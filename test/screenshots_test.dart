// Draws the app's screens and writes the pictures to a folder, for looking
// at beside the prototype. It only runs when asked to, in one of two ways.
//
// Every state of the heater screen and every other screen, at the two
// target phone sizes, in light and dark:
//
//     LEFUEGO_SHOTS_DIR=/some/folder flutter test test/screenshots_test.dart
//
// The pictures kept in the repository, in `docs/screenshots`: a few states
// of the heater screen, and each other screen once in light and once in
// dark:
//
//     LEFUEGO_DOCS_DIR=docs/screenshots flutter test test/screenshots_test.dart
//
// The pictures come from the test renderer, not from a phone: same layout
// and fonts, but no status bar, notch or home indicator.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/saved_heater.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/bluetooth/radio_bluetooth.dart';
import 'package:lefuego/src/heater/fault_clock.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/run_clock.dart';
import 'package:lefuego/src/screens/pin_screen.dart';
import 'package:lefuego/src/ui/kit.dart';

import 'support/bluetooth.dart';
import 'support/harness.dart';
import 'support/screens.dart';

const _shots = <(String, RunPhase, HeatingMode, HeaterErrorCategory?)>[
  ('off', RunPhase.off, HeatingMode.temperature, null),
  ('starting', RunPhase.selfTest, HeatingMode.temperature, null),
  ('igniting', RunPhase.igniting, HeatingMode.temperature, null),
  ('heating', RunPhase.running, HeatingMode.temperature, null),
  ('heating-level', RunPhase.running, HeatingMode.level, null),
  ('cooling', RunPhase.coolingDown, HeatingMode.temperature, null),
  ('fan', RunPhase.ventilating, HeatingMode.temperature, null),
  (
    'fault',
    RunPhase.fault,
    HeatingMode.temperature,
    HeaterErrorCategory.flameOut,
  ),
  (
    'fault-longest',
    RunPhase.fault,
    HeatingMode.temperature,
    HeaterErrorCategory.sensor,
  ),
];

/// The heater screen as `docs/screenshots` shows it: file name, phase,
/// theme and unit.
const _docsHeater =
    <(String, RunPhase, Brightness, TemperatureUnit, HeaterErrorCategory?)>[
      (
        'off-light',
        RunPhase.off,
        Brightness.light,
        TemperatureUnit.celsius,
        null,
      ),
      (
        'off-fahrenheit-light',
        RunPhase.off,
        Brightness.light,
        TemperatureUnit.fahrenheit,
        null,
      ),
      (
        'heating-light',
        RunPhase.running,
        Brightness.light,
        TemperatureUnit.celsius,
        null,
      ),
      (
        'heating-dark',
        RunPhase.running,
        Brightness.dark,
        TemperatureUnit.celsius,
        null,
      ),
      (
        'cooling-down-light',
        RunPhase.coolingDown,
        Brightness.light,
        TemperatureUnit.celsius,
        null,
      ),
      (
        'fan-only-light',
        RunPhase.ventilating,
        Brightness.light,
        TemperatureUnit.celsius,
        null,
      ),
      (
        'fault-light',
        RunPhase.fault,
        Brightness.light,
        TemperatureUnit.celsius,
        HeaterErrorCategory.flameOut,
      ),
      (
        'fault-dark',
        RunPhase.fault,
        Brightness.dark,
        TemperatureUnit.celsius,
        HeaterErrorCategory.flameOut,
      ),
    ];

