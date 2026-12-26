import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_desktop/controllers/desktop_cleaner_controller.dart';
import 'package:ordo_desktop/controllers/ordo_controller.dart';
import 'package:ordo_desktop/ui/ordo_app.dart';
import 'package:ordo_linux/ordo_linux.dart';

class _NoopNotifier implements NotifierPort {
  @override
  Future<void> notify(String title, String body) async {}
}

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  testWidgets('Ordo macOS-style desktop UI renders crisply at 1024x680 and 1920x1080', (tester) async {
    tester.view.physicalSize = const Size(1024, 680);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory sandbox;
    late Directory dataDir;
    late Directory configDir;
    late File invoice;
    late File duplicateCopy;
    late OrdoController controller;
    late InMemorySecretStore secretStore;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/ordo_sandbox/desktop_mac_$suffix');
      dataDir = Directory('/tmp/ordo_sandbox/desktop_mac_data_$suffix');
      configDir = Directory('/tmp/ordo_sandbox/desktop_mac_cfg_$suffix');
      await sandbox.create(recursive: true);
      await dataDir.create(recursive: true);
      await configDir.create(recursive: true);

      invoice = File(p.join(sandbox.path, 'acme_invoice.pdf'));
      duplicateCopy = File(p.join(sandbox.path, 'acme_invoice_copy.pdf'));
      await invoice.writeAsString('same-invoice-payload');
      await duplicateCopy.writeAsString('same-invoice-payload');
      final old = DateTime.now().subtract(const Duration(minutes: 5));
      await invoice.setLastModified(old);
      await duplicateCopy.setLastModified(old);

      final fs = LinuxFileSystemAdapter();
      final xdg = XdgPaths(environment: {
        'HOME': '/tmp/ordo_sandbox',
        'XDG_CONFIG_HOME': configDir.path,
        'XDG_DATA_HOME': dataDir.path,
      });
      secretStore = InMemorySecretStore();
      controller = OrdoController(
        fs: fs,
        notifier: _NoopNotifier(),
        xdgPaths: xdg,
        initialTargetDirectory: sandbox.path,
        secretStore: secretStore,
        cleanerController: DesktopCleanerController(
          homeDirProvider: () => sandbox.path,
          customStatsProvider: (_) async => const LinuxVolumeStats(
            totalBytes: 100 * 1024 * 1024 * 1024,
            usedBytes: 42 * 1024 * 1024 * 1024,
            availableBytes: 58 * 1024 * 1024 * 1024,
          ),
        ),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/api/tags')) {
            return http.Response('{"models":[]}', 200);
          }
          if (request.headers['Authorization'] == 'Bearer invalid-key') {
            return http.Response('Unauthorized', 401);
          }
          return http.Response('{"data":[]}', 200);
        }),
        autoCheckOllama: false,
      );
      await controller.checkOllamaStatus();
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
        if (await dataDir.exists()) await dataDir.delete(recursive: true);
        if (await configDir.exists()) await configDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoApp(controller: controller));
    await tester.pumpAndSettle();

    // Sidebar 4 tabs + no Watch Mode + no debug double-underline
    expect(find.text('Ordo'), findsOneWidget);
    expect(find.text('Organize'), findsWidgets);
    expect(find.text('Clean'), findsWidgets);
    expect(find.text('History & Undo'), findsWidgets);
    expect(find.text('Rules & AI'), findsOneWidget);
    expect(find.text('Watch Mode'), findsNothing);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Apply (0)'), findsOneWidget);
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Pictures'), findsOneWidget);

    // Verify DefaultTextStyle has no underline fallback
    final scanText = tester.widget<Text>(find.text('Scan'));
    expect(scanText.style?.decoration, TextDecoration.none);

    // Open top-right AI pull-down GlassMenu
    await tester.tap(find.text('AI'));
    await tester.pumpAndSettle();
    expect(find.text('AI Smart Sort'), findsOneWidget);
    expect(find.text('Ollama Ready'), findsWidgets);
    expect(find.text('Configure AI Settings'), findsOneWidget);
    // Close menu by tapping outside on the top-left sidebar barrier
    await tester.tapAt(const Offset(50, 50));
    await tester.pumpAndSettle();
    expect(find.text('AI Smart Sort'), findsNothing);

    // Scan & verify single Duplicate pill (no redundant DUPLICATE badge)
    await tester.runAsync(() => controller.scan());
    await tester.pumpAndSettle();

    expect(find.text('PROPOSED OPERATIONS (2)'), findsOneWidget);
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('DUPLICATE'), findsNothing);
    expect(find.text('Apply (2)'), findsOneWidget);

    // Test at 1920x1080 as well
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pumpAndSettle();
    expect(find.text('PROPOSED OPERATIONS (2)'), findsOneWidget);

    // Filter with GlassSegmentedControl
    await tester.tap(find.text('Duplicates (1)').first);
    await tester.pumpAndSettle();
    expect(find.text('PROPOSED OPERATIONS (1)'), findsOneWidget);

    await tester.tap(find.text('All (2)').first);
    await tester.pumpAndSettle();
    expect(find.text('PROPOSED OPERATIONS (2)'), findsOneWidget);

    // Apply confirmation dialog
    await tester.tap(find.text('Apply (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Apply Selected Moves?'), findsOneWidget);

    await tester.runAsync(() => controller.executeSelected());
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(
      File(p.join(sandbox.path, 'Finance', 'acme_invoice.pdf')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(sandbox.path, 'Duplicates', 'acme_invoice_copy.pdf'))
          .existsSync(),
      isTrue,
    );

    // History & Undo tab
    await tester.tap(find.text('History & Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Undo Last Batch'), findsOneWidget);

    await tester.runAsync(() => controller.undoLast());
    await tester.pumpAndSettle();
    expect(invoice.existsSync(), isTrue);

    // Rules & AI tab + Light Mode switch + Reduce Transparency + persistence + Model dropdown
    await tester.tap(find.text('Rules & AI'));
    await tester.pumpAndSettle();

    expect(find.text('Reduce Transparency'), findsOneWidget);
    expect(find.text('Liquid Glass Optics'), findsNothing);

    // Toggle Reduce Transparency ON (scoped to Rules tab inside IndexedStack)
    final rulesScope = find.byKey(const ValueKey('tab_rules'));
    final switches = find.descendant(
      of: rulesScope,
      matching: find.byType(GlassSwitch),
    );
    expect(switches, findsNWidgets(3));
    expect(find.text('Ordo — Smart File & Storage Cleaner'), findsOneWidget);
    await tester.tap(switches.at(1));
    await tester.pumpAndSettle();
    expect(controller.reduceTransparency, isTrue);
    expect(controller.glassThemeData.dark.quality, GlassQuality.minimal);

    // Switch to Light Appearance and verify GlassTheme brightness & Model pull-down menu
    await tester.tap(find.text('Dark Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Light Appearance'), findsOneWidget);
    expect(controller.isDarkMode, isFalse);
    expect(controller.glassThemeData.brightness, Brightness.light);

    // Verify preferences persist across controller re-initialization
    await tester.runAsync(() async {
      final reloaded = OrdoController(
        fs: LinuxFileSystemAdapter(),
        notifier: _NoopNotifier(),
        xdgPaths: XdgPaths(environment: {
          'HOME': '/tmp/ordo_sandbox',
          'XDG_CONFIG_HOME': configDir.path,
          'XDG_DATA_HOME': dataDir.path,
        }),
        secretStore: secretStore,
        initialTargetDirectory: sandbox.path,
        autoCheckOllama: false,
      );
      await reloaded.initialize();
      expect(reloaded.isDarkMode, isFalse);
      expect(reloaded.reduceTransparency, isTrue);
    });

    // Ollama has no API key input; switching to Gemini shows Secure API Key & privacy toggle
    expect(
      find.text('Stored securely in your system keyring — never saved in rules.yaml'),
      findsNothing,
    );
    await tester.tap(find.text('Local (Ollama)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google Gemini'));
    await tester.pumpAndSettle();
    expect(controller.aiProvider, AiProvider.gemini);
    expect(controller.aiModel, 'gemini-3.5-flash-lite');
    expect(
      find.text('Stored securely in your system keyring — never saved in rules.yaml'),
      findsOneWidget,
    );
    expect(find.text('Send text snippets to cloud AI'), findsOneWidget);
    expect(controller.sendFileSnippetsToCloud, isFalse);

    // Store API key via SecretStore and verify rules.yaml never contains it
    const fakeSecret = 'gemini-secret-abc-123';
    final rulesTextFields = find.descendant(
      of: rulesScope,
      matching: find.byType(GlassTextField),
    );
    await tester.enterText(rulesTextFields.at(2), fakeSecret);
    await tester.tap(find.text('Save Key'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await controller.persistCurrentConfig();
      expect(await secretStore.readApiKey(AiProvider.gemini), fakeSecret);
      final rulesYaml = File(controller.rulesFilePath).readAsStringSync();
      expect(rulesYaml, isNot(contains(fakeSecret)));
    });

    // Switch back to Local (Ollama) and open Model dropdown in Light Mode + Reduce Transparency ON
    await tester.tap(find.text('Google Gemini').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Local (Ollama)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('qwen3:1.7b').last);
    await tester.pumpAndSettle();
    expect(find.text('llama3.2:3b'), findsOneWidget);
    await tester.tap(find.text('llama3.2:3b'));
    await tester.pumpAndSettle();
    expect(controller.ollamaModel, 'llama3.2:3b');

    // Toggle Reduce Transparency back OFF and Dark Mode back ON
    await tester.tap(switches.at(1));
    await tester.pumpAndSettle();
    expect(controller.reduceTransparency, isFalse);

    await tester.tap(find.text('Light Appearance'));
    await tester.pumpAndSettle();
    expect(controller.isDarkMode, isTrue);
    expect(controller.glassThemeData.brightness, Brightness.dark);

    await tester.tap(find.text('Add Rule'));
    await tester.pumpAndSettle();
    expect(find.text('Keyword Regex'), findsWidgets);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byIcon(CupertinoIcons.folder_fill), findsWidgets);
  });

  testWidgets(
      'Ordo Desktop Clean tab, Organize Details sheet, single-file Delete, and Glass HUD flow',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory sandbox;
    late Directory dataDir;
    late Directory configDir;
    late File samplePdf;
    late File junkTmp;
    late OrdoController controller;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/ordo_sandbox/desktop_clean_$suffix');
      dataDir = Directory('/tmp/ordo_sandbox/desktop_clean_data_$suffix');
      configDir = Directory('/tmp/ordo_sandbox/desktop_clean_cfg_$suffix');
      await sandbox.create(recursive: true);
      await dataDir.create(recursive: true);
      await configDir.create(recursive: true);

      samplePdf = File(p.join(sandbox.path, 'statement.pdf'));
      await samplePdf.writeAsString('pdf-statement-bytes');
      junkTmp = File(p.join(sandbox.path, 'stale_cache.tmp'));
      await junkTmp.writeAsBytes(List<int>.filled(1024, 7));

      final old = DateTime.now().subtract(const Duration(minutes: 5));
      await samplePdf.setLastModified(old);
      await junkTmp.setLastModified(old);

      final cleaner = DesktopCleanerController(
        homeDirProvider: () => sandbox.path,
        customStatsProvider: (_) async => const LinuxVolumeStats(
          totalBytes: 200 * 1024 * 1024 * 1024,
          usedBytes: 80 * 1024 * 1024 * 1024,
          availableBytes: 120 * 1024 * 1024 * 1024,
        ),
        customScanner: (_, _, _) async => CleanScanResult(
          scannedAt: DateTime.now().toUtc(),
          scanDuration: const Duration(milliseconds: 12),
          breakdown: const StorageBreakdown(
            totalBytes: 1024,
            freeBytes: 0,
            usedBytes: 1024,
            categoryBytes: {
              StorageMediaBucket.documents: 512,
              StorageMediaBucket.other: 512,
            },
          ),
          junkItems: [
            CleanableItem(
              path: junkTmp.path,
              name: 'stale_cache.tmp',
              sizeBytes: 1024,
              modifiedAt: old.toUtc(),
              category: CleanCategory.junkAndTemp,
              reason: 'Temporary/junk .tmp file',
            ),
          ],
          installerItems: [
            CleanableItem(
              path: p.join(sandbox.path, 'app.deb'),
              name: 'app.deb',
              sizeBytes: 2048,
              modifiedAt: old.toUtc(),
              category: CleanCategory.obsoleteInstallers,
              reason: 'Linux installer package (.deb)',
            ),
          ],
        ),
        customExecutor: (items) async {
          for (final i in items) {
            final f = File(i.path);
            if (f.existsSync()) f.deleteSync();
          }
          return CleanExecutionReport(
            deletedCount: items.length,
            failedCount: 0,
            reclaimedBytes: items.fold<int>(0, (s, i) => s + i.sizeBytes),
            deletedPaths: items.map((e) => e.path).toList(),
            errors: const [],
          );
        },
      );

      controller = OrdoController(
        fs: LinuxFileSystemAdapter(),
        notifier: _NoopNotifier(),
        xdgPaths: XdgPaths(environment: {
          'HOME': sandbox.path,
          'XDG_CONFIG_HOME': configDir.path,
          'XDG_DATA_HOME': dataDir.path,
        }),
        initialTargetDirectory: sandbox.path,
        cleanerController: cleaner,
        autoCheckOllama: false,
      );
      await controller.initialize();
      await controller.scan();
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
        if (await dataDir.exists()) await dataDir.delete(recursive: true);
        if (await configDir.exists()) await configDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(OrdoApp(controller: controller));
    await tester.pumpAndSettle();

    // Open Organize row three-dot menu -> Details sheet -> Calculate SHA-256 -> Delete -> Glass HUD
    await tester.tap(find.byIcon(CupertinoIcons.ellipsis).first);
    await tester.pumpAndSettle();
    expect(find.text('Reveal in File Manager'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Details'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kind'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Calculate SHA-256'), findsOneWidget);

    await tester.tap(find.text('Calculate SHA-256'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Calculate SHA-256'), findsNothing);

    await tester.tap(find.text('Delete File'));
    await tester.pumpAndSettle();
    expect(find.text('Delete File?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Deleting...'), findsOneWidget);

    for (var i = 0; i < 30 && find.text('Cleaned').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Cleaned'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(controller.currentPlan!.operations, hasLength(1));

    // Switch to Clean tab -> Scan Storage -> Review Junk -> Delete with HUD
    await tester.tap(find.text('Clean').first);
    await tester.pumpAndSettle();
    expect(find.text('Junk, Temp & Empty Folders'), findsOneWidget);
    expect(find.text('Obsolete Linux Installers'), findsOneWidget);
    expect(find.text('Duplicate Files (SHA-256)'), findsOneWidget);
    expect(find.text('Large Files'), findsOneWidget);
    expect(find.text('User Caches & Trash'), findsOneWidget);
    expect(find.text('500 MB'), findsOneWidget);

    await tester.tap(find.text('Scan Storage'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Junk, Temp & Empty Folders'));
    await tester.pumpAndSettle();
    expect(find.text('stale_cache.tmp'), findsOneWidget);

    await tester.tap(find.textContaining('Delete Selected'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 Selected Item(s)?'), findsOneWidget);

    await tester.tap(find.text('Delete Permanently'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Deleting...'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.text('Cleaned'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(junkTmp.existsSync(), isFalse);
  });
}
