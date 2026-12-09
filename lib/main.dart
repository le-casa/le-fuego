import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/debug/dev_gestures.dart';
import 'src/debug/sample_faults.dart';
import 'src/heater/heater_screen.dart';
import 'src/heater/heater_view.dart';
import 'src/theme/tokens.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The heater screen is laid out for a phone held upright.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const LeFuegoApp());
}

/// Le'Fuego, for now one heater screen on a simulated heater.
class LeFuegoApp extends StatefulWidget {
  const LeFuegoApp({super.key});

  @override
  State<LeFuegoApp> createState() => _LeFuegoAppState();
}

class _LeFuegoAppState extends State<LeFuegoApp> {
  /// The demo heater. No Bluetooth yet, so it is the only heater there is.
  final FakeHeater _heater = FakeHeater(
    description: const HeaterDescription(
      family: 'fake',
      displayName: 'Van heater',
    ),
  );

  /// The units setting. It lives in memory only until there is a settings
  /// screen to change it from.
  TemperatureUnit _unit = TemperatureUnit.celsius;

  int _nextFault = 0;

  @override
  void dispose() {
    _heater.close();
    super.dispose();
  }

  void _debugInjectFault() {
    _heater.injectFault(
      debugSampleFaults[_nextFault++ % debugSampleFaults.length],
    );
  }

  void _debugToggleUnit() {
    setState(() {
      _unit = _unit == TemperatureUnit.celsius
          ? TemperatureUnit.fahrenheit
          : TemperatureUnit.celsius;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Le'Fuego",
      debugShowCheckedModeBanner: false,
      // Light and dark follow the system; the screen takes its colours from
      // LeFuegoTokens, not from these themes.
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: LeFuegoTokens.light.base,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: LeFuegoTokens.dark.base,
      ),
      home: HeaterScreen(
        session: _heater,
        unit: _unit,
        demo: true,
        // Debug builds and LEFUEGO_DEV builds only. In a plain release
        // build both are null and the code behind them is dropped.
        onDebugFault: devGesturesEnabled ? _debugInjectFault : null,
        onDebugToggleUnit: devGesturesEnabled ? _debugToggleUnit : null,
      ),
    );
  }
}