/// A real heater's screen: file name, the link, why it is down, and the
/// reading the session holds. The readings are a stand-in's, not a
/// heater's.
final _realShots = <(String, HeaterLink, LinkProblem?, HeaterState)>[
  (
    'real-heating',
    HeaterLink.connected,
    null,
    const HeaterState(
      phase: RunPhase.running,
      heatingMode: HeatingMode.temperature,
      targetTemperature: 25,
      cabinTemperature: 19,
      bodyTemperature: 212,
      supplyVoltage: 25,
      altitude: 970,
    ),
  ),
  (
    'real-fan-only',
    HeaterLink.connected,
    null,
    const HeaterState(
      phase: RunPhase.ventilating,
      fanLevel: 5,
      cabinTemperature: 21,
      bodyTemperature: 30,
      supplyVoltage: 26,
      altitude: 970,
    ),
  ),
  (
    'real-standby',
    HeaterLink.connected,
    null,
    const HeaterState(
      phase: RunPhase.standby,
      targetTemperature: 22,
      cabinTemperature: 25,
      bodyTemperature: 40,
      supplyVoltage: 26,
      altitude: 970,
    ),
  ),
  (
    'real-unknown',
    HeaterLink.connected,
    null,
    const HeaterState(
      phase: RunPhase.unknown,
      cabinTemperature: 19,
      bodyTemperature: 60,
      supplyVoltage: 25,
      altitude: 970,
    ),
  ),
  (
    'real-fault',
    HeaterLink.connected,
    null,
    const HeaterState(
      phase: RunPhase.fault,
      cabinTemperature: 19,
      bodyTemperature: 60,
      supplyVoltage: 25,
      altitude: 970,
      // The fault a heater has been seen in: no mode, level or target.
      error: HeaterError(
        category: HeaterErrorCategory.flameOut,
        rawCode: 8,
        displayCode: 'E08',
      ),
    ),
  ),
  (
    'real-connecting',
    HeaterLink.connecting,
    null,
    const HeaterState(phase: RunPhase.unknown),
  ),
  (
    'real-not-connected',
    HeaterLink.lost,
    LinkProblem.lost,
    const HeaterState(phase: RunPhase.unknown),
  ),
];

/// A real heater's screen on a stand-in session, in the state [shot] names.
Future<void> _pumpReal(
  WidgetTester tester,
  (String, HeaterLink, LinkProblem?, HeaterState) shot, {
  required Phone phone,
  required Brightness brightness,
  required Key boundary,
}) async {
  final (_, link, why, state) = shot;
  final session = StubSession(
    state,
    capabilities: HcalorySession.heaterCapabilities,
    description: const HeaterDescription(
      family: 'hcalory',
      displayName: heaterName,
    ),
  )..setLink(link);
  final problem = ValueNotifier<LinkProblem?>(why);
  addTearDown(problem.dispose);
  await pumpHeaterScreen(
    tester,
    session,
    phone: phone,
    brightness: brightness,
    boundaryKey: boundary,
    source: HeaterSource.real,
    problem: problem,
    errorMeanings: hcalory.errorMeanings,
    // Seen already running: when it started is not known.
    clock: RunClock(state.phase),
  );
  await tester.pump(const Duration(seconds: 1));
}

/// How far adding a real heater has got in a picture.
enum _Adding {
  /// The search has found the heater.
  found('add-heater-found'),

  /// It was tapped and is being connected with the usual PIN.
  connecting('connecting-real'),

  /// It turned the usual PIN down three times, and the PIN is asked for.
  pinNeeded('pin-needed-real'),

  /// A PIN was typed and refused.
  pinRefused('pin-refused');

  const _Adding(this.file);

  /// The name its pictures are filed under.
  final String file;
}

/// The app on a fake radio with one fake heater in reach that turns every
/// PIN down, as far into adding that heater as [stage] says.
Future<void> _openRealAdd(
  WidgetTester tester, {
  required Brightness brightness,
  required Key boundary,
  required _Adding stage,
  Phone phone = Phone.prototype,
}) async {
  final radio = FakeRadio()..nearby.add(hcaloryAdvert());
  final heater = FakeHcalory(acceptsPin: false);
  radio.onConnect = heater.attach;
  final bluetooth = RadioBluetooth(radio);
  final model = await makeModel(
    stored: storedHeaters([savedDemo]),
    bluetooth: bluetooth,
    connector: bluetooth,
    scanner: bluetooth,
  );
  await pumpApp(
    tester,
    model,
    phone: phone,
    brightness: brightness,
    boundaryKey: boundary,
  );
  await tester.tap(find.bySemanticsLabel('Add a heater'));
  await settle(tester);
  await tester.pump(const Duration(seconds: 9));
  if (stage == _Adding.found) return;
  await tester.tap(find.text(heaterName));
  await settle(tester);
  if (stage == _Adding.connecting) return;
  // Three tries of the usual PIN, four seconds apart.
  await tester.pump(const Duration(seconds: 10));
  await settle(tester);
  if (stage == _Adding.pinNeeded) return;
  for (var i = 0; i < 4; i++) {
    await tester.tap(
      find.descendant(
        of: find.byType(PinScreen),
        matching: find.widgetWithText(Tappable, '1'),
      ),
    );
    await tester.pump();
  }
  await tester.tap(find.text('Add this heater'));
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
}

