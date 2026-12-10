import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app/app.dart';
import 'src/app/app_model.dart';
import 'src/app/licences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The screens are laid out for a phone held upright.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  registerLicences();
  // The saved heaters decide the first screen, so they are read first.
  final model = await AppModel.load();
  runApp(LeFuegoApp(model: model));
}
