import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tidyflow_android/tidyflow_android.dart';

import 'controllers/mobile_controller.dart';
import 'ui/tidyflow_mobile_app.dart';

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

  runApp(TidyFlowMobileApp(controller: controller));
}