/// A real heater as the app saves it, for the pictures of the list. The
/// identifiers and names are made up.
SavedHeater _savedReal(int n, String name) => SavedHeater(
  id: 'test-heater-$n',
  name: name,
  kind: HeaterKind.real,
  pin: '0000',
  family: 'hcalory',
);

/// The list of all heaters with three real heaters saved, on a fake radio:
/// one heating, one out of reach and one that turns its PIN down. With
/// [open], the last one has been tapped and its PIN screen is on show.
Future<void> _openLiveList(
  WidgetTester tester, {
  required Brightness brightness,
  required Key boundary,
  bool open = false,
  Phone phone = Phone.prototype,
}) async {
  final radio = FakeRadio();
  final heaters = {
    'test-heater-1': FakeHcalory(status: heating25C),
    'test-heater-3': FakeHcalory(acceptsPin: false),
  };
  for (final id in heaters.keys) {
    radio.nearby.add(hcaloryAdvert(id: id));
  }
  radio.onConnect = (link) => heaters[radio.connects.last]!.attach(link);
  final bluetooth = RadioBluetooth(radio);
  final model = await makeModel(
    stored: storedHeaters([
      _savedReal(1, 'Camper'),
      _savedReal(2, 'Workshop'),
      _savedReal(3, 'Boat'),
      savedDemo,
    ]),
    bluetooth: bluetooth,
    connector: bluetooth,
    scanner: bluetooth,
  );
  await pumpApp(
    tester,
    model,
    phone: phone,
    brightness: brightness,
    boundaryKey: boundary,
  );
  // Long enough for the three tries of the refused PIN, and for the first
  // search for the heater that is not there to give up.
  await tester.pump(const Duration(milliseconds: 10500));
  await settle(tester);
  if (!open) return;
  await tester.tap(find.text('Boat'));
  await settle(tester);
}

