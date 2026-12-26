import 'dart:io';

import 'package:ordo_core/ordo_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory sandbox;
  final fixedNow = DateTime.utc(2026, 12, 26, 12, 0, 0);

  setUp(() async {
    sandbox = Directory(
      '/tmp/ordo_sandbox/v1_1_scanners_${DateTime.now().microsecondsSinceEpoch}',
    );
    await sandbox.create(recursive: true);
  });

  tearDown(() async {
    if (await sandbox.exists()) {
      await sandbox.delete(recursive: true);
    }
  });

  File writeSizedFile(
    String relPath,
    int sizeBytes, {
    required DateTime modifiedAt,
    int fillByte = 7,
  }) {
    final file = File(p.joinAll([sandbox.path, ...relPath.split('/')]));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(List<int>.filled(sizeBytes, fillByte));
    file.setLastModifiedSync(modifiedAt);
    return file;
  }

  group('ScreenshotScanner', () {
    test('buckets screenshots by age, excludes camera photos & recent files, deduplicates links', () {
      final guard = CleanerGuard(clock: () => fixedNow);
      final scanner = ScreenshotScanner(guard: guard);

      writeSizedFile(
        'Pictures/Screenshots/recent.png',
        500,
        modifiedAt: fixedNow.subtract(const Duration(days: 2)),
      );
      writeSizedFile(
        'DCIM/Screenshots/week_old.jpg',
        800,
        modifiedAt: fixedNow.subtract(const Duration(days: 14)),
      );
      writeSizedFile(
        'Screenshots/month_old.webp',
        1200,
        modifiedAt: fixedNow.subtract(const Duration(days: 45)),
      );
      writeSizedFile(
        'Pictures/Screenshots/ancient.heic',
        1600,
        modifiedAt: fixedNow.subtract(const Duration(days: 120)),
      );
      // Filename fallback in top-level Pictures/DCIM vs camera photos
      writeSizedFile(
        'Pictures/Screenshot_2026.png',
        600,
        modifiedAt: fixedNow.subtract(const Duration(days: 60)),
      );
      writeSizedFile(
        'DCIM/IMG_20261201.jpg',
        5000,
        modifiedAt: fixedNow.subtract(const Duration(days: 40)),
      );
      writeSizedFile(
        'Pictures/PXL_20261201.jpg',
        5000,
        modifiedAt: fixedNow.subtract(const Duration(days: 40)),
      );
      writeSizedFile(
        'Pictures/DSC_0001.jpg',
        5000,
        modifiedAt: fixedNow.subtract(const Duration(days: 40)),
      );
      // Guard exclusions: too recent (< 60s), .trashed-*, non-image
      writeSizedFile(
        'Pictures/Screenshots/too_new.png',
        400,
        modifiedAt: fixedNow.subtract(const Duration(seconds: 20)),
      );
      writeSizedFile(
        'Pictures/Screenshots/.trashed-123-shot.png',
        400,
        modifiedAt: fixedNow.subtract(const Duration(days: 40)),
      );
      writeSizedFile(
        'Pictures/Screenshots/notes.txt',
        400,
        modifiedAt: fixedNow.subtract(const Duration(days: 40)),
      );

      final result = scanner.scanSync(sandbox.path);

      expect(result.items.map((e) => e.name), unorderedEquals([
        'recent.png',
        'week_old.jpg',
        'month_old.webp',
        'Screenshot_2026.png',
        'ancient.heic',
      ]));
      expect(result.buckets[ScreenshotAgeBucket.last7Days]!.single.name, 'recent.png');
      expect(result.buckets[ScreenshotAgeBucket.days7To30]!.single.name, 'week_old.jpg');
      expect(
        result.buckets[ScreenshotAgeBucket.days30To90]!.map((e) => e.name),
        ['month_old.webp', 'Screenshot_2026.png'],
      );
      expect(result.buckets[ScreenshotAgeBucket.olderThan90Days]!.single.name, 'ancient.heic');
      expect(result.olderThan30DaysCount, 3);
      expect(result.olderThan30DaysBytes, 1200 + 600 + 1600);
      expect(result.totalBytes, 500 + 800 + 1200 + 600 + 1600);
    });
  });

  group('RedundantArchiveScanner', () {
    test('detects .zip and .tar.gz redundant archives with exact vs partial confidence and safe deletion list', () {
      final oldTime = fixedNow.subtract(const Duration(days: 5));
      final guard = CleanerGuard(clock: () => fixedNow);
      final scanner = RedundantArchiveScanner(guard: guard);

      // Exact match (.zip + extracted sibling folder >= 50% size)
      final exactZip = writeSizedFile(
        'Download/project-backup.zip',
        1000,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Download/project_backup/src/main.dart',
        900,
        modifiedAt: oldTime,
      );

      // Partial match (.tar.gz + extracted folder < 50% size)
      final partialTarGz = writeSizedFile(
        'Documents/release_assets.tar.gz',
        2000,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Documents/release_assets/readme.md',
        300,
        modifiedAt: oldTime,
      );

      // Safety: matching sibling directory is EMPTY -> must NOT flag
      writeSizedFile(
        'Download/empty_extract.zip',
        1500,
        modifiedAt: oldTime,
      );
      Directory(p.join(sandbox.path, 'Download', 'empty_extract')).createSync();

      // Safety: archive modified < 60s ago -> must skip
      writeSizedFile(
        'Download/brand_new.zip',
        1200,
        modifiedAt: fixedNow.subtract(const Duration(seconds: 15)),
      );
      writeSizedFile(
        'Download/brand_new/file.txt',
        1200,
        modifiedAt: oldTime,
      );

      final result = scanner.scanSync(sandbox.path);
      expect(result.items, hasLength(2));
      // Sorted descending by archive size (2000 first, 1000 second)
      expect(result.items[0].archivePath, partialTarGz.path);
      expect(result.items[0].confidence, ArchiveMatchConfidence.partial);
      expect(result.items[0].warningLabel, isNotNull);

      expect(result.items[1].archivePath, exactZip.path);
      expect(result.items[1].confidence, ArchiveMatchConfidence.exact);
      expect(result.items[1].extractedFolderName, 'project_backup');
      expect(result.items[1].extractedFileCount, 1);

      // Never include extracted folder path in deletable CleanableItem
      final cleanables = result.items.map((e) => e.toCleanableItem()).toList();
      expect(
        cleanables.map((e) => e.path),
        unorderedEquals([partialTarGz.path, exactZip.path]),
      );
      expect(
        cleanables.every((e) => !e.isDirectory),
        isTrue,
      );
      expect(result.totalReclaimableBytes, 3000);
    });
  });

  group('FolderSpaceAnalyzer', () {
    test('builds recursive size tree, enforces protected paths, finds 7d heavy files, and updates via removeDeletedPaths', () {
      final guard = CleanerGuard(clock: () => fixedNow);
      final analyzer = FolderSpaceAnalyzer(guard: guard);

      const fiveMb = 5 * 1024 * 1024;
      final recentFile = writeSizedFile(
        'Download/big_video.mp4',
        fiveMb + 1024,
        modifiedAt: fixedNow.subtract(const Duration(days: 2)),
      );
      final oldHeavyFile = writeSizedFile(
        'Movies/old_movie.mkv',
        fiveMb + 2048,
        modifiedAt: fixedNow.subtract(const Duration(days: 20)),
      );
      writeSizedFile(
        'Download/small_recent.pdf',
        2048,
        modifiedAt: fixedNow.subtract(const Duration(days: 1)),
      );
      // Protected directories must be excluded completely
      writeSizedFile(
        'Android/data/com.secret/huge.bin',
        fiveMb + 4096,
        modifiedAt: fixedNow.subtract(const Duration(days: 1)),
      );
      writeSizedFile(
        'Android/obb/com.game/main.obb',
        fiveMb + 4096,
        modifiedAt: fixedNow.subtract(const Duration(days: 1)),
      );

      final scan = analyzer.analyzeSync(sandbox.path, rootDisplayName: 'Storage');

      expect(scan.root.name, 'Storage');
      expect(scan.root.fileCount, 3);
      expect(
        scan.root.totalBytes,
        (fiveMb + 1024) + (fiveMb + 2048) + 2048,
      );
      // Sorted descending: Download (fiveMb + 3072) > Movies (fiveMb + 2048) > Android (0)
      expect(scan.root.subFolders.first.name, 'Download');
      expect(scan.root.subFolders[1].name, 'Movies');

      // Recent heavy files (>= 5 MB in last 7 days) excludes oldHeavyFile & protected paths
      expect(scan.recentHeavyFiles.map((e) => e.path), [recentFile.path]);
      expect(oldHeavyFile.existsSync(), isTrue);

      // In-memory recalculation after deleting recentFile
      final updated = scan.removeDeletedPaths({recentFile.path});
      expect(updated.root.fileCount, 2);
      expect(updated.root.totalBytes, (fiveMb + 2048) + 2048);
      expect(updated.recentHeavyFiles, isEmpty);
      final downloadNode = updated.root.findNodeByPath(p.join(sandbox.path, 'Download'));
      expect(downloadNode?.totalBytes, 2048);
      expect(downloadNode?.fileCount, 1);
    });
  });

  group('AppMediaScanner', () {
    test('detects WhatsApp, Telegram, Instagram, and Downloads media while hiding empty apps and respecting guards', () {
      final guard = CleanerGuard(clock: () => fixedNow);
      final scanner = AppMediaScanner(guard: guard);
      final oldTime = fixedNow.subtract(const Duration(days: 3));

      // WhatsApp (Sent Videos, Images, Documents)
      final waSentVid = writeSizedFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video/Sent/vid1.mp4',
        4096,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/img1.jpg',
        1024,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents/doc1.pdf',
        2048,
        modifiedAt: oldTime,
      );
      // Guard: .nomedia and < 60s recent file skipped
      writeSizedFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/.nomedia',
        10,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/too_new.png',
        512,
        modifiedAt: fixedNow.subtract(const Duration(seconds: 10)),
      );

      // Telegram
      writeSizedFile(
        'Android/media/org.telegram.messenger/Telegram/Telegram Video/tg_clip.mp4',
        8192,
        modifiedAt: oldTime,
      );
      // Instagram
      writeSizedFile(
        'Pictures/Instagram/ig_photo.jpg',
        3072,
        modifiedAt: oldTime,
      );
      // Downloads Media (non-media .zip must NOT appear here)
      writeSizedFile(
        'Download/trailer.mp4',
        16384,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Download/archive.zip',
        9999,
        modifiedAt: oldTime,
      );
      // Snapchat directory exists but empty -> hidden!
      Directory(p.join(sandbox.path, 'Pictures', 'Snapchat'))
          .createSync(recursive: true);

      final scan = scanner.scanSync(sandbox.path);
      expect(
        scan.apps.map((a) => a.appKind),
        [
          MediaAppKind.whatsapp,
          MediaAppKind.telegram,
          MediaAppKind.instagram,
          MediaAppKind.downloadsMedia,
        ],
      );

      final wa = scan.apps.first;
      expect(wa.buckets[AppMediaBucketType.sentVideos]?.single.path, waSentVid.path);
      expect(wa.buckets[AppMediaBucketType.images]?.single.name, 'img1.jpg');
      expect(wa.buckets[AppMediaBucketType.documents]?.single.name, 'doc1.pdf');

      final dl = scan.apps.last;
      expect(dl.buckets[AppMediaBucketType.videos]?.single.name, 'trailer.mp4');
      expect(dl.totalItemCount, 1);

      final pruned = scan.removeDeletedPaths({waSentVid.path});
      expect(
        pruned.apps.first.buckets[AppMediaBucketType.sentVideos],
        isNull,
      );
    });

    test('excludes Sent/Private/.Statuses/.Links/.Shared caches from received buckets, deduplicates symlinks, and preserves strict bottom-up invariants', () {
      final guard = CleanerGuard(clock: () => fixedNow);
      final oldTime = fixedNow.subtract(const Duration(days: 5));

      final androidWaRoot = 'Android/media/com.whatsapp/WhatsApp/Media';
      final recvVid = writeSizedFile(
        '$androidWaRoot/WhatsApp Video/recv1.mp4',
        3000,
        modifiedAt: oldTime,
      );
      final sentVid = writeSizedFile(
        '$androidWaRoot/WhatsApp Video/Sent/sent1.mp4',
        4000,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        '$androidWaRoot/WhatsApp Video/Private/priv.mp4',
        5000,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        '$androidWaRoot/WhatsApp Images/.Statuses/status1.jpg',
        1200,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        '$androidWaRoot/WhatsApp Documents/Sent/sent_doc.pdf',
        900,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        '$androidWaRoot/WhatsApp Documents/recv_doc.pdf',
        1100,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        '$androidWaRoot/WhatsApp Images/.trashed-1-img.jpg',
        800,
        modifiedAt: oldTime,
      );
      writeSizedFile(
        'Download/dl_clip.mp4',
        7000,
        modifiedAt: oldTime,
      );

      // Symlink legacy WhatsApp/Media -> Android/media/com.whatsapp/WhatsApp/Media
      // and Downloads -> Download to ensure canonical path deduplication.
      final legacyWaDir = Directory(p.join(sandbox.path, 'WhatsApp'));
      legacyWaDir.createSync(recursive: true);
      Link(p.join(legacyWaDir.path, 'Media')).createSync(
        p.joinAll([sandbox.path, ...androidWaRoot.split('/')]),
      );
      Link(p.join(sandbox.path, 'Downloads')).createSync(
        p.join(sandbox.path, 'Download'),
      );

      // 1. WhatsAppMediaScanner invariants
      final waBuckets = WhatsAppMediaScanner(guard: guard).scanSync(sandbox.path);
      expect(
        waBuckets[WhatsAppMediaScanner.receivedVideosBucket]!.map((e) => e.name),
        ['recv1.mp4'],
      );
      expect(
        waBuckets[WhatsAppMediaScanner.sentVideosBucket]!.map((e) => e.name),
        ['sent1.mp4'],
      );
      expect(
        waBuckets[WhatsAppMediaScanner.receivedImagesBucket],
        isNull,
      );

      // 2. AppMediaScanner invariants before deletion
      final scan = AppMediaScanner(guard: guard).scanSync(sandbox.path);
      final wa = scan.apps.firstWhere((a) => a.appKind == MediaAppKind.whatsapp);
      expect(wa.buckets[AppMediaBucketType.videos]!.map((e) => e.path), [recvVid.path]);
      expect(wa.buckets[AppMediaBucketType.sentVideos]!.map((e) => e.path), [sentVid.path]);
      expect(wa.buckets[AppMediaBucketType.documents]!.map((e) => e.name), ['recv_doc.pdf']);

      void verifyInvariants(AppMediaScanResult r) {
        var grandSum = 0;
        var grandBytes = 0;
        for (final app in r.apps) {
          final bucketSum =
              app.buckets.values.fold<int>(0, (s, list) => s + list.length);
          final bucketBytes = app.buckets.values
              .expand((list) => list)
              .fold<int>(0, (s, item) => s + item.sizeBytes);
          expect(app.totalItemCount, bucketSum);
          expect(app.totalBytes, bucketBytes);
          grandSum += app.totalItemCount;
          grandBytes += app.totalBytes;
        }
        expect(r.totalItemCount, grandSum);
        expect(r.totalBytes, grandBytes);
      }

      verifyInvariants(scan);
      final dl = scan.apps.firstWhere((a) => a.appKind == MediaAppKind.downloadsMedia);
      expect(dl.totalItemCount, 1);

      // 3. Invariants hold strictly after deletion
      final afterDelete = scan.removeDeletedPaths({recvVid.path});
      verifyInvariants(afterDelete);
      final waAfter = afterDelete.apps.firstWhere((a) => a.appKind == MediaAppKind.whatsapp);
      expect(waAfter.buckets[AppMediaBucketType.videos], isNull);
      expect(waAfter.totalItemCount, wa.totalItemCount - 1);

      // 4. Other scanners also deduplicate symlinked Downloads/Download cleanly
      final large = LargeFilesScanner(guard: guard).scanSync(
        sandbox.path,
        thresholdBytes: 6000,
      );
      expect(large, hasLength(1));

      final junkOut = JunkAndClutterScanner(guard: guard).scanSync(sandbox.path);
      // .Statuses dot-directory is skipped; symlinked Downloads/WhatsApp deduplicated -> 7 live files.
      expect(junkOut.filesScanned, 7);
    });
  });
}
