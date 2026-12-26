import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/cleanable_item.dart';
import '../models/storage_breakdown.dart';
import 'cleaner_guard.dart';

class JunkScanOutput {
  const JunkScanOutput({
    required this.junkItems,
    required this.apkItems,
    this.installerItems = const [],
    required this.emptyFolders,
    required this.categoryBytes,
    required this.filesScanned,
  });

  final List<CleanableItem> junkItems;
  final List<CleanableItem> apkItems;
  final List<CleanableItem> installerItems;
  final List<CleanableItem> emptyFolders;
  final Map<StorageMediaBucket, int> categoryBytes;
  final int filesScanned;
}

class JunkAndClutterScanner {
  JunkAndClutterScanner({
    CleanerGuard? guard,
    this.includeLinuxInstallers = false,
    this.includeLinuxSwapAndTilde = false,
  }) : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;
  final bool includeLinuxInstallers;
  final bool includeLinuxSwapAndTilde;

  static const Set<String> junkExtensions = {
    'tmp',
    'temp',
    'log',
    'bak',
    'old',
    'dmp',
    'crdownload',
    'part',
  };

  static const Set<String> linuxExtraJunkExtensions = {
    'swp',
    'swo',
  };

  static const Set<String> apkExtensions = {
    'apk',
    'apks',
    'xapk',
  };

  static const Set<String> linuxInstallerExtensions = {
    'deb',
    'rpm',
    'appimage',
    'flatpakref',
    'snap',
    'run',
  };

  static final RegExp _installerArchiveNameRegex = RegExp(
    r'(installer|setup|appimage|bundle|launcher)',
    caseSensitive: false,
  );

  static const Set<String> _archiveExtensions = {
    'zip',
    'gz',
    'tgz',
    'xz',
    'bz2',
  };

  static bool _isThumbnailDir(String path) {
    final norm = p.posix.normalize(path.replaceAll('\\', '/'));
    return norm.endsWith('/DCIM/.thumbnails') ||
        norm.endsWith('/Pictures/.thumbnails') ||
        norm.endsWith('/.cache/thumbnails');
  }

  static bool _isInsideThumbnailDir(String filePath) {
    final norm = p.posix.normalize(filePath.replaceAll('\\', '/'));
    return norm.contains('/DCIM/.thumbnails/') ||
        norm.contains('/Pictures/.thumbnails/') ||
        norm.contains('/.cache/thumbnails/');
  }

  static bool _isInsideDownloads(String filePath, String rootPath) {
    final normRoot = p.posix.normalize(rootPath.replaceAll('\\', '/'));
    final normFile = p.posix.normalize(filePath.replaceAll('\\', '/'));
    final rel = p.posix.relative(normFile, from: normRoot).toLowerCase();
    final topSeg = rel.split('/').firstOrNull ?? '';
    return topSeg == 'download' ||
        topSeg == 'downloads' ||
        p.posix.basename(normRoot).toLowerCase() == 'downloads';
  }

  static bool _shouldScanApkLocation(String filePath, String rootPath) {
    final normRoot = p.posix.normalize(rootPath.replaceAll('\\', '/'));
    final normFile = p.posix.normalize(filePath.replaceAll('\\', '/'));
    final rel = p.posix.relative(normFile, from: normRoot).toLowerCase();
    final topSeg = rel.split('/').firstOrNull ?? '';
    return topSeg == 'download' ||
        topSeg == 'downloads' ||
        topSeg == 'documents' ||
        rel.contains('whatsapp') ||
        rel.contains('telegram') ||
        rel.contains('messenger') ||
        !CleanerGuard.standardFolderNamesLower.contains(topSeg);
  }

