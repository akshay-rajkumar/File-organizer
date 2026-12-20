import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/cleanable_item.dart';
import 'cleaner_guard.dart';

class LargeFilesScanner {
  LargeFilesScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const int defaultThresholdBytes = 50 * 1024 * 1024; // 50 MB

  List<CleanableItem> scanSync(
    String rootPath, {
    int thresholdBytes = defaultThresholdBytes,
    List<String>? explicitRoots,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final roots = explicitRoots ?? CleanerGuard.resolveUserVisibleRoots(rootPath);
    final results = <CleanableItem>[];
    final seenPaths = <String>{};
    var count = 0;

    void walk(Directory dir) {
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

      for (final entity in children) {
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
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;

        final name = p.basename(entity.path);
        if (name.startsWith('.')) continue;

        final normPath = p.posix.normalize(entity.path.replaceAll('\\', '/'));
        if (!seenPaths.add(normPath)) continue;

        count++;
        if (count % 50 == 0) {
          onProgress?.call('Scanning large files', count);
        }

        final modifiedUtc = stat.modified.toUtc();
        if (stat.size >= thresholdBytes && !guard.isTooRecent(modifiedUtc)) {
          final parentLabel = p.basename(p.dirname(entity.path));
          results.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.largeFiles,
              reason: 'In $parentLabel',
            ),
          );
        }
      }
    }

    for (final root in roots) {
      if (isCancelled?.call() == true) return const [];
      final dir = Directory(root);
      if (dir.existsSync()) {
        walk(dir);
      }
    }

    results.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    onProgress?.call('Scanning large files', count);
    return List<CleanableItem>.unmodifiable(results);
  }
}
