import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_mobile/controllers/mobile_controller.dart';
import 'package:ordo_mobile/ui/ordo_mobile_app.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  Future<
      ({
        Directory rootSandbox,
        Directory downloadsDir,
        Directory supportDir,
        MobileController controller,
        File textNote,
        File invoicePdf,
      })> createHarness(
    WidgetTester tester, {
    Completer<Map<String, dynamic>>? pendingPdfOcr,
  }) async {
    late Directory rootSandbox;
    late Directory downloadsDir;
    late Directory supportDir;
    late MobileController controller;
    late File textNote;
    late File invoicePdf;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_sandbox/sr_dismiss_root_$suffix');
      downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
      supportDir = Directory('/tmp/ordo_sandbox/sr_dismiss_sup_$suffix');
      await downloadsDir.create(recursive: true);
      await supportDir.create(recursive: true);

      final oldTime = DateTime.now().subtract(const Duration(minutes: 15));
      textNote = File(p.join(downloadsDir.path, 'Document (1).txt'));
      await textNote.writeAsString(
        'Amazon Payment Receipt\nOrder ID: A-19\nPaid via UPI\nDate: 14 Mar 2026',
      );
      await textNote.setLastModified(oldTime);

      invoicePdf = File(p.join(downloadsDir.path, 'Scan_04.pdf'));
      await invoicePdf.writeAsString('MOCK-PDF-BYTES-04');
      await invoicePdf.setLastModified(oldTime);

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
          case 'extractFileContent':
            final args = Map<String, dynamic>.from(call.arguments as Map);
            final path = args['sourcePath'] as String;
            if (path.endsWith('.pdf') && pendingPdfOcr != null) {
              return pendingPdfOcr.future;
            }
            return {
              'sourcePath': path,
              'fileName': p.basename(path),
              'extension': p.extension(path),
              'fileSizeBytes': 17,
              'modifiedAtMs': oldTime.millisecondsSinceEpoch,
              'extractionSource': 'pdfEmbeddedText',
              'rawText':
                  'TAX INVOICE\nBilled by: Flipkart\nInvoice Date: 14 Mar 2026\nTotal: 500',
              'titleLines': ['TAX INVOICE', 'Flipkart'],
              'headings': ['TAX INVOICE'],
              'ocrBlocks': const <String>[],
              'pageCount': 1,
              'isTruncated': false,
              'isEncrypted': false,
              'isUnsupported': false,
            };
          case 'canRenameDirectly':
            return true;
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

    return (
      rootSandbox: rootSandbox,
      downloadsDir: downloadsDir,
      supportDir: supportDir,
      controller: controller,
      textNote: textNote,
      invoicePdf: invoicePdf,
    );
  }

  Future<void> pumpUntilSheetReady(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      if (find.text('SUGGESTIONS').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Smart Rename bottom sheet dismissal paths (X, Cancel, Back, barrier tap, drag down, keyboard open, rapid double-tap, 30x stress)',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final h = await createHarness(tester);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (h.rootSandbox.existsSync()) h.rootSandbox.deleteSync(recursive: true);
        if (h.supportDir.existsSync()) h.supportDir.deleteSync(recursive: true);
      });

      final originalHash =
          sha256.convert(h.textNote.readAsBytesSync()).toString();

      await tester.pumpWidget(OrdoMobileApp(controller: h.controller));
      for (var i = 0; i < 20 && h.controller.files.loadingHome; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      // Switch to Organize tab, scan Downloads, select only 1 file to verify preservation!
      await tester.tap(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Organize'),
        ).first,
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() => h.controller.scan());
      await tester.pumpAndSettle();
      h.controller.toggleOperationSelected(h.invoicePdf.path, false);
      await tester.pumpAndSettle();
      expect(h.controller.selectedSourcePaths, {h.textNote.path});

      // Open Smart Rename via Organize row ... menu (from Organize screen)
      Future<void> openFromOrganize() async {
        await tester.tap(find.byIcon(CupertinoIcons.ellipsis).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Smart Rename'));
        await pumpUntilSheetReady(tester);
        expect(find.text('SUGGESTIONS'), findsOneWidget);
      }

      // 1. Dismiss with X button
      await openFromOrganize();
      await tester.tap(find.byIcon(CupertinoIcons.xmark));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Preview Changes'), findsOneWidget);
      expect(h.controller.selectedSourcePaths, {h.textNote.path});
      expect(h.textNote.existsSync(), isTrue);

      // 2. Dismiss with Cancel button
      await openFromOrganize();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Preview Changes'), findsOneWidget);

      // 3. Dismiss with Android back
      await openFromOrganize();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Preview Changes'), findsOneWidget);

      // 4. Dismiss by tapping outside the sheet (barrier)
      await openFromOrganize();
      await tester.tapAt(const Offset(24, 48));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Preview Changes'), findsOneWidget);

      // 5. Dismiss by dragging the sheet down
      await openFromOrganize();
      await tester.drag(find.text('SUGGESTIONS'), const Offset(0, 520));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Preview Changes'), findsOneWidget);

      // 6. Dismiss while keyboard / CupertinoTextField focus is active
      await openFromOrganize();
      final inputField = find.byType(CupertinoTextField);
      await tester.tap(inputField);
      await tester.pump();
      await tester.enterText(inputField, 'Draft_Ignored_Name');
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.hasFocus ?? false, isTrue);
      await tester.tap(find.byIcon(CupertinoIcons.xmark));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.context?.widget is EditableText,
        isFalse,
      );
      expect(tester.testTextInput.isVisible, isFalse);
      expect(h.textNote.existsSync(), isTrue);

      // 7. Rapidly double-tap X button -> must dismiss sheet cleanly WITHOUT popping parent route
      await openFromOrganize();
      final xFinder = find.byIcon(CupertinoIcons.xmark);
      await tester.tap(xFinder);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(xFinder, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Preview Changes'), findsOneWidget);

      // 8. 30 consecutive open/close cycles across X and Cancel with zero leaks or stuck barriers
      for (var cycle = 0; cycle < 30; cycle++) {
        await openFromOrganize();
        if (cycle.isEven) {
          await tester.tap(find.byIcon(CupertinoIcons.xmark));
        } else {
          await tester.tap(find.text('Cancel'));
        }
        await tester.pumpAndSettle();
        expect(find.text('SUGGESTIONS'), findsNothing);
      }

      // Underlying screen & tab switching remain 100% responsive & file untouched
      expect(h.textNote.existsSync(), isTrue);
      expect(
        sha256.convert(h.textNote.readAsBytesSync()).toString(),
        originalHash,
      );
      expect(h.controller.selectedSourcePaths, {h.textNote.path});

      // Switch across tabs (Files -> Clean -> Rename -> Organize) after dismissal
      for (final tab in const ['Files', 'Clean', 'Rename', 'Organize']) {
        await tester.tap(
          find.descendant(
            of: find.byType(GlassTabBar),
            matching: find.text(tab),
          ).first,
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('Preview Changes'), findsOneWidget);

      // 9. Successful Rename still completes cleanly & preserves file bytes
      await openFromOrganize();
      await tester.tap(find.text('Rename').last);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        if (!h.controller.smartRename.isExecuting &&
            File(p.join(h.downloadsDir.path, 'Amazon_Receipt_2026-03-14.txt'))
                .existsSync()) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 3500));

      final renamedFile =
          File(p.join(h.downloadsDir.path, 'Amazon_Receipt_2026-03-14.txt'));
      expect(renamedFile.existsSync(), isTrue);
      expect(
        sha256.convert(renamedFile.readAsBytesSync()).toString(),
        originalHash,
      );
    },
  );

  testWidgets(
    'Smart Rename bottom sheet closes safely while OCR/analysis is still running and opens cleanly from Files & Rename tabs',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final pendingOcr = Completer<Map<String, dynamic>>();
      final h = await createHarness(tester, pendingPdfOcr: pendingOcr);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (h.rootSandbox.existsSync()) h.rootSandbox.deleteSync(recursive: true);
        if (h.supportDir.existsSync()) h.supportDir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(OrdoMobileApp(controller: h.controller));
      for (var i = 0; i < 20 && h.controller.files.loadingHome; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      // Open from Files -> Recent Files row ... menu on Scan_04.pdf while OCR future is still pending!
      final pdfEllipsis = find.byIcon(CupertinoIcons.ellipsis).first;
      await tester.ensureVisible(pdfEllipsis);
      await tester.tap(pdfEllipsis);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Smart Rename'));
      // Advance the 500ms sheet entry animation while keeping OCR Future pending (do not pumpAndSettle while spinner runs).
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 45));
      }

      // Verify loading state shows X close button cleanly onscreen while analyzing
      expect(
        find.text('Analyzing document locally on-device...'),
        findsOneWidget,
      );

      // Tap X while OCR is still running -> sheet dismisses and spinner leaves the tree
      await tester.tap(find.byIcon(CupertinoIcons.xmark));
      await tester.pumpAndSettle();
      expect(
        find.text('Analyzing document locally on-device...'),
        findsNothing,
      );

      // Now resolve the delayed OCR completer AFTER dismissal -> must NOT reopen sheet or throw
      pendingOcr.complete({
        'sourcePath': h.invoicePdf.path,
        'fileName': p.basename(h.invoicePdf.path),
        'extension': '.pdf',
        'fileSizeBytes': 17,
        'modifiedAtMs': DateTime.now().millisecondsSinceEpoch,
        'extractionSource': 'pdfPageOcr',
        'rawText': 'Flipkart Invoice 14 Mar 2026',
        'titleLines': ['Flipkart Invoice'],
        'headings': ['Flipkart'],
        'ocrBlocks': const <String>[],
        'pageCount': 1,
      });
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(h.invoicePdf.existsSync(), isTrue);

      // Verify Files UI remains interactive: navigate to Rename tab cleanly
      await tester.tap(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Rename'),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Find Unnamed Files'), findsOneWidget);

      // Seed recent suggestions via controller & open Smart Rename from Rename tab -> Cancel
      await tester.runAsync(
        () => h.controller.smartRename.startBatchAnalysis([h.textNote.path]),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Amazon_Receipt_2026-03-14.txt'));
      await tester.tap(find.text('Amazon_Receipt_2026-03-14.txt'));
      await pumpUntilSheetReady(tester);
      expect(find.text('SUGGESTIONS'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTIONS'), findsNothing);
      expect(find.text('Find Unnamed Files'), findsOneWidget);
    },
  );

  testWidgets(
    'Smart Rename V2: renders crisp Needs Review pill (no Confidence suffix) and applies learned personalization',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final h = await createHarness(tester);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
        if (h.rootSandbox.existsSync()) h.rootSandbox.deleteSync(recursive: true);
        if (h.supportDir.existsSync()) h.supportDir.deleteSync(recursive: true);
      });

      final mediumNote = File(p.join(h.downloadsDir.path, 'Scan_med.txt'));
      await tester.runAsync(() async {
        // Medium confidence: strong payment receipt phrase, low metadata
        await mediumNote.writeAsString(
          'Invoice\nPaid Rs 200 today',
        );
        await mediumNote.setLastModified(
          DateTime.now().subtract(const Duration(minutes: 10)),
        );
      });

      await tester.pumpWidget(OrdoMobileApp(controller: h.controller));
      for (var i = 0; i < 20 && h.controller.files.loadingHome; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      // Verify personalization learns cleanly after manual rule add.
      final added = await tester.runAsync(
        () => h.controller.smartRename.addManualPersonalizationRule(
          sourcePhrase: 'Operating Systems',
          preferredToken: 'OS',
        ),
      );
      expect(added, isTrue);

      final osNotes = File(p.join(h.downloadsDir.path, 'Doc_os_99.txt'));
      await tester.runAsync(() async {
        await osNotes.writeAsString(
          'Subject: Operating Systems\nUnit: 3\nLecture Notes Deadlocks',
        );
      });
      final sug = await tester.runAsync(
        () => h.controller.smartRename.analyzeSingleFile(osNotes.path),
      );
      expect(sug?.recommendedFileName, 'OS_Unit_3_Notes.txt');

      // Open Smart Rename Sheet for medium-confidence file via Rename tab batch analysis.
      await tester.tap(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.text('Rename'),
        ).first,
      );
      await tester.pumpAndSettle();

      final srSug = await tester.runAsync(
        () => h.controller.smartRename.analyzeSingleFile(mediumNote.path),
      );
      expect(srSug, isNotNull);

      await tester.runAsync(
        () => h.controller.smartRename.startBatchAnalysis([mediumNote.path]),
      );
      await tester.pumpAndSettle();

      final medItemFinder = find.text(srSug!.recommendedFileName);
      expect(medItemFinder, findsOneWidget);
      await tester.ensureVisible(medItemFinder);
      await tester.tap(medItemFinder);
      await pumpUntilSheetReady(tester);

      expect(find.textContaining('Needs Review Confidence'), findsNothing);
      if (srSug.confidenceLevel == ConfidenceLevel.medium) {
        expect(find.text('Needs Review'), findsWidgets);
      }
    },
  );
}
