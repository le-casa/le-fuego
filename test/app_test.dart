import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/app_model.dart';
import 'package:lefuego/src/app/routes.dart';
import 'package:lefuego/src/app/saved_heater.dart';
import 'package:lefuego/src/bluetooth/bluetooth_access.dart';
import 'package:lefuego/src/bluetooth/heater_scanner.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/screens/add_heater_screen.dart';
import 'package:lefuego/src/screens/connecting_screen.dart';
import 'package:lefuego/src/screens/heaters_screen.dart';
import 'package:lefuego/src/screens/pin_screen.dart';
import 'package:lefuego/src/screens/settings_screen.dart';
import 'package:lefuego/src/screens/welcome_screen.dart';
import 'package:lefuego/src/theme/tokens.dart';
import 'package:lefuego/src/ui/kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

Finder semantics(String label) => find.bySemanticsLabel(label);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
}

/// Scrolls the screen's list until [finder] is on show.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

/// Types [pin] on the PIN screen's keypad.
Future<void> typePin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(
      find.descendant(
        of: find.byType(PinScreen),
        matching: find.widgetWithText(Tappable, digit),
      ),
    );
    await tester.pump();
  }
}

/// The background the screen on show is painted in.
Color backgroundOf(WidgetTester tester, Type screen) => tester
    .widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(screen),
            matching: find.byType(ColoredBox),
          )
          .first,
    )
    .color;

