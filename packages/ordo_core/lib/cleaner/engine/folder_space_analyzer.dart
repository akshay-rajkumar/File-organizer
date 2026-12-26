import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/cleanable_item.dart';
import '../models/folder_space_models.dart';
import 'cleaner_guard.dart';

class FolderSpaceAnalyzer {
  FolderSpaceAnalyzer({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const int defaultRecentHeavyMinBytes = 5 * 1024 * 1024; // 5 MB
  static const int defaultRecentDays = 7;
  static const int defaultRecentMaxCount = 100;

  FolderSpaceScanResult analyzeSync(
    String rootPath, {
    String? rootDisplayName,
    int recentHeavyMinBytes = defaultRecentHeavyMinBytes,
    int recentDays = defaultRecentDays,
    int recentMaxCount = defaultRecentMaxCount,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final sw = Stopwatch()..start();
    final cutoff = guard.now.subtract(Duration(days: recentDays));
    final recentCandidates = <CleanableItem>[];
    var totalScannedFiles = 0;

    FolderSpaceNode buildNode(Directory dir, {required bool isRoot}) {
      final resolvedName = isRoot
          ? (rootDisplayName ??
              (p.basename(dir.path).isEmpty ? 'Storage' : p.basename(dir.path)))
          : p.basename(dir.path);

      if (isCancelled?.call() == true) {
        return FolderSpaceNode(
          path: dir.path,
          name: resolvedName,
          totalBytes: 0,
          directFilesBytes: 0,
          fileCount: 0,
          directFileCount: 0,
          folderCount: 0,
        );
      }

      List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } on FileSystemException {
        return FolderSpaceNode(
          path: dir.path,
          name: resolvedName,
          totalBytes: 0,
          directFilesBytes: 0,
          fileCount: 0,
          directFileCount: 0,
          folderCount: 0,
        );
      }

      final directFiles = <CleanableItem>[];
      final subFolders = <FolderSpaceNode>[];
      var directBytes = 0;
      DateTime? latestModified;

      try {
        latestModified = dir.statSync().modified.toUtc();
      } on FileSystemException {
        latestModified = null;
      }

      for (final entity in children) {
        if (isCancelled?.call() == true) break;
        if (CleanerGuard.isProtectedPath(entity.path)) continue;

        final name = p.basename(entity.path);
        if (name.startsWith('.trashed-')) continue;

        FileStat stat;
        try {
          stat = entity.statSync();
        } on FileSystemException {
          continue;
        }

        if (stat.type == FileSystemEntityType.link) continue;

        if (stat.type == FileSystemEntityType.directory) {
          if (name.startsWith('.')) continue;
          final childNode = buildNode(Directory(entity.path), isRoot: false);
          subFolders.add(childNode);
          final childMod = childNode.lastModified;
          if (childMod != null &&
              (latestModified == null || childMod.isAfter(latestModified))) {
            latestModified = childMod;
          }
          continue;
        }

        if (stat.type != FileSystemEntityType.file) continue;
        if (name.startsWith('.')) continue;

        final modifiedUtc = stat.modified.toUtc();
        if (latestModified == null || modifiedUtc.isAfter(latestModified)) {
          latestModified = modifiedUtc;
        }

        totalScannedFiles++;
        if (totalScannedFiles % 60 == 0) {
          onProgress?.call('Analyzing folder space', totalScannedFiles);
        }

        final parentLabel = p.basename(dir.path);
        final item = CleanableItem(
          path: entity.path,
          name: name,
          sizeBytes: stat.size,
          modifiedAt: modifiedUtc,
          category: CleanCategory.largeFiles,
          reason: 'In $parentLabel',
        );
        directFiles.add(item);
        directBytes += stat.size;

        if (stat.size >= recentHeavyMinBytes && modifiedUtc.isAfter(cutoff)) {
          recentCandidates.add(item);
        }
      }

      directFiles.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      subFolders.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));

      var recursiveBytes = directBytes;
      var recursiveFiles = directFiles.length;
      var recursiveFolders = subFolders.length;
      for (final sub in subFolders) {
        recursiveBytes += sub.totalBytes;
        recursiveFiles += sub.fileCount;
        recursiveFolders += sub.folderCount;
      }

      return FolderSpaceNode(
        path: dir.path,
        name: resolvedName,
        totalBytes: recursiveBytes,
        directFilesBytes: directBytes,
        fileCount: recursiveFiles,
        directFileCount: directFiles.length,
        folderCount: recursiveFolders,
        lastModified: latestModified,
        subFolders: List<FolderSpaceNode>.unmodifiable(subFolders),
        directFiles: List<CleanableItem>.unmodifiable(directFiles),
      );
    }

    final rootDir = Directory(rootPath);
    final rootNode = rootDir.existsSync()
        ? buildNode(rootDir, isRoot: true)
        : FolderSpaceNode(
            path: rootPath,
            name: rootDisplayName ?? 'Storage',
            totalBytes: 0,
            directFilesBytes: 0,
            fileCount: 0,
            directFileCount: 0,
            folderCount: 0,
          );

    recentCandidates.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    final cappedRecent = recentCandidates.length > recentMaxCount
        ? recentCandidates.sublist(0, recentMaxCount)
        : recentCandidates;

    sw.stop();
    onProgress?.call('Analyzing folder space', totalScannedFiles);
    return FolderSpaceScanResult(
      root: rootNode,
      recentHeavyFiles: List<CleanableItem>.unmodifiable(cappedRecent),
      scanDuration: sw.elapsed,
      totalScannedFiles: totalScannedFiles,
    );
  }
}
