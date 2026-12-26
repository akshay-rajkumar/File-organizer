import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/app_media_models.dart';
import '../models/cleanable_item.dart';
import 'cleaner_guard.dart';

class AppMediaScanner {
  AppMediaScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const Set<String> imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'heic',
    'avif',
    'bmp',
  };

  static const Set<String> videoExtensions = {
    'mp4',
    'mkv',
    'mov',
    'avi',
    'webm',
    '3gp',
    'm4v',
  };

  static const Set<String> audioExtensions = {
    'mp3',
    'wav',
    'flac',
    'ogg',
    'opus',
    'm4a',
    'aac',
    'amr',
  };

  static const Set<String> documentExtensions = {
    'pdf',
    'doc',
    'docx',
    'txt',
    'md',
    'rtf',
    'odt',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'csv',
  };

  static bool isImagePath(String path) => imageExtensions.contains(_extOf(path));

  static bool isVideoPath(String path) => videoExtensions.contains(_extOf(path));

  static const Set<String> _ignoredSubdirNames = {
    'private',
    'sent',
    '.statuses',
    '.links',
    '.shared',
  };

  static const Set<String> _ignoredCacheExtensions = {
    'nomedia',
    'tmp',
    'temp',
    'bak',
  };

  static bool isAudioPath(String path) => audioExtensions.contains(_extOf(path));

  static String _extOf(String path) {
    final name = p.basename(path);
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot >= name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  AppMediaScanResult scanSync(
    String sharedRootPath, {
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final globalSeenPaths = <String>{};
    var totalInspected = 0;

    void collectDirectory({
      required String dirPath,
      required AppMediaBucketType? fixedBucket,
      required Map<AppMediaBucketType, List<CleanableItem>> targetBuckets,
      required bool recursive,
      required String appLabel,
    }) {
      if (isCancelled?.call() == true) return;
      final dir = Directory(dirPath);
      if (!dir.existsSync() || CleanerGuard.isProtectedPath(dirPath)) return;

      List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } on FileSystemException {
        return;
      }

      for (final entity in children) {
        if (isCancelled?.call() == true) return;
        final name = p.basename(entity.path);
        if (name == '.nomedia' || CleanerGuard.isProtectedPath(entity.path)) {
          continue;
        }

        FileStat stat;
        try {
          stat = entity.statSync();
        } on FileSystemException {
          continue;
        }

        if (stat.type == FileSystemEntityType.link) continue;
        if (stat.type == FileSystemEntityType.directory) {
          final lowerDir = name.toLowerCase();
          if (recursive &&
              !name.startsWith('.') &&
              !_ignoredSubdirNames.contains(lowerDir)) {
            collectDirectory(
              dirPath: entity.path,
              fixedBucket: fixedBucket,
              targetBuckets: targetBuckets,
              recursive: true,
              appLabel: appLabel,
            );
          }
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;
        final lowerName = name.toLowerCase();
        if (name.startsWith('.') ||
            name.startsWith('.trashed-') ||
            lowerName == 'thumbs.db') {
          continue;
        }
        final ext = _extOf(entity.path);
        if (_ignoredCacheExtensions.contains(ext)) continue;

        final modifiedUtc = stat.modified.toUtc();
        if (guard.isTooRecent(modifiedUtc)) continue;

        final AppMediaBucketType? bucket;
        if (fixedBucket != null) {
          bucket = fixedBucket;
        } else {
          if (imageExtensions.contains(ext)) {
            bucket = AppMediaBucketType.images;
          } else if (videoExtensions.contains(ext)) {
            bucket = AppMediaBucketType.videos;
          } else if (audioExtensions.contains(ext)) {
            bucket = AppMediaBucketType.audio;
          } else if (documentExtensions.contains(ext)) {
            bucket = AppMediaBucketType.documents;
          } else {
            bucket = null;
          }
        }
        if (bucket == null) continue;

        final canonicalPath = CleanerGuard.canonicalPathOf(entity.path);
        if (!globalSeenPaths.add(canonicalPath)) continue;

        totalInspected++;
        if (totalInspected % 50 == 0) {
          onProgress?.call('Scanning app media ($appLabel)', totalInspected);
        }

        targetBuckets.putIfAbsent(bucket, () => <CleanableItem>[]).add(
              CleanableItem(
                path: entity.path,
                name: name,
                sizeBytes: stat.size,
                modifiedAt: modifiedUtc,
                category: CleanCategory.whatsappMedia,
                reason: '$appLabel · ${bucket.label}',
                groupId: '${appLabel}_${bucket.name}',
              ),
            );
      }
    }

    AppMediaGroup? finalizeGroup(
      MediaAppKind kind,
      Map<AppMediaBucketType, List<CleanableItem>> rawBuckets,
    ) {
      if (rawBuckets.isEmpty) return null;
      final sortedMap = <AppMediaBucketType, List<CleanableItem>>{};
      for (final bucketType in AppMediaBucketType.values) {
        final list = rawBuckets[bucketType];
        if (list != null && list.isNotEmpty) {
          list.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
          sortedMap[bucketType] = List<CleanableItem>.unmodifiable(list);
        }
      }
      if (sortedMap.isEmpty) return null;
      return AppMediaGroup(
        appKind: kind,
        displayName: kind.displayName,
        buckets: Map<AppMediaBucketType, List<CleanableItem>>.unmodifiable(
          sortedMap,
        ),
      );
    }

    final groups = <AppMediaGroup>[];

    // 1. WhatsApp
    final waBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    for (final root in [
      p.join(sharedRootPath, 'Android', 'media', 'com.whatsapp', 'WhatsApp', 'Media'),
      p.join(sharedRootPath, 'WhatsApp', 'Media'),
    ]) {
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Video', 'Sent'),
        fixedBucket: AppMediaBucketType.sentVideos,
        targetBuckets: waBuckets,
        recursive: false,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Video'),
        fixedBucket: AppMediaBucketType.videos,
        targetBuckets: waBuckets,
        recursive: false,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Images', 'Sent'),
        fixedBucket: AppMediaBucketType.sentImages,
        targetBuckets: waBuckets,
        recursive: false,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Images'),
        fixedBucket: AppMediaBucketType.images,
        targetBuckets: waBuckets,
        recursive: false,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Documents'),
        fixedBucket: AppMediaBucketType.documents,
        targetBuckets: waBuckets,
        recursive: true,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Audio'),
        fixedBucket: AppMediaBucketType.audio,
        targetBuckets: waBuckets,
        recursive: true,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'WhatsApp Voice Notes'),
        fixedBucket: AppMediaBucketType.audio,
        targetBuckets: waBuckets,
        recursive: true,
        appLabel: MediaAppKind.whatsapp.displayName,
      );
    }
    final waGroup = finalizeGroup(MediaAppKind.whatsapp, waBuckets);
    if (waGroup != null) groups.add(waGroup);

    // 2. WhatsApp Business
    final wabBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    for (final root in [
      p.join(
        sharedRootPath,
        'Android',
        'media',
        'com.whatsapp.w4b',
        'WhatsApp Business',
        'Media',
      ),
      p.join(sharedRootPath, 'WhatsApp Business', 'Media'),
    ]) {
      for (final prefix in const ['WhatsApp Business', 'WhatsApp']) {
        collectDirectory(
          dirPath: p.join(root, '$prefix Video', 'Sent'),
          fixedBucket: AppMediaBucketType.sentVideos,
          targetBuckets: wabBuckets,
          recursive: false,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
        collectDirectory(
          dirPath: p.join(root, '$prefix Video'),
          fixedBucket: AppMediaBucketType.videos,
          targetBuckets: wabBuckets,
          recursive: false,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
        collectDirectory(
          dirPath: p.join(root, '$prefix Images', 'Sent'),
          fixedBucket: AppMediaBucketType.sentImages,
          targetBuckets: wabBuckets,
          recursive: false,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
        collectDirectory(
          dirPath: p.join(root, '$prefix Images'),
          fixedBucket: AppMediaBucketType.images,
          targetBuckets: wabBuckets,
          recursive: false,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
        collectDirectory(
          dirPath: p.join(root, '$prefix Documents'),
          fixedBucket: AppMediaBucketType.documents,
          targetBuckets: wabBuckets,
          recursive: true,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
        collectDirectory(
          dirPath: p.join(root, '$prefix Audio'),
          fixedBucket: AppMediaBucketType.audio,
          targetBuckets: wabBuckets,
          recursive: true,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
        collectDirectory(
          dirPath: p.join(root, '$prefix Voice Notes'),
          fixedBucket: AppMediaBucketType.audio,
          targetBuckets: wabBuckets,
          recursive: true,
          appLabel: MediaAppKind.whatsappBusiness.displayName,
        );
      }
    }
    final wabGroup = finalizeGroup(MediaAppKind.whatsappBusiness, wabBuckets);
    if (wabGroup != null) groups.add(wabGroup);

    // 3. Telegram
    final tgBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    for (final root in [
      p.join(sharedRootPath, 'Android', 'media', 'org.telegram.messenger', 'Telegram'),
      p.join(sharedRootPath, 'Telegram'),
    ]) {
      collectDirectory(
        dirPath: p.join(root, 'Telegram Images'),
        fixedBucket: AppMediaBucketType.images,
        targetBuckets: tgBuckets,
        recursive: true,
        appLabel: MediaAppKind.telegram.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'Telegram Video'),
        fixedBucket: AppMediaBucketType.videos,
        targetBuckets: tgBuckets,
        recursive: true,
        appLabel: MediaAppKind.telegram.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'Telegram Audio'),
        fixedBucket: AppMediaBucketType.audio,
        targetBuckets: tgBuckets,
        recursive: true,
        appLabel: MediaAppKind.telegram.displayName,
      );
      collectDirectory(
        dirPath: p.join(root, 'Telegram Documents'),
        fixedBucket: AppMediaBucketType.documents,
        targetBuckets: tgBuckets,
        recursive: true,
        appLabel: MediaAppKind.telegram.displayName,
      );
    }
    collectDirectory(
      dirPath: p.join(sharedRootPath, 'Pictures', 'Telegram'),
      fixedBucket: AppMediaBucketType.images,
      targetBuckets: tgBuckets,
      recursive: true,
      appLabel: MediaAppKind.telegram.displayName,
    );
    collectDirectory(
      dirPath: p.join(sharedRootPath, 'Movies', 'Telegram'),
      fixedBucket: AppMediaBucketType.videos,
      targetBuckets: tgBuckets,
      recursive: true,
      appLabel: MediaAppKind.telegram.displayName,
    );
    final tgGroup = finalizeGroup(MediaAppKind.telegram, tgBuckets);
    if (tgGroup != null) groups.add(tgGroup);

    // 4. Instagram
    final igBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    collectDirectory(
      dirPath: p.join(sharedRootPath, 'Pictures', 'Instagram'),
      fixedBucket: AppMediaBucketType.images,
      targetBuckets: igBuckets,
      recursive: true,
      appLabel: MediaAppKind.instagram.displayName,
    );
    collectDirectory(
      dirPath: p.join(sharedRootPath, 'Movies', 'Instagram'),
      fixedBucket: AppMediaBucketType.videos,
      targetBuckets: igBuckets,
      recursive: true,
      appLabel: MediaAppKind.instagram.displayName,
    );
    final igGroup = finalizeGroup(MediaAppKind.instagram, igBuckets);
    if (igGroup != null) groups.add(igGroup);

    // 5. Snapchat
    final scBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    collectDirectory(
      dirPath: p.join(sharedRootPath, 'Pictures', 'Snapchat'),
      fixedBucket: AppMediaBucketType.images,
      targetBuckets: scBuckets,
      recursive: true,
      appLabel: MediaAppKind.snapchat.displayName,
    );
    collectDirectory(
      dirPath: p.join(sharedRootPath, 'Movies', 'Snapchat'),
      fixedBucket: AppMediaBucketType.videos,
      targetBuckets: scBuckets,
      recursive: true,
      appLabel: MediaAppKind.snapchat.displayName,
    );
    final scGroup = finalizeGroup(MediaAppKind.snapchat, scBuckets);
    if (scGroup != null) groups.add(scGroup);

    // 6. Other Social / Downloads Media
    final dlBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    for (final dlName in const ['Download', 'Downloads']) {
      collectDirectory(
        dirPath: p.join(sharedRootPath, dlName),
        fixedBucket: null,
        targetBuckets: dlBuckets,
        recursive: true,
        appLabel: MediaAppKind.downloadsMedia.displayName,
      );
    }
    final dlGroup = finalizeGroup(MediaAppKind.downloadsMedia, dlBuckets);
    if (dlGroup != null) groups.add(dlGroup);

    onProgress?.call('Scanning app media', totalInspected);
    return AppMediaScanResult(apps: List<AppMediaGroup>.unmodifiable(groups));
  }
}
