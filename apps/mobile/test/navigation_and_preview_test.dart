import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_mobile/controllers/mobile_controller.dart';
import 'package:ordo_mobile/ui/ordo_mobile_app.dart';
import 'package:path/path.dart' as p;

const _tinyPngBytes = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  testWidgets(
    'Files home, Quick Access, search, Folder Browser actions & Android back return cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory rootSandbox;
      late Directory downloadsDir;
      late Directory documentsDir;
      late Directory supportDir;
      late MobileController controller;

      await tester.runAsync(() async {
        final suffix = DateTime.now().microsecondsSinceEpoch;
        rootSandbox = Directory('/tmp/ordo_sandbox/files_nav_$suffix');
        downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
        documentsDir = Directory(p.join(rootSandbox.path, 'Documents'));
        supportDir = Directory('/tmp/ordo_sandbox/files_nav_sup_$suffix');
        await downloadsDir.create(recursive: true);
        await documentsDir.create(recursive: true);
        await supportDir.create(recursive: true);

        final oldTime = DateTime.now().subtract(const Duration(minutes: 15));
        final note = File(p.join(downloadsDir.path, 'nptel_ml_notes.txt'));
        await note.writeAsString('Week 1 Supervised Learning');
        await note.setLastModified(oldTime);

        final doc = File(p.join(documentsDir.path, 'semester_schedule.txt'));
        await doc.writeAsString('Exam dates: 22 Nov 2026');
        await doc.setLastModified(oldTime);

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
                  'id': 'documents',
                  'name': 'Documents',
                  'path': documentsDir.path,
                  'exists': true,
                },
                {
                  'id': 'root',
                  'name': 'Root',
                  'path': rootSandbox.path,
                  'exists': true,
                },
              ];
            case 'getStorageVolumes':
              return [
                {
                  'id': 'primary',
                  'label': 'Internal Storage',
                  'kind': 'internal',
                  'path': rootSandbox.path,
                  'isRemovable': false,
                  'totalBytes': 128000000000,
                  'availableBytes': 64000000000,
                  'usedBytes': 64000000000,
                },
              ];
            case 'getStorageStats':
              return {
                'totalBytes': 128000000000,
                'availableBytes': 64000000000,
                'usedBytes': 64000000000,
              };
            case 'scanMediaFiles':
            case 'notifyFilesMoved':
            case 'notifyFilesDeleted':
              return 1;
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
        if (rootSandbox.existsSync()) rootSandbox.deleteSync(recursive: true);
        if (supportDir.existsSync()) supportDir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(OrdoMobileApp(controller: controller));
      for (var i = 0; i < 25 && controller.files.loadingHome; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      // Cold launch lands on Files with 5 tabs
      expect(find.text('QUICK ACCESS'), findsOneWidget);
      expect(find.text('Internal Storage'), findsOneWidget);
      expect(find.text('RECENT FILES'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Files'),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Swipe'),
        ),
        findsWidgets,
      );

      // Debounced search on Files home
      await tester.enterText(find.byType(GlassTextField).first, 'nptel');
      await tester.pump(const Duration(milliseconds: 450));
      for (var i = 0; i < 25 && controller.files.searchingHome; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('nptel_ml_notes.txt'), findsWidgets);

      // Clear search and browse Internal Storage folder
      await tester.enterText(find.byType(GlassTextField).first, '');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Internal Storage'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('tab_files')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Internal Storage'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Documents'), findsWidgets);

      // Switch to grid view, create subfolder, verify persisted on disk
      await tester.tap(find.byIcon(CupertinoIcons.square_grid_2x2));
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.list_bullet), findsOneWidget);

      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Folder'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(GlassTextField).last, 'StudyReceipts');
      await tester.tap(find.text('Create'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(Directory(p.join(rootSandbox.path, 'StudyReceipts')).existsSync(), isTrue);

      // Close Folder Browser back to Files
      await tester.tap(find.bySemanticsLabel('Back').last);
      await tester.pumpAndSettle();

      // Switch to Organize tab then press Android Back -> returns cleanly to Files tab (0)
      await tester.tap(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Organize'),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Preview Changes'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('QUICK ACCESS'), findsOneWidget);
    },
  );

  testWidgets(
    'Unified Activity History shows All/Organized/Renamed/Cleanups tabs & reversible undo only',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory rootSandbox;
      late Directory downloadsDir;
      late Directory supportDir;
      late MobileController controller;

      await tester.runAsync(() async {
        final suffix = DateTime.now().microsecondsSinceEpoch;
        rootSandbox = Directory('/tmp/ordo_sandbox/hist_root_$suffix');
        downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
        supportDir = Directory('/tmp/ordo_sandbox/hist_sup_$suffix');
        await downloadsDir.create(recursive: true);
        await supportDir.create(recursive: true);

        final oldTime = DateTime.now().subtract(const Duration(minutes: 20));
        final pdf = File(p.join(downloadsDir.path, 'invoice_march.pdf'));
        await pdf.writeAsString('march');
        await pdf.setLastModified(oldTime);

        final junk = File(p.join(downloadsDir.path, 'old.tmp'));
        await junk.writeAsString('tmp');
        await junk.setLastModified(oldTime);

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
                (call) async {
          switch (call.method) {
            case 'hasAllFilesAccess':
              return true;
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
        await controller.scan();
        await controller.executeSelected();
        final cleanupItem = CleanableItem(
          path: junk.path,
          name: p.basename(junk.path),
          sizeBytes: 3,
          modifiedAt: oldTime,
          category: CleanCategory.junkAndTemp,
          reason: 'Temporary file',
          isDirectory: false,
        );
        await controller.cleaner.deleteSelected([cleanupItem]);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await controller.refreshUnifiedHistory();
      });

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (rootSandbox.existsSync()) rootSandbox.deleteSync(recursive: true);
        if (supportDir.existsSync()) supportDir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(OrdoMobileApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('History').first);
      await tester.pumpAndSettle();

      expect(find.text('Activity History'), findsOneWidget);
      expect(find.text('Organized'), findsOneWidget);
      expect(find.text('Renamed'), findsOneWidget);
      expect(find.text('Cleanups'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Cleanups'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cleaned 1 item'), findsOneWidget);
      // Cleanup deletions are permanent and must not expose an Undo pill.
      expect(find.text('Undo'), findsNothing);
    },
  );

  testWidgets(
    'Full-Screen Preview & Review One by One: PDF, Encrypted PDF, Text, Image, Audio & non-destructive staging',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory downloadsDir;
      late Directory supportDir;
      late MobileController controller;
      late File renderedPdfPng;
      late File textFile;
      late File imageFile;
      late File pdfFile;
      late File encryptedPdf;
      late File audioFile;
      var audioPlaying = false;
      final audioCalls = <String>[];

      await tester.runAsync(() async {
        final suffix = DateTime.now().microsecondsSinceEpoch;
        downloadsDir = Directory('/tmp/ordo_sandbox/preview_dl_$suffix');
        supportDir = Directory('/tmp/ordo_sandbox/preview_sup_$suffix');
        await downloadsDir.create(recursive: true);
        await supportDir.create(recursive: true);

        final oldTime = DateTime.now().subtract(const Duration(minutes: 10));
        renderedPdfPng = File(p.join(supportDir.path, 'pdf_page_0.png'));
        await renderedPdfPng.writeAsBytes(_tinyPngBytes);

        textFile = File(p.join(downloadsDir.path, 'Document_1.txt'));
        await textFile.writeAsString('DBMS Lecture Notes\nBCNF Normal Form\nDate: 14 Mar 2026');
        await textFile.setLastModified(oldTime);

        imageFile = File(p.join(downloadsDir.path, 'IMG_20260314.png'));
        await imageFile.writeAsBytes(_tinyPngBytes);
        await imageFile.setLastModified(oldTime);

        pdfFile = File(p.join(downloadsDir.path, 'Scan_HallTicket.pdf'));
        await pdfFile.writeAsString('MOCK-PDF');
        await pdfFile.setLastModified(oldTime);

        encryptedPdf = File(p.join(downloadsDir.path, 'Bank_Locked.pdf'));
        await encryptedPdf.writeAsString('LOCKED-PDF');
        await encryptedPdf.setLastModified(oldTime);

        audioFile = File(p.join(downloadsDir.path, 'Voice_Note.mp3'));
        await audioFile.writeAsBytes([1, 2, 3, 4]);
        await audioFile.setLastModified(oldTime);

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
                (call) async {
          switch (call.method) {
            case 'hasAllFilesAccess':
              return true;
            case 'getStandardDirectories':
              return [
                {
                  'id': 'downloads',
                  'name': 'Downloads',
                  'path': downloadsDir.path,
                  'exists': true,
                },
              ];
            case 'extractFileContent':
              final args = Map<String, dynamic>.from(call.arguments as Map);
              final path = args['sourcePath'] as String;
              if (path.endsWith('Bank_Locked.pdf')) {
                return {
                  'sourcePath': path,
                  'fileName': p.basename(path),
                  'extension': '.pdf',
                  'fileSizeBytes': 10,
                  'modifiedAtMs': oldTime.millisecondsSinceEpoch,
                  'extractionSource': 'filenameOnly',
                  'rawText': '',
                  'isEncrypted': true,
                  'isUnsupported': false,
                };
              }
              if (path.endsWith('Scan_HallTicket.pdf')) {
                return {
                  'sourcePath': path,
                  'fileName': p.basename(path),
                  'extension': '.pdf',
                  'fileSizeBytes': 8,
                  'modifiedAtMs': oldTime.millisecondsSinceEpoch,
                  'extractionSource': 'pdfEmbeddedText',
                  'rawText': 'NPTEL EXAM ADMIT CARD / HALL TICKET\nMachine Learning\nExam Date: 26 Apr 2026',
                  'titleLines': ['NPTEL EXAM ADMIT CARD / HALL TICKET'],
                  'headings': ['NPTEL'],
                  'ocrBlocks': const <String>[],
                  'pageCount': 2,
                };
              }
              return {
                'sourcePath': path,
                'fileName': p.basename(path),
                'extension': p.extension(path),
                'fileSizeBytes': 8,
                'modifiedAtMs': oldTime.millisecondsSinceEpoch,
                'extractionSource': 'ocrImage',
                'rawText': 'Screenshot Paytm Receipt 500 Date: 14 Mar 2026',
                'titleLines': ['Paytm Receipt'],
                'headings': ['Paytm'],
                'ocrBlocks': const <String>[],
              };
            case 'getPdfInfo':
              final path = (call.arguments as Map)['path'] as String;
              if (path.endsWith('Bank_Locked.pdf')) {
                return {
                  'ok': false,
                  'pageCount': 0,
                  'isEncrypted': true,
                  'error': 'Password protected',
                };
              }
              return {
                'ok': true,
                'pageCount': 2,
                'firstPageAspectRatio': 0.75,
                'isEncrypted': false,
              };
            case 'renderPdfPage':
              return {
                'imagePath': renderedPdfPng.path,
                'pageIndex': (call.arguments as Map)['pageIndex'],
              };
            case 'prepareAudio':
            case 'playAudio':
            case 'pauseAudio':
            case 'seekAudio':
            case 'getAudioState':
              audioCalls.add(call.method);
              if (call.method == 'playAudio') audioPlaying = true;
              if (call.method == 'pauseAudio') audioPlaying = false;
              return {
                'ok': true,
                'durationMs': 12000,
                'positionMs': 2000,
                'isPlaying': audioPlaying,
                'completed': false,
              };
            case 'stopAudio':
              audioCalls.add('stopAudio');
              audioPlaying = false;
              return true;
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
        await controller.smartRename.startBatchAnalysis([
          textFile.path,
          pdfFile.path,
          imageFile.path,
          encryptedPdf.path,
        ]);
      });

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (downloadsDir.existsSync()) downloadsDir.deleteSync(recursive: true);
        if (supportDir.existsSync()) supportDir.deleteSync(recursive: true);
      });

      final orderedPreviewItems = [
        controller.smartRename.reviewSuggestions
            .firstWhere((s) => s.sourcePath == textFile.path),
        controller.smartRename.reviewSuggestions
            .firstWhere((s) => s.sourcePath == pdfFile.path),
        controller.smartRename.reviewSuggestions
            .firstWhere((s) => s.sourcePath == imageFile.path),
        controller.smartRename.reviewSuggestions
            .firstWhere((s) => s.sourcePath == encryptedPdf.path),
      ];

      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (ctx) => CupertinoPageScaffold(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CupertinoButton(
                      onPressed: () => openSmartRenamePreviewSession(
                        context: ctx,
                        controller: controller,
                        items: orderedPreviewItems,
                        initialIndex: 0,
                        oneByOneMode: true,
                      ),
                      child: const Text('Start 1-by-1'),
                    ),
                    CupertinoButton(
                      onPressed: () => openFilePreviewScreen(
                        context: ctx,
                        controller: controller,
                        filePath: audioFile.path,
                      ),
                      child: const Text('Open Audio'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Start Review 1-by-1: Text -> PDF -> Image -> Encrypted PDF
      await tester.tap(find.text('Start 1-by-1'));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 25));
        if (find.textContaining('DBMS Lecture Notes', findRichText: true)
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(
        find.textContaining('DBMS Lecture Notes', findRichText: true),
        findsOneWidget,
      );

      // Accept first item -> moves to item 2 (PDF with lazy page viewer)
      await tester.tap(find.text('Accept Name'));
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 25));
        if (find.text('Page 1 of 2').evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();
      expect(find.text('Page 1 of 2'), findsOneWidget);

      // Keep Original on PDF -> moves to item 3 (Image with InteractiveViewer)
      await tester.tap(find.text('Keep Original'));
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);

      // Next -> item 4 (Encrypted PDF)
      await tester.tap(find.byIcon(CupertinoIcons.chevron_right));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.text('Password-Protected PDF'), findsOneWidget);

      // Finish -> Summary sheet! Physical files MUST STILL BE UNCHANGED.
      await tester.tap(find.byIcon(CupertinoIcons.checkmark_seal_fill));
      await tester.pumpAndSettle();
      expect(find.text('Review Summary'), findsOneWidget);
      expect(textFile.existsSync(), isTrue);
      expect(pdfFile.existsSync(), isTrue);

      await tester.tap(find.text('Return to Review'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(CupertinoIcons.chevron_back).first);
      await tester.pumpAndSettle();

      // 2. Open Audio Preview and test Play/Pause bridge calls
      await tester.tap(find.text('Open Audio'));
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.text('Voice_Note.mp3'), findsWidgets);
      await tester.tap(find.text('Play'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pause'), findsOneWidget);
      expect(audioCalls, containsAll(['prepareAudio', 'playAudio']));
    },
  );

  testWidgets(
    'Responsive layout check across 320dp, 360dp, 390dp, and 412dp widths with zero RenderFlex overflow',
    (tester) async {
      late Directory downloadsDir;
      late Directory supportDir;
      late MobileController controller;

      await tester.runAsync(() async {
        final suffix = DateTime.now().microsecondsSinceEpoch;
        downloadsDir = Directory('/tmp/ordo_sandbox/resp_dl_$suffix');
        supportDir = Directory('/tmp/ordo_sandbox/resp_sup_$suffix');
        await downloadsDir.create(recursive: true);
        await supportDir.create(recursive: true);

        final f = File(p.join(downloadsDir.path, 'Document (1).txt'));
        await f.writeAsString('Invoice Amazon Date: 14 Mar 2026');
        await f.setLastModified(DateTime.now().subtract(const Duration(minutes: 5)));

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
                (call) async {
          switch (call.method) {
            case 'hasAllFilesAccess':
              return true;
            case 'getStandardDirectories':
              return [
                {
                  'id': 'downloads',
                  'name': 'Downloads',
                  'path': downloadsDir.path,
                  'exists': true,
                },
              ];
            case 'getStorageVolumes':
              return [
                {
                  'id': 'primary',
                  'label': 'Internal Storage',
                  'kind': 'internal',
                  'path': downloadsDir.path,
                  'isRemovable': false,
                  'totalBytes': 64000000000,
                  'availableBytes': 32000000000,
                  'usedBytes': 32000000000,
                },
              ];
            case 'getStorageStats':
              return {
                'totalBytes': 64000000000,
                'availableBytes': 32000000000,
                'usedBytes': 32000000000,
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
        tester.binding.setSurfaceSize(null);
        tester.view.reset();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (downloadsDir.existsSync()) downloadsDir.deleteSync(recursive: true);
        if (supportDir.existsSync()) supportDir.deleteSync(recursive: true);
      });

      for (final width in const [320.0, 360.0, 390.0, 412.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        await tester.binding.setSurfaceSize(Size(width, 844));

        await tester.pumpWidget(OrdoMobileApp(controller: controller));
        await tester.pumpAndSettle();

        for (final tabLabel in const ['Organize', 'Rename', 'Clean', 'Files']) {
          await tester.tap(
            find.descendant(
              of: find.byType(GlassTabBar),
              matching: find.text(tabLabel),
            ).first,
          );
          await tester.pumpAndSettle();
        }
      }
    },
  );
}