  JunkScanOutput scanSync(
    String rootPath, {
    List<String>? explicitRoots,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final junkItems = <CleanableItem>[];
    final apkItems = <CleanableItem>[];
    final installerItems = <CleanableItem>[];
    final emptyFolders = <CleanableItem>[];
    final bucketTotals = <StorageMediaBucket, int>{
      for (final b in StorageMediaBucket.values) b: 0,
    };
    final seenCanonicalFiles = <String>{};
    final seenCanonicalEmptyDirs = <String>{};
    var filesScanned = 0;

    // Post-order recursive walk returning `true` when subtree has zero live
    // entries (files or non-empty subdirectories).
    bool walkDir(Directory dir, {required bool isRoot}) {
      if (isCancelled?.call() == true) return false;
      if (!isRoot && CleanerGuard.isProtectedPath(dir.path)) return false;

      final dirName = p.basename(dir.path);
      if (!isRoot && dirName.startsWith('.') && !_isThumbnailDir(dir.path)) {
        return false;
      }

      List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } on FileSystemException {
        return false;
      }

      if (children.isEmpty) {
        if (!isRoot &&
            !CleanerGuard.isStandardRootDirectory(dir.path, rootPath: rootPath) &&
            !_isThumbnailDir(dir.path) &&
            seenCanonicalEmptyDirs.add(CleanerGuard.canonicalPathOf(dir.path))) {
          DateTime modifiedAt;
          try {
            modifiedAt = dir.statSync().modified.toUtc();
          } on FileSystemException {
            modifiedAt = guard.now;
          }
          emptyFolders.add(
            CleanableItem(
              path: dir.path,
              name: dirName,
              sizeBytes: 0,
              modifiedAt: modifiedAt,
              category: CleanCategory.emptyFolders,
              reason: 'Empty folder (${p.relative(dir.path, from: rootPath)})',
              isDirectory: true,
            ),
          );
          return true;
        }
        return false;
      }

      var hasLiveChild = false;

      for (final entity in children) {
        if (isCancelled?.call() == true) return false;
        if (CleanerGuard.isProtectedPath(entity.path)) {
          hasLiveChild = true;
          continue;
        }

        FileStat stat;
        try {
          stat = entity.statSync();
        } on FileSystemException {
          hasLiveChild = true;
          continue;
        }

        if (stat.type == FileSystemEntityType.link) {
          hasLiveChild = true;
          continue;
        }

        if (stat.type == FileSystemEntityType.directory) {
          final subEmpty = walkDir(Directory(entity.path), isRoot: false);
          if (!subEmpty) {
            hasLiveChild = true;
          }
          continue;
        }

        if (stat.type != FileSystemEntityType.file) {
          hasLiveChild = true;
          continue;
        }

        hasLiveChild = true;
        final canonicalFile = CleanerGuard.canonicalPathOf(entity.path);
        if (!seenCanonicalFiles.add(canonicalFile)) {
          continue;
        }
        filesScanned++;
        if (filesScanned % 50 == 0) {
          onProgress?.call('Scanning storage', filesScanned);
        }

        final name = p.basename(entity.path);
        final dot = name.lastIndexOf('.');
        final ext = (dot > 0 && dot < name.length - 1)
            ? name.substring(dot + 1).toLowerCase()
            : '';

        final bucket = StorageMediaBucket.fromExtension(
          ext,
          includeLinuxInstallers: includeLinuxInstallers,
        );
        bucketTotals[bucket] = (bucketTotals[bucket] ?? 0) + stat.size;

        final modifiedUtc = stat.modified.toUtc();
        if (guard.isTooRecent(modifiedUtc)) {
          continue;
        }

        if (_isInsideThumbnailDir(entity.path)) {
          junkItems.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.junkAndTemp,
              reason: 'Thumbnail cache file',
            ),
          );
          continue;
        }

        if (includeLinuxSwapAndTilde && linuxExtraJunkExtensions.contains(ext)) {
          junkItems.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.junkAndTemp,
              reason: 'Editor swap file (.$ext)',
            ),
          );
          continue;
        }

        if (name.startsWith('.')) {
          continue;
        }

        if (includeLinuxSwapAndTilde && name.endsWith('~')) {
          junkItems.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.junkAndTemp,
              reason: 'Backup file (*~)',
            ),
          );
          continue;
        }

        if (junkExtensions.contains(ext)) {
          junkItems.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.junkAndTemp,
              reason: 'Temporary/junk .$ext file',
            ),
          );
          continue;
        }

        if (includeLinuxInstallers && _isInsideDownloads(entity.path, rootPath)) {
          if (linuxInstallerExtensions.contains(ext)) {
            installerItems.add(
              CleanableItem(
                path: entity.path,
                name: name,
                sizeBytes: stat.size,
                modifiedAt: modifiedUtc,
                category: CleanCategory.obsoleteInstallers,
                reason: 'Linux installer package (.$ext)',
              ),
            );
            continue;
          }
          if (_archiveExtensions.contains(ext) &&
              _installerArchiveNameRegex.hasMatch(name)) {
            installerItems.add(
              CleanableItem(
                path: entity.path,
                name: name,
                sizeBytes: stat.size,
                modifiedAt: modifiedUtc,
                category: CleanCategory.obsoleteInstallers,
                reason: 'Installer archive in Downloads',
              ),
            );
            continue;
          }
        }

        if (apkExtensions.contains(ext) &&
            _shouldScanApkLocation(entity.path, rootPath)) {
          apkItems.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.obsoleteApks,
              reason: 'Installer package (.$ext)',
            ),
          );
        }
      }

      if (!hasLiveChild &&
          !isRoot &&
          !CleanerGuard.isStandardRootDirectory(dir.path, rootPath: rootPath) &&
          !_isThumbnailDir(dir.path) &&
          seenCanonicalEmptyDirs.add(CleanerGuard.canonicalPathOf(dir.path))) {
        DateTime modifiedAt;
        try {
          modifiedAt = dir.statSync().modified.toUtc();
        } on FileSystemException {
          modifiedAt = guard.now;
        }
        emptyFolders.add(
          CleanableItem(
            path: dir.path,
            name: dirName,
            sizeBytes: 0,
            modifiedAt: modifiedAt,
            category: CleanCategory.emptyFolders,
            reason: 'Contains only empty subdirectories',
            isDirectory: true,
          ),
        );
        return true;
      }

      return !hasLiveChild;
    }

    final scanRoots = explicitRoots ?? [rootPath];
    for (final scanRoot in scanRoots) {
      if (isCancelled?.call() == true) break;
      final root = Directory(scanRoot);
      if (root.existsSync()) {
        walkDir(root, isRoot: true);
      }
    }

    junkItems.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    apkItems.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    installerItems.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    // Sort empty folders deepest-first so nested trees delete cleanly.
    emptyFolders.sort((a, b) => b.path.length.compareTo(a.path.length));

    onProgress?.call('Scanning storage', filesScanned);
    return JunkScanOutput(
      junkItems: List<CleanableItem>.unmodifiable(junkItems),
      apkItems: List<CleanableItem>.unmodifiable(apkItems),
      installerItems: List<CleanableItem>.unmodifiable(installerItems),
      emptyFolders: List<CleanableItem>.unmodifiable(emptyFolders),
      categoryBytes: Map<StorageMediaBucket, int>.unmodifiable(bucketTotals),
      filesScanned: filesScanned,
    );
  }
}
