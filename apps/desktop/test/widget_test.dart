import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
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
  testWidgets('TidyFlow desktop 4-tab workflow: Organize, Watch Mode, History & Undo, Rules & AI', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory sandbox;
    late Directory dataDir;
    late Directory configDir;
    late File invoice;
    late TidyFlowController controller;

    await tester.runAsync(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/tidyflow_sandbox/desktop_ui_$suffix');
      dataDir = Directory('/tmp/tidyflow_sandbox/desktop_data_$suffix');
      configDir = Directory('/tmp/tidyflow_sandbox/desktop_cfg_$suffix');
      await sandbox.create(recursive: true);
      await dataDir.create(recursive: true);
      await configDir.create(recursive: true);

      invoice = File(p.join(sandbox.path, 'acme_invoice.pdf'));
      await invoice.writeAsString('invoice data');
      await invoice.setLastModified(
        DateTime.now().subtract(const Duration(minutes: 5)),
      );

      final fs = LinuxFileSystemAdapter();
      final xdg = XdgPaths(environment: {
        'HOME': '/tmp/tidyflow_sandbox',
        'XDG_CONFIG_HOME': configDir.path,
        'XDG_DATA_HOME': dataDir.path,
      });
      controller = TidyFlowController(
        fs: fs,
        notifier: _NoopNotifier(),
        xdgPaths: xdg,
        initialTargetDirectory: sandbox.path,
        httpClient: MockClient((_) async => http.Response('{"models":[]}', 200)),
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

    // Organize tab
    expect(find.text('Scan / Preview (Dry Run)'), findsOneWidget);
    expect(find.text('Ollama: Online'), findsOneWidget);

    await tester.runAsync(() => controller.scan());
    await tester.pumpAndSettle();

    expect(find.text('acme_invoice.pdf'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Apply Selected Moves (1)'), findsOneWidget);

    await tester.runAsync(() => controller.executeSelected());
    await tester.pumpAndSettle();

    expect(
      File(p.join(sandbox.path, 'Finance', 'acme_invoice.pdf')).existsSync(),
      isTrue,
    );

    // Watch Mode tab
    await tester.tap(find.text('Watch Mode'));
    await tester.pumpAndSettle();
    expect(find.text('Start Watcher'), findsOneWidget);

    // History & Undo tab
    await tester.tap(find.text('History & Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Undo Last Batch'), findsOneWidget);

    await tester.runAsync(() => controller.undoLast());
    await tester.pumpAndSettle();

    expect(invoice.existsSync(), isTrue);
    expect(
      Directory(p.join(sandbox.path, 'Finance')).existsSync(),
      isFalse,
    );

    // Rules & AI tab
    await tester.tap(find.text('Rules & AI'));
    await tester.pumpAndSettle();
    expect(find.text('Extension Category Mappings'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Keyword Regex Rules (Tier 1)'),
      300,
      scrollable: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ).last,
    );
    expect(find.text('Keyword Regex Rules (Tier 1)'), findsOneWidget);
  });
}
