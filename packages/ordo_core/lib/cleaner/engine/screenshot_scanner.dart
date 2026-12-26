import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/screenshot_models.dart';
import 'cleaner_guard.dart';

class ScreenshotScanner {
  ScreenshotScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const Set<String> imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'webp',
    'heic',
  };

  static const List<String> defaultAndroidRelativeDirs = [
    'Pictures/Screenshots',
    'DCIM/Screenshots',
    'Screenshots',
  ];

  static final RegExp fallbackScreenshotRegex = RegExp(
    r'^(screenshot|screen_shot|scr_)',
    caseSensitive: false,
  );

  static final RegExp cameraPhotoPrefixRegex = RegExp(
    r'^(img_|pxl_|dsc_|mvimg_|vid_)',
    caseSensitive: false,
  );

  static List<String> resolveAndroidScreenshotDirs(String rootPath) {
    return [
      for (final rel in defaultAndroidRelativeDirs)
        p.joinAll([rootPath, ...rel.split('/')]),
    ];
  }

  ScreenshotScanResult scanSync(
    String rootPath, {
    List<String>? screenshotDirectories,
    List<String>? fallbackSearchDirectories,
    bool includeFilenameFallback = true,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final primaryDirs =
        screenshotDirectories ?? resolveAndroidScreenshotDirs(rootPath);
    final fallbackDirs = fallbackSearchDirectories ??
        [
          p.join(rootPath, 'Pictures'),
          p.join(rootPath, 'DCIM'),
        ];

    final seenCanonical = <String>{};
    final items = <ScreenshotItem>[];
    var scannedCount = 0;

    String canonicalKey(File file) {
      try {
        return file.resolveSymbolicLinksSync();
      } on FileSystemException {
        return p.posix.normalize(file.path.replaceAll('\\', '/'));
      }
    }

    ScreenshotAgeBucket bucketFor(DateTime modifiedUtc) {
      final age = guard.now.difference(modifiedUtc);
      if (age.inDays >= 90) return ScreenshotAgeBucket.olderThan90Days;
      if (age.inDays >= 30) return ScreenshotAgeBucket.days30To90;
      if (age.inDays >= 7) return ScreenshotAgeBucket.days7To30;
      return ScreenshotAgeBucket.last7Days;
    }

    void considerFile(
      FileSystemEntity entity, {
      required bool requireFilenamePrefix,
    }) {
      if (isCancelled?.call() == true) return;
      if (CleanerGuard.isProtectedPath(entity.path)) return;

      final name = p.basename(entity.path);
      if (name.startsWith('.') || name.startsWith('.trashed-')) return;

      FileStat stat;
      try {
        stat = entity.statSync();
      } on FileSystemException {
        return;
      }

      if (stat.type != FileSystemEntityType.file) return;

      final dot = name.lastIndexOf('.');
      final ext = (dot > 0 && dot < name.length - 1)
          ? name.substring(dot + 1).toLowerCase()
          : '';
      if (!imageExtensions.contains(ext)) return;

      if (requireFilenamePrefix) {
        if (cameraPhotoPrefixRegex.hasMatch(name)) return;
        if (!fallbackScreenshotRegex.hasMatch(name)) return;
      }

      final modifiedUtc = stat.modified.toUtc();
      if (guard.isTooRecent(modifiedUtc)) return;

      final file = File(entity.path);
      final key = canonicalKey(file);
      if (!seenCanonical.add(key)) return;

      scannedCount++;
      if (scannedCount % 40 == 0) {
        onProgress?.call('Scanning screenshots', scannedCount);
      }

      items.add(
        ScreenshotItem(
          path: entity.path,
          name: name,
          sizeBytes: stat.size,
          modifiedAt: modifiedUtc,
          ageBucket: bucketFor(modifiedUtc),
          parentFolder: p.basename(p.dirname(entity.path)),
        ),
      );
    }

    void walkScreenshotDir(Directory dir) {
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
          walkScreenshotDir(Directory(entity.path));
          continue;
        }
        considerFile(entity, requireFilenamePrefix: false);
      }
    }

    for (final dirPath in primaryDirs) {
      if (isCancelled?.call() == true) break;
      final dir = Directory(dirPath);
      if (!CleanerGuard.isProtectedPath(dirPath) && dir.existsSync()) {
        walkScreenshotDir(dir);
      }
    }

    if (includeFilenameFallback && isCancelled?.call() != true) {
      for (final fallbackPath in fallbackDirs) {
        if (isCancelled?.call() == true) break;
        final dir = Directory(fallbackPath);
        if (CleanerGuard.isProtectedPath(fallbackPath) || !dir.existsSync()) {
          continue;
        }
        List<FileSystemEntity> children;
        try {
          children = dir.listSync(followLinks: false);
        } on FileSystemException {
          continue;
        }
        for (final entity in children) {
          if (isCancelled?.call() == true) break;
          FileStat stat;
          try {
            stat = entity.statSync();
          } on FileSystemException {
            continue;
          }
          if (stat.type != FileSystemEntityType.file) continue;
          considerFile(entity, requireFilenamePrefix: true);
        }
      }
    }

    onProgress?.call('Scanning screenshots', scannedCount);
    return ScreenshotScanResult.fromItems(items);
  }
}
