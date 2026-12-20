import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/clean_execution_report.dart';
import '../models/cleanable_item.dart';
import 'cleaner_guard.dart';

typedef CleanDeleteProgress = void Function(
  int deletedSoFar,
  int totalCount,
  String currentFileName,
  int reclaimedBytesSoFar,
);

class SafeCleanerExecutor {
  SafeCleanerExecutor({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  CleanExecutionReport executeSync(
    List<CleanableItem> selectedItems, {
    CleanDeleteProgress? onProgress,
  }) {
    if (selectedItems.isEmpty) {
      return const CleanExecutionReport(
        deletedCount: 0,
        failedCount: 0,
        reclaimedBytes: 0,
        deletedPaths: [],
        errors: [],
      );
    }

    final seenPaths = <String>{};
    final uniqueItems = <CleanableItem>[];
    for (final item in selectedItems) {
      final norm = p.posix.normalize(item.path.replaceAll('\\', '/'));
      if (seenPaths.add(norm)) {
        uniqueItems.add(item);
      }
    }

    final files = uniqueItems.where((i) => !i.isDirectory).toList();
    final dirs = uniqueItems.where((i) => i.isDirectory).toList()
      // Delete deepest directories first so nested empty trees clean cleanly.
      ..sort((a, b) => b.path.length.compareTo(a.path.length));

    var deletedCount = 0;
    var failedCount = 0;
    var reclaimedBytes = 0;
    final totalCount = uniqueItems.length;
    final deletedPaths = <String>[];
    final errors = <String>[];

    for (final item in files) {
      if (CleanerGuard.isProtectedPath(item.path)) {
        failedCount++;
        errors.add('Blocked protected path: ${item.path}');
        onProgress?.call(deletedCount, totalCount, item.name, reclaimedBytes);
        continue;
      }

      final file = File(item.path);
      try {
        if (!file.existsSync()) {
          failedCount++;
          errors.add('Missing file: ${item.path}');
          onProgress?.call(deletedCount, totalCount, item.name, reclaimedBytes);
          continue;
        }
        final stat = file.statSync();
        if (stat.type == FileSystemEntityType.link) {
          failedCount++;
          errors.add('Refused deleting symlink: ${item.path}');
          onProgress?.call(deletedCount, totalCount, item.name, reclaimedBytes);
          continue;
        }
        if (guard.isTooRecent(stat.modified.toUtc())) {
          failedCount++;
          errors.add('Skipped active/recent file (<60s): ${item.name}');
          onProgress?.call(deletedCount, totalCount, item.name, reclaimedBytes);
          continue;
        }
        final actualSize = stat.size;
        file.deleteSync();
        deletedCount++;
        reclaimedBytes += actualSize;
        deletedPaths.add(item.path);
        onProgress?.call(deletedCount, totalCount, item.name, reclaimedBytes);
      } catch (e) {
        failedCount++;
        errors.add('${item.name}: $e');
        onProgress?.call(deletedCount, totalCount, item.name, reclaimedBytes);
      }
    }

    for (final dirItem in dirs) {
      if (CleanerGuard.isProtectedPath(dirItem.path) ||
          CleanerGuard.isStandardRootDirectory(dirItem.path)) {
        failedCount++;
        errors.add('Blocked protected directory: ${dirItem.path}');
        onProgress?.call(deletedCount, totalCount, dirItem.name, reclaimedBytes);
        continue;
      }

      final dir = Directory(dirItem.path);
      try {
        if (!dir.existsSync()) {
          onProgress?.call(deletedCount, totalCount, dirItem.name, reclaimedBytes);
          continue;
        }
        if (dir.listSync(followLinks: false).isNotEmpty) {
          failedCount++;
          errors.add('Skipped non-empty folder: ${dirItem.name}');
          onProgress?.call(deletedCount, totalCount, dirItem.name, reclaimedBytes);
          continue;
        }
        dir.deleteSync();
        deletedCount++;
        deletedPaths.add(dirItem.path);
        onProgress?.call(deletedCount, totalCount, dirItem.name, reclaimedBytes);
      } catch (e) {
        failedCount++;
        errors.add('${dirItem.name}: $e');
        onProgress?.call(deletedCount, totalCount, dirItem.name, reclaimedBytes);
      }
    }

    return CleanExecutionReport(
      deletedCount: deletedCount,
      failedCount: failedCount,
      reclaimedBytes: reclaimedBytes,
      deletedPaths: List<String>.unmodifiable(deletedPaths),
      errors: List<String>.unmodifiable(errors),
    );
  }
}
