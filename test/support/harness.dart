import 'dart:async';
import 'dart:io';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/debug/dev_gestures.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';

/// Loads the app's real fonts, so text in tests is as wide as on a phone.
/// Without this, tests measure every glyph as a square.
Future<void> loadAppFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('League Spartan', ['LeagueSpartan-VariableFont_wght.ttf']);
  await load('Space Mono', ['SpaceMono-Regular.ttf', 'SpaceMono-Bold.ttf']);
}

/// A phone to lay the screen out on: its size in logical pixels and the
/// system insets at the top and bottom.
class Phone {
  const Phone(this.name, this.size, {required this.top, required this.bottom});

  /// iPhone 12 mini: 375 x 812 points, notch and home indicator.
  static const iPhone12Mini = Phone(
    'iPhone 12 mini',
    Size(375, 812),
    top: 50,
    bottom: 34,
  );

  /// Pixel 3: 393 x 786 dp, status bar and three-button navigation bar.
  static const pixel3 = Phone('Pixel 3', Size(393, 786), top: 24, bottom: 48);

  /// The size the prototype is drawn at, with its stand-in insets.
  static const prototype = Phone(
    'prototype',
    Size(390, 844),
    top: 54,
    bottom: 34,
  );

  final String name;
  final Size size;
  final double top;
  final double bottom;
}

/// A heater whose state the test sets directly, and which records what it
/// is sent instead of acting on it.
class StubSession implements HeaterSession {
  StubSession(
    this._state, {
    this.capabilities = FakeHeater.defaultCapabilities,
    this.description = const HeaterDescription(
      family: 'stub',
      displayName: 'Van heater',
    ),
  });

  @override
  final HeaterCapabilities capabilities;

  @override
  final HeaterDescription description;

  final List<HeaterCommand> sent = [];
  final StreamController<HeaterState> _controller =
      StreamController<HeaterState>.broadcast(sync: true);
  HeaterState _state;

  @override
  HeaterState get state => _state;

  @override
  Stream<HeaterState> get states => _controller.stream;

  void emit(HeaterState next) {
    _state = next;
    _controller.add(next);
  }

  @override
  Future<void> send(HeaterCommand command) async => sent.add(command);

  @override
  Future<void> close() => _controller.close();
}

/// A state with every reading present, as the simulated heater reports it.
HeaterState sampleState(
  RunPhase phase, {
  HeatingMode heatingMode = HeatingMode.temperature,
  double? cabin = 18,
  double? target = 21,
  double? body = 164,
  int? heatingLevel = 6,
  int? fanLevel = 5,
  int? altitude = 2140,
  HeaterError? error,
}) {
  return HeaterState(
    phase: phase,
    heatingMode: heatingMode,
    heatingLevel: heatingLevel,
    targetTemperature: target,
    fanLevel: fanLevel,
    cabinTemperature: cabin,
    bodyTemperature: body,
    supplyVoltage: 13.1,
    altitude: altitude,
    error: error,
  );
}

/// Shows the heater screen for [session] on [phone], and closes the
/// session when the test's widget tree goes away.
Future<void> pumpHeaterScreen(
  WidgetTester tester,
  HeaterSession session, {
  Phone phone = Phone.prototype,
  Brightness brightness = Brightness.light,
  TemperatureUnit unit = TemperatureUnit.celsius,
  DateTime Function()? now,
  bool devGestures = devGesturesEnabled,
  VoidCallback? onDebugFault,
  VoidCallback? onDebugToggleUnit,
  Key? boundaryKey,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = phone.size;
  tester.view.padding = FakeViewPadding(top: phone.top, bottom: phone.bottom);
  tester.view.viewPadding = FakeViewPadding(
    top: phone.top,
    bottom: phone.bottom,
  );
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  await tester.pumpWidget(
    _Host(
      session: session,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: boundaryKey,
          child: HeaterScreen(
            session: session,
            unit: unit,
            demo: true,
            now: now ?? DateTime.now,
            devGestures: devGestures,
            onDebugFault: onDebugFault,
            onDebugToggleUnit: onDebugToggleUnit,
          ),
        ),
      ),
    ),
  );
}

class _Host extends StatefulWidget {
  const _Host({required this.session, required this.child});

  final HeaterSession session;
  final Widget child;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  void dispose() {
    widget.session.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The text of the sentence under the headline, bold opening included.
String sentenceText(WidgetTester tester) {
  final text = tester.widget<Text>(
    find.byKey(const ValueKey('status-sentence')),
  );
  return text.textSpan!.toPlainText();
}
