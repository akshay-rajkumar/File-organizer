import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'controllers/tidyflow_controller.dart';
import 'services/tray_service.dart';
import 'ui/tidyflow_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = TidyFlowController();
  await controller.initialize();

  late final TrayService trayService;
  trayService = TrayService(
    onToggleWatch: () async {
      await controller.toggleWatchMode();
      await trayService.updateMenu(isWatching: controller.isWatching);
    },
    onQuit: () async {
      await controller.stopWatchMode();
      await trayService.dispose();
      exit(0);
    },
  );
  await trayService.init(isWatching: controller.isWatching);

  runApp(TidyFlowApp(controller: controller));
}
