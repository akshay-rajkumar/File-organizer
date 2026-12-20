import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'controllers/ordo_controller.dart';
import 'ui/ordo_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize();

  final controller = OrdoController();
  await controller.initialize();

  runApp(OrdoApp(controller: controller));
}
