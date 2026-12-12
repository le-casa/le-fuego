import 'dart:async';
import 'dart:io';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/app.dart';
import 'package:lefuego/src/app/app_model.dart';
import 'package:lefuego/src/app/saved_heater.dart';
import 'package:lefuego/src/bluetooth/bluetooth_access.dart';
import 'package:lefuego/src/bluetooth/heater_connector.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/bluetooth/heater_scanner.dart';
import 'package:lefuego/src/debug/dev_gestures.dart';
import 'package:lefuego/src/heater/fault_clock.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/run_clock.dart';
import 'package:lefuego/src/heater/slide_control.dart';
import 'package:lefuego/src/ui/kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  await load('TenPixel', ['10Pixel-Bold.ttf']);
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

  /// A large phone: 430 x 932 points, as an iPhone Pro Max.
  static const large = Phone(
    'large phone',
    Size(430, 932),
    top: 59,
    bottom: 34,
  );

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
      displayName: 'Demo heater',
    ),
  });

  @override
  final HeaterCapabilities capabilities;

  @override
  final HeaterDescription description;

  final List<HeaterCommand> sent = [];
  final StreamController<HeaterState> _controller =
      StreamController<HeaterState>.broadcast(sync: true);
  final StreamController<HeaterLink> _links =
      StreamController<HeaterLink>.broadcast(sync: true);
  HeaterState _state;
  HeaterLink _link = HeaterLink.connected;

  /// What [send] throws instead of recording the command, when set.
  Object? failWith;

  @override
  HeaterLink get link => _link;

  @override
  Stream<HeaterLink> get linkChanges => _links.stream;

  void setLink(HeaterLink next) {
    _link = next;
    _links.add(next);
  }

  @override
  HeaterState get state => _state;

  @override
  Stream<HeaterState> get states => _controller.stream;

  void emit(HeaterState next) {
    _state = next;
    _controller.add(next);
  }

  @override
  Future<void> send(HeaterCommand command) async {
    final failure = failWith;
    if (failure != null) throw failure;
    sent.add(command);
  }

  @override
  Future<void> close() async {
    await _controller.close();
    await _links.close();
  }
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
  HeaterSource source = HeaterSource.demo,
  ValueListenable<LinkProblem?>? problem,
  TemperatureUnit? Function()? heaterUnit,
  ErrorMeanings errorMeanings = ErrorMeanings.established,
  String? name,
  RunClock? clock,
  FaultClock? faults,
}) async {
  setPhone(tester, phone, brightness: brightness);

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
            name: name,
            source: source,
            problem: problem,
            heaterUnit: heaterUnit,
            errorMeanings: errorMeanings,
            clock: clock,
            faults: faults,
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

/// The text of the sentence under the headline, bold opening included,
/// with a space that does not break read as a plain one.
String sentenceText(WidgetTester tester) {
  final text = tester.widget<Text>(
    find.byKey(const ValueKey('status-sentence')),
  );
  return text.textSpan!.toPlainText().replaceAll('\u00A0', ' ');
}

/// Drags the slider handle labelled [label] by [fraction] of its travel, to
/// the right for a positive fraction, and lets go.
Future<void> slide(WidgetTester tester, String label, double fraction) async {
  final track = tester.getSize(find.byType(SlideControl)).width;
  final travel = SlideControl.travelFor(track);
  final gesture = await tester.startGesture(
    tester.getCenter(find.bySemanticsLabel(label)),
  );
  await tester.pump();
  // In a few moves, as a finger would.
  for (var i = 0; i < 4; i++) {
    await gesture.moveBy(Offset(travel * fraction / 4, 0));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Makes the test's screen [phone], in light or dark.
void setPhone(
  WidgetTester tester,
  Phone phone, {
  Brightness brightness = Brightness.light,
}) {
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
}

/// Bluetooth access that gives a fixed answer and counts how often it was
/// asked.
class FixedBluetoothAccess implements BluetoothAccess {
  FixedBluetoothAccess(this.answer);

  /// What the phone says. A test may change it between two requests.
  BluetoothAnswer answer;
  int asked = 0;
  int settingsOpened = 0;

  @override
  Future<BluetoothAnswer> request() async {
    asked++;
    return answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// A saved demo heater, and a saved simulated heater, as the app stores
/// them.
const savedDemo = SavedHeater(
  id: AppModel.demoId,
  name: AppModel.demoName,
  kind: HeaterKind.demo,
);
const savedSimulated = SavedHeater(
  id: 'sim-1',
  name: 'SIM-HEATER-1',
  kind: HeaterKind.simulated,
  pin: '1234',
);

const savedWorkshop = SavedHeater(
  id: 'sim-2',
  name: 'Workshop',
  kind: HeaterKind.simulated,
  pin: '0000',
);

/// The phone's preferences holding [heaters], as a restart would find
/// them.
Map<String, Object> storedHeaters(List<SavedHeater> heaters) => {
  'heaters':
      '[${heaters.map((h) => '{"id":"${h.id}","name":"${h.name}",'
          '"kind":"${h.kind.name}"${h.pin == null ? '' : ',"pin":"${h.pin}"'}'
          '${h.family == null ? '' : ',"family":"${h.family}"'}}').join(',')}]',
};

/// An app model on preferences holding [stored]. Its heaters are
/// [StubSession]s in [states] (off when not given), so nothing ticks, and
/// the links it is asked to open are collected in [opened].
Future<AppModel> makeModel({
  Map<String, Object> stored = const {},
  HeaterScanner scanner = const SimulatedScanner(
    step: Duration(milliseconds: 100),
  ),
  BluetoothAccess bluetooth = const NoBluetoothAccess(),
  HeaterConnector connector = const NoConnector(),
  Map<String, HeaterState> states = const {},
  List<Uri>? opened,
  bool simulated = false,
  DateTime Function() now = DateTime.now,
}) async {
  SharedPreferences.setMockInitialValues(stored);
  return AppModel(
    preferences: await SharedPreferences.getInstance(),
    scanner: scanner,
    bluetooth: bluetooth,
    connector: connector,
    now: now,
    openSession: simulated
        ? null
        : (heater) => StubSession(
            states[heater.id] ?? sampleState(RunPhase.off),
            description: HeaterDescription(
              family: 'stub',
              displayName: heater.name,
            ),
          ),
    openLink: (url) async {
      opened?.add(url);
      return true;
    },
  );
}

/// Shows the whole app on [model], and takes it down with the test so the
/// heaters' sessions are closed.
Future<void> pumpApp(
  WidgetTester tester,
  AppModel model, {
  Phone phone = Phone.prototype,
  Brightness brightness = Brightness.light,
  Key? boundaryKey,
}) async {
  setPhone(tester, phone, brightness: brightness);
  await tester.pumpWidget(
    _ModelHost(
      model: model,
      child: RepaintBoundary(
        key: boundaryKey,
        child: LeFuegoApp(model: model),
      ),
    ),
  );
}

/// Disposes the model, and with it the heaters' sessions and their timers,
/// when the test's widget tree goes away.
class _ModelHost extends StatefulWidget {
  const _ModelHost({required this.model, required this.child});

  final AppModel model;
  final Widget child;

  @override
  State<_ModelHost> createState() => _ModelHostState();
}

class _ModelHostState extends State<_ModelHost> {
  @override
  void dispose() {
    widget.model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Lets a screen change finish: the page transition and anything the new
/// screen starts.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Fails when any text on the screen is cut off or wider than its box.
///
/// Texts in [mayEllipsize] are the user's own (a heater's name) and can be
/// any length, so those may end in an ellipsis, as in the prototype.
void expectNoTextCutOff(
  WidgetTester tester,
  String reason, {
  Set<String> mayEllipsize = const {},
}) {
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  )) {
    final text = paragraph.text.toPlainText();
    if (mayEllipsize.contains(text)) continue;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '"$text" is cut off ($reason)',
    );
    if (paragraph.maxLines == 1) {
      expect(
        paragraph.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(paragraph.size.width + 0.01),
        reason: '"$text" is wider than its box ($reason)',
      );
    }
  }
}

/// Fails when anything that can be tapped is smaller than 44 px either
/// way.
void expectTouchTargets(WidgetTester tester, String reason) {
  for (final element in find.byType(Tappable).evaluate()) {
    final size = (element.renderObject! as RenderBox).size;
    expect(
      size.shortestSide,
      greaterThanOrEqualTo(44),
      reason: 'a $size touch target ($reason)',
    );
  }
}
