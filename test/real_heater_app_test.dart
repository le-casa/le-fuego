import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/app_model.dart';
import 'package:lefuego/src/app/routes.dart';
import 'package:lefuego/src/app/saved_heater.dart';
import 'package:lefuego/src/bluetooth/heater_scanner.dart';
import 'package:lefuego/src/bluetooth/radio.dart';
import 'package:lefuego/src/bluetooth/radio_bluetooth.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/slide_control.dart';
import 'package:lefuego/src/screens/add_heater_screen.dart';
import 'package:lefuego/src/screens/heaters_screen.dart';
import 'package:lefuego/src/screens/pin_screen.dart';
import 'package:lefuego/src/screens/settings_screen.dart';
import 'package:lefuego/src/ui/kit.dart';

import 'support/bluetooth.dart';
import 'support/harness.dart';

Finder semantics(String label) => find.bySemanticsLabel(label);

/// The slider on the heater screen, as the screen set it up.
SlideControl slider(WidgetTester tester) =>
    tester.widget<SlideControl>(find.byType(SlideControl));

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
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

/// A real heater as the app saves it. The identifier and the name are made
/// up for the tests.
const savedReal = SavedHeater(
  id: heaterId,
  name: heaterName,
  kind: HeaterKind.real,
  pin: '0000',
  family: 'hcalory',
);

/// The whole app on a fake phone radio, with a fake Hcalory heater in
/// reach that answers with the library's captured frames.
class Rig {
  Rig({String status = heating25C}) : heater = FakeHcalory(status: status) {
    radio.nearby.add(hcaloryAdvert());
    radio.onConnect = heater.attach;
    bluetooth = RadioBluetooth(radio);
  }

  final FakeRadio radio = FakeRadio();
  final FakeHcalory heater;
  late final RadioBluetooth bluetooth;
  late final AppModel model;

  /// Every command frame written on any connection. The PIN and the clock,
  /// which the library's session sends to open and hold the link, are not
  /// commands.
  List<String> get commands => [
    for (final link in radio.links) ...link.commands,
  ];

  Future<void> start(
    WidgetTester tester, {
    List<SavedHeater> saved = const [],
    bool withSimulated = false,
    Phone phone = Phone.prototype,
  }) async {
    model = await makeModel(
      stored: storedHeaters(saved),
      bluetooth: bluetooth,
      connector: bluetooth,
      scanner: withSimulated
          ? WithSimulated(
              bluetooth,
              simulated: const SimulatedScanner(
                step: Duration(milliseconds: 100),
              ),
            )
          : bluetooth,
    );
    await pumpApp(tester, model, phone: phone);
    await settle(tester);
  }

  /// From first run to the PIN screen of the heater in reach.
  Future<void> openPin(WidgetTester tester) async {
    await tap(tester, find.text('Allow Bluetooth'));
    await tester.pump(const Duration(milliseconds: 300));
    await tap(tester, find.text(heaterName));
  }
}

