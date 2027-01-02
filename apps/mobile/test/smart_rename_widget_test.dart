import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_mobile/controllers/mobile_controller.dart';
import 'package:ordo_mobile/controllers/smart_rename_controller.dart';
import 'package:ordo_mobile/ui/ordo_mobile_app.dart';

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  testWidgets(
    'Smart Rename E2E: discovery banner, bulk review, edit, execute with SHA-256 preservation, and undo',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory rootSandbox;
      late Directory downloadsDir;
      late Directory supportDir;
      late MobileController controller;

      final oldTime = DateTime.now().subtract(const Duration(minutes: 10));
      late String docTxtHashBefore;
      late String scanPdfHashBefore;

      await tester.runAsync(() async {
        final suffix = DateTime.now().microsecondsSinceEpoch;
        rootSandbox = Directory('/tmp/ordo_sandbox/sr_e2e_root_$suffix');
        downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
        supportDir = Directory('/tmp/ordo_sandbox/sr_e2e_sup_$suffix');
        await downloadsDir.create(recursive: true);
        await supportDir.create(recursive: true);

        final docTxt = File(p.join(downloadsDir.path, 'Document (1).txt'));
        final scanPdf = File(p.join(downloadsDir.path, 'Scan_04.pdf'));
        final goodFile =
            File(p.join(downloadsDir.path, 'Acme_Invoice_2026-03-14.pdf'));

        await docTxt.writeAsString(
          'DBMS Lecture Notes\nUnit 1: Database Management Systems and Normalization\nBCNF Theorem\nDate: 14 Mar 2026',
        );
        await scanPdf.writeAsString('MOCK-PDF-BYTES-FOR-INVOICE-04');
        await goodFile.writeAsString('ALREADY-GOOD-PDF');
        await docTxt.setLastModified(oldTime);
        await scanPdf.setLastModified(oldTime);
        await goodFile.setLastModified(oldTime);

        docTxtHashBefore = sha256.convert(await docTxt.readAsBytes()).toString();
        scanPdfHashBefore =
            sha256.convert(await scanPdf.readAsBytes()).toString();

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
                (call) async {
          switch (call.method) {
            case 'hasAllFilesAccess':
              return true;
            case 'getDevicePerformanceProfile':
              return {
                'sdkInt': 35,
                'totalRamMb': 8192,
                'isLowRamDevice': false,
                'supportsVulkan11': true,
                'tier': 'high',
              };
            case 'getStandardDirectories':
              return [
                {
                  'id': 'downloads',
                  'name': 'Downloads',
                  'path': downloadsDir.path,
                  'exists': true,
                },
                {
                  'id': 'root',
                  'name': 'Root',
                  'path': rootSandbox.path,
                  'exists': true,
                },
              ];
            case 'scanMediaFiles':
            case 'notifyFilesMoved':
            case 'notifyFilesDeleted':
              return 1;
            case 'getStorageStats':
              return {
                'totalBytes': 128000000000,
                'availableBytes': 64000000000,
                'usedBytes': 64000000000,
              };
            case 'extractFileContent':
              final args = Map<String, dynamic>.from(call.arguments as Map);
              final path = args['sourcePath'] as String;
              if (path.endsWith('Scan_04.pdf')) {
                return {
                  'sourcePath': path,
                  'fileName': 'Scan_04.pdf',
                  'extension': '.pdf',
                  'fileSizeBytes': 27,
                  'modifiedAtMs': oldTime.millisecondsSinceEpoch,
                  'extractionSource': 'pdfEmbeddedText',
                  'rawText':
                      'TAX INVOICE\nBilled by: Flipkart\nInvoice Number: INV-992\nInvoice Date: 14 Mar 2026\nTotal Amount Due: 1200',
                  'titleLines': ['TAX INVOICE', 'Flipkart'],
                  'headings': ['TAX INVOICE', 'Flipkart'],
                  'ocrBlocks': const <String>[],
                  'pageCount': 1,
                  'isTruncated': false,
                  'isEncrypted': false,
                  'isUnsupported': false,
                  'warningMessage': null,
                };
              }
              return {
                'sourcePath': path,
                'fileName': p.basename(path),
                'extension': p.extension(path),
                'fileSizeBytes': 20,
                'modifiedAtMs': oldTime.millisecondsSinceEpoch,
                'extractionSource': 'filenameOnly',
                'rawText': '',
                'titleLines': const <String>[],
                'headings': const <String>[],
                'ocrBlocks': const <String>[],
                'pageCount': 0,
                'isTruncated': false,
                'isEncrypted': false,
                'isUnsupported': false,
                'warningMessage': null,
              };
            case 'canRenameDirectly':
              return true;
            case 'safeRenameFile':
              final args = Map<String, dynamic>.from(call.arguments as Map);
              final src = args['sourcePath'] as String;
              final newName = args['newFileName'] as String;
              final srcFile = File(src);
              final targetPath = p.join(p.dirname(src), newName);
              final renamed = srcFile.renameSync(targetPath);
              return {
                'success': true,
                'sourcePath': src,
                'newPath': renamed.path,
                'oldFileName': p.basename(src),
                'newFileName': p.basename(renamed.path),
                'mechanism': 'direct_fs',
                'requiresUserConsent': false,
                'errorCode': null,
                'errorMessage': null,
                'fileSizeBytes': renamed.lengthSync(),
              };
            default:
              return null;
          }
        });

        final paths = await AndroidStoragePaths.resolve(
          supportDirProvider: () async => supportDir,
        );
        controller = MobileController(
          storagePaths: paths,
          secretStore: InMemorySecretStore(),
        );
        await controller.initialize();
      });

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (rootSandbox.existsSync()) {
          rootSandbox.deleteSync(recursive: true);
        }
        if (supportDir.existsSync()) {
          supportDir.deleteSync(recursive: true);
        }
      });

      await tester.pumpWidget(OrdoMobileApp(controller: controller));
      await tester.pumpAndSettle();

      // Switch to dedicated Rename tab and trigger Find Unnamed Files.
      await tester.tap(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Rename'),
        ).first,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Give your files meaningful names automatically.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Find Unnamed Files'));
      for (var step = 0; step < 30; step++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        if (!controller.smartRename.isScanningDiscovery &&
            !controller.smartRename.isAnalyzingBatch &&
            controller.smartRename.reviewSuggestions.length >= 2) {
          break;
        }
      }
      await tester.pumpAndSettle();

      expect(find.text('Smart Rename'), findsWidgets);
      expect(find.text('Recommended'), findsWidgets);
      expect(find.text('Needs Review'), findsOneWidget);
      expect(find.text('Unsure'), findsOneWidget);
      expect(find.textContaining('Flipkart_Invoice_2026-03-14'), findsOneWidget);
      expect(find.textContaining('DBMS_Unit_1_Notes_2026-03-14'), findsOneWidget);

      // Rename via bottom primary CTA
      await tester.tap(find.text('Rename 2 Files'));
      await tester.pumpAndSettle();
      expect(find.text('Rename 2 Files?'), findsOneWidget);

      await tester.tap(find.text('Rename').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('Renaming...'), findsOneWidget);

      for (var i = 0; i < 120 && controller.smartRename.isExecuting; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(controller.smartRename.isExecuting, isFalse);
      expect(controller.smartRename.lastError, isNull);

      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 950));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();

      // Completion dialog
      expect(find.text('Smart Rename Complete'), findsOneWidget);
      expect(find.textContaining('2 files renamed'), findsOneWidget);

      // Verify disk SHA-256 unchanged after real renames!
      final renamedInvoice =
          File(p.join(downloadsDir.path, 'Flipkart_Invoice_2026-03-14.pdf'));
      final renamedNotes =
          File(p.join(downloadsDir.path, 'DBMS_Unit_1_Notes_2026-03-14.txt'));
      expect(renamedInvoice.existsSync(), isTrue);
      expect(renamedNotes.existsSync(), isTrue);
      expect(
        sha256.convert(renamedInvoice.readAsBytesSync()).toString(),
        scanPdfHashBefore,
      );
      expect(
        sha256.convert(renamedNotes.readAsBytesSync()).toString(),
        docTxtHashBefore,
      );

      // Undo Batch from Completion Summary dialog
      await tester.tap(find.text('Undo Batch'));
      for (var step = 0; step < 25; step++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        if (File(p.join(downloadsDir.path, 'Scan_04.pdf')).existsSync()) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 400));

      expect(File(p.join(downloadsDir.path, 'Scan_04.pdf')).existsSync(), isTrue);
      expect(
        File(p.join(downloadsDir.path, 'Document (1).txt')).existsSync(),
        isTrue,
      );
    },
  );

  test('SmartRenameController handles 100-file batch benchmark, caching, cancellation & preferences', () async {
    final dir = await Directory.systemTemp.createTemp('ordo_sr_bench_');
    final sup = await Directory.systemTemp.createTemp('ordo_sr_bench_sup_');
    try {
      final pathsList = <String>[];
      for (var i = 0; i < 100; i++) {
        final f = File(p.join(dir.path, 'Document_$i.txt'));
        await f.writeAsString(
          i.isEven
              ? 'TAX INVOICE\nAmazon\nInvoice Date: 14 Mar 2026\nTotal Amount: ${100 + i}'
              : 'DBMS Lecture Notes\nChapter $i Relational Database Schema\nDate: 15 Mar 2026',
        );
        pathsList.add(f.path);
      }

      final storagePaths = AndroidStoragePaths(rootDir: sup.path);
      final ctrl = SmartRenameController(storagePaths: storagePaths);
      await ctrl.initialize(deviceTier: DevicePerformanceTier.standard);

      final sw = Stopwatch()..start();
      await ctrl.startBatchAnalysis(pathsList);
      sw.stop();

      expect(ctrl.reviewSuggestions.length, 100);
      expect(ctrl.isAnalyzingBatch, isFalse);
      // 100 files in pure Dart should complete very quickly (< 5s even on slow CI).
      expect(sw.elapsedMilliseconds, lessThan(5000));

      // Verify single-file cache hit and preference live preview updates
      final sFirst = await ctrl.analyzeSingleFile(pathsList.first);
      final sSecond = await ctrl.analyzeSingleFile(pathsList.first);
      expect(sSecond.recommendedFileName, sFirst.recommendedFileName);

      await ctrl.updatePreferences(
        const RenamePreferences(
          namingStyle: NamingStyle.snakeCase,
        ),
      );
      expect(ctrl.previewExample(), 'acme_cloud_hosting_invoice_2026-03-14.pdf');

      // Test cancellation stops batch analysis safely
      final futureCancel = ctrl.startBatchAnalysis(pathsList);
      ctrl.cancelBatchAnalysis();
      await futureCancel;
      expect(ctrl.isAnalyzingBatch, isFalse);
    } finally {
      await dir.delete(recursive: true);
      await sup.delete(recursive: true);
    }
  });

  testWidgets(
    'Single-file Smart Rename bottom sheet preserves extension and Naming Preferences updates live preview',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory downloadsDir;
      late Directory supportDir;
      late MobileController controller;
      late File noteFile;

      await tester.runAsync(() async {
        final suffix = DateTime.now().microsecondsSinceEpoch;
        downloadsDir = Directory('/tmp/ordo_sandbox/sr_single_dl_$suffix');
        supportDir = Directory('/tmp/ordo_sandbox/sr_single_sup_$suffix');
        await downloadsDir.create(recursive: true);
        await supportDir.create(recursive: true);

        noteFile = File(p.join(downloadsDir.path, 'Untitled_1.txt'));
        await noteFile.writeAsString(
          'Amazon Payment Receipt\nOrder ID: A-19\nPaid via UPI\nDate: 14 Mar 2026',
        );
        await noteFile.setLastModified(
          DateTime.now().subtract(const Duration(minutes: 10)),
        );

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
                (call) async {
          switch (call.method) {
            case 'hasAllFilesAccess':
              return true;
            case 'getDevicePerformanceProfile':
              return {
                'sdkInt': 35,
                'totalRamMb': 8192,
                'isLowRamDevice': false,
                'supportsVulkan11': true,
                'tier': 'high',
              };
            case 'getStandardDirectories':
              return [
                {
                  'id': 'downloads',
                  'name': 'Downloads',
                  'path': downloadsDir.path,
                  'exists': true,
                },
              ];
            case 'notifyFilesMoved':
              return 1;
            case 'getStorageStats':
              return {
                'totalBytes': 128000000000,
                'availableBytes': 64000000000,
                'usedBytes': 64000000000,
              };
            case 'safeRenameFile':
              final args = Map<String, dynamic>.from(call.arguments as Map);
              final src = args['sourcePath'] as String;
              final newName = args['newFileName'] as String;
              final renamed =
                  File(src).renameSync(p.join(p.dirname(src), newName));
              return {
                'success': true,
                'sourcePath': src,
                'newPath': renamed.path,
                'oldFileName': p.basename(src),
                'newFileName': p.basename(renamed.path),
                'mechanism': 'direct_fs',
                'requiresUserConsent': false,
                'errorCode': null,
                'errorMessage': null,
                'fileSizeBytes': renamed.lengthSync(),
              };
            default:
              return null;
          }
        });

        final paths = await AndroidStoragePaths.resolve(
          supportDirProvider: () async => supportDir,
        );
        controller = MobileController(
          storagePaths: paths,
          secretStore: InMemorySecretStore(),
        );
        await controller.initialize();
      });

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (downloadsDir.existsSync()) {
          downloadsDir.deleteSync(recursive: true);
        }
        if (supportDir.existsSync()) {
          supportDir.deleteSync(recursive: true);
        }
      });

      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (ctx) => CupertinoPageScaffold(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CupertinoButton(
                      onPressed: () => showSmartRenameSheet(
                        context: ctx,
                        controller: controller,
                        sourcePath: noteFile.path,
                      ),
                      child: const Text('Open Single Sheet'),
                    ),
                    CupertinoButton(
                      onPressed: () => openRenamePreferencesScreen(
                        context: ctx,
                        controller: controller,
                      ),
                      child: const Text('Open Preferences'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open single-file Smart Rename sheet
      await tester.tap(find.text('Open Single Sheet'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        if (find.text('SUGGESTIONS').evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      expect(find.text('SUGGESTIONS'), findsOneWidget);
      expect(find.text('.txt'), findsOneWidget);
      expect(find.textContaining('Amazon_Receipt_2026-03-14.txt'), findsOneWidget);

      await tester.tap(find.text('Rename'));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        if (!controller.smartRename.isExecuting &&
            File(p.join(downloadsDir.path, 'Amazon_Receipt_2026-03-14.txt'))
                .existsSync()) {
          break;
        }
      }
      // Let GlassModalSheet dismiss animation and toast clear cleanly.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 3500));
      expect(
        File(p.join(downloadsDir.path, 'Amazon_Receipt_2026-03-14.txt'))
            .existsSync(),
        isTrue,
      );

      // Navigate to Naming Preferences Screen & verify live preview
      await tester.tap(find.text('Open Preferences'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Naming Preferences'), findsOneWidget);
      expect(find.text('LIVE EXAMPLE PREVIEW'), findsOneWidget);
      expect(find.textContaining('2026-03-14.pdf'), findsOneWidget);
    },
  );
}
