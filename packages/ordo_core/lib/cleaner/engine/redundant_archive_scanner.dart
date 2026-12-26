import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/redundant_archive_models.dart';
import 'cleaner_guard.dart';

class RedundantArchiveScanner {
  RedundantArchiveScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const String partialWarningMessage =
      'Check folder before deleting — extracted size is smaller than archive';

  /// Ordered longest-first so compound extensions strip cleanly before single
  /// extensions (`.tar.gz` before `.gz`).
  static const List<String> supportedExtensions = [
    '.tar.gz',
    '.tar.xz',
    '.tar.bz2',
    '.tgz',
    '.tar',
    '.zip',
    '.rar',
    '.7z',
  ];

  /// Returns the base stem of [fileName] if it ends with a supported archive
  /// extension, or `null` otherwise.
  static String? extractArchiveStem(String fileName) {
    if (fileName.isEmpty || fileName.startsWith('.')) return null;
    final lower = fileName.toLowerCase();
    for (final ext in supportedExtensions) {
      if (lower.endsWith(ext) && fileName.length > ext.length) {
        return fileName.substring(0, fileName.length - ext.length);
      }
    }
    return null;
  }

  static String _normalizeVariant(String input) =>
      input.toLowerCase().replaceAll(RegExp(r'[\s\-_]+'), '_');

  RedundantArchiveScanResult scanSync(
    String rootPath, {
    List<String>? explicitRoots,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final roots = explicitRoots ?? CleanerGuard.resolveUserVisibleRoots(rootPath);
    final items = <RedundantArchiveItem>[];
    final seenArchives = <String>{};
    var scannedCount = 0;

    ({int bytes, int fileCount}) measureFolder(Directory dir) {
      var bytes = 0;
      var count = 0;

      void walk(Directory current) {
        if (isCancelled?.call() == true) return;
        if (CleanerGuard.isProtectedPath(current.path)) return;

        List<FileSystemEntity> entries;
        try {
          entries = current.listSync(followLinks: false);
        } on FileSystemException {
          return;
        }

        for (final entity in entries) {
          if (isCancelled?.call() == true) return;
          if (CleanerGuard.isProtectedPath(entity.path)) continue;

          FileStat stat;
          try {
            stat = entity.statSync();
          } on FileSystemException {
            continue;
          }

          if (stat.type == FileSystemEntityType.link) continue;
          if (stat.type == FileSystemEntityType.directory) {
            walk(Directory(entity.path));
          } else if (stat.type == FileSystemEntityType.file) {
            count++;
            bytes += stat.size;
          }
        }
      }

      walk(dir);
      return (bytes: bytes, fileCount: count);
    }

    void scanDirectory(Directory dir) {
      if (isCancelled?.call() == true) return;
      if (CleanerGuard.isProtectedPath(dir.path)) return;
      final dirName = p.basename(dir.path);
      if (dirName.startsWith('.')) return;

      List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } on FileSystemException {
        return;
      }

      final siblingDirs = <Directory>[];
      final candidateArchives = <({File file, String name, String stem, FileStat stat})>[];

      for (final entity in children) {
        if (isCancelled?.call() == true) return;
        if (CleanerGuard.isProtectedPath(entity.path)) continue;

        final name = p.basename(entity.path);
        if (name.startsWith('.') || name.startsWith('.trashed-')) continue;

        FileStat stat;
        try {
          stat = entity.statSync();
        } on FileSystemException {
          continue;
        }

        if (stat.type == FileSystemEntityType.link) continue;
        if (stat.type == FileSystemEntityType.directory) {
          siblingDirs.add(Directory(entity.path));
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;

        scannedCount++;
        if (scannedCount % 40 == 0) {
          onProgress?.call('Scanning archives', scannedCount);
        }

        final modifiedUtc = stat.modified.toUtc();
        if (stat.size <= 0 || guard.isTooRecent(modifiedUtc)) continue;

        final stem = extractArchiveStem(name);
        if (stem == null || stem.trim().isEmpty) continue;

        candidateArchives.add((
          file: File(entity.path),
          name: name,
          stem: stem,
          stat: stat,
        ));
      }

      if (candidateArchives.isNotEmpty && siblingDirs.isNotEmpty) {
        for (final arch in candidateArchives) {
          if (isCancelled?.call() == true) return;
          final normPath = p.posix.normalize(arch.file.path.replaceAll('\\', '/'));
          if (!seenArchives.add(normPath)) continue;

          final stemLower = arch.stem.toLowerCase();
          final stemNorm = _normalizeVariant(arch.stem);

          Directory? exactNameMatch;
          Directory? variantNameMatch;
          for (final sib in siblingDirs) {
            if (CleanerGuard.isStandardRootDirectory(sib.path, rootPath: rootPath)) {
              continue;
            }
            final sibName = p.basename(sib.path);
            if (sibName.toLowerCase() == stemLower) {
              exactNameMatch = sib;
              break;
            }
            if (variantNameMatch == null &&
                _normalizeVariant(sibName) == stemNorm) {
              variantNameMatch = sib;
            }
          }

          final matchedDir = exactNameMatch ?? variantNameMatch;
          if (matchedDir == null) continue;

          final stats = measureFolder(matchedDir);
          if (stats.fileCount <= 0 || stats.bytes <= 0) {
            // Safety validation: ignore empty or unreadable directories.
            continue;
          }

          final isExact = stats.bytes >= (arch.stat.size * 0.50);
          items.add(
            RedundantArchiveItem(
              archivePath: arch.file.path,
              archiveName: arch.name,
              archiveSizeBytes: arch.stat.size,
              archiveModifiedAt: arch.stat.modified.toUtc(),
              extractedFolderPath: matchedDir.path,
              extractedFolderName: p.basename(matchedDir.path),
              extractedFolderBytes: stats.bytes,
              extractedFileCount: stats.fileCount,
              confidence: isExact
                  ? ArchiveMatchConfidence.exact
                  : ArchiveMatchConfidence.partial,
              warningLabel: isExact ? null : partialWarningMessage,
            ),
          );
        }
      }

      for (final subDir in siblingDirs) {
        if (isCancelled?.call() == true) return;
        scanDirectory(subDir);
      }
    }

    for (final root in roots) {
      if (isCancelled?.call() == true) break;
      final dir = Directory(root);
      if (dir.existsSync()) {
        scanDirectory(dir);
      }
    }

    onProgress?.call('Scanning archives', scannedCount);
    return RedundantArchiveScanResult.fromItems(items);
  }
}
