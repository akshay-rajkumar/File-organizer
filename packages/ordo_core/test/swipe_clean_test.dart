import 'dart:io';

import 'package:ordo_core/ordo_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('SwipePhotoScanner', () {
    late Directory sandbox;

    setUp(() async {
      sandbox = await Directory.systemTemp.createTemp('ordo_swipe_core_');
    });

    tearDown(() async {
      if (await sandbox.exists()) {
        await sandbox.delete(recursive: true);
      }
    });

    test('scans albums & months newest-first, skips protected/recent/hidden files, and filters reviewed checkpoints', () async {
      final camDir = Directory(p.join(sandbox.path, 'DCIM', 'Camera'));
      final shotsDir = Directory(p.join(sandbox.path, 'Pictures', 'Screenshots'));
      final waDir = Directory(
        p.join(sandbox.path, 'Android', 'media', 'com.whatsapp', 'WhatsApp', 'Media', 'WhatsApp Images'),
      );
      final protectedAndroidData =
          Directory(p.join(sandbox.path, 'Android', 'data', 'com.app'));
      await camDir.create(recursive: true);
      await shotsDir.create(recursive: true);
      await waDir.create(recursive: true);
      await protectedAndroidData.create(recursive: true);

      final now = DateTime.now().toUtc();
      final dec = DateTime.utc(2026, 12, 18, 12, 0, 0);
      final nov = DateTime.utc(2026, 11, 10, 9, 0, 0);

      final cam1 = File(p.join(camDir.path, 'PXL_dec.jpg'));
      await cam1.writeAsBytes(List<int>.filled(4096, 1));
      await cam1.setLastModified(dec);

      final cam2 = File(p.join(camDir.path, 'PXL_nov.jpg'));
      await cam2.writeAsBytes(List<int>.filled(2048, 2));
      await cam2.setLastModified(nov);

      final shot1 = File(p.join(shotsDir.path, 'shot_1.png'));
      await shot1.writeAsBytes(List<int>.filled(1024, 3));
      await shot1.setLastModified(dec.add(const Duration(hours: 1)));

      final wa1 = File(p.join(waDir.path, 'IMG-WA.webp'));
      await wa1.writeAsBytes(List<int>.filled(512, 4));
      await wa1.setLastModified(nov.add(const Duration(days: 1)));

      // Should be excluded: protected Android/data, dotfile, .trashed-, < 60s old
      final restricted = File(p.join(protectedAndroidData.path, 'cache.jpg'));
      await restricted.writeAsBytes(List<int>.filled(100, 5));
      await restricted.setLastModified(dec);

      final hidden = File(p.join(camDir.path, '.hidden.jpg'));
      await hidden.writeAsBytes(List<int>.filled(100, 6));
      await hidden.setLastModified(dec);

      final trashed = File(p.join(camDir.path, '.trashed-123-old.jpg'));
      await trashed.writeAsBytes(List<int>.filled(100, 7));
      await trashed.setLastModified(dec);

      final brandNew = File(p.join(camDir.path, 'active_write.jpg'));
      await brandNew.writeAsBytes(List<int>.filled(100, 8));
      await brandNew.setLastModified(now);

      final cam1Item = SwipePhotoItem(
        path: cam1.path,
        name: 'PXL_dec.jpg',
        sizeBytes: 4096,
        modifiedAt: dec,
        albumName: 'Camera',
      );

      final result = SwipePhotoScanner(
        guard: CleanerGuard(clock: () => now),
      ).scanSync(
        sandbox.path,
        reviewedKeys: {cam1Item.checkpointKey},
      );

      expect(result.allPhotos, hasLength(4));
      expect(result.totalReviewedCount, 1);
      expect(result.totalUnreviewedCount, 3);

      final cameraBucket =
          result.albumBuckets.firstWhere((b) => b.title == 'Camera');
      expect(cameraBucket.items.map((e) => e.name).toList(), ['PXL_dec.jpg', 'PXL_nov.jpg']);
      expect(cameraBucket.reviewedCount, 1);
      expect(cameraBucket.unreviewedCount, 1);
      expect(cameraBucket.progress, closeTo(0.5, 0.001));

      expect(result.monthBuckets, hasLength(2));
      expect(result.monthBuckets.first.title, 'December 2026');
      expect(result.monthBuckets.last.title, 'November 2026');
    });

    test('handles empty directory cleanly', () {
      final result = SwipePhotoScanner().scanSync(sandbox.path);
      expect(result.albumBuckets, isEmpty);
      expect(result.monthBuckets, isEmpty);
      expect(result.allPhotos, isEmpty);
      expect(result.totalUnreviewedCount, 0);
    });
  });

  group('SwipeSessionController & SwipeCheckpointStore', () {
    test('supports swipeRight, swipeLeft, rewind for both decisions, restoreFromTrash, and markDeleted', () {
      final t0 = DateTime.utc(2026, 12, 20, 12, 0);
      final p1 = SwipePhotoItem(
        path: '/a/1.jpg',
        name: '1.jpg',
        sizeBytes: 1000,
        modifiedAt: t0,
        albumName: 'Camera',
      );
      final p2 = SwipePhotoItem(
        path: '/a/2.jpg',
        name: '2.jpg',
        sizeBytes: 2500,
        modifiedAt: t0,
        albumName: 'Camera',
      );
      final p3 = SwipePhotoItem(
        path: '/a/3.jpg',
        name: '3.jpg',
        sizeBytes: 4000,
        modifiedAt: t0,
        albumName: 'Camera',
      );

      final keptLog = <String>[];
      final session = SwipeSessionController(
        items: [p1, p2, p3],
        onKeepCheckpoint: keptLog.add,
        onUnkeepCheckpoint: keptLog.remove,
      );

      expect(session.currentItem, p1);
      expect(session.swipeRight(), p1); // keep
      expect(session.keptPaths, {p1.path});
      expect(keptLog, [p1.checkpointKey]);

      expect(session.swipeLeft(), p2); // trash
      expect(session.trashQueue, [p2]);
      expect(session.trashQueueBytes, 2500);

      // Rewind left swipe (trash)
      final rewoundTrash = session.rewind();
      expect(rewoundTrash?.decision, SwipeDecision.trash);
      expect(session.trashQueue, isEmpty);
      expect(session.trashQueueBytes, 0);
      expect(session.currentItem, p2);

      // Rewind right swipe (keep)
      final rewoundKeep = session.rewind();
      expect(rewoundKeep?.decision, SwipeDecision.keep);
      expect(session.keptPaths, isEmpty);
      expect(keptLog, isEmpty);
      expect(session.currentItem, p1);

      // Swipe through all 3: p1 keep, p2 trash, p3 trash
      session.swipeRight();
      session.swipeLeft();
      session.swipeLeft();
      expect(session.isFinished, isTrue);
      expect(session.trashQueueBytes, 6500);

      // Restore p2 from trash queue
      expect(session.restoreFromTrash(p2.path), isTrue);
      expect(session.trashQueue, [p3]);
      expect(session.trashQueueBytes, 4000);

      // Delete p3 cleanly
      session.markDeleted({p3.path});
      expect(session.trashQueue, isEmpty);
      expect(session.deck.map((e) => e.path).toList(), [p1.path, p2.path]);
    });

    test('persists and reloads reviewed checkpoints atomically', () async {
      final dir = await Directory.systemTemp.createTemp('ordo_ckpt_');
      addTearDown(() => dir.delete(recursive: true));

      final store = SwipeCheckpointStore(
        filePath: p.join(dir.path, 'swipe_reviewed.json'),
      );
      expect(await store.load(), isEmpty);

      await store.save({'/a/1.jpg|100', '/a/2.jpg|200'});
      final loaded = await store.load();
      expect(loaded, {'/a/1.jpg|100', '/a/2.jpg|200'});
    });
  });
}
