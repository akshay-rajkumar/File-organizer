import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/cleanable_item.dart';
import 'cleaner_guard.dart';

/// Safely inspects user-owned Linux Trash (`~/.local/share/Trash/files`),
/// thumbnail cache (`~/.cache/thumbnails`), and optional user-space developer
/// caches (`~/.cache/pip`, `~/.cache/npm`). Never invokes `sudo` or inspects
/// `/var/cache`.
class LinuxCacheAndTrashScanner {
  LinuxCacheAndTrashScanner({
    CleanerGuard? guard,
    this.includeDeveloperCaches = true,
  }) : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;
  final bool includeDeveloperCaches;

  static const String bucketTrash = 'Trash';
  static const String bucketThumbnails = 'Thumbnail Cache';
  static const String bucketPip = 'pip Cache';
  static const String bucketNpm = 'npm Cache';

  Map<String, List<CleanableItem>> scanSync(
    String homeDirectory, {
    String? xdgDataHome,
    String? xdgCacheHome,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final resolvedDataHome = (xdgDataHome != null && xdgDataHome.trim().isNotEmpty)
        ? xdgDataHome.trim()
        : p.join(homeDirectory, '.local', 'share');
    final resolvedCacheHome =
        (xdgCacheHome != null && xdgCacheHome.trim().isNotEmpty)
            ? xdgCacheHome.trim()
            : p.join(homeDirectory, '.cache');

    final candidates = <String, Directory>{
      bucketTrash: Directory(p.join(resolvedDataHome, 'Trash', 'files')),
      bucketThumbnails: Directory(p.join(resolvedCacheHome, 'thumbnails')),
      if (includeDeveloperCaches) ...{
        bucketPip: Directory(p.join(resolvedCacheHome, 'pip')),
        bucketNpm: Directory(p.join(resolvedCacheHome, 'npm')),
      },
    };

    final result = <String, List<CleanableItem>>{};
    var totalScanned = 0;

    for (final entry in candidates.entries) {
      if (isCancelled?.call() == true) return const {};
      final bucket = entry.key;
      final dir = entry.value;
      if (!dir.existsSync() || CleanerGuard.isProtectedPath(dir.path)) {
        continue;
      }

      final bucketItems = <CleanableItem>[];

      void walk(Directory current) {
        if (isCancelled?.call() == true) return;
        if (CleanerGuard.isProtectedPath(current.path)) return;

        List<FileSystemEntity> children;
        try {
          children = current.listSync(followLinks: false);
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

          totalScanned++;
          if (totalScanned % 50 == 0) {
            onProgress?.call('Inspecting Linux caches & trash', totalScanned);
          }

          final modifiedUtc = stat.modified.toUtc();
          if (guard.isTooRecent(modifiedUtc)) continue;

          final name = p.basename(entity.path);
          bucketItems.add(
            CleanableItem(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modifiedAt: modifiedUtc,
              category: CleanCategory.userCachesAndTrash,
              reason: bucket,
              groupId: bucket,
            ),
          );
        }
      }

      walk(dir);
      if (bucketItems.isNotEmpty) {
        bucketItems.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
        result[bucket] = List<CleanableItem>.unmodifiable(bucketItems);
      }
    }

    onProgress?.call('Inspecting Linux caches & trash', totalScanned);
    return Map<String, List<CleanableItem>>.unmodifiable(result);
  }
}
