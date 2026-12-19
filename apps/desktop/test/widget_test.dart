import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';
import 'package:tidyflow_desktop/controllers/tidyflow_controller.dart';
import 'package:tidyflow_desktop/ui/tidyflow_app.dart';
import 'package:tidyflow_linux/tidyflow_linux.dart';

class _NoopNotifier implements NotifierPort {
  @override
  Future<void> notify(String title, String body) async {}
}

void main() {
  setUpAll(() async {
    await LiquidGlassWidgets.initialize();
  });

  testWidgets('TidyFlow macOS-style desktop UI renders crisply at 1024x680 and 1920x1080', (tester) async {
    tester.view.physicalSize = const Size(1024, 680);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory sandbox;
    late Directory dataDir;
    late Directory configDir;
    late File invoice;
    late File duplicateCopy;
    late TidyFlowController controller;
    late InMemorySecretStore secretStore;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/tidyflow_sandbox/desktop_mac_$suffix');
      dataDir = Directory('/tmp/tidyflow_sandbox/desktop_mac_data_$suffix');
      configDir = Directory('/tmp/tidyflow_sandbox/desktop_mac_cfg_$suffix');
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
        'HOME': '/tmp/tidyflow_sandbox',
        'XDG_CONFIG_HOME': configDir.path,
        'XDG_DATA_HOME': dataDir.path,
      });
      secretStore = InMemorySecretStore();
      controller = TidyFlowController(
        fs: fs,
        notifier: _NoopNotifier(),
        xdgPaths: xdg,
        initialTargetDirectory: sandbox.path,
        secretStore: secretStore,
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

    await tester.pumpWidget(TidyFlowApp(controller: controller));
    await tester.pumpAndSettle();

    // Sidebar 3 tabs + no Watch Mode + no debug double-underline
    expect(find.text('TidyFlow'), findsOneWidget);
    expect(find.text('Organize'), findsOneWidget);
    expect(find.text('History & Undo'), findsOneWidget);
    expect(find.text('Rules & AI'), findsOneWidget);
    expect(find.text('Watch Mode'), findsNothing);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Apply (0)'), findsOneWidget);

    // Verify DefaultTextStyle has no underline fallback
    final scanText = tester.widget<Text>(find.text('Scan'));
    expect(scanText.style?.decoration, TextDecoration.none);

    // Open AI popover
    await tester.tap(find.text('Ollama Ready'));
    await tester.pumpAndSettle();
    expect(find.text('AI Smart Sort'), findsOneWidget);
    expect(find.text('Ollama Ready'), findsWidgets);
    // Close popover by tapping outside on the top-left sidebar barrier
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

    // Toggle Reduce Transparency ON
    final switches = find.byType(GlassSwitch);
    expect(switches, findsNWidgets(3));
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
      final reloaded = TidyFlowController(
        fs: LinuxFileSystemAdapter(),
        notifier: _NoopNotifier(),
        xdgPaths: XdgPaths(environment: {
          'HOME': '/tmp/tidyflow_sandbox',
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
    await tester.enterText(find.byType(GlassTextField).at(2), fakeSecret);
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
}
