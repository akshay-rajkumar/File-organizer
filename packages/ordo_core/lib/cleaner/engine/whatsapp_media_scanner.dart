import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/cleanable_item.dart';
import 'cleaner_guard.dart';

class WhatsAppMediaScanner {
  WhatsAppMediaScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const String sentVideosBucket = 'Sent Videos';
  static const String receivedVideosBucket = 'Received Videos';
  static const String sentImagesBucket = 'Sent Images';
  static const String receivedImagesBucket = 'Received Images';
  static const String documentsBucket = 'Documents';
  static const String audioVoiceNotesBucket = 'Audio & Voice Notes';

  static List<String> candidateMediaRoots(String sharedRootPath) => [
        p.join(
          sharedRootPath,
          'Android',
          'media',
          'com.whatsapp',
          'WhatsApp',
          'Media',
        ),
        p.join(
          sharedRootPath,
          'Android',
          'media',
          'com.whatsapp.w4b',
          'WhatsApp Business',
          'Media',
        ),
        p.join(sharedRootPath, 'WhatsApp', 'Media'),
      ];

  Map<String, List<CleanableItem>> scanSync(
    String sharedRootPath, {
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final buckets = <String, List<CleanableItem>>{
      sentVideosBucket: [],
      receivedVideosBucket: [],
      sentImagesBucket: [],
      receivedImagesBucket: [],
      documentsBucket: [],
      audioVoiceNotesBucket: [],
    };
    final seenPaths = <String>{};
    var count = 0;

    void scanFolder(
      String folderPath, {
      required String bucket,
      required bool recursive,
    }) {
      if (isCancelled?.call() == true) return;
      final dir = Directory(folderPath);
      if (!dir.existsSync()) return;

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
              lowerDir != 'private' &&
              lowerDir != 'sent' &&
              lowerDir != '.statuses' &&
              lowerDir != '.links' &&
              lowerDir != '.shared') {
            scanFolder(entity.path, bucket: bucket, recursive: true);
          }
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;
        if (name.startsWith('.') ||
            name.startsWith('.trashed-') ||
            name.toLowerCase() == 'thumbs.db') {
          continue;
        }

        final modifiedUtc = stat.modified.toUtc();
        if (guard.isTooRecent(modifiedUtc)) continue;

        final canonPath = CleanerGuard.canonicalPathOf(entity.path);
        if (!seenPaths.add(canonPath)) continue;

        count++;
        if (count % 50 == 0) {
          onProgress?.call('Scanning WhatsApp media', count);
        }

        buckets[bucket]!.add(
          CleanableItem(
            path: entity.path,
            name: name,
            sizeBytes: stat.size,
            modifiedAt: modifiedUtc,
            category: CleanCategory.whatsappMedia,
            reason: bucket,
            groupId: bucket,
          ),
        );
      }
    }

    for (final mediaRoot in candidateMediaRoots(sharedRootPath)) {
      if (isCancelled?.call() == true) return const {};
      if (!Directory(mediaRoot).existsSync()) continue;

      final isBusiness = mediaRoot.contains('WhatsApp Business');
      final prefixes = isBusiness
          ? const ['WhatsApp Business', 'WhatsApp']
          : const ['WhatsApp'];

      for (final prefix in prefixes) {
        final videoDir = p.join(mediaRoot, '$prefix Video');
        scanFolder(
          p.join(videoDir, 'Sent'),
          bucket: sentVideosBucket,
          recursive: false,
        );
        scanFolder(videoDir, bucket: receivedVideosBucket, recursive: false);

        final imagesDir = p.join(mediaRoot, '$prefix Images');
        scanFolder(
          p.join(imagesDir, 'Sent'),
          bucket: sentImagesBucket,
          recursive: false,
        );
        scanFolder(imagesDir, bucket: receivedImagesBucket, recursive: false);

        final docsDir = p.join(mediaRoot, '$prefix Documents');
        scanFolder(docsDir, bucket: documentsBucket, recursive: false);
        scanFolder(
          p.join(docsDir, 'Sent'),
          bucket: documentsBucket,
          recursive: false,
        );

        final audioDir = p.join(mediaRoot, '$prefix Audio');
        scanFolder(audioDir, bucket: audioVoiceNotesBucket, recursive: false);
        scanFolder(
          p.join(audioDir, 'Sent'),
          bucket: audioVoiceNotesBucket,
          recursive: false,
        );

        final voiceDir = p.join(mediaRoot, '$prefix Voice Notes');
        scanFolder(voiceDir, bucket: audioVoiceNotesBucket, recursive: true);
      }
    }

    final result = <String, List<CleanableItem>>{};
    for (final entry in buckets.entries) {
      if (entry.value.isEmpty) continue;
      entry.value.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      result[entry.key] = List<CleanableItem>.unmodifiable(entry.value);
    }

    onProgress?.call('Scanning WhatsApp media', count);
    return Map<String, List<CleanableItem>>.unmodifiable(result);
  }
}