/// The whole app: which screen comes when, and what is kept.
void main() {
  setUpAll(loadAppFonts);

  group('first run', () {
    testWidgets('with no heater saved the app opens on the welcome screen', (
      tester,
    ) async {
      final bluetooth = FixedBluetoothAccess(BluetoothAnswer.allowed);
      final model = await makeModel(bluetooth: bluetooth);
      await pumpApp(tester, model);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text("Le'Fuego"), findsOneWidget);
      expect(bluetooth.asked, 0);

      // Allow Bluetooth asks, then goes straight to Add a heater, which
      // has nothing behind it.
      await tap(tester, find.text('Allow Bluetooth'));
      expect(bluetooth.asked, greaterThanOrEqualTo(1));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(semantics('Back'), findsNothing);
      expect(model.stack.single, isA<AddRoute>());
    });

    testWidgets('the demo heater is one tap away and asks for no PIN', (
      tester,
    ) async {
      final bluetooth = FixedBluetoothAccess(BluetoothAnswer.allowed);
      final model = await makeModel(bluetooth: bluetooth);
      await pumpApp(tester, model);
      await tap(tester, find.text('Try a demo heater instead'));

      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
      expect(find.text('Demo heater'), findsOneWidget);
      expect(find.text('DEMO HEATER'), findsOneWidget);
      expect(bluetooth.asked, 0);
      expect(model.heaters, [savedDemo]);
    });

    testWidgets('a refused Bluetooth request is said plainly', (tester) async {
      final bluetooth = FixedBluetoothAccess(BluetoothAnswer.denied);
      final model = await makeModel(bluetooth: bluetooth);
      await pumpApp(tester, model);
      await tap(tester, find.text('Allow Bluetooth'));
      expect(find.text('Not allowed'), findsOneWidget);
      expect(find.text('Searching'), findsNothing);
      expect(find.text('SIM-HEATER-1'), findsNothing);
      // The way to put it right is one tap away.
      await tap(tester, find.text("Open the phone's settings"));
      expect(bluetooth.settingsOpened, 1);
      // The demo heater still works.
      await tap(tester, find.text('Demo heater'));
      expect(find.byType(HeaterScreen), findsOneWidget);
    });
  });

  group('add a heater', () {
    testWidgets('a plain release build lists nothing and says why', (
      tester,
    ) async {
      final model = await makeModel(scanner: const NoScanner());
      await pumpApp(tester, model);
      await tap(tester, find.text('Allow Bluetooth'));

      expect(find.text('No search yet'), findsOneWidget);
      expect(find.text('Searching'), findsNothing);
      expect(find.text('Bluetooth heaters will appear here.'), findsOneWidget);
      expect(find.byType(SignalBars), findsNothing);
      // Nothing to search with, so the button is not offered.
      expect(
        tester
            .widget<BigButton>(find.widgetWithText(BigButton, 'Search again'))
            .onPressed,
        isNull,
      );

      // The demo row is the way in, with no hardware.
      await tap(tester, find.text('Demo heater'));
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(model.heaters.single.kind, HeaterKind.demo);
    });

    testWidgets('a developer build finds simulated heaters, labelled as such', (
      tester,
    ) async {
      final model = await makeModel(
        scanner: const SimulatedScanner(step: Duration(seconds: 2)),
      );
      await pumpApp(tester, model);
      await tap(tester, find.text('Allow Bluetooth'));
      expect(find.text('Searching'), findsOneWidget);
      expect(find.text('Bluetooth heaters will appear here.'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('SIM-HEATER-1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('SIM-HEATER-2'), findsOneWidget);
      // Each says it is simulated, and the second that it has its own PIN.
      expect(find.text('Simulated heater, for testing.'), findsOneWidget);
      expect(find.text('Simulated, with a PIN of its own.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('2 found'), findsOneWidget);

      // Search again starts over.
      await tester.tap(find.text('Search again'));
      await tester.pump();
      expect(find.text('Searching'), findsOneWidget);
      expect(find.text('SIM-HEATER-1'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('2 found'), findsOneWidget);
    });

    testWidgets('a found heater that takes the usual PIN is added with no '
        'PIN screen: "Connecting", then its own screen', (tester) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      // One heater saved: the header leads with a plus.
      await tap(tester, semantics('Add a heater'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      expect(semantics('Back'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));

      await tap(tester, find.text('SIM-HEATER-1'));
      expect(find.byType(ConnectingScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
      expect(find.text('Connecting'), findsOneWidget);
      expect(find.textContaining('the usual PIN, 0000'), findsOneWidget);
      // Nothing to press but Back, and nothing saved yet.
      expect(find.byType(BigButton), findsNothing);
      expect(model.heaters, [savedDemo]);
      expectNoTextCutOff(tester, 'connecting');
      expectTouchTargets(tester, 'connecting');

      await tester.pump(AppModel.simulatedConnect);
      await settle(tester);
      expect(
        model.heaters.last,
        const SavedHeater(
          id: 'sim-1',
          name: 'SIM-HEATER-1',
          kind: HeaterKind.simulated,
          pin: '0000',
        ),
      );
      // Two heaters now: the new one's screen, over the list.
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('SIM-HEATER-1'), findsOneWidget);
      expect(find.text('SIMULATED HEATER'), findsOneWidget);
      expect(semantics('Back to all heaters'), findsOneWidget);
      expect(semantics('Add a heater'), findsNothing);
    });

    testWidgets('leaving "Connecting" calls it off: nothing is added', (
      tester,
    ) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      await tap(tester, semantics('Add a heater'));
      await tester.pump(const Duration(milliseconds: 300));
      await tap(tester, find.text('SIM-HEATER-1'));
      expect(find.byType(ConnectingScreen), findsOneWidget);
      await tap(tester, semantics('Back to the search'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(model.heaters, [savedDemo]);
      expect(find.byType(AddHeaterScreen), findsOneWidget);
    });

    testWidgets('a found heater that turns the usual PIN down leads to the '
        'PIN screen, which says why, and is added with the PIN typed', (
      tester,
    ) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      await tap(tester, semantics('Add a heater'));
      await tester.pump(const Duration(milliseconds: 300));

      await tap(tester, find.text('SIM-HEATER-2'));
      expect(find.byType(ConnectingScreen), findsOneWidget);
      await tester.pump(AppModel.simulatedConnect);
      await settle(tester);
      // The PIN screen takes the Connecting screen's place.
      expect(find.byType(ConnectingScreen), findsNothing);
      expect(find.byType(PinScreen), findsOneWidget);
      expect(model.stack.map((r) => r.key), ['heater:demo', 'add', 'pin']);
      expect(find.text('PIN needed'), findsOneWidget);
      expect(find.textContaining('turns the usual PIN, 0000, down'), findsOne);
      expect(model.heaters, [savedDemo]);
      expect(semantics('0 of 4 digits entered'), findsOneWidget);
      expectNoTextCutOff(tester, 'PIN needed');
      BigButton add() => tester.widget<BigButton>(
        find.widgetWithText(BigButton, 'Add this heater'),
      );
      expect(add().onPressed, isNull);

      await typePin(tester, '12');
      // Typing puts the usual headline back.
      expect(find.text('Heater PIN'), findsOneWidget);
      await tester.tap(semantics('Delete the last digit'));
      await tester.pump();
      expect(semantics('1 of 4 digits entered'), findsOneWidget);
      await typePin(tester, '9345');
      // A fifth digit is not taken.
      expect(semantics('4 of 4 digits entered'), findsOneWidget);
      expect(add().onPressed, isNotNull);

      await tap(tester, find.text('Add this heater'));
      expect(
        model.heaters.last,
        const SavedHeater(
          id: 'sim-2',
          name: 'SIM-HEATER-2',
          kind: HeaterKind.simulated,
          pin: '1934',
        ),
      );
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('SIM-HEATER-2'), findsOneWidget);
      expect(find.text('SIMULATED HEATER'), findsOneWidget);
    });

    testWidgets('a found heater with no PIN to try first is asked for its '
        'PIN straight away', (tester) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      model.choose(
        const FoundHeater(
          id: 'sim-9',
          name: 'SIM-HEATER-9',
          note: 'Simulated heater, for testing.',
          signal: SignalStrength.weak,
          simulated: true,
        ),
      );
      await settle(tester);
      expect(find.byType(ConnectingScreen), findsNothing);
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('Heater PIN'), findsOneWidget);
      await typePin(tester, '4071');
      await tap(tester, find.text('Add this heater'));
      expect(model.heaters.last.pin, '4071');
      expect(find.byType(HeaterScreen), findsOneWidget);
    });

    testWidgets('the demo heater is never saved twice', (tester) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      await tap(tester, semantics('Add a heater'));
      await tap(tester, find.text('Try the app without a real heater.'));
      expect(model.heaters, [savedDemo]);
      expect(find.byType(HeaterScreen), findsOneWidget);
    });

    testWidgets('not listed: the steps, the demo heater and the report link', (
      tester,
    ) async {
      final opened = <Uri>[];
      final model = await makeModel(opened: opened);
      await pumpApp(tester, model);
      await tap(tester, find.text('Allow Bluetooth'));
      await tap(tester, find.text('My heater is not listed'));
      expect(find.text('Not listed?'), findsOneWidget);
      expect(find.text('Close other heater apps'), findsOneWidget);
      expect(find.text('Wake the controller'), findsOneWidget);
      expect(find.text('Check it has Bluetooth'), findsOneWidget);

      await tap(tester, find.text('Tell us about your heater'));
      expect(opened, [
        Uri.parse('https://github.com/le-casa/aio_cdh_dart/issues/new'),
      ]);

      await tap(tester, semantics('Back to the search'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      await tap(tester, find.text('My heater is not listed'));
      await tap(tester, find.text('Try the demo heater'));
      expect(find.byType(HeaterScreen), findsOneWidget);
    });
  });

  group('all heaters', () {
    testWidgets('is where the app opens with two or more saved', (
      tester,
    ) async {
      final model = await makeModel(
        stored: storedHeaters([savedDemo, savedSimulated]),
        states: {
          AppModel.demoId: sampleState(RunPhase.running),
          'sim-1': sampleState(RunPhase.off, cabin: 9),
        },
      );
      await pumpApp(tester, model);
      expect(find.byType(HeatersScreen), findsOneWidget);
      expect(find.text('2 SAVED'), findsOneWidget);
      expect(find.text('Demo heater'), findsOneWidget);
      expect(find.text('Heating to 21 °C'), findsOneWidget);
      expect(find.text('SIM-HEATER-1'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(semantics('Cabin: 18 °C'), findsOneWidget);
      expect(semantics('Cabin: 9 °C'), findsOneWidget);

      await tap(tester, find.text('SIM-HEATER-1'));
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('SIMULATED HEATER'), findsOneWidget);

      await tap(tester, semantics('Back to all heaters'));
      expect(find.byType(HeatersScreen), findsOneWidget);
      expect(find.byType(HeaterScreen), findsNothing);

      await tap(tester, find.widgetWithText(BigButton, 'Add a heater'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      await tap(tester, semantics('Back'));
      expect(find.byType(HeatersScreen), findsOneWidget);
    });

    testWidgets('is not used with one heater', (tester) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.byType(HeatersScreen), findsNothing);
      expect(model.stack.single, isA<HeaterRoute>());
      expect(semantics('Back to all heaters'), findsNothing);
    });

    testWidgets('a card follows its heater', (tester) async {
      final model = await makeModel(
        stored: storedHeaters([savedDemo, savedSimulated]),
      );
      await pumpApp(tester, model);
      expect(find.text('Off'), findsNWidgets(2));
      (model.live('sim-1').session as StubSession).emit(
        sampleState(RunPhase.coolingDown),
      );
      await settle(tester);
      expect(find.text('Cooling down'), findsOneWidget);
    });
  });

  group('settings', () {
    Future<AppModel> open(
      WidgetTester tester, {
      List<SavedHeater> heaters = const [savedDemo],
      List<Uri>? opened,
    }) async {
      final model = await makeModel(
        stored: storedHeaters(heaters),
        opened: opened,
      );
      await pumpApp(tester, model);
      if (heaters.length > 1) await tap(tester, find.text(heaters.first.name));
      await tap(tester, semantics('Settings'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      return model;
    }

    testWidgets('the gear opens it and the chevron goes back', (tester) async {
      await open(tester);
      for (final label in ['This heater', 'Display', 'Heating', 'Service']) {
        expect(semantics(label), findsOneWidget);
      }
      await tap(tester, semantics('Back to the heater'));
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('the unit is changed here and shown on the heater', (
      tester,
    ) async {
      final model = await open(tester);
      await tap(tester, find.text('°F'));
      expect(model.unit, TemperatureUnit.fahrenheit);
      expect(model.preferences.getString('unit'), 'fahrenheit');
      await tap(tester, semantics('Back to the heater'));
      expect(semantics('Cabin: 64 °F'), findsOneWidget);
    });

    testWidgets('appearance: system, light or dark', (tester) async {
      final model = await open(tester);
      expect(find.text('System'), findsOneWidget);
      expect(backgroundOf(tester, SettingsScreen), LeFuegoTokens.light.base);

      await tap(tester, find.text('Dark'));
      expect(model.appearance, Appearance.dark);
      expect(model.preferences.getString('appearance'), 'dark');
      expect(backgroundOf(tester, SettingsScreen), LeFuegoTokens.dark.base);

      // Back to following the phone, which is in dark here.
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tap(tester, find.text('Light'));
      expect(backgroundOf(tester, SettingsScreen), LeFuegoTokens.light.base);
      await tap(tester, find.text('System'));
      expect(backgroundOf(tester, SettingsScreen), LeFuegoTokens.dark.base);
    });

    testWidgets('the name can be changed', (tester) async {
      final model = await open(tester);
      await tap(tester, find.text('Name'));
      expect(find.text('Heater name'), findsWidgets);
      BigButton save() =>
          tester.widget<BigButton>(find.widgetWithText(BigButton, 'Save'));

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(save().onPressed, isNull);

      await tester.enterText(find.byType(TextField), ' Camper ');
      await tester.pump();
      await tap(tester, find.text('Save'));
      expect(model.heaters.single.name, 'Camper');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Camper'), findsOneWidget);

      await tap(tester, semantics('Back to the heater'));
      expect(find.text('Camper'), findsOneWidget);
      // Still the demo heater, whatever it is called.
      expect(find.text('DEMO HEATER'), findsOneWidget);
    });

    testWidgets('PIN: Change opens the keypad and keeps the new PIN', (
      tester,
    ) async {
      final model = await open(
        tester,
        heaters: const [savedSimulated, savedDemo],
      );
      await tap(tester, find.text('Change'));
      expect(find.byType(PinScreen), findsOneWidget);
      await typePin(tester, '4821');
      await tap(tester, find.text('Save PIN'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(model.heater('sim-1')!.pin, '4821');
    });

    testWidgets('control switches the heater between thermostat and level', (
      tester,
    ) async {
      final model = await open(tester);
      final session = model.live(AppModel.demoId).session as StubSession;
      await tap(tester, find.text('Level'));
      expect(session.sent, [const SetHeatingMode(HeatingMode.level)]);
    });

    testWidgets('what the library cannot do yet is shown as unavailable', (
      tester,
    ) async {
      await open(tester);
      for (final label in ['High plateau mode', 'Auto start and stop']) {
        expect(
          tester
              .widget<ToggleSwitch>(
                find.byWidgetPredicate(
                  (w) => w is ToggleSwitch && w.label == label,
                ),
              )
              .onChanged,
          isNull,
        );
      }
      expect(find.byKey(const ValueKey('heating-note')), findsOneWidget);
    });

    testWidgets('about: name, version, licence and the notices', (
      tester,
    ) async {
      final opened = <Uri>[];
      await open(tester, opened: opened);
      await reveal(tester, find.text('About and open-source notices'));
      await tap(tester, find.text('About and open-source notices'));

      final name = tester.widget<Text>(
        find.byKey(const ValueKey('about-name')),
      );
      expect(name.data, "Le'Fuego");
      expect(name.style!.fontFamily, 'TenPixel');
      expect(find.text('VERSION 0.1.0'), findsOneWidget);
      expect(find.textContaining('GNU General Public License'), findsOneWidget);

      await tap(tester, find.text('Source code'));
      expect(opened, [Uri.parse('https://github.com/le-casa/le-fuego')]);

      // The notices are a long list; each is there once scrolled to.
      for (final notice in [
        '10 Pixel',
        'League Spartan',
        'Space Mono',
        'Lucide',
        'aio_cdh_dart',
        'Flutter, shared_preferences and url_launcher',
        'Full licence texts',
      ]) {
        await reveal(tester, find.text(notice));
        expect(find.text(notice), findsOneWidget);
      }
      expect(find.textContaining('Designed by MagicType'), findsOneWidget);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await settle(tester);
      await tap(tester, semantics('Back to settings'));
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('forget asks first, then goes to what is left', (tester) async {
      final model = await open(
        tester,
        heaters: const [savedDemo, savedSimulated],
      );
      Future<void> forget({required String answer}) async {
        await reveal(tester, find.text('Forget this heater'));
        await tap(tester, find.text('Forget this heater'));
        expect(find.text('Forget this heater?'), findsOneWidget);
        await tap(tester, find.text(answer));
      }

      await forget(answer: 'Cancel');
      expect(model.heaters.length, 2);
      expect(find.byType(SettingsScreen), findsOneWidget);

      // Two heaters, one forgotten: the other's own screen, with the plus.
      await forget(answer: 'Forget');
      expect(model.heaters, [savedSimulated]);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('SIM-HEATER-1'), findsOneWidget);
      expect(semantics('Add a heater'), findsOneWidget);

      // The last one forgotten: first run again.
      await tap(tester, semantics('Settings'));
      await forget(answer: 'Forget');
      expect(model.heaters, isEmpty);
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });
  });

  group('what is kept', () {
    testWidgets('heaters, unit and appearance survive a restart', (
      tester,
    ) async {
      final first = await makeModel();
      first.openDemo();
      await first.addFound(SimulatedScanner.heaters.first, pin: '2468');
      first.rename('sim-1', 'Workshop');
      first.setUnit(TemperatureUnit.fahrenheit);
      first.setAppearance(Appearance.dark);
      addTearDown(first.dispose);

      // A new model on the same storage is the app started again.
      final second = AppModel(
        preferences: await SharedPreferences.getInstance(),
      );
      addTearDown(second.dispose);
      expect(second.heaters, [
        savedDemo,
        const SavedHeater(
          id: 'sim-1',
          name: 'Workshop',
          kind: HeaterKind.simulated,
          pin: '2468',
        ),
      ]);
      expect(second.unit, TemperatureUnit.fahrenheit);
      expect(second.appearance, Appearance.dark);
      expect(second.stack.single, isA<HeatersRoute>());
    });

    testWidgets('storage that cannot be read starts at first run', (
      tester,
    ) async {
      final model = await makeModel(
        stored: {'heaters': 'not json', 'unit': 'kelvin', 'appearance': 7},
      );
      addTearDown(model.dispose);
      expect(model.heaters, isEmpty);
      expect(model.unit, TemperatureUnit.celsius);
      expect(model.appearance, Appearance.system);
      expect(model.stack.single, isA<WelcomeRoute>());
    });
  });

  group('the system back button', () {
    testWidgets('goes one screen back', (tester) async {
      final model = await makeModel(stored: storedHeaters([savedDemo]));
      await pumpApp(tester, model);
      await tap(tester, semantics('Settings'));
      expect(find.byType(SettingsScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(model.stack.single, isA<HeaterRoute>());
    });
  });

  group('the demo heater', () {
    testWidgets('runs on the simulated heater, with the developer gestures', (
      tester,
    ) async {
      final model = await makeModel(simulated: true);
      await pumpApp(tester, model);
      await tap(tester, find.text('Try a demo heater instead'));
      expect(model.live(AppModel.demoId).session, isA<FakeHeater>());
      expect(find.text('Off'), findsOneWidget);

      // A long press on the headline steps through the sample faults.
      await tester.longPress(find.text('Off'));
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      await tester.longPress(find.text('Error 08'));
      await tester.pump();
      expect(find.text('Error 09'), findsOneWidget);

      // A long press on the cabin reading switches the units.
      expect(find.textContaining('°F'), findsNothing);
      await tester.longPress(find.byKey(const ValueKey('cabin-reading')));
      await tester.pump();
      expect(find.textContaining('°F'), findsWidgets);
      expect(model.unit, TemperatureUnit.fahrenheit);
    });

    testWidgets('keeps its run time across a visit to Settings', (
      tester,
    ) async {
      final model = await makeModel(simulated: true);
      await pumpApp(tester, model);
      await tap(tester, find.text('Try a demo heater instead'));
      await model.live(AppModel.demoId).session.send(const StartHeating());
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('--'), findsOneWidget); // altitude only

      await tap(tester, semantics('Settings'));
      await tap(tester, semantics('Back to the heater'));
      // The run time is still counted, not lost with the screen.
      expect(find.text('--'), findsOneWidget);
    });
  });
}
