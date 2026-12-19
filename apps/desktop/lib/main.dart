import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'controllers/tidyflow_controller.dart';
import 'ui/tidyflow_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize();

  final controller = TidyFlowController();
  await controller.initialize();

  runApp(TidyFlowApp(controller: controller));
}
