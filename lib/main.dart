import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app/app.dart';
import 'src/app/app_model.dart';
import 'src/app/licences.dart';
import 'src/bluetooth/heater_scanner.dart';
import 'src/bluetooth/plugin_radio.dart';
import 'src/bluetooth/radio_bluetooth.dart';
import 'src/debug/dev_gestures.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The screens are laid out for a phone held upright.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  registerLicences();
  // The phone's Bluetooth. Nothing is asked of it until the user taps
  // Allow Bluetooth or opens a screen that needs it.
  final bluetooth = RadioBluetooth(PluginRadio());
  // The saved heaters decide the first screen, so they are read first.
  final model = await AppModel.load(
    bluetooth: bluetooth,
    connector: bluetooth,
    // A debug or LEFUEGO_DEV build also "finds" two simulated heaters,
    // labelled as simulated. A plain release build lists real ones only.
    scanner: devGesturesEnabled ? WithSimulated(bluetooth) : bluetooth,
  );
  runApp(LeFuegoApp(model: model));
}
