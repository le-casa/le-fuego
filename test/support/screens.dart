import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/app_model.dart';
import 'package:lefuego/src/bluetooth/heater_scanner.dart';

import 'harness.dart';

/// One of the app's screens other than the heater's, and how to get the
/// app to show it.
class ScreenCase {
  const ScreenCase(
    this.name, {
    required this.open,
    this.heaters = const [],
    this.scanner = const SimulatedScanner(step: Duration(milliseconds: 100)),
    this.scrolls = false,
  });

  /// The name its screenshots are filed under.
  final String name;

  /// The heaters saved when the app starts.
  final List<dynamic> heaters;

  final HeaterScanner scanner;

  /// Gets from the app's first screen to this one.
  final Future<void> Function(WidgetTester tester, AppModel model) open;

  /// Whether the screen's content scrolls, so it need not all fit.
  final bool scrolls;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
}

Future<void> _settings(WidgetTester tester) =>
    _tap(tester, find.bySemanticsLabel('Settings'));

/// From a heater's screen to the PIN screen of the simulated heater that
/// turns the usual PIN down.
Future<void> _pinNeeded(WidgetTester tester) async {
  await _tap(tester, find.bySemanticsLabel('Add a heater'));
  await _tap(tester, find.text('SIM-HEATER-2'));
  await tester.pump(AppModel.simulatedConnect);
  await settle(tester);
}

/// Every new screen, as the tests and the screenshots open it.
final List<ScreenCase> screenCases = [
  ScreenCase('welcome', open: (tester, model) async {}),
  ScreenCase(
    'add-heater',
    heaters: const [savedDemo],
    open: (tester, model) async {
      await _tap(tester, find.bySemanticsLabel('Add a heater'));
    },
  ),
  ScreenCase(
    'add-heater-first-run',
    scanner: const NoScanner(),
    open: (tester, model) async {
      await _tap(tester, find.text('Allow Bluetooth'));
    },
  ),
  // A found heater being connected with the usual PIN.
  ScreenCase(
    'connecting',
    heaters: const [savedDemo],
    open: (tester, model) async {
      await _tap(tester, find.bySemanticsLabel('Add a heater'));
      await _tap(tester, find.text('SIM-HEATER-1'));
    },
  ),
  // The PIN screen as it comes up when the usual PIN was not taken.
  ScreenCase(
    'pin-needed',
    heaters: const [savedDemo],
    open: (tester, model) => _pinNeeded(tester),
  ),
  ScreenCase(
    'pin',
    heaters: const [savedDemo],
    open: (tester, model) async {
      await _pinNeeded(tester);
      for (final digit in ['4', '8']) {
        await tester.tap(find.bySemanticsLabel(digit));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
    },
  ),
  ScreenCase(
    'heaters',
    heaters: const [savedDemo, savedSimulated, savedWorkshop],
    open: (tester, model) async {},
  ),
  ScreenCase(
    'settings',
    heaters: const [savedDemo],
    scrolls: true,
    open: (tester, model) => _settings(tester),
  ),
  ScreenCase(
    'name',
    heaters: const [savedDemo],
    open: (tester, model) async {
      await _settings(tester);
      await _tap(tester, find.text('Name'));
    },
  ),
  ScreenCase(
    'about',
    heaters: const [savedDemo],
    scrolls: true,
    open: (tester, model) async {
      await _settings(tester);
      await tester.scrollUntilVisible(
        find.text('About and open-source notices'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await _tap(tester, find.text('About and open-source notices'));
    },
  ),
  ScreenCase(
    'not-listed',
    heaters: const [savedDemo],
    scrolls: true,
    open: (tester, model) async {
      await _tap(tester, find.bySemanticsLabel('Add a heater'));
      await _tap(tester, find.text('My heater is not listed'));
    },
  ),
];

/// The states the three heaters of the list are shown in.
final Map<String, HeaterState> listStates = {
  AppModel.demoId: sampleState(RunPhase.running),
  'sim-1': sampleState(RunPhase.off, cabin: 9),
  'sim-2': sampleState(RunPhase.coolingDown, cabin: -4),
};

/// Starts the app on [phone] and opens [screen].
Future<AppModel> openScreen(
  WidgetTester tester,
  ScreenCase screen, {
  Phone phone = Phone.prototype,
  Brightness brightness = Brightness.light,
  Key? boundaryKey,
}) async {
  final model = await makeModel(
    stored: storedHeaters(screen.heaters.cast()),
    scanner: screen.scanner,
    states: listStates,
  );
  await pumpApp(
    tester,
    model,
    phone: phone,
    brightness: brightness,
    boundaryKey: boundaryKey,
  );
  await screen.open(tester, model);
  return model;
}
