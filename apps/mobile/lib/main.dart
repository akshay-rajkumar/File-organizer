import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ordo_android/ordo_android.dart';

import 'controllers/mobile_controller.dart';
import 'ui/ordo_mobile_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
  final (_, storagePaths) = await (
    LiquidGlassWidgets.initialize(),
    AndroidStoragePaths.resolve(),
  ).wait;
  final controller = MobileController(storagePaths: storagePaths);
  await controller.initialize();

  runApp(OrdoMobileApp(controller: controller));
}
