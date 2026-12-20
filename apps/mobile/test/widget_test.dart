import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:tidyflow_android/tidyflow_android.dart';
import 'package:tidyflow_core/tidyflow_core.dart';
import 'package:tidyflow_mobile/controllers/mobile_controller.dart';
import 'package:tidyflow_mobile/ui/tidyflow_mobile_app.dart';

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  testWidgets('TidyFlow Android All Files Access, Prominent Disclosure, Folder Browser, iOS Liquid Glass & Undo flow', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory downloadsDir;
    late Directory docsDir;
    late Directory supportDir;
    late InMemorySecretStore secretStore;
    late MobileController controller;

    var allFilesGranted = false;
    final mediaScannedPaths = <String>[];

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/tidyflow_sandbox/mob_root_$suffix');
      downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
      docsDir = Directory(p.join(rootSandbox.path, 'Documents'));
      supportDir = Directory('/tmp/tidyflow_sandbox/mob_support_$suffix');
      await downloadsDir.create(recursive: true);
      await docsDir.create(recursive: true);
      await supportDir.create(recursive: true);

      final oldTime = DateTime.utc(2026, 12, 18);
      final f1 = File(p.join(downloadsDir.path, 'march_invoice.pdf'));
      final f2 = File(p.join(downloadsDir.path, 'march_invoice_copy.pdf'));
      await f1.writeAsString('pdf-payload');
      await f2.writeAsString('pdf-payload');
      await f1.setLastModified(oldTime);
      await f2.setLastModified(oldTime);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
              (call) async {
        switch (call.method) {
          case 'hasAllFilesAccess':
            return allFilesGranted;
          case 'requestAllFilesAccess':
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
                'id': 'documents',
                'name': 'Documents',
                'path': docsDir.path,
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
            final raw = (call.arguments as Map)['paths'] as List;
            mediaScannedPaths.addAll(raw.map((e) => e.toString()));
            return raw.length;
          case 'notifyFilesDeleted':
            final raw = (call.arguments as Map)['paths'] as List;
            return raw.length;
          case 'getStorageStats':
            return {
              'totalBytes': 128000000000,
              'availableBytes': 48000000000,
              'usedBytes': 80000000000,
            };
          case 'openSystemStorageSettings':
            return true;
          default:
            return null;
        }
      });

      secretStore = InMemorySecretStore();
      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: secretStore,
        httpClient: MockClient((_) async => http.Response('{"data":[]}', 200)),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(TidyFlowMobileApp(controller: controller));
    await tester.pumpAndSettle();

    // 1. Single Prominent Disclosure gate when permission is not granted
    expect(find.text('Allow File Access'), findsOneWidget);
    expect(find.textContaining('Ordo needs All Files Access'), findsOneWidget);
    expect(find.bySemanticsLabel('Ordo emblem'), findsOneWidget);
    expect(find.text('Continue to Settings'), findsOneWidget);
    expect(find.text('Not Now'), findsOneWidget);

    // Verify CTA uses squircle LiquidRoundedSuperellipse (NOT stretched LiquidOval)
    final ctaButton = tester.widget<GlassButton>(find.byType(GlassButton).first);
    expect(ctaButton.shape, isA<LiquidRoundedSuperellipse>());
    expect(ctaButton.height, 52);

    // 2. Grant All Files Access and simulate returning to app (AppLifecycleState.resumed)
    allFilesGranted = true;
    await tester.runAsync(() => controller.handleAppResumed());
    await tester.pumpAndSettle();

    expect(find.text('Allow File Access'), findsNothing);
    expect(find.text('Organize'), findsWidgets);
    expect(find.text('Clean'), findsWidgets);
    expect(find.text('History'), findsWidgets);
    expect(find.text('Rules & AI'), findsWidgets);
    expect(find.text('Downloads'), findsWidgets);
    expect(find.text('Scan & Preview'), findsOneWidget);

    // Verify compact Organize header alignment & top-right AI glass pill + popover
    final organizeTitleBox = tester.getTopLeft(find.text('Organize').first);
    final aiPillBox = tester.getTopLeft(find.text('AI'));
    expect(organizeTitleBox.dy, lessThan(40));
    expect((aiPillBox.dy - organizeTitleBox.dy).abs(), lessThan(24));

    await tester.tap(find.text('AI'));
    await tester.pumpAndSettle();
    expect(find.text('AI Smart Sort'), findsOneWidget);
    expect(find.text('AI Auto-Rename'), findsOneWidget);
    expect(find.text('Configure AI Settings'), findsOneWidget);
    await tester.tapAt(const Offset(20, 400));
    await tester.pumpAndSettle();
    expect(find.text('AI Smart Sort'), findsNothing);

    // Verify Liquid Glass Archive pull-down menu
    await tester.tap(find.text('Archive: Off'));
    await tester.pumpAndSettle();
    expect(find.text('30d'), findsOneWidget);
    await tester.tap(find.text('30d'));
    await tester.pumpAndSettle();
    expect(find.text('Archive: 30d'), findsOneWidget);

    // Reset Archive back to Off for remaining flow
    await tester.tap(find.text('Archive: 30d'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();

    // 3. Open Built-in Folder Browser sheet cleanly
    final horizontalStrip = find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    );
    await tester.drag(horizontalStrip, const Offset(-180, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browse...'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pumpAndSettle();
    expect(find.text('Browse Storage'), findsOneWidget);
    expect(find.text('Select This Folder'), findsOneWidget);
    await tester.tap(find.text('Select This Folder'));
    await tester.pumpAndSettle();

    // 4. Scan Downloads, Apply moves, verify media scan & Undo in History
    await tester.runAsync(() => controller.scan());
    await tester.pumpAndSettle();

    expect(find.text('PROPOSED (2)'), findsOneWidget);
    final proposedBottom = tester.getBottomLeft(find.text('PROPOSED (2)')).dy;
    final firstRowTop = tester.getTopLeft(find.text('march_invoice.pdf')).dy;
    expect(firstRowTop - proposedBottom, lessThan(28));
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('Apply Selected (2)'), findsOneWidget);

    await tester.tap(find.text('Apply Selected (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Apply Selected Moves?'), findsOneWidget);

    await tester.runAsync(() => controller.executeSelected());
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(
      File(p.join(downloadsDir.path, 'Finance', 'march_invoice.pdf')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(downloadsDir.path, 'Duplicates', 'march_invoice_copy.pdf'))
          .existsSync(),
      isTrue,
    );
    expect(mediaScannedPaths, isNotEmpty);

    // Switch to History & Undo
    await tester.tap(find.text('History').first);
    await tester.pumpAndSettle();
    expect(find.text('Undo Last Batch'), findsOneWidget);
    await tester.runAsync(() => controller.undoLast());
    await tester.pumpAndSettle();
    expect(
      File(p.join(downloadsDir.path, 'march_invoice.pdf')).existsSync(),
      isTrue,
    );

    // 5. Settings: HTTPS enforcement, KeyStore isolation, Reduce Transparency & Light Mode
    await tester.tap(find.text('Rules & AI').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(GlassTextField).first,
      'http://insecure.local/v1',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Cleartext HTTP is disabled on Android. Use https:// instead.'),
      findsOneWidget,
    );

    const demoKey = 'gemini-android-key-xyz';
    await tester.ensureVisible(find.byType(GlassTextField).at(2));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(GlassTextField).at(2), demoKey);
    await tester.ensureVisible(find.text('Save Key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Key'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await controller.persistCurrentConfig();
      expect(await secretStore.readApiKey(AiProvider.gemini), demoKey);
      if (File(controller.rulesFilePath).existsSync()) {
        expect(
          File(controller.rulesFilePath).readAsStringSync(),
          isNot(contains(demoKey)),
        );
      }
    });

    // Scroll all the way back to the top where APPEARANCE sits cleanly below GlassAppBar
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1200));
    await tester.pumpAndSettle();

    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Reduce Transparency'), findsOneWidget);

    final appearanceSwitches = find.byType(GlassSwitch);
    expect(appearanceSwitches, findsNWidgets(3));
    await tester.tap(appearanceSwitches.at(1));
    await tester.pumpAndSettle();
    expect(controller.reduceTransparency, isTrue);
    expect(controller.glassThemeData.dark.quality, GlassQuality.minimal);

    await tester.tap(appearanceSwitches.first);
    await tester.pumpAndSettle();
    expect(controller.isDarkMode, isFalse);
    expect(controller.glassThemeData.brightness, Brightness.light);
  });

  testWidgets('Storage Cleaner tab: isolate scan, Keep-Oldest invariant, irreversible delete dialog & system cache shortcut', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory downloadsDir;
    late Directory supportDir;
    late MobileController controller;

    final deletedNotified = <String>[];
    var openedStorageSettings = false;
    late File junkFile;
    late File dupOld;
    late File dupNew;
    late File waSentVideo;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/tidyflow_sandbox/clean_tab_$suffix');
      downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
      supportDir = Directory('/tmp/tidyflow_sandbox/clean_support_$suffix');
      await downloadsDir.create(recursive: true);
      await supportDir.create(recursive: true);

      final oldTime = DateTime.utc(2026, 12, 18, 10, 0, 0);
      final olderDupTime = DateTime.utc(2026, 12, 10, 10, 0, 0);

      junkFile = File(p.join(downloadsDir.path, 'old_temp.tmp'));
      await junkFile.writeAsBytes(List.filled(2048, 4));
      await junkFile.setLastModified(oldTime);

      dupOld = File(p.join(downloadsDir.path, 'photo_orig.bin'));
      dupNew = File(p.join(downloadsDir.path, 'photo_copy.bin'));
      final payload = List<int>.generate(9000, (i) => (i * 5) % 256);
      await dupOld.writeAsBytes(payload);
      await dupNew.writeAsBytes(payload);
      await dupOld.setLastModified(olderDupTime);
      await dupNew.setLastModified(oldTime);

      waSentVideo = File(
        p.join(
          rootSandbox.path,
          'Android',
          'media',
          'com.whatsapp',
          'WhatsApp',
          'Media',
          'WhatsApp Video',
          'Sent',
          'clip.mp4',
        ),
      );
      await waSentVideo.parent.create(recursive: true);
      await waSentVideo.writeAsBytes(List.filled(4096, 9));
      await waSentVideo.setLastModified(oldTime);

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
          case 'getStorageStats':
            return {
              'totalBytes': 128000000000,
              'availableBytes': 48000000000,
              'usedBytes': 80000000000,
            };
          case 'notifyFilesDeleted':
            final raw = (call.arguments as Map)['paths'] as List;
            deletedNotified.addAll(raw.map((e) => e.toString()));
            return raw.length;
          case 'openSystemStorageSettings':
            openedStorageSettings = true;
            return true;
          default:
            return null;
        }
      });

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(TidyFlowMobileApp(controller: controller));
    await tester.pumpAndSettle();

    // Switch to Clean tab (index 1)
    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();

    expect(find.text('Scan Storage'), findsOneWidget);
    expect(find.text('Junk, Temp & Empty Folders'), findsOneWidget);
    expect(find.text('Duplicate Files (SHA-256)'), findsOneWidget);
    expect(find.text('WhatsApp Media'), findsOneWidget);
    expect(find.text('Review App Caches'), findsOneWidget);

    // Trigger system app cache shortcut
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(openedStorageSettings, isTrue);

    // Scroll back up & run Isolate storage scan
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.cleaner.startScan());
    await tester.pumpAndSettle();

    expect(controller.cleaner.scanResult, isNotNull);
    expect(controller.cleaner.scanResult!.junkItems, hasLength(1));
    expect(controller.cleaner.scanResult!.duplicateGroups, hasLength(1));
    expect(controller.cleaner.scanResult!.whatsappItemCount, 1);

    // Open Junk review sheet -> confirm dialog -> Delete via iOS Progress HUD
    await tester.tap(find.text('Junk, Temp & Empty Folders'));
    await tester.pumpAndSettle();
    expect(find.text('old_temp.tmp'), findsOneWidget);
    await tester.tap(find.textContaining('Delete Selected'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be undone'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Deleting...'), findsOneWidget);
    expect(find.byType(CupertinoActivityIndicator), findsOneWidget);

    for (var i = 0; i < 40 && controller.cleaner.isDeleting; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(controller.cleaner.isDeleting, isFalse);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cleaned'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Cleaned'), findsNothing);
    expect(find.text('old_temp.tmp'), findsNothing);

    expect(junkFile.existsSync(), isFalse);
    expect(deletedNotified, contains(junkFile.path));

    // Open Duplicate Files sheet -> test Keep Oldest invariant
    await tester.tap(find.text('Duplicate Files (SHA-256)'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(GlassSwitch).first);
    await tester.pumpAndSettle();
    expect(controller.cleaner.isSelected(dupNew.path), isTrue);
    expect(controller.cleaner.isSelected(dupOld.path), isFalse);

    // Attempt to select last remaining copy while Protect 1 copy is ON -> blocked!
    await tester.tap(find.text('photo_orig.bin'));
    await tester.pumpAndSettle();
    expect(controller.cleaner.isSelected(dupOld.path), isFalse);
    expect(find.text('At least 1 copy is protected per duplicate group.'), findsOneWidget);
  });

  testWidgets('Organize row three-dot menu: File Details sheet, SHA-256 isolate & safe single-file Delete', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory downloadsDir;
    late Directory supportDir;
    late MobileController controller;
    late File samplePdf;
    late File otherZip;
    final deletedMediaPaths = <String>[];

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/tidyflow_sandbox/details_del_$suffix');
      downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
      supportDir = Directory('/tmp/tidyflow_sandbox/details_sup_$suffix');
      await downloadsDir.create(recursive: true);
      await supportDir.create(recursive: true);

      final oldTime = DateTime.utc(2026, 12, 18, 9, 30, 0);
      samplePdf = File(p.join(downloadsDir.path, 'tax_report_2026.pdf'));
      otherZip = File(p.join(downloadsDir.path, 'archive_bundle.zip'));
      await samplePdf.writeAsString('tax-pdf-bytes');
      await otherZip.writeAsString('zip-bytes');
      await samplePdf.setLastModified(oldTime);
      await otherZip.setLastModified(oldTime);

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
          case 'notifyFilesDeleted':
            final raw = (call.arguments as Map)['paths'] as List;
            deletedMediaPaths.addAll(raw.map((e) => e.toString()));
            return raw.length;
          case 'getStorageStats':
            return {
              'totalBytes': 128000000000,
              'availableBytes': 48000000000,
              'usedBytes': 80000000000,
            };
          default:
            return null;
        }
      });

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(TidyFlowMobileApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.runAsync(() => controller.scan());
    await tester.pumpAndSettle();
    expect(find.text('PROPOSED (2)'), findsOneWidget);

    // Open three-dot menu on first row and check Details + Delete
    final moreButtons = find.byIcon(CupertinoIcons.ellipsis);
    expect(moreButtons, findsNWidgets(2));
    await tester.tap(moreButtons.first);
    await tester.pumpAndSettle();
    expect(find.text('Exclude from batch'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    // Open File Manager Details sheet
    await tester.tap(find.text('Details'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Kind'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);
    expect(find.text('Planned Move'), findsOneWidget);
    expect(find.text('Modified'), findsOneWidget);
    expect(find.text('Changed / Accessed'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('SHA-256 Hash'), findsOneWidget);
    expect(find.text('Copy Path'), findsOneWidget);
    expect(find.text('Delete File'), findsOneWidget);

    // Calculate SHA-256 on background isolate if not precomputed
    if (find.text('Calculate SHA-256').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Calculate SHA-256'));
      await tester.tap(find.text('Calculate SHA-256'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pumpAndSettle();
      expect(find.text('Calculate SHA-256'), findsNothing);
    }

    // Delete File from Details sheet -> Confirmation dialog -> HUD -> closes sheet & removes row
    await tester.tap(find.text('Delete File'));
    await tester.pumpAndSettle();
    expect(find.text('Delete File?'), findsOneWidget);
    expect(find.textContaining('cannot be undone'), findsOneWidget);

    await tester.tap(find.text('Delete').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Deleting...'), findsOneWidget);

    for (var i = 0; i < 30 && find.text('Cleaned').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(controller.currentPlan!.operations, hasLength(1));
    expect(find.text('Cleaned'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    expect(find.text('PROPOSED (1)'), findsOneWidget);
    expect(find.text('Delete File'), findsNothing);
    expect(samplePdf.existsSync() && otherZip.existsSync(), isFalse);
    expect(deletedMediaPaths, isNotEmpty);
  });
}