/// A real heater in the whole app: finding it, adding it with its PIN,
/// and its screen as the link comes and goes. The phone's radio and the
/// heater are fakes; the frames are the library's captured ones.
void main() {
  setUpAll(loadAppFonts);

  group('finding a heater', () {
    testWidgets('a heater in reach is listed by its advertised name', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      expect(find.text('Searching'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(heaterName), findsOneWidget);
      expect(find.text('Recognised. Ready to add.'), findsOneWidget);
      expect(find.byType(SignalBars), findsOneWidget);
      expect(find.text('Bluetooth heaters will appear here.'), findsNothing);

      await tester.pump(const Duration(seconds: 8));
      expect(find.text('1 found'), findsOneWidget);
      expect(rig.radio.scanning, isFalse);
      // Looking connected to nothing and wrote nothing.
      expect(rig.radio.connects, isEmpty);
    });

    testWidgets('other Bluetooth devices nearby are not listed', (
      tester,
    ) async {
      final rig = Rig();
      rig.radio.nearby
        ..clear()
        ..add(
          hcaloryAdvert(
            id: 'speaker',
            name: 'Speaker',
            services: ['0000180f-0000-1000-8000-00805f9b34fb'],
          ),
        );
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('None found'), findsOneWidget);
      expect(find.text('Speaker'), findsNothing);
      expect(find.text('Bluetooth heaters will appear here.'), findsOneWidget);
    });

    testWidgets('a plain release build lists real heaters only', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('SIM-HEATER-1'), findsNothing);
      expect(find.textContaining('Simulated'), findsNothing);
    });

    testWidgets('a developer build adds the simulated ones, labelled', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, withSimulated: true);
      await tap(tester, find.text('Allow Bluetooth'));
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('3 found'), findsOneWidget);
      expect(find.text(heaterName), findsOneWidget);
      expect(find.text('Recognised. Ready to add.'), findsOneWidget);
      expect(find.text('SIM-HEATER-1'), findsOneWidget);
      expect(find.text('SIM-HEATER-2'), findsOneWidget);
      expect(find.text('Simulated heater, for testing.'), findsNWidgets(2));
    });

    testWidgets('first run asks the phone for Bluetooth, once', (tester) async {
      final rig = Rig();
      rig.radio.radioState = RadioState.unauthorized;
      await rig.start(tester);
      expect(rig.radio.stateAsked, 0);
      expect(rig.radio.authorizeAsked, 0);
      await tap(tester, find.text('Allow Bluetooth'));
      expect(rig.radio.authorizeAsked, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(heaterName), findsOneWidget);
    });

    testWidgets('Bluetooth refused: said plainly, with the way to settings, '
        'and looked at again on coming back', (tester) async {
      final rig = Rig();
      rig.radio
        ..radioState = RadioState.unauthorized
        ..grants = false;
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Not allowed'), findsOneWidget);
      expect(find.text('Searching'), findsNothing);
      expect(find.text(heaterName), findsNothing);
      expect(rig.radio.scansStarted, 0);

      await tap(tester, find.text("Open the phone's settings"));
      expect(rig.radio.settingsOpened, 1);
      // Allowed in the phone's settings, then back to the app.
      rig.radio.radioState = RadioState.on;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(heaterName), findsOneWidget);
      // The demo heater was there throughout.
      expect(find.text('Demo heater'), findsOneWidget);
    });

    testWidgets('Bluetooth switched off: said as that, not as refused', (
      tester,
    ) async {
      final rig = Rig();
      rig.radio.radioState = RadioState.off;
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      expect(find.text('Bluetooth is off'), findsOneWidget);
      expect(find.text('Not allowed'), findsNothing);
      expect(rig.radio.authorizeAsked, 0);
      expect(rig.radio.scansStarted, 0);

      rig.radio.radioState = RadioState.on;
      await tap(tester, find.text('Search again'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(heaterName), findsOneWidget);
    });
  });

  group('adding a heater', () {
    testWidgets('asks for the PIN, checks it with the heater, then saves', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester);
      await rig.openPin(tester);
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('Heater PIN'), findsOneWidget);
      // The factory PIN is offered as a hint, not typed for the owner.
      expect(find.textContaining('it is 0000'), findsOneWidget);
      expect(semantics('0 of 4 digits entered'), findsOneWidget);
      // Nothing has been connected yet, and nothing is saved.
      expect(rig.radio.connects, isEmpty);
      expect(rig.model.heaters, isEmpty);

      await typePin(tester, '0000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump();
      // While the heater is asked, the screen says so and saves nothing.
      expect(find.text('Connecting'), findsWidgets);
      expect(rig.model.heaters, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(rig.model.heaters, [savedReal]);
      expect(rig.radio.links.single.writes.first, commandHex(pinVector));

      // Its screen opens on the connection that checked the PIN.
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text(heaterName), findsOneWidget);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(find.text('Heating'), findsOneWidget);
      expect(semantics('Cabin: 19 °C'), findsOneWidget);
      expect(semantics('Set to 25 °C'), findsOneWidget);
      expect(rig.radio.links, hasLength(1));
      expect(rig.radio.links.single.closed, isFalse);
      // Adding sent no command.
      expect(rig.commands, isEmpty);
    });

    testWidgets('a refused PIN says so, saves nothing, and can be tried '
        'again', (tester) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester);
      await rig.openPin(tester);
      await typePin(tester, '1234');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);

      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('PIN refused'), findsOneWidget);
      expect(
        find.textContaining('The heater did not accept that PIN'),
        findsOneWidget,
      );
      expect(rig.model.heaters, isEmpty);
      // The digits are cleared for another go, and the link was let go.
      expect(semantics('0 of 4 digits entered'), findsOneWidget);
      expect(rig.radio.links.single.closed, isTrue);
      // The wrong PIN is not sent again by itself.
      await tester.pump(const Duration(minutes: 1));
      expect(rig.radio.links, hasLength(1));

      // The right one, typed by the owner.
      rig.heater.acceptsPin = true;
      await typePin(tester, '0');
      expect(find.text('Heater PIN'), findsOneWidget);
      await typePin(tester, '000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(rig.model.heaters, [savedReal]);
      expect(rig.commands, isEmpty);
    });

    testWidgets('a heater that goes out of reach is not added', (tester) async {
      final rig = Rig();
      await rig.start(tester);
      await rig.openPin(tester);
      // Let the search on the screen underneath finish, then the heater
      // goes away.
      await tester.pump(const Duration(seconds: 9));
      rig.radio.nearby.clear();
      await typePin(tester, '0000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 11));
      await settle(tester);
      expect(find.text('No answer'), findsOneWidget);
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.connects, isEmpty);
      // No retry in the background: the owner decides.
      await tester.pump(const Duration(minutes: 1));
      expect(rig.radio.scanning, isFalse);
    });

    testWidgets('a heater that connects and gives no reading is not added', (
      tester,
    ) async {
      final rig = Rig();
      rig.heater.answers = false;
      await rig.start(tester);
      await rig.openPin(tester);
      await typePin(tester, '0000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 12));
      await settle(tester);
      expect(find.text('Not let in'), findsOneWidget);
      expect(find.textContaining('The PIN may be wrong'), findsOneWidget);
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.links.single.closed, isTrue);
    });

    testWidgets('leaving the PIN screen calls the check off', (tester) async {
      final rig = Rig();
      rig.heater.answers = false;
      await rig.start(tester);
      await rig.openPin(tester);
      await typePin(tester, '0000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 1));
      await tap(tester, semantics('Back to the search'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.links.single.closed, isTrue);
      expect(rig.radio.links, hasLength(1));
    });

    testWidgets('the keypad rests while the heater is asked', (tester) async {
      final rig = Rig();
      rig.heater.answers = false;
      await rig.start(tester);
      await rig.openPin(tester);
      await typePin(tester, '0000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.widget<BigButton>(find.byType(BigButton)).onPressed,
        isNull,
      );
      await tester.tap(semantics('Delete the last digit'), warnIfMissed: false);
      await tester.pump();
      expect(semantics('4 of 4 digits entered'), findsOneWidget);
      expectNoTextCutOff(tester, 'checking the PIN');
      await tap(tester, semantics('Back to the search'));
    });

    for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
      testWidgets('every answer of the PIN screen fits ${phone.name}', (
        tester,
      ) async {
        final rig = Rig();
        rig.heater.acceptsPin = false;
        await rig.start(tester, phone: phone);
        await rig.openPin(tester);
        expectNoTextCutOff(tester, 'PIN on ${phone.name}');
        expectTouchTargets(tester, 'PIN on ${phone.name}');
        final cells = tester.getRect(find.byKey(const ValueKey('pin-cell-0')));

        Future<void> answer(String headline, void Function() arrange) async {
          arrange();
          await typePin(tester, '0000');
          await tester.tap(find.text('Add this heater'));
          await tester.pump(const Duration(seconds: 12));
          await settle(tester);
          expect(find.text(headline), findsOneWidget);
          expectNoTextCutOff(tester, '$headline on ${phone.name}');
          expect(
            tester.getRect(find.byKey(const ValueKey('pin-cell-0'))),
            cells,
            reason: headline,
          );
        }

        await answer('PIN refused', () {});
        await answer('Not let in', () => rig.heater.answers = false);
        await answer(
          'Bluetooth is off',
          () => rig.radio.radioState = RadioState.off,
        );
        await answer(
          'Not allowed',
          () => rig.radio.radioState = RadioState.unauthorized,
        );
        await answer(
          'No Bluetooth',
          () => rig.radio.radioState = RadioState.unknown,
        );
        await answer('Not connected', () {
          rig.radio
            ..radioState = RadioState.on
            ..connectError = const RadioException(RadioFailure.connectFailed);
        });
        await answer('Not recognised', () {
          rig.radio.connectError = const RadioException(
            RadioFailure.missingCharacteristic,
          );
        });
        await tester.pump(const Duration(seconds: 9));
        await answer('No answer', () => rig.radio.nearby.clear());
        expect(rig.model.heaters, isEmpty);
      });
    }
  });

  group('a saved heater', () {
    testWidgets('is connected when the app opens, and nothing is sent', (
      tester,
    ) async {
      final rig = Rig(status: gearLevel5);
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(find.text('LEVEL'), findsOneWidget);
      expect(semantics('Level 5'), findsOneWidget);
      // It was found running: when it started is not known.
      expect(semantics('Run time: not known'), findsOneWidget);
      expect(rig.radio.authorizeAsked, 0);
      await tester.pump(const Duration(minutes: 2));
      expect(rig.commands, isEmpty);
    });

    testWidgets('looks for the heater before it is found', (tester) async {
      final rig = Rig();
      rig.radio.nearby.clear();
      await rig.start(tester, saved: [savedReal]);
      expect(find.text('Connecting'), findsOneWidget);
      expect(find.text('CONNECTING'), findsOneWidget);
      expect(semantics('Cabin: no reading'), findsOneWidget);
      expect(slider(tester).locked, isTrue);
      expect(slider(tester).engaged, SliderEngaged.none);
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('Not connected'), findsOneWidget);
      expect(find.text('NOT CONNECTED'), findsOneWidget);
    });

    testWidgets('link lost: the "Not connected" look, then back by itself', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Heating'), findsOneWidget);

      rig.radio.links.single.drop();
      rig.radio.nearby.clear();
      await tester.pump();
      await tester.pump();
      expect(find.text('Not connected'), findsOneWidget);
      expect(find.text('NOT CONNECTED'), findsOneWidget);
      expect(semantics('Cabin: no reading'), findsOneWidget);
      expect(semantics('Set to: not known'), findsOneWidget);
      expect(find.text('--'), findsNWidgets(4));
      expect(slider(tester).locked, isTrue);
      // The heater was heating when it went out of reach. No handle is
      // left engaged, and a slide sends nothing.
      expect(slider(tester).engaged, SliderEngaged.none);
      await slide(tester, 'Start heating', 1);
      await tester.tap(semantics('Raise'), warnIfMissed: false);

      // Back in reach: found on a later try, with no tap.
      rig.heater.status = offAfterManualStop;
      await tester.pump(const Duration(seconds: 13));
      rig.radio.nearby.add(hcaloryAdvert());
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(semantics('Cabin: 32 °C'), findsOneWidget);
      expect(slider(tester).locked, isFalse);
      // The heater was heating to 25 before; nothing was put back.
      expect(rig.commands, isEmpty);
    });

    testWidgets('background: the connection is let go; foreground: it is '
        'opened again at once', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      final first = rig.radio.links.single;

      // The app switcher or a system sheet is not the background.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(first.closed, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(first.closed, isTrue);
      final written = first.writes.length;
      await tester.pump(const Duration(minutes: 10));
      expect(rig.radio.links, hasLength(1));
      expect(rig.radio.scanning, isFalse);
      expect(first.writes, hasLength(written));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(rig.radio.links, hasLength(2));
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(rig.commands, isEmpty);
    });

    testWidgets('sliding the flame back sends the captured off frame, once', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(slider(tester).engaged, SliderEngaged.heat);
      // Not far enough is no stop at all.
      await slide(tester, 'Stop heating', -0.74);
      expect(rig.commands, isEmpty);
      await slide(tester, 'Stop heating', -0.76);
      expect(rig.commands, [commandHex(buttonOffVector)]);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, [commandHex(buttonOffVector)]);
    });

    testWidgets('standby: the flame handle is engaged, and sliding it back '
        'sends the off frame, once', (tester) async {
      final rig = Rig(status: standbyAfterAutoStop);
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Standby'), findsOneWidget);
      // Opening the screen on a heater in standby sent nothing.
      expect(rig.commands, isEmpty);
      expect(slider(tester).engaged, SliderEngaged.hold);
      expect(slider(tester).locked, isFalse);
      // No second start is offered, and no fan.
      expect(semantics('Start heating'), findsNothing);
      expect(semantics('Run the fan only'), findsNothing);
      await slide(tester, 'Switch the heater off', -1);
      expect(rig.commands, [commandHex(buttonOffVector)]);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, [commandHex(buttonOffVector)]);
    });

    testWidgets('a state byte the library cannot read: the flame handle is '
        'engaged, and sliding it back sends the off frame, once', (
      tester,
    ) async {
      // Never captured: a captured frame with bit 3 of its state byte set,
      // which the library reads as an unknown state.
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      rig.heater.link!.notify(withByte(statusHex(heating25C), {20: 0x08}));
      rig.heater.keepsTalking = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Unknown state'), findsOneWidget);
      expect(slider(tester).engaged, SliderEngaged.hold);
      expect(semantics('Start heating'), findsNothing);
      expect(semantics('Run the fan only'), findsNothing);
      expect(rig.commands, isEmpty);
      await slide(tester, 'Switch the heater off', -1);
      expect(rig.commands, [commandHex(buttonOffVector)]);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, [commandHex(buttonOffVector)]);
    });

    testWidgets('cooling down: the slider is locked and sends nothing', (
      tester,
    ) async {
      final rig = Rig(status: shutDownManual);
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Cooling down'), findsOneWidget);
      expect(slider(tester).locked, isTrue);
      await slide(tester, 'Start heating', 1);
      await slide(tester, 'Run the fan only', -1);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, isEmpty);
    });

    testWidgets('an arrow sends one target, in the heater\'s own unit', (
      tester,
    ) async {
      // The heater is in Fahrenheit at 104 °F; the app shows Celsius.
      final rig = Rig(status: heating104F);
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(semantics('Set to 40 °C'), findsOneWidget);
      await tester.tap(semantics('Lower'));
      await tester.pump();
      // 39 °C is 102 °F: the captured 103 °F frame with its value changed.
      expect(rig.commands, [
        withByte(commandHex('Set target temperature 103 F'), {12: 102}),
      ]);
      // At the top of the range the up arrow has nothing to send.
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      await tester.pump();
      expect(rig.commands, hasLength(1));
    });

    testWidgets('a command that fails on the way is said and not repeated', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      rig.radio.links.single.writeError = StateError('the write failed');
      await slide(tester, 'Stop heating', -1);
      expect(sentenceText(tester), startsWith('Not confirmed. Stop may not'));
      expect(find.text('Heating'), findsOneWidget);
      rig.radio.links.single.writeError = null;
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, isEmpty);
    });

    testWidgets('fan only: the fan level cannot be set, and is not offered', (
      tester,
    ) async {
      final rig = Rig(status: fanOnlyLevel10);
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Fan only'), findsOneWidget);
      expect(semantics('Fan level 10'), findsOneWidget);
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      await tester.tap(semantics('Lower'), warnIfMissed: false);
      await tester.pump();
      expect(rig.commands, isEmpty);
      expect(sentenceText(tester), isNot(contains('Not sent')));
      // The fan handle stops it.
      expect(slider(tester).engaged, SliderEngaged.fan);
      await slide(tester, 'Stop the fan', 1);
      expect(rig.commands, [commandHex(buttonOffVector)]);
    });

    testWidgets('a fault shows the code the heater sent, carefully', (
      tester,
    ) async {
      // No fault has been captured. The library reads a state byte with a
      // high half of f as a fault with its code in byte 22, from a source;
      // this is a captured frame with those two bytes changed.
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      rig.heater.link!.notify(
        withByte(statusHex(heating25C), {20: 0xF0, 22: 0x03}),
      );
      rig.heater.keepsTalking = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Error 03'), findsOneWidget);
      expect(sentenceText(tester), startsWith('Fault code E03. It may mean'));
      expect(sentenceText(tester), contains('not confirmed for this heater'));
      // As after any fault: both handles at rest, the flame to try again.
      expect(slider(tester).engaged, SliderEngaged.none);
      expect(slider(tester).locked, isFalse);
      expect(semantics('Try heating again'), findsOneWidget);
      expect(rig.commands, isEmpty);
    });

    testWidgets('Settings: control is offered only when the heater can take '
        'it', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      await tap(tester, semantics('Settings'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      Segmented<HeatingMode> control() => tester.widget<Segmented<HeatingMode>>(
        find.byType(Segmented<HeatingMode>),
      );
      await tester.scrollUntilVisible(
        find.text('Control'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      // Heating in temperature mode: the switch works, and sends the
      // captured gear-mode button.
      expect(control().value, HeatingMode.temperature);
      expect(control().onChanged, isNotNull);
      await tester.tap(find.text('Level'));
      await tester.pump();
      expect(rig.commands, [commandHex(buttonGearVector)]);

      // Off: the heater reports no mode and the driver takes no switch.
      rig.heater.push(offAfterManualStop);
      await tester.pump();
      await tester.pump();
      expect(control().onChanged, isNull);
      await tester.tap(find.text('Thermostat'), warnIfMissed: false);
      await tester.pump();
      expect(rig.commands, hasLength(1));

      // Not connected: locked too. The link stays wanted under Settings.
      rig.radio.nearby.clear();
      rig.heater.link!.drop();
      await tester.pump();
      await tester.pump();
      expect(control().onChanged, isNull);
      expect(control().value, isNull);
    });

    testWidgets('Settings: a new PIN is the one the app signs in with next', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      await tap(tester, semantics('Settings'));
      await tap(tester, find.text('PIN'));
      expect(find.textContaining("the heater's own PIN stays"), findsOneWidget);
      await typePin(tester, '4071');
      await tap(tester, find.text('Save PIN'));
      await tester.pump(const Duration(seconds: 1));
      expect(rig.model.heater(heaterId)!.pin, '4071');
      expect(rig.radio.links, hasLength(2));
      expect(rig.radio.links.first.closed, isTrue);
      expect(
        rig.radio.links.last.writes.first,
        withByte(commandHex(pinVector), {13: 4, 14: 0, 15: 7, 16: 1}),
      );
    });

    testWidgets('a refused PIN on a saved heater points to Settings', (
      tester,
    ) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Not connected'), findsOneWidget);
      expect(sentenceText(tester), contains('refused the PIN'));
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(1));
    });

    testWidgets('forgetting it lets the connection go', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      rig.model.forget(heaterId);
      await settle(tester);
      expect(rig.radio.links.single.closed, isTrue);
      expect(rig.model.heaters, isEmpty);
      await tester.pump(const Duration(minutes: 1));
      expect(rig.radio.links, hasLength(1));
    });

    testWidgets('survives a restart with its family and PIN', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      expect(rig.model.heaters.single, savedReal);
      expect(rig.model.heaters.single.family, 'hcalory');
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('with the demo heater saved too', () {
    testWidgets('in the list a real heater is not connected, and says so', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedDemo, savedReal]);
      expect(find.byType(HeatersScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(rig.radio.connects, isEmpty);
      expect(find.text('NOT CONNECTED'), findsOneWidget);
      expect(find.text('DEMO HEATER'), findsOneWidget);
      final card = find.byKey(const ValueKey('heater-card-$heaterId'));
      expect(
        find.descendant(of: card, matching: find.text('Not connected')),
        findsOneWidget,
      );

      // Opening it connects; going back lets go.
      await tap(tester, card);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(rig.model.stack.last, isA<HeaterRoute>());
      await tap(tester, semantics('Back to all heaters'));
      await tester.pump();
      expect(rig.radio.links.single.closed, isTrue);
      expect(find.text('NOT CONNECTED'), findsOneWidget);
    });

    testWidgets('the demo heater uses no Bluetooth', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedDemo]);
      expect(find.text('DEMO HEATER'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(rig.radio.stateAsked, 0);
      expect(rig.radio.scansStarted, 0);
    });
  });
}
