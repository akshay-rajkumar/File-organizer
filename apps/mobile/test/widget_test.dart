import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_mobile/controllers/mobile_controller.dart';
import 'package:ordo_mobile/ui/ordo_mobile_app.dart';

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  testWidgets('Ordo Android All Files Access, Prominent Disclosure, Folder Browser, iOS Liquid Glass & Undo flow', (tester) async {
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
          case 'notifyFilesMoved':
            final moves = (call.arguments as Map)['moves'] as List;
            for (final item in moves.whereType<Map>()) {
              final oldP = item['oldPath']?.toString() ?? '';
              final newP = item['newPath']?.toString() ?? '';
              if (oldP.isNotEmpty) mediaScannedPaths.add(oldP);
              if (newP.isNotEmpty) mediaScannedPaths.add(newP);
            }
            return moves.length;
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

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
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
    expect(find.text('Files'), findsWidgets);
    expect(find.text('Organize'), findsWidgets);
    expect(find.text('Rename'), findsWidgets);
    expect(find.text('Clean'), findsWidgets);
    expect(find.text('Swipe'), findsWidgets);
    expect(find.text('Rules & AI'), findsNothing);

    // Switch to Organize tab via bottom GlassTabBar
    await tester.tap(
      find.descendant(
        of: find.byType(GlassTabBar),
        matching: find.text('Organize'),
      ).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Downloads'), findsWidgets);
    expect(find.text('Preview Changes'), findsOneWidget);

    // Verify compact Organize header alignment, top-right AI glass pill + Settings icon
    final organizeTitleFinder = find
        .descendant(
          of: find.byKey(const ValueKey('tab_organize')),
          matching: find.text('Organize'),
        )
        .first;
    final organizeTitleBox = tester.getTopLeft(organizeTitleFinder);
    final organizeTitleCenter = tester.getCenter(organizeTitleFinder);
    final aiPillFinder = find.text('AI');
    final aiPillBox = tester.getTopLeft(aiPillFinder);
    final aiPillCenter = tester.getCenter(aiPillFinder);
    final settingsBtn = find.descendant(
      of: find.byKey(const ValueKey('tab_organize')),
      matching: find.bySemanticsLabel('Settings'),
    );
    expect(settingsBtn, findsOneWidget);
    final settingsBtnBox = tester.getTopLeft(settingsBtn);
    expect(organizeTitleBox.dy, lessThan(40));
    expect((aiPillCenter.dy - organizeTitleCenter.dy).abs(), lessThan(18));
    expect(settingsBtnBox.dx, greaterThan(aiPillBox.dx));

    await tester.tap(find.text('AI'));
    await tester.pumpAndSettle();
    expect(find.text('AI Smart Sort'), findsOneWidget);
    expect(find.text('AI Auto-Rename'), findsOneWidget);
    expect(find.text('Configure AI Settings'), findsOneWidget);
    await tester.tap(find.text('Configure AI Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Rules & AI'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Rules & AI'), findsNothing);

    // Verify Liquid Glass Archive pull-down menu
    await tester.tap(find.text('Archive Options'));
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
    await tester.ensureVisible(find.text('Browse...'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browse...'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pumpAndSettle();
    expect(find.text('Browse Storage'), findsOneWidget);
    expect(find.text('Select This Folder'), findsOneWidget);
    await tester.tap(find.text('Select This Folder'));
    await tester.pumpAndSettle();

    // 4. Scan Downloads, Apply moves, verify media scan & Undo in Unified History
    await tester.runAsync(() => controller.scan());
    await tester.pumpAndSettle();

    expect(find.text('SUGGESTED CHANGES (2)'), findsOneWidget);
    final proposedBottom =
        tester.getBottomLeft(find.text('SUGGESTED CHANGES (2)')).dy;
    final firstRowTop = tester.getTopLeft(find.text('march_invoice.pdf')).dy;
    expect(firstRowTop - proposedBottom, lessThan(28));
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('Organize 2 Files'), findsOneWidget);

    await tester.tap(find.text('Organize 2 Files'));
    await tester.pumpAndSettle();
    expect(find.text('Organize 2 Selected Files?'), findsOneWidget);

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

    // Open Activity History via top app-bar clock button & Undo
    final historyHeaderBtn = find.descendant(
      of: find.byKey(const ValueKey('tab_organize')),
      matching: find.bySemanticsLabel('History'),
    );
    await tester.tap(historyHeaderBtn);
    await tester.pumpAndSettle();
    expect(find.text('Activity History'), findsOneWidget);
    expect(find.text('Undo'), findsWidgets);
    await tester.runAsync(() => controller.undoLast());
    await tester.pumpAndSettle();
    expect(
      File(p.join(downloadsDir.path, 'march_invoice.pdf')).existsSync(),
      isTrue,
    );
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();

    // 5. Settings: Open via top-right Settings icon, verify HTTPS enforcement, KeyStore isolation, Reduce Transparency & Light Mode
    final organizeSettingsBtn = find.descendant(
      of: find.byKey(const ValueKey('tab_organize')),
      matching: find.bySemanticsLabel('Settings'),
    );
    await tester.tap(organizeSettingsBtn);
    await tester.pumpAndSettle();
    expect(find.text('Rules & AI'), findsWidgets);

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

    // Pop back cleanly via top-left Back button
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Rules & AI'), findsNothing);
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

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        (call) async => null,
      );

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        null,
      );
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    // Switch to Clean tab (index 1)
    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();

    expect(find.text('Scan Storage'), findsOneWidget);
    expect(find.text('QUICK CLEANUP'), findsOneWidget);
    expect(find.text('Junk & Empty Folders'), findsOneWidget);
    expect(find.text('Duplicate Files'), findsOneWidget);
    expect(find.text('App Media'), findsOneWidget);

    // Trigger system app cache shortcut (scroll into view under SYSTEM UTILITIES)
    final cleanScrollable = find.descendant(
      of: find.byKey(const ValueKey('tab_clean')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('App Cache Settings'),
      200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('PHOTOS & MEDIA'), findsOneWidget);
    expect(find.text('FILES & INSTALLERS'), findsOneWidget);
    expect(find.text('SYSTEM UTILITIES'), findsOneWidget);
    expect(find.text('App Cache Settings'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(openedStorageSettings, isTrue);

    // Scroll back up & run Isolate storage scan
    await tester.scrollUntilVisible(
      find.text('Junk & Empty Folders'),
      -200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.cleaner.startScan());
    await tester.pumpAndSettle();

    expect(controller.cleaner.scanResult, isNotNull);
    expect(controller.cleaner.scanResult!.junkItems, hasLength(1));
    expect(controller.cleaner.scanResult!.duplicateGroups, hasLength(1));
    expect(controller.cleaner.scanResult!.whatsappItemCount, 1);

    // Open Junk review sheet -> confirm dialog -> Delete via iOS Progress HUD
    await tester.tap(find.text('Junk & Empty Folders'));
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
    await tester.tap(find.text('Duplicate Files'));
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

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        (call) async => null,
      );

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        null,
      );
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(GlassTabBar),
        matching: find.text('Organize'),
      ).first,
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() => controller.scan());
    await tester.pumpAndSettle();
    expect(find.text('SUGGESTED CHANGES (2)'), findsOneWidget);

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

    expect(find.text('SUGGESTED CHANGES (1)'), findsOneWidget);
    expect(find.text('Delete File'), findsNothing);
    expect(samplePdf.existsSync() && otherZip.existsSync(), isFalse);
    expect(deletedMediaPaths, isNotEmpty);
  });

  testWidgets(
      'Ordo Android v1.1: Smart Screenshots, Redundant Archives, and Visual Folder Space Analyzer',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory supportDir;
    late MobileController controller;
    late File oldScreenshot;
    late File newScreenshot;
    late File exactArchive;
    late File partialArchive;
    late File extractedDoc;
    late File heavyRecentVideo;
    final deletedMediaPaths = <String>[];

    // Valid 1x1 transparent PNG bytes so Image.file decodes cleanly with cacheWidth: 320.
    const tinyPngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_sandbox/v1_1_ui_$suffix');
      supportDir = Directory('/tmp/ordo_sandbox/v1_1_sup_$suffix');
      await Directory(p.join(rootSandbox.path, 'Pictures', 'Screenshots'))
          .create(recursive: true);
      await Directory(p.join(rootSandbox.path, 'Download'))
          .create(recursive: true);
      await supportDir.create(recursive: true);

      final now = DateTime.now().toUtc();
      oldScreenshot = File(
        p.join(rootSandbox.path, 'Pictures', 'Screenshots', 'old_shot.png'),
      );
      await oldScreenshot.writeAsBytes(tinyPngBytes);
      await oldScreenshot.setLastModified(now.subtract(const Duration(days: 45)));

      newScreenshot = File(
        p.join(rootSandbox.path, 'Pictures', 'Screenshots', 'fresh_shot.png'),
      );
      await newScreenshot.writeAsBytes(tinyPngBytes);
      await newScreenshot.setLastModified(now.subtract(const Duration(days: 2)));

      exactArchive = File(p.join(rootSandbox.path, 'Download', 'toolkit.zip'));
      await exactArchive.writeAsBytes(List<int>.filled(1000, 5));
      await exactArchive.setLastModified(now.subtract(const Duration(days: 10)));

      extractedDoc = File(
        p.join(rootSandbox.path, 'Download', 'toolkit', 'manual.txt'),
      );
      extractedDoc.parent.createSync(recursive: true);
      await extractedDoc.writeAsBytes(List<int>.filled(1200, 6));
      await extractedDoc.setLastModified(now.subtract(const Duration(days: 10)));

      partialArchive = File(p.join(rootSandbox.path, 'Download', 'partial.zip'));
      await partialArchive.writeAsBytes(List<int>.filled(2000, 7));
      await partialArchive.setLastModified(now.subtract(const Duration(days: 10)));
      final partialOut = File(
        p.join(rootSandbox.path, 'Download', 'partial', 'small.txt'),
      );
      partialOut.parent.createSync(recursive: true);
      await partialOut.writeAsBytes(List<int>.filled(200, 8));
      await partialOut.setLastModified(now.subtract(const Duration(days: 10)));

      heavyRecentVideo = File(
        p.join(rootSandbox.path, 'Download', 'week_clip.mp4'),
      );
      await heavyRecentVideo.writeAsBytes(
        List<int>.filled(5 * 1024 * 1024 + 1024, 9),
      );
      await heavyRecentVideo.setLastModified(
        now.subtract(const Duration(days: 1)),
      );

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
                'path': p.join(rootSandbox.path, 'Download'),
                'exists': true,
              },
              {
                'id': 'root',
                'name': 'Internal Storage',
                'path': rootSandbox.path,
                'exists': true,
              },
            ];
          case 'getStorageStats':
            return {
              'totalBytes': 128 * 1024 * 1024 * 1024,
              'availableBytes': 70 * 1024 * 1024 * 1024,
              'usedBytes': 58 * 1024 * 1024 * 1024,
            };
          case 'scanMediaFiles':
          case 'notifyFilesDeleted':
            final paths = (call.arguments['paths'] as List).cast<String>();
            deletedMediaPaths.addAll(paths);
            return paths.length;
          default:
            return null;
        }
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        (call) async => null,
      );

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        null,
      );
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    // Switch to Clean tab & trigger scan
    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.cleaner.startScan());
    await tester.pumpAndSettle();

    final cleanScrollable = find.descendant(
      of: find.byKey(const ValueKey('tab_clean')),
      matching: find.byType(Scrollable),
    );

    // 1. Screenshots -> Select > 30 Days -> Delete via HUD
    await tester.scrollUntilVisible(
      find.text('Screenshots'),
      200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Screenshots'), findsOneWidget);
    expect(find.text('1 older than 30d'), findsOneWidget);
    await tester.tap(find.text('Screenshots'));
    await tester.pumpAndSettle();

    final imgs = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(imgs, hasLength(2));
    for (final img in imgs) {
      expect((img.image as ResizeImage).width, controller.cleaner.gridCacheWidth);
    }

    await tester.tap(find.text('Select > 30 Days'));
    await tester.pumpAndSettle();
    expect(controller.cleaner.isSelected(oldScreenshot.path), isTrue);
    expect(controller.cleaner.isSelected(newScreenshot.path), isFalse);

    await tester.tap(find.textContaining('Delete Selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    for (var i = 0; i < 40 && controller.cleaner.isDeleting; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 40 && controller.cleaner.isLoadingCompressible; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(oldScreenshot.existsSync(), isFalse);
    expect(newScreenshot.existsSync(), isTrue);

    // Close Screenshots sheet
    await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
    await tester.pumpAndSettle();

    // 2. Extracted Archives -> Select Exact Matches -> Delete exact archive safely
    await tester.scrollUntilVisible(
      find.text('Extracted Archives'),
      200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extracted Archives'));
    await tester.pumpAndSettle();
    expect(find.text('Partial match · verify folder'), findsOneWidget);

    await tester.tap(find.text('Select Exact Matches'));
    await tester.pumpAndSettle();
    expect(controller.cleaner.isSelected(exactArchive.path), isTrue);
    expect(controller.cleaner.isSelected(partialArchive.path), isFalse);

    await tester.tap(find.textContaining('Delete Selected Archives'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('extracted folders will remain untouched'),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    for (var i = 0; i < 40 && controller.cleaner.isDeleting; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 40 && controller.cleaner.isLoadingCompressible; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(exactArchive.existsSync(), isFalse);
    expect(extractedDoc.existsSync(), isTrue); // Extracted folder untouched!

    await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
    await tester.pumpAndSettle();

    // 3. Visual Folder Space Analyzer -> Breadcrumb drilldown -> Recent (7d) -> Light Mode + Reduce Transparency
    await tester.drag(cleanScrollable, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Storage Breakdown'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0;
        i < 40 && controller.cleaner.folderSpaceResult == null;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Folder Space'), findsOneWidget);
    expect(find.text('Download'), findsWidgets);

    // Switch to Recent (7d) view & verify heavyRecentVideo
    await tester.tap(find.text('Recent (7d)'));
    await tester.pumpAndSettle();
    expect(find.text('Added in Last 7 Days'), findsOneWidget);
    expect(find.text('week_clip.mp4'), findsOneWidget);

    // Toggle Light Mode + Reduce Transparency to confirm contrast parity without errors
    controller.setDarkMode(false);
    controller.setReduceTransparency(true);
    await tester.pumpAndSettle();
    expect(controller.isDarkMode, isFalse);
    expect(controller.reduceTransparency, isTrue);

    expect(deletedMediaPaths, contains(oldScreenshot.path));
    expect(deletedMediaPaths, contains(exactArchive.path));
  });

  testWidgets(
      'Unified Smart Media Grid: multi-app media, Large Files grid toggle, side ... Open With/Delete & Lightbox',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory supportDir;
    late MobileController controller;
    late File waImg;
    late File waVid;
    late File waDoc;
    late File tgImg;
    late File largeImg;
    late File thumbPng;
    final openedPaths = <String>[];
    final deletedMediaPaths = <String>[];

    const tinyPngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_sandbox/unified_media_$suffix');
      supportDir = Directory('/tmp/ordo_sandbox/unified_sup_$suffix');
      await Directory(
        p.join(rootSandbox.path, 'WhatsApp', 'Media', 'WhatsApp Images'),
      ).create(recursive: true);
      await Directory(
        p.join(rootSandbox.path, 'WhatsApp', 'Media', 'WhatsApp Video'),
      ).create(recursive: true);
      await Directory(
        p.join(rootSandbox.path, 'WhatsApp', 'Media', 'WhatsApp Documents'),
      ).create(recursive: true);
      await Directory(
        p.join(rootSandbox.path, 'Pictures', 'Telegram'),
      ).create(recursive: true);
      await Directory(
        p.join(rootSandbox.path, 'Download'),
      ).create(recursive: true);
      await supportDir.create(recursive: true);

      thumbPng = File(p.join(supportDir.path, 'mock_vthumb.png'));
      await thumbPng.writeAsBytes(tinyPngBytes);

      final oldTime = DateTime.now().toUtc().subtract(const Duration(days: 5));
      waImg = File(
        p.join(
          rootSandbox.path,
          'WhatsApp',
          'Media',
          'WhatsApp Images',
          'wa_photo.png',
        ),
      );
      await waImg.writeAsBytes(tinyPngBytes);
      await waImg.setLastModified(oldTime);

      waVid = File(
        p.join(
          rootSandbox.path,
          'WhatsApp',
          'Media',
          'WhatsApp Video',
          'wa_clip.mp4',
        ),
      );
      await waVid.writeAsBytes(List<int>.filled(4096, 11));
      await waVid.setLastModified(oldTime);

      waDoc = File(
        p.join(
          rootSandbox.path,
          'WhatsApp',
          'Media',
          'WhatsApp Documents',
          'invoice_march.pdf',
        ),
      );
      await waDoc.writeAsBytes(List<int>.filled(2048, 12));
      await waDoc.setLastModified(oldTime);

      tgImg = File(
        p.join(rootSandbox.path, 'Pictures', 'Telegram', 'tg_meme.png'),
      );
      await tgImg.writeAsBytes(tinyPngBytes);
      await tgImg.setLastModified(oldTime);

      // Large image >= 25 MB (smallest threshold option) so Large Files has a visual media item
      final largeBytes = List<int>.filled(25 * 1024 * 1024 + 512, 0)
        ..setAll(0, tinyPngBytes);
      largeImg = File(p.join(rootSandbox.path, 'Download', 'huge_poster.png'));
      await largeImg.writeAsBytes(largeBytes);
      await largeImg.setLastModified(oldTime);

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
                'path': p.join(rootSandbox.path, 'Download'),
                'exists': true,
              },
              {
                'id': 'root',
                'name': 'Internal Storage',
                'path': rootSandbox.path,
                'exists': true,
              },
            ];
          case 'getStorageStats':
            return {
              'totalBytes': 128 * 1024 * 1024 * 1024,
              'availableBytes': 70 * 1024 * 1024 * 1024,
              'usedBytes': 58 * 1024 * 1024 * 1024,
            };
          case 'openFileWith':
            final args = Map<String, dynamic>.from(call.arguments as Map);
            openedPaths.add(args['path'] as String);
            return true;
          case 'getVideoThumbnail':
            return {
              'thumbPath': thumbPng.path,
              'durationMs': 14000,
            };
          case 'scanMediaFiles':
          case 'notifyFilesDeleted':
            final paths = (call.arguments['paths'] as List).cast<String>();
            deletedMediaPaths.addAll(paths);
            return paths.length;
          default:
            return null;
        }
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        (call) async => null,
      );

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        null,
      );
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.cleaner.startScan());
    await tester.pumpAndSettle();

    // 1. Open App Media -> verify multi-app selector pills + video duration badge + docs Open With
    await tester.tap(find.text('App Media'));
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp (3)'), findsOneWidget);
    expect(find.text('Telegram (1)'), findsOneWidget);
    expect(find.textContaining('WhatsApp · 3 files'), findsOneWidget);

    // Verify switching app pills updates the header subtitle dynamically
    await tester.tap(find.text('Telegram (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Telegram · 1 file'), findsOneWidget);

    await tester.tap(find.text('WhatsApp (3)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('WhatsApp · 3 files'), findsOneWidget);

    // Switch to Documents bucket & invoke side ... menu -> Open With
    await tester.ensureVisible(find.text('Documents (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Documents (1)'));
    await tester.pumpAndSettle();
    expect(find.text('invoice_march.pdf'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.ellipsis).first);
    await tester.pumpAndSettle();
    expect(find.text('Open With'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    await tester.tap(find.text('Open With'));
    await tester.pumpAndSettle();
    expect(openedPaths, contains(waDoc.path));

    // Close App Media sheet
    await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
    await tester.pumpAndSettle();

    // 2. Open Large Files -> switch threshold to 25 MB -> toggle Grid view -> Lightbox Open With + Delete
    await tester.tap(find.text('Large Files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25 MB'));
    await tester.pumpAndSettle();
    expect(find.text('huge_poster.png'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.square_grid_2x2_fill));
    await tester.pumpAndSettle();
    expect(find.byType(SliverGrid), findsOneWidget);

    // Tap visual thumbnail in grid -> opens UnifiedMediaPreviewLightbox
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('Open With'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Open With'));
    await tester.pumpAndSettle();
    expect(openedPaths, contains(largeImg.path));

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete File?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    for (var i = 0; i < 40 && controller.cleaner.isDeleting; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 40 && controller.cleaner.isLoadingCompressible; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(largeImg.existsSync(), isFalse);
    expect(deletedMediaPaths, contains(largeImg.path));
  });

  testWidgets(
      'Ordo Android v1.2: Similar & Blurry Photo Finder + On-Device Image & Video Compressor',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory supportDir;
    late MobileController controller;
    late File camSharp;
    late File camBlurry;
    late File waCopy;
    late File heavyVideo;
    late File heavyPhoto;
    late File thumbPng;
    final deletedMediaPaths = <String>[];
    final compressedRequests = <Map<String, dynamic>>[];

    const tinyPngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_sandbox/v1_2_ui_$suffix');
      supportDir = Directory('/tmp/ordo_sandbox/v1_2_sup_$suffix');
      await Directory(p.join(rootSandbox.path, 'DCIM', 'Camera'))
          .create(recursive: true);
      await Directory(
        p.join(rootSandbox.path, 'WhatsApp', 'Media', 'WhatsApp Images'),
      ).create(recursive: true);
      await Directory(p.join(rootSandbox.path, 'Movies')).create(recursive: true);
      await supportDir.create(recursive: true);

      thumbPng = File(p.join(supportDir.path, 'vthumb.png'));
      await thumbPng.writeAsBytes(tinyPngBytes);

      final oldTime = DateTime.now().toUtc().subtract(const Duration(days: 3));
      camSharp = File(p.join(rootSandbox.path, 'DCIM', 'Camera', 'PXL_sharp.jpg'));
      await camSharp.writeAsBytes(List<int>.filled(4000, 1));
      await camSharp.setLastModified(oldTime);

      camBlurry = File(p.join(rootSandbox.path, 'DCIM', 'Camera', 'PXL_blur.jpg'));
      await camBlurry.writeAsBytes(List<int>.filled(3500, 2));
      await camBlurry.setLastModified(oldTime.add(const Duration(seconds: 2)));

      waCopy = File(
        p.join(rootSandbox.path, 'WhatsApp', 'Media', 'WhatsApp Images', 'IMG_wa.jpg'),
      );
      await waCopy.writeAsBytes(List<int>.filled(900, 3));
      await waCopy.setLastModified(oldTime.add(const Duration(minutes: 2)));

      heavyPhoto = File(
        p.join(rootSandbox.path, 'DCIM', 'Camera', 'PXL_heavy.jpg'),
      );
      await heavyPhoto.writeAsBytes(
        List<int>.filled(2 * 1024 * 1024 + 512, 4),
      );
      await heavyPhoto.setLastModified(oldTime);

      heavyVideo = File(p.join(rootSandbox.path, 'Movies', 'vacation_clip.mp4'));
      await heavyVideo.writeAsBytes(
        List<int>.filled(15 * 1024 * 1024 + 1024, 5),
      );
      await heavyVideo.setLastModified(oldTime);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
              (call) async {
        switch (call.method) {
          case 'hasAllFilesAccess':
            return true;
          case 'getStandardDirectories':
            return [
              {
                'id': 'root',
                'name': 'Internal Storage',
                'path': rootSandbox.path,
                'exists': true,
              },
            ];
          case 'getStorageStats':
            return {
              'totalBytes': 128 * 1024 * 1024 * 1024,
              'availableBytes': 70 * 1024 * 1024 * 1024,
              'usedBytes': 58 * 1024 * 1024 * 1024,
            };
          case 'getVideoThumbnail':
            return {'thumbPath': thumbPng.path, 'durationMs': 18000};
          case 'analyzePhotosBatch':
            final paths = (call.arguments['paths'] as List).cast<String>();
            final out = <Map<String, dynamic>>[];
            for (final path in paths) {
              if (path == camSharp.path) {
                out.add({
                  'path': path,
                  'name': 'PXL_sharp.jpg',
                  'sizeBytes': 4000,
                  'modifiedAt': oldTime.toIso8601String(),
                  'width': 4000,
                  'height': 3000,
                  'dHash64Hex': '1122334455667788',
                  'sharpnessScore': 180.0,
                  'edgeDensity': 0.30,
                  'parentFolder': p.dirname(path),
                });
              } else if (path == camBlurry.path) {
                out.add({
                  'path': path,
                  'name': 'PXL_blur.jpg',
                  'sizeBytes': 3500,
                  'modifiedAt': oldTime.add(const Duration(seconds: 2)).toIso8601String(),
                  'width': 4000,
                  'height': 3000,
                  'dHash64Hex': '1122334455667789',
                  'sharpnessScore': 25.0,
                  'edgeDensity': 0.25,
                  'parentFolder': p.dirname(path),
                });
              } else if (path == waCopy.path) {
                out.add({
                  'path': path,
                  'name': 'IMG_wa.jpg',
                  'sizeBytes': 900,
                  'modifiedAt': oldTime.add(const Duration(minutes: 2)).toIso8601String(),
                  'width': 1280,
                  'height': 960,
                  'dHash64Hex': '112233445566778a',
                  'sharpnessScore': 150.0,
                  'edgeDensity': 0.25,
                  'parentFolder': p.dirname(path),
                });
              } else {
                out.add({
                  'path': path,
                  'name': p.basename(path),
                  'sizeBytes': 2 * 1024 * 1024 + 512,
                  'modifiedAt': oldTime.toIso8601String(),
                  'width': 4000,
                  'height': 3000,
                  'dHash64Hex': 'ff00ff00ff00ff00',
                  'sharpnessScore': 72.0,
                  'edgeDensity': 0.25,
                  'parentFolder': p.dirname(path),
                });
              }
            }
            return out;
          case 'compressVideo':
            final args = Map<String, dynamic>.from(call.arguments as Map);
            compressedRequests.add({'kind': 'video', ...args});
            return {
              'sourcePath': args['sourcePath'],
              'outputPath': '/tmp/vacation_clip_compressed.mp4',
              'originalBytes': 15 * 1024 * 1024 + 1024,
              'compressedBytes': 5 * 1024 * 1024,
              'savedBytes': 10 * 1024 * 1024 + 1024,
              'savingsPercent': 66.7,
              'skippedAlreadyOptimal': false,
              'error': null,
            };
          case 'compressImage':
            final args = Map<String, dynamic>.from(call.arguments as Map);
            compressedRequests.add({'kind': 'image', ...args});
            return {
              'sourcePath': args['sourcePath'],
              'outputPath': '/tmp/PXL_heavy_compressed.jpg',
              'originalBytes': 2 * 1024 * 1024 + 512,
              'compressedBytes': 600 * 1024,
              'savedBytes': 1500 * 1024,
              'savingsPercent': 70.0,
              'skippedAlreadyOptimal': false,
              'error': null,
            };
          case 'notifyFilesDeleted':
            final paths = (call.arguments['paths'] as List).cast<String>();
            deletedMediaPaths.addAll(paths);
            return paths.length;
          default:
            return null;
        }
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        (call) async => null,
      );

      controller = MobileController(
        storagePaths: AndroidStoragePaths(rootDir: supportDir.path),
        secretStore: InMemorySecretStore(),
      );
      await controller.initialize();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.ordo.android/media_progress'),
        null,
      );
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();

    final cleanScrollable = find.descendant(
      of: find.byKey(const ValueKey('tab_clean')),
      matching: find.byType(Scrollable),
    );

    // 1. Similar & Blurry Photos: cluster ★ Best badge, Keep Best, Select Rest -> Delete, Blurry sensitivity pills
    await tester.scrollUntilVisible(
      find.text('App Cache Settings'),
      200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Similar & Blurry Photos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    for (var i = 0;
        i < 40 &&
            (controller.cleaner.isAnalyzingPhotos ||
                controller.cleaner.photoQualityResult == null);
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(controller.cleaner.errorMessage, isNull);
    expect(controller.cleaner.photoQualityResult, isNotNull);

    expect(find.text('Similar (1)'), findsOneWidget);
    expect(find.text('Blurry (1)'), findsOneWidget);
    expect(find.text('★ Best'), findsOneWidget);

    await tester.tap(find.text('Keep Best, Select Rest'));
    await tester.pumpAndSettle();
    expect(controller.cleaner.isSelected(camSharp.path), isFalse);
    expect(controller.cleaner.isSelected(camBlurry.path), isTrue);
    expect(controller.cleaner.isSelected(waCopy.path), isTrue);

    // Switch to Blurry tab & test instant sensitivity filtering (Balanced -> Sensitive)
    await tester.tap(find.text('Blurry (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sensitive'));
    await tester.pumpAndSettle();
    expect(find.text('Blurry (2)'), findsOneWidget);

    // Switch back to Similar & delete the selected non-best photos
    await tester.tap(find.text('Similar (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Delete Selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    for (var i = 0; i < 40 && controller.cleaner.isDeleting; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 40 && controller.cleaner.isLoadingCompressible; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(camSharp.existsSync(), isTrue);
    expect(camBlurry.existsSync(), isFalse);
    expect(waCopy.existsSync(), isFalse);
    expect(deletedMediaPaths, containsAll([camBlurry.path, waCopy.path]));

    // Close Similar & Blurry Photos sheet
    await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
    await tester.pumpAndSettle();

    // 2. Compress Media: pick Heavy Video -> Replace Original amber warning -> Compress via HUD
    await tester.scrollUntilVisible(
      find.text('App Cache Settings'),
      200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compress Media'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    for (var i = 0;
        i < 40 &&
            (controller.cleaner.isLoadingCompressible ||
                controller.cleaner.compressibleVideos.isEmpty);
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Heavy Videos (1)'), findsOneWidget);
    expect(find.text('Heavy Photos (1)'), findsOneWidget);
    expect(find.text('vacation_clip.mp4'), findsOneWidget);

    await tester.tap(find.text('vacation_clip.mp4'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Configure Compression'));
    await tester.pumpAndSettle();

    expect(find.text('Compression Options'), findsOneWidget);
    await tester.tap(find.text('Replace Original'));
    await tester.pumpAndSettle();
    expect(
      find.text('Original file will be overwritten after verifying smaller output'),
      findsOneWidget,
    );

    await tester.tap(find.text('Save as Copy'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Compress (1 item'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    for (var i = 0; i < 40 && controller.cleaner.isCompressing; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 40 && controller.cleaner.isLoadingCompressible; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(compressedRequests, hasLength(1));
    expect(compressedRequests.single['kind'], 'video');
    expect(compressedRequests.single['saveMode'], 'saveCopy');
  });

  testWidgets(
      'Ordo Android Swipe Clean: album/month picker, Tinder gesture physics, rewind, trash queue & confirmed delete',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory supportDir;
    late MobileController controller;
    late File cam1;
    late File cam2;
    late File cam3;
    final deletedMediaPaths = <String>[];

    const tinyPngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_sandbox/swipe_ui_$suffix');
      supportDir = Directory('/tmp/ordo_sandbox/swipe_sup_$suffix');
      await Directory(p.join(rootSandbox.path, 'DCIM', 'Camera'))
          .create(recursive: true);
      await supportDir.create(recursive: true);

      final t0 = DateTime.utc(2026, 12, 20, 12, 0, 0);
      cam1 = File(p.join(rootSandbox.path, 'DCIM', 'Camera', 'cam_newest.png'));
      cam2 = File(p.join(rootSandbox.path, 'DCIM', 'Camera', 'cam_middle.png'));
      cam3 = File(p.join(rootSandbox.path, 'DCIM', 'Camera', 'cam_oldest.png'));
      await cam1.writeAsBytes(tinyPngBytes);
      await cam2.writeAsBytes(tinyPngBytes);
      await cam3.writeAsBytes(tinyPngBytes);
      await cam1.setLastModified(t0.add(const Duration(hours: 2)));
      await cam2.setLastModified(t0.add(const Duration(hours: 1)));
      await cam3.setLastModified(t0);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
              (call) async {
        switch (call.method) {
          case 'hasAllFilesAccess':
            return true;
          case 'getStandardDirectories':
            return [
              {
                'id': 'root',
                'name': 'Internal Storage',
                'path': rootSandbox.path,
                'exists': true,
              },
            ];
          case 'getStorageStats':
            return {
              'totalBytes': 128 * 1024 * 1024 * 1024,
              'availableBytes': 70 * 1024 * 1024 * 1024,
              'usedBytes': 58 * 1024 * 1024 * 1024,
            };
          case 'notifyFilesDeleted':
            final paths = (call.arguments['paths'] as List).cast<String>();
            deletedMediaPaths.addAll(paths);
            return paths.length;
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

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    // Swipe scanner must stay lazy (zero scan on startup before visiting Swipe tab)
    expect(controller.cleaner.swipeScanResult, isNull);

    // Verify Clean tab was decluttered (redundant Swipe Clean Photos row removed)
    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();

    final cleanScrollable = find.descendant(
      of: find.byKey(const ValueKey('tab_clean')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('App Cache Settings'),
      200,
      scrollable: cleanScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Swipe Clean Photos'), findsNothing);

    // Switch to the bottom Swipe tab (lazy scan initializes on first visit)
    final swipeTabBarItem = find.descendant(
      of: find.byType(GlassTabBar),
      matching: find.text('Swipe'),
    );
    await tester.tap(swipeTabBarItem.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    for (var i = 0;
        i < 40 &&
            (controller.cleaner.isScanningSwipe ||
                controller.cleaner.swipeScanResult == null);
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('By Month'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);

    // Check By Month view too
    await tester.tap(find.text('By Month'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();

    // Launch Camera swipe deck
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3'), findsOneWidget);

    // 1. Swipe Right via drag past threshold (KEEP cam_newest.png)
    await tester.drag(find.byKey(ValueKey(cam1.path)), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 of 3'), findsOneWidget);

    // 2. Tap Trash action button (stages cam_middle.png in Trash Queue)
    await tester.tap(find.bySemanticsLabel('Trash photo'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3'), findsOneWidget);
    expect(cam2.existsSync(), isTrue); // Never permanently deleted on swipe!

    // 3. Tap Rewind -> restores cam_middle.png back to deck
    await tester.tap(find.bySemanticsLabel('Rewind'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 3'), findsOneWidget);

    // 4. Swipe Left via drag for cam_middle.png, then Trash cam_oldest.png via button
    await tester.drag(find.byKey(ValueKey(cam2.path)), const Offset(-180, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Trash photo'));
    await tester.pumpAndSettle();

    expect(find.text('All Caught Up!'), findsOneWidget);
    expect(find.textContaining('Kept 1 · Queued 2'), findsOneWidget);

    // 5. Open Review & Delete Trash Sheet -> Restore cam_middle -> Delete cam_oldest safely
    await tester.tap(find.textContaining('Review & Delete 2 Photos'));
    await tester.pumpAndSettle();
    expect(find.text('Review Trash Queue'), findsOneWidget);

    // Uncheck first tile in Trash grid to restore it cleanly
    final firstTileCheck = find.byIcon(CupertinoIcons.check_mark).first;
    await tester.tap(firstTileCheck);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Delete Selected (1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be undone'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    for (var i = 0; i < 40 && controller.cleaner.isDeleting; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    // Verify cam_oldest deleted, cam_newest kept, cam_middle restored & intact
    expect(cam1.existsSync(), isTrue);
    expect(cam2.existsSync(), isTrue);
    expect(cam3.existsSync(), isFalse);
    expect(deletedMediaPaths, [cam3.path]);
  });

  testWidgets('Android 10 (API 29) low-RAM adaptive tuning, Grant Storage Access CTA & tablet layout', (tester) async {
    tester.view.physicalSize = const Size(720, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory supportDir;
    late MobileController controller;
    var granted = false;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_api29_$suffix');
      supportDir = Directory('/tmp/ordo_api29_sup_$suffix');
      final downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
      await downloadsDir.create(recursive: true);
      await supportDir.create(recursive: true);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
              (call) async {
        switch (call.method) {
          case 'getDevicePerformanceProfile':
            return {
              'sdkInt': 29,
              'totalRamMb': 3072,
              'isLowRamDevice': false,
              'supportsVulkan11': false,
              'tier': 'low',
            };
          case 'hasAllFilesAccess':
            return granted;
          case 'requestAllFilesAccess':
            granted = true;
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

    expect(controller.isLegacyStoragePlatform, isTrue);
    expect(controller.reduceTransparency, isTrue);
    expect(PaintingBinding.instance.imageCache.maximumSize, 80);
    expect(controller.cleaner.gridCacheWidth, 220);
    expect(controller.cleaner.photoBatchSize, 20);
    expect(controller.cleaner.swipeImageMaxDimension, 1080);

    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Grant Storage Access'), findsOneWidget);

    await tester.tap(find.text('Grant Storage Access'));
    await tester.pump();
    await tester.runAsync(() => controller.handleAppResumed());
    await tester.pumpAndSettle();

    expect(find.text('Files'), findsWidgets);
    expect(find.text('Organize'), findsWidgets);
    // Simulate OS memory pressure trim cleanly
    controller.handleMemoryPressure();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  testWidgets('Rapid consecutive Swipe Clean flings, pointer-cancel recovery & pre-apply permission gate', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory rootSandbox;
    late Directory downloadsDir;
    late Directory camDir;
    late Directory supportDir;
    late MobileController controller;
    final movedSyncCalls = <List<dynamic>>[];
    var accessGranted = true;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      rootSandbox = Directory('/tmp/ordo_rapid_$suffix');
      downloadsDir = Directory(p.join(rootSandbox.path, 'Download'));
      camDir = Directory(p.join(rootSandbox.path, 'DCIM', 'Camera'));
      supportDir = Directory('/tmp/ordo_rapid_sup_$suffix');
      await downloadsDir.create(recursive: true);
      await camDir.create(recursive: true);
      await supportDir.create(recursive: true);

      final baseTime = DateTime.utc(2026, 12, 18, 12, 0);
      final samplePdf = File(p.join(downloadsDir.path, 'contract_2026.pdf'));
      await samplePdf.writeAsString('contract-bytes');
      await samplePdf.setLastModified(baseTime);

      for (var i = 1; i <= 4; i++) {
        final f = File(p.join(camDir.path, 'IMG_rapid_$i.png'));
        await f.writeAsBytes(
          const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
        );
        await f.setLastModified(baseTime.add(Duration(minutes: i)));
      }

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel,
              (call) async {
        switch (call.method) {
          case 'hasAllFilesAccess':
            return accessGranted;
          case 'getStandardDirectories':
            return [
              {'id': 'downloads', 'name': 'Downloads', 'path': downloadsDir.path, 'exists': true},
              {'id': 'root', 'name': 'Root', 'path': rootSandbox.path, 'exists': true},
            ];
          case 'notifyFilesMoved':
            movedSyncCalls.add((call.arguments as Map)['moves'] as List);
            return movedSyncCalls.last.length;
          case 'setSwipeGestureExclusionRects':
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
      await controller.scan();
    });

    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidStorageBridge.defaultChannel, null);
      await tester.runAsync(() async {
        if (await rootSandbox.exists()) await rootSandbox.delete(recursive: true);
        if (await supportDir.exists()) await supportDir.delete(recursive: true);
      });
    });

    // 1. Pre-apply permission gate: if access is revoked in Settings, executeSelected pauses cleanly
    accessGranted = false;
    final blockedBatch = await tester.runAsync(() => controller.executeSelected());
    expect(blockedBatch, isNull);
    expect(controller.hasAllFilesAccess, isFalse);

    // Restore permission -> executeSelected moves & calls notifyFilesMoved
    accessGranted = true;
    await tester.runAsync(() => controller.handleAppResumed());
    final executedBatch = await tester.runAsync(() => controller.executeSelected());
    expect(executedBatch?.successCount, 1);
    expect(movedSyncCalls, hasLength(1));

    // 2. Rapid consecutive Swipe Clean flings + pointer cancel recovery
    await tester.pumpWidget(OrdoMobileApp(controller: controller));
    await tester.pumpAndSettle();

    final swipeTabBarItem = find.descendant(
      of: find.byType(GlassTabBar),
      matching: find.text('Swipe'),
    );
    await tester.tap(swipeTabBarItem.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    for (var i = 0; i < 40 &&
        (controller.cleaner.isScanningSwipe ||
            controller.cleaner.swipeScanResult == null); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();

    expect(find.text('1 of 4'), findsOneWidget);

    // Simulated interrupted touch (PointerDown -> small move -> PointerCancel) must not freeze deck
    final center = tester.getCenter(
      find.byKey(ValueKey(p.join(camDir.path, 'IMG_rapid_4.png'))),
    );
    final g = await tester.startGesture(center);
    await g.moveBy(const Offset(24, 0));
    await tester.pump();
    await g.cancel();
    await tester.pumpAndSettle();
    expect(find.text('1 of 4'), findsOneWidget);

    // Three rapid consecutive flings without waiting for exit animations to complete
    await tester.fling(find.byKey(ValueKey(p.join(camDir.path, 'IMG_rapid_4.png'))), const Offset(180, 0), 900);
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('2 of 4'), findsOneWidget);

    await tester.fling(find.byKey(ValueKey(p.join(camDir.path, 'IMG_rapid_3.png'))), const Offset(-180, 0), 900);
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('3 of 4'), findsOneWidget);

    await tester.fling(find.byKey(ValueKey(p.join(camDir.path, 'IMG_rapid_2.png'))), const Offset(180, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('4 of 4'), findsOneWidget);
  });
}
