import 'package:ordo_core/ordo_core.dart';
import 'package:test/test.dart';

void main() {
  group('hammingDistance64', () {
    test('counts bit differences accurately across 64-bit signed values', () {
      expect(hammingDistance64(0, 0), 0);
      expect(hammingDistance64(0x0F, 0x00), 4);
      // High bit set (negative in signed 64-bit Dart int)
      final highBitA = BigInt.parse('8000000000000000', radix: 16)
          .toSigned(64)
          .toInt();
      final highBitB = BigInt.parse('800000000000000f', radix: 16)
          .toSigned(64)
          .toInt();
      expect(hammingDistance64(highBitA, 0), 1);
      expect(hammingDistance64(highBitA, highBitB), 4);
    });
  });

  group('SimilarPhotoClusterer & BestShot scoring', () {
    test('groups burst shots via Union-Find and picks sharpest high-res Best Shot over WhatsApp copy', () {
      final t0 = DateTime.utc(2026, 12, 20, 10, 0, 0);
      final baseHash = 0x123456789ABCDEF0;

      // Original crisp camera shot
      final cameraSharp = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/PXL_1001.jpg',
        name: 'PXL_1001.jpg',
        sizeBytes: 4200000,
        modifiedAt: t0,
        width: 4000,
        height: 3000,
        dHash64: baseHash,
        sharpnessScore: 185.0,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );
      // Slightly shifted blurry burst shot (4 bits away)
      final cameraBlurry = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/PXL_1002.jpg',
        name: 'PXL_1002.jpg',
        sizeBytes: 3900000,
        modifiedAt: t0.add(const Duration(seconds: 2)),
        width: 4000,
        height: 3000,
        dHash64: baseHash ^ 0x0F,
        sharpnessScore: 42.0,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );
      // Transitive burst shot within 15s & 10-bit distance to cameraBlurry
      final burstTransitive = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/PXL_1003.jpg',
        name: 'PXL_1003.jpg',
        sizeBytes: 3700000,
        modifiedAt: t0.add(const Duration(seconds: 4)),
        width: 4000,
        height: 3000,
        // 6 bits from cameraBlurry (0x0F ^ 0x3F0 = 0x3FF -> 10 bits from baseHash)
        dHash64: baseHash ^ 0x3FF,
        sharpnessScore: 120.0,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );
      // Low-res WhatsApp compressed copy of same scene
      final whatsappCopy = PhotoFingerprint(
        path: '/storage/emulated/0/WhatsApp/Media/WhatsApp Images/IMG-WA01.jpg',
        name: 'IMG-WA01.jpg',
        sizeBytes: 240000,
        modifiedAt: t0.add(const Duration(minutes: 5)),
        width: 1280,
        height: 960,
        dHash64: baseHash ^ 0x03,
        sharpnessScore: 170.0,
        parentFolder: '/storage/emulated/0/WhatsApp/Media/WhatsApp Images',
      );
      // Completely unrelated photo
      final unrelated = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/PXL_9999.jpg',
        name: 'PXL_9999.jpg',
        sizeBytes: 5100000,
        modifiedAt: t0.add(const Duration(hours: 2)),
        width: 4000,
        height: 3000,
        dHash64: baseHash ^ 0x0F0F0F0F0F0F0F0F,
        sharpnessScore: 210.0,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );

      final result = const PhotoQualityAnalyzer().analyze([
        whatsappCopy,
        cameraBlurry,
        cameraSharp,
        burstTransitive,
        unrelated,
      ]);

      expect(result.similarGroups, hasLength(1));
      final group = result.similarGroups.single;
      expect(group.photos, hasLength(4));
      expect(group.bestShot.path, cameraSharp.path);
      expect(group.photos.first.path, cameraSharp.path);
      expect(
        group.reclaimableBytes,
        cameraBlurry.sizeBytes + burstTransitive.sizeBytes + whatsappCopy.sizeBytes,
      );

      // Removing deleted items updates group reclaimable bytes cleanly
      final afterDelete = result.removeDeletedPaths({
        cameraBlurry.path,
        whatsappCopy.path,
      });
      expect(afterDelete.similarGroups.single.photos, hasLength(2));
      expect(afterDelete.totalSimilarReclaimableBytes, burstTransitive.sizeBytes);
    });
  });

  group('BlurryPhotoFilter', () {
    test('flags blurry camera shots while excluding PNG screenshots and flat UI graphics', () {
      final t0 = DateTime.utc(2026, 12, 20);
      final blurryCam = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/blur.jpg',
        name: 'blur.jpg',
        sizeBytes: 2100000,
        modifiedAt: t0,
        width: 3000,
        height: 4000,
        dHash64: 1,
        sharpnessScore: 28.5,
        edgeDensity: 0.14,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );
      final screenshot = PhotoFingerprint(
        path: '/storage/emulated/0/Pictures/Screenshots/Screenshot_1.png',
        name: 'Screenshot_1.png',
        sizeBytes: 900000,
        modifiedAt: t0,
        width: 1080,
        height: 2400,
        dHash64: 2,
        sharpnessScore: 12.0,
        edgeDensity: 0.25,
        parentFolder: '/storage/emulated/0/Pictures/Screenshots',
      );
      final flatWall = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/blank_wall.jpg',
        name: 'blank_wall.jpg',
        sizeBytes: 800000,
        modifiedAt: t0,
        width: 3000,
        height: 4000,
        dHash64: 3,
        sharpnessScore: 15.0,
        edgeDensity: 0.01,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );
      final sharpCam = PhotoFingerprint(
        path: '/storage/emulated/0/DCIM/Camera/sharp.jpg',
        name: 'sharp.jpg',
        sizeBytes: 3500000,
        modifiedAt: t0,
        width: 3000,
        height: 4000,
        dHash64: 4,
        sharpnessScore: 78.0,
        edgeDensity: 0.40,
        parentFolder: '/storage/emulated/0/DCIM/Camera',
      );

      const filter = BlurryPhotoFilter();
      final balanced = filter.filter(
        [blurryCam, screenshot, flatWall, sharpCam],
        thresholdOverride: BlurSensitivity.balanced.threshold,
      );
      expect(balanced.map((e) => e.path).toList(), [blurryCam.path]);

      final sensitive = filter.filter(
        [blurryCam, screenshot, flatWall, sharpCam],
        thresholdOverride: BlurSensitivity.sensitive.threshold,
      );
      expect(
        sensitive.map((e) => e.path).toList(),
        [blurryCam.path, sharpCam.path],
      );
    });
  });

  group('CompressionModels', () {
    test('computes savings percentage and batch totals accurately', () {
      final shrunk = CompressionResult.fromSizes(
        sourcePath: '/tmp/a.mp4',
        outputPath: '/tmp/a_compressed.mp4',
        originalBytes: 100000000,
        compressedBytes: 36000000,
      );
      final skipped = CompressionResult.fromSizes(
        sourcePath: '/tmp/b.jpg',
        originalBytes: 500000,
        compressedBytes: 500000,
        skippedAlreadyOptimal: true,
      );
      final failed = CompressionResult.fromSizes(
        sourcePath: '/tmp/c.mp4',
        originalBytes: 1000000,
        compressedBytes: 0,
        error: 'Codec error',
      );

      expect(shrunk.succeeded, isTrue);
      expect(shrunk.savedBytes, 64000000);
      expect(shrunk.savingsPercent, closeTo(64.0, 0.01));

      final batch = CompressionBatchReport([shrunk, skipped, failed]);
      expect(batch.compressedCount, 1);
      expect(batch.skippedCount, 1);
      expect(batch.failedCount, 1);
      expect(batch.totalSavedBytes, 64000000);
      expect(CompressionPreset.balanced.imageMaxDimension, 1920);
      expect(CompressionPreset.balanced.imageQuality, 80);
      expect(CompressionPreset.balanced.videoMaxHeight, 720);
    });
  });
}