/// The heater screen with a setpoint the owner has just chosen and the
/// heater has not confirmed yet.
Future<void> _pumpPending(
  WidgetTester tester, {
  required Phone phone,
  required Brightness brightness,
  required Key boundary,
}) async {
  await pumpHeaterScreen(
    tester,
    StubSession(sampleState(RunPhase.running)),
    phone: phone,
    brightness: brightness,
    boundaryKey: boundary,
  );
  await tester.pump(const Duration(seconds: 1));
  for (var i = 0; i < 3; i++) {
    await tester.tap(find.bySemanticsLabel('Raise'));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

/// A real heater's screen 30 seconds into a fault the app saw begin: the
/// slider locked and the sentence counting down what is left of the 135
/// seconds in which an Hcalory heater ignores a start. The reading is the
/// library's captured first frame of such a fault.
Future<void> _pumpHoldOff(
  WidgetTester tester, {
  required Phone phone,
  required Brightness brightness,
  required Key boundary,
}) async {
  final state = hcaloryReading(statusHex(faultE08AsItBegan));
  final session = StubSession(
    state,
    capabilities: HcalorySession.heaterCapabilities,
    description: const HeaterDescription(
      family: 'hcalory',
      displayName: heaterName,
    ),
  );
  // A clock that stands still, so the picture is the same every time.
  var now = DateTime(2026, 1, 1, 12);
  final faults = FaultClock(
    RunPhase.running,
    holdOff: session.capabilities.restartHoldOff,
    now: () => now,
  )..update(RunPhase.fault);
  now = now.add(const Duration(seconds: 30));
  await pumpHeaterScreen(
    tester,
    session,
    phone: phone,
    brightness: brightness,
    boundaryKey: boundary,
    source: HeaterSource.real,
    errorMeanings: hcalory.errorMeanings,
    clock: RunClock(state.phase),
    faults: faults,
    now: () => now,
  );
  await tester.pump(const Duration(seconds: 1));
}

/// The size the heater screen's pictures in `docs/screenshots` are drawn
/// at.
const _docsPhone = Phone('docs', Size(402, 874), top: 62, bottom: 34);

/// The fault in a picture, with the number an Hcalory heater gives that
/// kind of fault.
HeaterError _error(HeaterErrorCategory category) {
  final number = switch (category) {
    HeaterErrorCategory.flameOut => 8,
    HeaterErrorCategory.sensor => 9,
    _ => throw ArgumentError('No picture shows a ${category.name} fault'),
  };
  return HeaterError(
    category: category,
    rawCode: number,
    displayCode: 'E${number.toString().padLeft(2, '0')}',
  );
}

/// Writes what is drawn under [boundary] to [path], at three pixels to
/// the point.
Future<void> _save(WidgetTester tester, Key boundary, String path) async {
  final render = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundary),
  );
  await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  final dir = Platform.environment['LEFUEGO_SHOTS_DIR'];
  final docs = Platform.environment['LEFUEGO_DOCS_DIR'];
  const boundary = ValueKey('shot');

  // The other screens, each on both phones in light and dark.
  for (final screen in screenCases) {
    testWidgets('${screen.name}, both phones', skip: dir == null, (
      tester,
    ) async {
      for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
        for (final brightness in Brightness.values) {
          await openScreen(
            tester,
            screen,
            phone: phone,
            brightness: brightness,
            boundaryKey: boundary,
          );
          final slug = phone.name.toLowerCase().replaceAll(' ', '-');
          await _save(
            tester,
            boundary,
            '$dir/render-$slug-${brightness.name}-${screen.name}.png',
          );
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    // For the repository: once in light and once in dark, at the
    // prototype's size.
    testWidgets('${screen.name}, for docs', skip: docs == null, (tester) async {
      for (final brightness in Brightness.values) {
        await openScreen(
          tester,
          screen,
          brightness: brightness,
          boundaryKey: boundary,
        );
        await _save(
          tester,
          boundary,
          '$docs/${screen.name}-${brightness.name}.png',
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('the heater screen, for docs', skip: docs == null, (
    tester,
  ) async {
    for (final (name, phase, brightness, unit, category) in _docsHeater) {
      await pumpHeaterScreen(
        tester,
        StubSession(
          sampleState(phase, error: category == null ? null : _error(category)),
        ),
        phone: _docsPhone,
        brightness: brightness,
        unit: unit,
        boundaryKey: boundary,
      );
      await tester.pump(const Duration(seconds: 1));
      await _save(tester, boundary, '$docs/heater-$name.png');
      await tester.pumpWidget(const SizedBox());
    }
    // A setpoint on its way to the heater.
    for (final brightness in Brightness.values) {
      await _pumpPending(
        tester,
        phone: _docsPhone,
        brightness: brightness,
        boundary: boundary,
      );
      await _save(
        tester,
        boundary,
        '$docs/heater-setpoint-pending-${brightness.name}.png',
      );
      await tester.pumpWidget(const SizedBox());
    }
    // A fault inside the time in which the heater ignores a start.
    for (final brightness in Brightness.values) {
      await _pumpHoldOff(
        tester,
        phone: _docsPhone,
        brightness: brightness,
        boundary: boundary,
      );
      await _save(
        tester,
        boundary,
        '$docs/heater-fault-hold-off-${brightness.name}.png',
      );
      await tester.pumpWidget(const SizedBox());
    }
    // Heating at the two test phones' sizes.
    for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.running)),
        phone: phone,
        boundaryKey: boundary,
      );
      await tester.pump(const Duration(seconds: 1));
      await _save(
        tester,
        boundary,
        '$docs/render-heating-'
        '${phone.size.width.round()}x${phone.size.height.round()}.png',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  // A real heater, for the repository: its screen in each link state in
  // light, the two that differ most in dark, the screens of adding one,
  // and the list of all heaters with real ones in it.
  testWidgets('a real heater, for docs', skip: docs == null, (tester) async {
    for (final shot in _realShots) {
      for (final brightness in Brightness.values) {
        if (brightness == Brightness.dark &&
            !{'real-heating', 'real-not-connected'}.contains(shot.$1)) {
          continue;
        }
        await _pumpReal(
          tester,
          shot,
          phone: _docsPhone,
          brightness: brightness,
          boundary: boundary,
        );
        await _save(
          tester,
          boundary,
          '$docs/heater-${shot.$1}-${brightness.name}.png',
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
    for (final brightness in Brightness.values) {
      for (final stage in _Adding.values) {
        await _openRealAdd(
          tester,
          brightness: brightness,
          boundary: boundary,
          stage: stage,
        );
        await _save(
          tester,
          boundary,
          '$docs/${stage.file}-${brightness.name}.png',
        );
        await tester.pumpWidget(const SizedBox());
      }
      for (final open in [false, true]) {
        await _openLiveList(
          tester,
          brightness: brightness,
          boundary: boundary,
          open: open,
        );
        await _save(
          tester,
          boundary,
          '$docs/${open ? 'pin-saved-refused' : 'heaters-real'}'
          '-${brightness.name}.png',
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  // A real heater on both phones in light and dark, for looking at.
  for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
    testWidgets('a real heater on ${phone.name}', skip: dir == null, (
      tester,
    ) async {
      final slug = phone.name.toLowerCase().replaceAll(' ', '-');
      for (final brightness in Brightness.values) {
        for (final shot in _realShots) {
          await _pumpReal(
            tester,
            shot,
            phone: phone,
            brightness: brightness,
            boundary: boundary,
          );
          await _save(
            tester,
            boundary,
            '$dir/render-$slug-${brightness.name}-${shot.$1}.png',
          );
          await tester.pumpWidget(const SizedBox());
        }
        for (final stage in _Adding.values) {
          await _openRealAdd(
            tester,
            phone: phone,
            brightness: brightness,
            boundary: boundary,
            stage: stage,
          );
          await _save(
            tester,
            boundary,
            '$dir/render-$slug-${brightness.name}-${stage.file}.png',
          );
          await tester.pumpWidget(const SizedBox());
        }
        for (final open in [false, true]) {
          await _openLiveList(
            tester,
            phone: phone,
            brightness: brightness,
            boundary: boundary,
            open: open,
          );
          await _save(
            tester,
            boundary,
            '$dir/render-$slug-${brightness.name}-'
            '${open ? 'pin-saved-refused' : 'heaters-real'}.png',
          );
          await tester.pumpWidget(const SizedBox());
        }
        await _pumpPending(
          tester,
          phone: phone,
          brightness: brightness,
          boundary: boundary,
        );
        await _save(
          tester,
          boundary,
          '$dir/render-$slug-${brightness.name}-setpoint-pending.png',
        );
        await tester.pumpWidget(const SizedBox());
        await _pumpHoldOff(
          tester,
          phone: phone,
          brightness: brightness,
          boundary: boundary,
        );
        await _save(
          tester,
          boundary,
          '$dir/render-$slug-${brightness.name}-fault-hold-off.png',
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  setUpAll(loadAppFonts);

  for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
    for (final brightness in Brightness.values) {
      for (final unit in TemperatureUnit.values) {
        testWidgets(
          '${phone.name}, ${brightness.name}, ${unit.symbol}',
          skip: dir == null,
          (tester) async {
            final session = StubSession(sampleState(RunPhase.off));
            await pumpHeaterScreen(
              tester,
              session,
              phone: phone,
              brightness: brightness,
              unit: unit,
              boundaryKey: boundary,
            );
            for (final (name, phase, mode, category) in _shots) {
              // Fahrenheit only needs the states where a temperature shows.
              if (unit == TemperatureUnit.fahrenheit &&
                  !{'off', 'heating'}.contains(name)) {
                continue;
              }
              session.emit(
                sampleState(
                  phase,
                  heatingMode: mode,
                  cabin: unit == TemperatureUnit.fahrenheit && name == 'heating'
                      ? 38
                      : 18,
                  error: category == null ? null : _error(category),
                ),
              );
              await tester.pump();
              await tester.pump(const Duration(seconds: 1));

              final slug = phone.name.toLowerCase().replaceAll(' ', '-');
              await _save(
                tester,
                boundary,
                '$dir/render-$slug-${brightness.name}-'
                '${unit == TemperatureUnit.fahrenheit ? 'f-' : ''}$name.png',
              );
            }
          },
        );
      }
    }
  }
}
