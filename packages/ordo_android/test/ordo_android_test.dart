import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AndroidDirectFsAdapter', () {
    late Directory sandbox;
    late Directory historyDir;

    setUp(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/ordo_sandbox/android_direct_$suffix');
      historyDir = Directory('/tmp/ordo_sandbox/android_hist_$suffix');
      await sandbox.create(recursive: true);
      await historyDir.create(recursive: true);
    });

    tearDown(() async {
      if (await sandbox.exists()) await sandbox.delete(recursive: true);
      if (await historyDir.exists()) await historyDir.delete(recursive: true);
    });

    test('strictly skips Android/data, Android/obb, .nomedia, .trashed-*, .crdownload, .part, .tmp', () async {
      expect(
        AndroidDirectFsAdapter.isRestrictedSystemPath(
          '/storage/emulated/0/Android/data/com.foo/file.txt',
        ),
        isTrue,
      );
      expect(
        AndroidDirectFsAdapter.isRestrictedSystemPath(
          '/storage/emulated/0/Android/obb/com.foo/main.obb',
        ),
        isTrue,
      );
      expect(
        AndroidDirectFsAdapter.isRestrictedSystemPath(
          '/storage/emulated/0/Download',
        ),
        isFalse,
      );

      final adapter = AndroidDirectFsAdapter();
      final oldTime = DateTime.now().subtract(const Duration(minutes: 10));

      for (final skippedName in [
        '.nomedia',
        '.trashed-1734000-photo.jpg',
        '.hidden_env',
        'video.crdownload',
        'archive.part',
        'notes.tmp',
      ]) {
        final f = File(p.join(sandbox.path, skippedName));
        await f.writeAsString('ignored');
        await f.setLastModified(oldTime);
      }

      final normal = File(p.join(sandbox.path, 'statement_2026.pdf'));
      await normal.writeAsString('pdf');
      await normal.setLastModified(oldTime);

      final entries = await adapter.listTopLevelFiles(sandbox.path);
      expect(entries.length, 1);
      expect(entries.single.name, 'statement_2026.pdf');

      final restrictedList = await adapter.listTopLevelFiles(
        '/storage/emulated/0/Android/data',
      );
      expect(restrictedList, isEmpty);
    });

    test('computes SHA-256 in Isolate, computes summary, moves, and cleanly undoes batch', () async {
      final adapter = AndroidDirectFsAdapter();
      final oldTime = DateTime.utc(2026, 12, 18);

      final f1 = File(p.join(sandbox.path, 'march_invoice.pdf'));
      final f2 = File(p.join(sandbox.path, 'march_invoice_dup.pdf'));
      final f3 = File(p.join(sandbox.path, 'old_notes.txt'));
      await f1.writeAsString('invoice-bytes');
      await f2.writeAsString('invoice-bytes');
      await f3.writeAsString('Hello plain text snippet');
      await f1.setLastModified(oldTime);
      await f2.setLastModified(oldTime);
      await f3.setLastModified(DateTime.utc(2024, 5, 1));

      final summary = await adapter.computeDirectorySummary(sandbox.path);
      expect(summary.fileCount, 3);
      expect(summary.totalBytes, 13 + 13 + 24);

      final digest = await adapter.computeSha256(f1.path);
      expect(digest, sha256.convert(utf8.encode('invoice-bytes')).toString());

      expect(
        await adapter.extractTextSnippet(f3.path, maxChars: 10),
        'Hello plai',
      );
      expect(await adapter.extractTextSnippet(f1.path), isNull);

      final config = RuleConfig.defaults().copyWith(coldArchiveDays: 90);
      final plan = await Planner(fs: adapter, config: config).buildPlan(
        sandbox.path,
        now: DateTime.utc(2026, 12, 19),
      );
      expect(plan.moveCount, 2);
      expect(plan.archiveCount, 1);
      expect(plan.duplicateCount, 1);

      final history = HistoryStore(dataDirectory: historyDir.path, fs: adapter);
      final batch =
          await Executor(fs: adapter, historyStore: history).execute(plan);
      expect(batch.successCount, 3);
      expect(batch.failureCount, 0);

      expect(
        await File(p.join(sandbox.path, 'Finance', 'march_invoice.pdf'))
            .exists(),
        isTrue,
      );
      expect(
        await File(p.join(sandbox.path, 'Duplicates', 'march_invoice_dup.pdf'))
            .exists(),
        isTrue,
      );
      expect(
        await File(p.join(sandbox.path, 'Archive', '2024-05', 'old_notes.txt'))
            .exists(),
        isTrue,
      );

      final subdirs = await adapter.listSubdirectories(sandbox.path);
      expect(subdirs.map((s) => s.name), containsAll(['Archive', 'Duplicates', 'Finance']));

      final undoLog = await history.undoLast();
      expect(undoLog, isNotNull);
      expect(undoLog!.successCount, 3);
      expect(await f1.exists(), isTrue);
      expect(await f2.exists(), isTrue);
      expect(await f3.exists(), isTrue);
      expect(await Directory(p.join(sandbox.path, 'Finance')).exists(), isFalse);
      expect(await Directory(p.join(sandbox.path, 'Duplicates')).exists(), isFalse);
      expect(await Directory(p.join(sandbox.path, 'Archive')).exists(), isFalse);
    });

    test('case-insensitive same-path move does not truncate or delete source file', () async {
      final adapter = AndroidDirectFsAdapter();
      final source = File(p.join(sandbox.path, 'Report.pdf'));
      await source.writeAsString('important-report-content');
      final origHash = await adapter.computeSha256(source.path);

      await adapter.moveFile(source.path, p.join(sandbox.path, 'report.pdf'));

      expect(await source.exists(), isTrue);
      expect(await source.length(), 'important-report-content'.length);
      expect(await adapter.computeSha256(source.path), origHash);
    });

    test('verified copy fallback produces identical SHA-256 and failed/partial copy leaves source 100% intact', () async {
      final adapter = AndroidDirectFsAdapter();
      final payload = utf8.encode('hello-android-11-fuse-verified-atomic-copy' * 20);
      final srcFile = File(p.join(sandbox.path, 'invoice_atomic.pdf'));
      await srcFile.writeAsBytes(payload);
      final origHash = await adapter.computeSha256(srcFile.path);

      final destDir = Directory(p.join(sandbox.path, 'Finance'));
      await destDir.create(recursive: true);

      // 1. Fault-injected partial/corrupted temp copy must abort, clean .ordo_tmp_*,
      //    and keep source 100% intact with identical SHA-256.
      await expectLater(
        () => AndroidDirectFsAdapter.atomicMoveFile(
          srcFile.path,
          p.join(destDir.path, 'invoice_atomic.pdf'),
          forceCopyFallback: true,
          faultInjectBeforeClose: (_, sink) {
            sink.add(const [1, 2, 3, 4]); // Corrupt length & SHA-256
          },
        ),
        throwsA(isA<FileSystemException>()),
      );

      expect(await srcFile.exists(), isTrue);
      expect(await adapter.computeSha256(srcFile.path), origHash);
      final leftoverTemps = destDir
          .listSync()
          .where((e) => p.basename(e.path).startsWith('.ordo_tmp_'));
      expect(leftoverTemps, isEmpty);

      // 2. Validated fallback copy succeeds with bit-identical SHA-256 and cleans source.
      final finalDest = await AndroidDirectFsAdapter.atomicMoveFile(
        srcFile.path,
        p.join(destDir.path, 'invoice:bad*?  .pdf.'),
        forceCopyFallback: true,
      );

      expect(p.basename(finalDest), 'invoice_bad__.pdf');
      expect(await File(finalDest).exists(), isTrue);
      expect(await adapter.computeSha256(finalDest), origHash);
      expect(await srcFile.exists(), isFalse);
      final tempsAfter = destDir
          .listSync()
          .where((e) => p.basename(e.path).startsWith('.ordo_tmp_'));
      expect(tempsAfter, isEmpty);
    });
  });

  group('AndroidStorageBridge MethodChannel', () {
    test('invokes permission, standard directories, and media scanner cleanly', () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
              (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'hasAllFilesAccess':
            return true;
          case 'requestAllFilesAccess':
            return true;
          case 'getStandardDirectories':
            return [
              {
                'id': 'downloads',
                'name': 'Downloads',
                'path': '/storage/emulated/0/Download',
                'exists': true,
              },
              {
                'id': 'documents',
                'name': 'Documents',
                'path': '/storage/emulated/0/Documents',
                'exists': true,
              },
            ];
          case 'scanMediaFiles':
          case 'notifyFilesDeleted':
            final paths = (call.arguments as Map)['paths'] as List;
            return paths.length;
          case 'getStorageStats':
            return {
              'totalBytes': 128000000000,
              'availableBytes': 42000000000,
              'usedBytes': 86000000000,
            };
          case 'openSystemStorageSettings':
            return true;
          case 'openFileWith':
            final path = (call.arguments as Map)['path'] as String;
            if (path.endsWith('.missing')) {
              throw PlatformException(
                code: 'NO_APP_FOUND',
                message: 'No app installed to open this file',
              );
            }
            return true;
          case 'getVideoThumbnail':
            return {
              'thumbPath': '/tmp/ordo_thumb_123.jpg',
              'durationMs': 84000,
            };
          case 'analyzePhotosBatch':
            return [
              {
                'path': '/storage/emulated/0/DCIM/Camera/IMG_1.jpg',
                'name': 'IMG_1.jpg',
                'sizeBytes': 4200000,
                'modifiedAt': '2026-12-20T10:00:00.000Z',
                'width': 4000,
                'height': 3000,
                'dHash64Hex': '123456789abcdef0',
                'sharpnessScore': 140.5,
                'edgeDensity': 0.25,
                'parentFolder': '/storage/emulated/0/DCIM/Camera',
              },
            ];
          case 'compressImage':
            return {
              'sourcePath': (call.arguments as Map)['sourcePath'],
              'outputPath': '/storage/emulated/0/DCIM/Camera/IMG_1_compressed.jpg',
              'originalBytes': 4000000,
              'compressedBytes': 1200000,
              'savedBytes': 2800000,
              'savingsPercent': 70.0,
              'skippedAlreadyOptimal': false,
              'error': null,
            };
          case 'compressVideo':
            return {
              'sourcePath': (call.arguments as Map)['sourcePath'],
              'outputPath': '/storage/emulated/0/Movies/VID_1_compressed.mp4',
              'originalBytes': 50000000,
              'compressedBytes': 18000000,
              'savedBytes': 32000000,
              'savingsPercent': 64.0,
              'skippedAlreadyOptimal': false,
              'error': null,
            };
          case 'cancelVideoCompression':
            return true;
          case 'getDevicePerformanceProfile':
            return {
              'sdkInt': 29,
              'totalRamMb': 3072,
              'isLowRamDevice': false,
              'supportsVulkan11': false,
              'tier': 'low',
            };
          case 'notifyFilesMoved':
            final moves = (call.arguments as Map)['moves'] as List;
            return moves.length;
          case 'setSwipeGestureExclusionRects':
            return true;
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
                AndroidStorageBridge.defaultChannel, null);
      });

      final bridge = AndroidStorageBridge();
      expect(await bridge.hasAllFilesAccess(), isTrue);
      expect(await bridge.requestAllFilesAccess(), isTrue);
      final dirs = await bridge.getStandardDirectories();
      expect(dirs.first.name, 'Downloads');
      expect(dirs.first.path, '/storage/emulated/0/Download');
      expect(
        await bridge.scanMediaFiles(['/storage/emulated/0/Download/a.pdf']),
        1,
      );
      expect(
        await bridge.notifyFilesDeleted(['/storage/emulated/0/Download/old.tmp']),
        1,
      );
      final stats = await bridge.getStorageStats();
      expect(stats, isNotNull);
      expect(stats!.totalBytes, 128000000000);
      expect(stats.availableBytes, 42000000000);
      expect(stats.usedBytes, 86000000000);
      expect(await bridge.openSystemStorageSettings(), isTrue);

      final openedOk = await bridge.openFileWith('/storage/emulated/0/Download/clip.mp4');
      expect(openedOk.opened, isTrue);

      final openedMissing = await bridge.openFileWith('/storage/emulated/0/Download/weird.missing');
      expect(openedMissing.opened, isFalse);
      expect(openedMissing.errorMessage, 'No app installed to open this file');

      final thumb1 = await bridge.getVideoThumbnail('/storage/emulated/0/Download/clip.mp4');
      final thumb2 = await bridge.getVideoThumbnail('/storage/emulated/0/Download/clip.mp4');
      expect(thumb1?.thumbPath, '/tmp/ordo_thumb_123.jpg');
      expect(thumb1?.durationMs, 84000);
      expect(thumb2?.thumbPath, '/tmp/ordo_thumb_123.jpg');

      final fps = await bridge.analyzePhotosBatch([
        '/storage/emulated/0/DCIM/Camera/IMG_1.jpg',
      ]);
      expect(fps, hasLength(1));
      expect(fps.single.sharpnessScore, 140.5);

      final imgComp = await bridge.compressImage(
        sourcePath: '/storage/emulated/0/DCIM/Camera/IMG_1.jpg',
        preset: CompressionPreset.balanced,
      );
      expect(imgComp.succeeded, isTrue);
      expect(imgComp.savedBytes, 2800000);

      final vidComp = await bridge.compressVideo(
        sourcePath: '/storage/emulated/0/Movies/VID_1.mp4',
        preset: CompressionPreset.balanced,
      );
      expect(vidComp.succeeded, isTrue);
      expect(vidComp.savedBytes, 32000000);
      expect(await bridge.cancelVideoCompression(), isTrue);

      final profile = await bridge.getDevicePerformanceProfile();
      expect(profile.sdkInt, 29);
      expect(profile.tier, DevicePerformanceTier.low);
      expect(profile.imageCacheMaxEntries, 80);
      expect(profile.gridCacheWidth, 220);
      expect(profile.photoBatchSize, 20);
      // Cached in memory on subsequent call:
      await bridge.getDevicePerformanceProfile();

      expect(
        await bridge.notifyFilesMoved([
          (
            oldPath: '/storage/emulated/0/Download/a.pdf',
            newPath: '/storage/emulated/0/Download/Finance/a.pdf',
          ),
        ]),
        1,
      );
      expect(
        await bridge.setSwipeGestureExclusionRects([
          (left: 0, top: 100, right: 64, bottom: 400),
        ]),
        isTrue,
      );

      // Second getVideoThumbnail hit memory cache, so MethodChannel was called only once.
      expect(calls, [
        'hasAllFilesAccess',
        'requestAllFilesAccess',
        'getStandardDirectories',
        'scanMediaFiles',
        'notifyFilesDeleted',
        'getStorageStats',
        'openSystemStorageSettings',
        'openFileWith',
        'openFileWith',
        'getVideoThumbnail',
        'analyzePhotosBatch',
        'compressImage',
        'compressVideo',
        'cancelVideoCompression',
        'getDevicePerformanceProfile',
        'notifyFilesMoved',
        'setSwipeGestureExclusionRects',
      ]);
    });
  });

  group('HTTPS endpoint validation & storage paths', () {
    test('enforces https:// and rejects cleartext http://', () {
      expect(validateHttpsEndpointUrl(''), isNotNull);
      expect(validateHttpsEndpointUrl('http://api.openai.com/v1'), isNotNull);
      expect(validateHttpsEndpointUrl('not-a-url'), isNotNull);
      expect(
        validateHttpsEndpointUrl(
          'https://generativelanguage.googleapis.com/v1beta/openai',
        ),
        isNull,
      );
    });

    test('AndroidStoragePaths resolves app-private ordo directory', () async {
      final base = await Directory.systemTemp.createTemp('ordo_and_paths_');
      addTearDown(() => base.delete(recursive: true));

      final paths = await AndroidStoragePaths.resolve(
        supportDirProvider: () async => base,
      );
      expect(paths.rulesFilePath, p.join(base.path, 'ordo', 'rules.yaml'));
      expect(paths.historyDir, p.join(base.path, 'ordo', 'history'));
      expect(await Directory(paths.rootDir).exists(), isTrue);
    });
  });
}
