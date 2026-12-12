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
import 'package:lefuego/src/screens/connecting_screen.dart';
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
    DateTime Function() now = DateTime.now,
  }) async {
    model = await makeModel(
      now: now,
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

  /// From first run to a tap on the heater in reach: the app connects with
  /// the usual PIN straight away.
  Future<void> choose(WidgetTester tester) async {
    await tap(tester, find.text('Allow Bluetooth'));
    await tester.pump(const Duration(milliseconds: 300));
    await tap(tester, find.text(heaterName));
  }

  /// From first run to the PIN screen of a heater that turns the usual PIN
  /// down: three tries, four seconds apart.
  Future<void> openPin(WidgetTester tester) async {
    heater.acceptsPin = false;
    await choose(tester);
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.byType(PinScreen), findsOneWidget);
    heater.acceptsPin = true;
  }
}

/// A second and further real heaters, for the list. Made-up identifiers.
SavedHeater savedRealNo(int n) => SavedHeater(
  id: 'test-heater-$n',
  name: 'Heater000$n',
  kind: HeaterKind.real,
  pin: '0000',
  family: 'hcalory',
);

/// Several fake heaters in reach of one fake phone, each on its own link.
class Fleet {
  Fleet(int count, {String status = heating25C}) {
    for (var n = 1; n <= count; n++) {
      final id = 'test-heater-$n';
      heaters[id] = FakeHcalory(status: status);
      radio.nearby.add(hcaloryAdvert(id: id, name: 'Heater000$n'));
    }
    // The fake radio records the device before it hands out the link.
    radio.onConnect = (link) => heaters[radio.connects.last]!.attach(link);
    bluetooth = RadioBluetooth(radio);
  }

  final FakeRadio radio = FakeRadio();
  final Map<String, FakeHcalory> heaters = {};
  late final RadioBluetooth bluetooth;
  late final AppModel model;

  List<SavedHeater> get saved => [
    for (var n = 1; n <= heaters.length; n++) savedRealNo(n),
  ];

  /// The links that are open now.
  List<FakeLink> get open => [
    for (final link in radio.links)
      if (!link.closed) link,
  ];

  List<String> get commands => [
    for (final link in radio.links) ...link.commands,
  ];

  Future<void> start(WidgetTester tester, {List<SavedHeater>? saved}) async {
    model = await makeModel(
      stored: storedHeaters(saved ?? this.saved),
      bluetooth: bluetooth,
      connector: bluetooth,
      scanner: bluetooth,
    );
    await pumpApp(tester, model);
    await settle(tester);
  }
}

/// The card of the saved heater [id] in the list of all heaters.
Finder cardOf(String id) => find.byKey(ValueKey('heater-card-$id'));

Finder inCard(String id, Finder what) =>
    find.descendant(of: cardOf(id), matching: what);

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
      expect(find.text('Simulated heater, for testing.'), findsOneWidget);
      expect(find.text('Simulated, with a PIN of its own.'), findsOneWidget);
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
    testWidgets('a tap connects with the usual PIN straight away, and saves '
        'the heater when it takes it: no PIN screen', (tester) async {
      final rig = Rig();
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      await tester.pump(const Duration(milliseconds: 300));
      // Nothing has been connected by looking.
      expect(rig.radio.connects, isEmpty);

      await tester.tap(find.text(heaterName));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // A plain "Connecting", and nothing saved while the heater is asked.
      expect(find.byType(ConnectingScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
      expect(find.text('Connecting'), findsOneWidget);
      expect(find.textContaining('the usual PIN, 0000'), findsOneWidget);
      // Nothing to press on it but Back.
      expect(
        find.descendant(
          of: find.byType(ConnectingScreen),
          matching: find.byType(BigButton),
        ),
        findsNothing,
      );
      expect(rig.model.heaters, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(rig.model.heaters, [savedReal]);
      // The PIN that went out is the library's captured frame for 0000.
      expect(rig.radio.links.single.writes.first, commandHex(pinVector));

      // Its screen opens on the connection that checked the PIN.
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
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

    testWidgets('the usual PIN refused: two more tries, then the PIN '
        'screen, and nothing saved', (tester) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester);
      await rig.choose(tester);
      await tester.pump(const Duration(seconds: 1));
      // Still a plain "Connecting" between the tries.
      expect(find.byType(ConnectingScreen), findsOneWidget);
      expect(find.text('Connecting'), findsOneWidget);
      expect(rig.radio.links, hasLength(1));

      await tester.pump(const Duration(seconds: 9));
      await settle(tester);
      expect(rig.radio.links, hasLength(3));
      expect(find.byType(ConnectingScreen), findsNothing);
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('PIN needed'), findsOneWidget);
      expect(
        find.textContaining('did not take the usual PIN, 0000'),
        findsOneWidget,
      );
      expect(semantics('0 of 4 digits entered'), findsOneWidget);
      expect(rig.model.heaters, isEmpty);
      for (final link in rig.radio.links) {
        expect(link.closed, isTrue);
        expect(link.writes, [commandHex(pinVector)]);
      }
      // No more tries by itself, however long the PIN screen stays open.
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(3));
      expect(rig.radio.scanning, isFalse);
    });

    testWidgets('a PIN the owner types gets one try: refused says so, the '
        'right one adds the heater', (tester) async {
      final rig = Rig();
      await rig.start(tester);
      await rig.openPin(tester);
      expect(rig.radio.links, hasLength(3));

      rig.heater.acceptsPin = false;
      await typePin(tester, '1234');
      await tester.tap(find.text('Add this heater'));
      await tester.pump();
      // While the heater is asked, the screen says so and saves nothing.
      expect(find.text('Connecting'), findsWidgets);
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
      expect(rig.radio.links, hasLength(4));
      expect(rig.radio.links.last.closed, isTrue);
      expect(
        rig.radio.links.last.writes.first,
        withByte(commandHex(pinVector), {13: 1, 14: 2, 15: 3, 16: 4}),
      );
      // The wrong PIN is not sent again by itself.
      await tester.pump(const Duration(minutes: 1));
      expect(rig.radio.links, hasLength(4));

      // The right one, typed by the owner.
      rig.heater.acceptsPin = true;
      await typePin(tester, '4');
      expect(find.text('Heater PIN'), findsOneWidget);
      await typePin(tester, '071');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(rig.model.heaters, [
        const SavedHeater(
          id: heaterId,
          name: heaterName,
          kind: HeaterKind.real,
          pin: '4071',
          family: 'hcalory',
        ),
      ]);
      expect(rig.radio.links, hasLength(5));
      expect(rig.commands, isEmpty);
    });

    testWidgets('a heater that connects and never answers the usual PIN: '
        'three tries, then the PIN screen says what is known', (tester) async {
      final rig = Rig();
      rig.heater.answers = false;
      await rig.start(tester);
      await rig.choose(tester);
      await tester.pump(const Duration(seconds: 12));
      expect(find.byType(ConnectingScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
      expect(rig.radio.links, hasLength(3));
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('PIN needed'), findsOneWidget);
      expect(
        find.textContaining('did not let the app in with the usual PIN'),
        findsOneWidget,
      );
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.links.every((link) => link.closed), isTrue);
      expectNoTextCutOff(tester, 'PIN needed, not let in');
    });

    testWidgets('a heater that goes out of reach is not added, and no PIN '
        'is asked for: "Connecting" says so and offers another try', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester);
      await tap(tester, find.text('Allow Bluetooth'));
      // Let the search finish, then the heater goes away.
      await tester.pump(const Duration(seconds: 9));
      rig.radio.nearby.clear();
      await tap(tester, find.text(heaterName));
      expect(find.text('Connecting'), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
      await settle(tester);
      expect(find.byType(ConnectingScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
      expect(find.text('No answer'), findsOneWidget);
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.connects, isEmpty);
      expectNoTextCutOff(tester, 'no answer');
      expectTouchTargets(tester, 'no answer');
      // No retry in the background: the owner decides.
      await tester.pump(const Duration(minutes: 1));
      expect(rig.radio.scanning, isFalse);

      // Back in reach, and the owner tries again.
      rig.radio.nearby.add(hcaloryAdvert());
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(find.text('Connecting'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(rig.model.heaters, [savedReal]);
    });

    testWidgets('leaving "Connecting" calls the check off', (tester) async {
      final rig = Rig();
      rig.heater.answers = false;
      await rig.start(tester);
      await rig.choose(tester);
      await tester.pump(const Duration(seconds: 1));
      await tap(tester, semantics('Back to the search'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      await tester.pump(const Duration(minutes: 2));
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.links.single.closed, isTrue);
      expect(rig.radio.links, hasLength(1));
    });

    testWidgets('going to the background calls the check off too: no PIN '
        'is tried while the app is not in front', (tester) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester);
      await rig.choose(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(rig.radio.links, hasLength(1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(1));
      expect(rig.radio.scanning, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      // Back in front: said, with the way to try again, and nothing saved.
      expect(find.byType(ConnectingScreen), findsOneWidget);
      expect(find.text('Not connected'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(rig.model.heaters, isEmpty);
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(1));
    });

    testWidgets('leaving the PIN screen calls the check off', (tester) async {
      final rig = Rig();
      await rig.start(tester);
      await rig.openPin(tester);
      rig.heater.answers = false;
      await typePin(tester, '0000');
      await tester.tap(find.text('Add this heater'));
      await tester.pump(const Duration(seconds: 1));
      await tap(tester, semantics('Back to the search'));
      expect(find.byType(AddHeaterScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.model.heaters, isEmpty);
      expect(rig.radio.links, hasLength(4));
      expect(rig.radio.links.last.closed, isTrue);
    });

    testWidgets('the keypad rests while the heater is asked', (tester) async {
      final rig = Rig();
      await rig.start(tester);
      await rig.openPin(tester);
      rig.heater.answers = false;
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
        await rig.start(tester, phone: phone);
        await rig.openPin(tester);
        expect(find.text('PIN needed'), findsOneWidget);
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

        await answer('PIN refused', () => rig.heater.acceptsPin = false);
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

      testWidgets('every answer of "Connecting" fits ${phone.name}', (
        tester,
      ) async {
        final rig = Rig();
        rig.radio.radioState = RadioState.off;
        await rig.start(tester, phone: phone);
        // The search cannot run with Bluetooth off, so the heater is
        // chosen as a search found it earlier.
        rig.model.choose(
          FoundHeater(
            id: heaterId,
            name: heaterName,
            note: 'Recognised. Ready to add.',
            signal: SignalStrength.strong,
            family: 'hcalory',
            defaultPin: hcalory.defaultPin,
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        final status = tester.getRect(find.byType(StatusBlock));

        Future<void> answer(String headline, void Function() arrange) async {
          expect(find.text(headline), findsOneWidget);
          expectNoTextCutOff(tester, '$headline on ${phone.name}');
          expectTouchTargets(tester, '$headline on ${phone.name}');
          expect(tester.getRect(find.byType(StatusBlock)), status);
          arrange();
          await tester.tap(find.text('Try again'));
          await tester.pump(const Duration(seconds: 12));
          await settle(tester);
        }

        await answer(
          'Bluetooth is off',
          () => rig.radio.radioState = RadioState.unauthorized,
        );
        await answer(
          'Not allowed',
          () => rig.radio.radioState = RadioState.unknown,
        );
        await answer('No Bluetooth', () {
          rig.radio
            ..radioState = RadioState.on
            ..connectError = const RadioException(RadioFailure.connectFailed);
        });
        await answer('Not connected', () {
          rig.radio.connectError = const RadioException(
            RadioFailure.missingCharacteristic,
          );
        });
        await answer('Not recognised', () => rig.radio.nearby.clear());
        await answer('No answer', () {
          rig.radio
            ..connectError = null
            ..nearby.add(hcaloryAdvert());
        });
        expect(find.byType(HeaterScreen), findsOneWidget);
        expect(rig.model.heaters, [savedReal]);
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
      // At the top of the range the up arrow has nothing to choose.
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      expect(rig.commands, isEmpty);

      await tester.tap(semantics('Lower'));
      await tester.pump();
      // The number changes at once; the command follows the last tap.
      expect(semantics('Set to 39 °C, not confirmed yet'), findsOneWidget);
      expect(rig.commands, isEmpty);
      await tester.pump(const Duration(milliseconds: 700));
      // 39 °C is 102 °F: the captured 103 °F frame with its value changed.
      expect(rig.commands, [
        withByte(commandHex('Set target temperature 103 F'), {12: 102}),
      ]);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, hasLength(1));
    });

    testWidgets('twenty quick taps send one captured-shape target frame, '
        'with the final value', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(semantics('Set to 25 °C'), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await tester.tap(semantics('Raise'));
        await tester.pump(const Duration(milliseconds: 120));
      }
      // The heater's range ends at 40 °C.
      expect(semantics('Set to 40 °C, not confirmed yet'), findsOneWidget);
      // The heater kept pushing its old 25 °C the whole time.
      expect(rig.commands, isEmpty);
      await tester.pump(const Duration(milliseconds: 700));
      expect(rig.commands, [
        withByte(commandHex('Set target temperature 27 C'), {12: 40}),
      ]);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, hasLength(1));
    });

    testWidgets('dragging the scale sends one frame when the finger lifts', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      final scale = find.byKey(const ValueKey('setpoint-scale'));
      final gesture = await tester.startGesture(tester.getCenter(scale));
      // 12 px a degree: 24 px down is two degrees up.
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, 4));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(semantics('Set to 27 °C, not confirmed yet'), findsOneWidget);
      expect(rig.commands, isEmpty);
      await gesture.up();
      await tester.pump();
      // The library's captured frame for 27 °C, byte for byte.
      expect(rig.commands, [commandHex('Set target temperature 27 C')]);
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, hasLength(1));
    });

    testWidgets('a link lost before the delayed send: nothing is sent, then '
        'or after the heater is back', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 3; i++) {
        await tester.tap(semantics('Raise'));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(semantics('Set to 28 °C, not confirmed yet'), findsOneWidget);
      rig.radio.links.single.drop();
      await tester.pump();
      await tester.pump();
      expect(find.text('Not connected'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      // Found again by itself; the value chosen before is not sent now.
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(semantics('Set to 25 °C'), findsOneWidget);
      expect(rig.commands, isEmpty);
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

    testWidgets('a fault shows the code the heater sent and what it means', (
      tester,
    ) async {
      // The captured frames: heating at level 1, then the fault the
      // heater's own controller showed as E08.
      final rig = Rig(status: gearLevel1BeforeFault);
      await rig.start(
        tester,
        saved: [savedReal],
        now: () => tester.binding.clock.now(),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Heating'), findsOneWidget);
      expect(semantics('Level 1'), findsOneWidget);
      rig.heater.push(faultE08);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Error 08'), findsOneWidget);
      // The app saw the fault begin, so it counts the time in which the
      // heater ignores a start, 135 seconds for this family.
      expect(
        sentenceText(tester),
        'Flame went out. Cooling down. Try again in 2:15.',
      );
      // The frame does not say what the heater was set to, and the level
      // it ran at before is not kept on the screen.
      expect(semantics('Set to: not known'), findsOneWidget);
      expect(semantics('Level 1'), findsNothing);
      // The readings are the fault frame's own.
      expect(semantics('Cabin: 26 °C'), findsOneWidget);
      expect(semantics('Heater body: 10 °C'), findsOneWidget);
      // Both handles at rest, and locked until the time is up.
      expect(slider(tester).engaged, SliderEngaged.none);
      expect(slider(tester).locked, isTrue);
      expect(semantics('Try heating again'), findsNothing);

      // Then as after any fault: the advice, and the flame to try again.
      await tester.pump(const Duration(seconds: 135));
      expect(find.text('Error 08'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Flame went out. The heater stopped. Check there is fuel in the '
        'tank, then try again.',
      );
      expect(slider(tester).locked, isFalse);
      expect(semantics('Try heating again'), findsOneWidget);
      // Going into a fault, and the count ending, send the heater nothing.
      expect(rig.commands, isEmpty);
    });

    testWidgets('found already in a fault: one slide writes the on button '
        'once, and a heater that ignores it is explained, not asked again', (
      tester,
    ) async {
      final rig = Rig(status: faultE08);
      await rig.start(
        tester,
        saved: [savedReal],
        now: () => tester.binding.clock.now(),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Error 08'), findsOneWidget);
      // Nobody saw this fault begin, so nothing is counted and the slider
      // is not locked. Arriving in a fault sends the heater nothing.
      expect(slider(tester).locked, isFalse);
      expect(semantics('Try heating again'), findsOneWidget);
      expect(rig.commands, isEmpty);

      await slide(tester, 'Try heating again', 1);
      // The library's captured frame for the on button, byte for byte, on
      // the radio once.
      expect(rig.commands, [commandHex(buttonOnVector)]);

      // This heater goes on reporting the fault, as the real one did when
      // the button came too soon.
      await tester.pump(const Duration(seconds: 6));
      expect(
        sentenceText(tester),
        'The heater did not start. After a fault it will not start for '
        'about two minutes.',
      );
      expect(find.text('Error 08'), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(rig.commands, [commandHex(buttonOnVector)]);
    });

    testWidgets('a fault seen to begin is still counted after the link '
        'drops and comes back, and after a visit to Settings', (tester) async {
      final rig = Rig();
      await rig.start(
        tester,
        saved: [savedReal],
        now: () => tester.binding.clock.now(),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Heating'), findsOneWidget);
      // The frames of 2026-12-11: one shut-down frame, then the fault.
      rig.heater.push(stopBeforeFaultE08);
      await tester.pump(const Duration(seconds: 1));
      rig.heater.push(faultE08AsItBegan);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(sentenceText(tester), endsWith('Try again in 2:15.'));
      expect(slider(tester).locked, isTrue);
      await tester.pump(const Duration(seconds: 20));
      expect(sentenceText(tester), endsWith('Try again in 1:55.'));

      rig.radio.links.single.drop();
      await tester.pump();
      await tester.pump();
      expect(find.text('Not connected'), findsOneWidget);
      // Found again by itself, 50.5 s after the fault began and still in
      // it: the same fault.
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(find.text('Error 08'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Flame went out. Cooling down. Try again in 1:25.',
      );
      expect(slider(tester).locked, isTrue);

      // The time is the app's, not the screen's.
      await tap(tester, semantics('Settings'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tap(tester, semantics('Back to the heater'));
      expect(sentenceText(tester), contains('Try again in 1:1'));
      expect(slider(tester).locked, isTrue);

      // Reconnecting and the count ending sent nothing.
      await tester.pump(const Duration(seconds: 80));
      expect(slider(tester).locked, isFalse);
      expect(semantics('Try heating again'), findsOneWidget);
      expect(rig.commands, isEmpty);
      // One slide, one frame, across both connections.
      await slide(tester, 'Try heating again', 1);
      expect(rig.commands, [commandHex(buttonOnVector)]);
      // The app saw this fault begin and the time is up, so it does not
      // put the heater not starting down to the hold-off.
      await tester.pump(const Duration(seconds: 6));
      expect(
        sentenceText(tester),
        'The heater did not start. Check what its own controller shows '
        'before trying again.',
      );
      await tester.pump(const Duration(seconds: 30));
      expect(rig.commands, hasLength(1));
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

    testWidgets('a refused PIN: two more tries a few seconds apart, then '
        'the PIN screen, and no more tries', (tester) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 1));
      // Between the tries the screen says "Connecting", nothing else.
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('Connecting'), findsOneWidget);
      expect(rig.radio.links, hasLength(1));
      await tester.pump(const Duration(seconds: 9));
      await settle(tester);
      expect(rig.radio.links, hasLength(3));

      // The PIN screen comes up by itself, over the heater's screen.
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('PIN refused'), findsOneWidget);
      expect(
        find.textContaining('did not accept the PIN saved for it'),
        findsOneWidget,
      );
      expect(semantics('Back to the heater'), findsOneWidget);
      expectNoTextCutOff(tester, 'PIN refused, saved heater');
      // The same PIN is not tried again: not after 30 seconds, not ever.
      await tester.pump(const Duration(minutes: 10));
      expect(rig.radio.links, hasLength(3));
      expect(rig.radio.scanning, isFalse);

      // A wrong PIN typed: one try, said, and the saved PIN is kept.
      await typePin(tester, '1111');
      await tester.tap(find.text('Sign in'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('PIN refused'), findsOneWidget);
      expect(rig.radio.links, hasLength(4));
      expect(rig.model.heater(heaterId)!.pin, '0000');
      await tester.pump(const Duration(minutes: 10));
      expect(rig.radio.links, hasLength(4));

      // The right one: kept, and the heater's screen is back.
      rig.heater.acceptsPin = true;
      await typePin(tester, '4071');
      await tester.tap(find.text('Sign in'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(PinScreen), findsNothing);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(rig.model.heater(heaterId)!.pin, '4071');
      expect(rig.radio.links, hasLength(5));
      expect(
        rig.radio.links.last.writes.first,
        withByte(commandHex(pinVector), {13: 4, 14: 0, 15: 7, 16: 1}),
      );
      expect(rig.commands, isEmpty);
    });

    testWidgets('leaving the PIN screen: the heater\'s screen says why, the '
        'PIN screen does not come straight back, and nothing is tried', (
      tester,
    ) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(find.byType(PinScreen), findsOneWidget);
      await tap(tester, semantics('Back to the heater'));
      expect(find.byType(PinScreen), findsNothing);
      expect(find.text('Not connected'), findsOneWidget);
      expect(sentenceText(tester), contains('refused the PIN'));
      expect(sentenceText(tester), contains('in Settings, under PIN'));
      await tester.pump(const Duration(minutes: 5));
      expect(find.byType(PinScreen), findsNothing);
      expect(rig.radio.links, hasLength(3));

      // Coming back to the app asks again, and still tries nothing.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(find.byType(PinScreen), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(3));
    });

    testWidgets('a heater that connects and never answers the PIN: three '
        'tries, then the PIN screen says it may be the PIN or the distance', (
      tester,
    ) async {
      final rig = Rig();
      rig.heater.answers = false;
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(seconds: 45));
      await settle(tester);
      expect(rig.radio.links, hasLength(3));
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text('Not let in'), findsOneWidget);
      expect(find.textContaining('or the heater too far away'), findsOneWidget);
      expectNoTextCutOff(tester, 'not let in, saved heater');
      await tap(tester, semantics('Back to the heater'));
      expect(sentenceText(tester), contains('did not let the app in'));
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(3));
    });

    testWidgets('a heater that is only out of reach is looked for again and '
        'again, and never asked about its PIN', (tester) async {
      final rig = Rig();
      rig.radio.nearby.clear();
      await rig.start(tester, saved: [savedReal]);
      await tester.pump(const Duration(minutes: 5));
      expect(find.byType(PinScreen), findsNothing);
      expect(rig.radio.scansStarted, greaterThan(6));
      expect(rig.radio.connects, isEmpty);
      rig.radio.nearby.add(hcaloryAdvert());
      await tester.pump(const Duration(seconds: 45));
      expect(find.text('CONNECTED'), findsOneWidget);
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

  group('the list of all heaters', () {
    testWidgets('is live: a real heater is connected and its card shows '
        'its state and cabin temperature', (tester) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedDemo, savedReal]);
      expect(find.byType(HeatersScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(rig.radio.connects, [heaterId]);
      expect(inCard(heaterId, find.text(heaterName)), findsOneWidget);
      expect(inCard(heaterId, find.text('Heating to 25 °C')), findsOneWidget);
      expect(inCard(heaterId, find.text('CONNECTED')), findsOneWidget);
      expect(inCard(heaterId, semantics('Cabin: 19 °C')), findsOneWidget);
      expect(find.text('DEMO HEATER'), findsOneWidget);

      // It follows the heater.
      rig.heater.push(offAfterManualStop);
      await tester.pump();
      await tester.pump();
      expect(inCard(heaterId, find.text('Off')), findsOneWidget);
      expect(inCard(heaterId, semantics('Cabin: 32 °C')), findsOneWidget);
      expectNoTextCutOff(tester, 'live list');
      // Showing the list sent nothing but the PIN and the clock.
      await tester.pump(const Duration(minutes: 1));
      expect(rig.commands, isEmpty);
    });

    testWidgets('into a heater and back again keeps the same connection', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, saved: [savedDemo, savedReal]);
      await tester.pump(const Duration(seconds: 1));
      final link = rig.radio.links.single;

      await tap(tester, cardOf(heaterId));
      expect(rig.model.stack.last, isA<HeaterRoute>());
      // Connected already: no "Connecting" on the way in.
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(find.text('Heating'), findsOneWidget);
      expect(semantics('Cabin: 19 °C'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(rig.radio.links, hasLength(1));
      expect(link.closed, isFalse);

      await tap(tester, semantics('Back to all heaters'));
      expect(find.byType(HeatersScreen), findsOneWidget);
      expect(inCard(heaterId, find.text('CONNECTED')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(rig.radio.links, hasLength(1));
      expect(link.closed, isFalse);

      // And in again, by way of Settings and back.
      await tap(tester, cardOf(heaterId));
      await tap(tester, semantics('Settings'));
      await tap(tester, semantics('Back to the heater'));
      await tap(tester, semantics('Back to all heaters'));
      expect(rig.radio.links, hasLength(1));
      expect(link.closed, isFalse);
      expect(rig.radio.scansStarted, 1);
      // One PIN went out in all that, and no command.
      expect(
        link.writes.where((hex) => hex == commandHex(pinVector)),
        hasLength(1),
      );
      expect(rig.commands, isEmpty);
    });

    testWidgets('two real heaters are both connected at once, each on its '
        'own link', (tester) async {
      final fleet = Fleet(2);
      fleet.heaters['test-heater-2']!.status = gearLevel5;
      await fleet.start(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(fleet.radio.connects, ['test-heater-1', 'test-heater-2']);
      expect(fleet.open, hasLength(2));
      expect(fleet.radio.connectedWhileScanning, isFalse);
      expect(
        inCard('test-heater-1', find.text('Heating to 25 °C')),
        findsOneWidget,
      );
      expect(
        inCard('test-heater-2', find.text('Heating at level 5')),
        findsOneWidget,
      );
      expect(find.text('CONNECTED'), findsNWidgets(2));

      // One going away does not touch the other.
      fleet.radio.nearby.removeWhere((a) => a.id == 'test-heater-2');
      fleet.heaters['test-heater-2']!.link!.drop();
      await tester.pump();
      await tester.pump();
      expect(
        inCard('test-heater-2', find.text('Connection lost')),
        findsOneWidget,
      );
      expect(inCard('test-heater-1', find.text('CONNECTED')), findsOneWidget);
      expect(fleet.open, hasLength(1));
      await tester.pump(const Duration(minutes: 1));
      expect(fleet.commands, isEmpty);
    });

    testWidgets('a heater out of reach says so on its card, under its own '
        'name, and is found again by itself', (tester) async {
      final rig = Rig();
      rig.radio.nearby.clear();
      await rig.start(tester, saved: [savedDemo, savedReal]);
      // Looking for it, and saying so.
      expect(inCard(heaterId, find.text('Connecting')), findsOneWidget);
      expect(inCard(heaterId, find.text('CONNECTING')), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
      await tester.pump();
      expect(inCard(heaterId, find.text(heaterName)), findsOneWidget);
      expect(inCard(heaterId, find.text('Out of reach')), findsOneWidget);
      expect(inCard(heaterId, find.text('NOT CONNECTED')), findsOneWidget);
      // No reading is shown for it.
      expect(inCard(heaterId, semantics('Cabin: no reading')), findsOneWidget);
      expectNoTextCutOff(tester, 'out of reach');

      rig.radio.nearby.add(hcaloryAdvert());
      await tester.pump(const Duration(seconds: 20));
      await tester.pump();
      expect(inCard(heaterId, find.text('CONNECTED')), findsOneWidget);
    });

    testWidgets('Bluetooth off is said on the card', (tester) async {
      final rig = Rig();
      rig.radio.radioState = RadioState.off;
      await rig.start(tester, saved: [savedDemo, savedReal]);
      await tester.pump(const Duration(seconds: 1));
      expect(inCard(heaterId, find.text('Bluetooth is off')), findsOneWidget);
      // The demo heater next to it carries on.
      expect(find.text('DEMO HEATER'), findsOneWidget);
    });

    testWidgets('a heater that refuses its PIN: the card says "PIN needed" '
        'and leads to the PIN screen, not to a screen of dashes', (
      tester,
    ) async {
      final rig = Rig();
      rig.heater.acceptsPin = false;
      await rig.start(tester, saved: [savedDemo, savedReal]);
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      // The list is not interrupted by a PIN screen of its own accord.
      expect(find.byType(HeatersScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
      expect(inCard(heaterId, find.text('PIN needed')), findsOneWidget);
      expect(inCard(heaterId, find.text('NOT CONNECTED')), findsOneWidget);
      expect(rig.radio.links, hasLength(3));

      await tap(tester, cardOf(heaterId));
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.byType(HeaterScreen), findsNothing);
      expect(find.text('PIN refused'), findsOneWidget);
      expect(semantics('Back to all heaters'), findsOneWidget);
      await tap(tester, semantics('Back to all heaters'));
      expect(find.byType(HeatersScreen), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(rig.radio.links, hasLength(3));

      // With the right PIN the heater's own screen follows, over the list.
      await tap(tester, cardOf(heaterId));
      rig.heater.acceptsPin = true;
      await typePin(tester, '4071');
      await tester.tap(find.text('Sign in'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(rig.model.stack.map((r) => r.key), [
        'heaters',
        'heater:$heaterId',
      ]);
      expect(rig.model.heater(heaterId)!.pin, '4071');
      await tap(tester, semantics('Back to all heaters'));
      expect(inCard(heaterId, find.text('CONNECTED')), findsOneWidget);
    });

    testWidgets('background: every connection is let go; foreground: all '
        'are opened again', (tester) async {
      final fleet = Fleet(2);
      await fleet.start(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(fleet.open, hasLength(2));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(fleet.open, isEmpty);
      final written = [
        for (final link in fleet.radio.links) link.writes.length,
      ];
      await tester.pump(const Duration(minutes: 10));
      expect(fleet.radio.links, hasLength(2));
      expect(fleet.radio.scanning, isFalse);
      expect([
        for (final link in fleet.radio.links) link.writes.length,
      ], written);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(fleet.open, hasLength(2));
      expect(find.text('CONNECTED'), findsNWidgets(2));
      expect(fleet.commands, isEmpty);
    });

    testWidgets('at most four are connected at once; a fifth says "Open to '
        'connect" and is connected when it is opened', (tester) async {
      final fleet = Fleet(5);
      await fleet.start(tester);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(AppModel.maxLinks, 4);
      expect(fleet.open, hasLength(4));
      expect(fleet.radio.connects, [
        'test-heater-1',
        'test-heater-2',
        'test-heater-3',
        'test-heater-4',
      ]);
      await tester.scrollUntilVisible(
        cardOf('test-heater-5'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(
        inCard('test-heater-5', find.text('Open to connect')),
        findsOneWidget,
      );
      expect(
        inCard('test-heater-5', find.text('NOT CONNECTED')),
        findsOneWidget,
      );
      // It is not looked for in the meantime.
      await tester.pump(const Duration(minutes: 2));
      expect(fleet.radio.connects, hasLength(4));

      // Opening it connects it; the last of the others gives way.
      await tap(tester, cardOf('test-heater-5'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(HeaterScreen), findsOneWidget);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(fleet.radio.connects.last, 'test-heater-5');
      expect(fleet.open, hasLength(4));
      expect(fleet.heaters['test-heater-4']!.link!.closed, isTrue);
      expect(fleet.heaters['test-heater-1']!.link!.closed, isFalse);
      expect(fleet.commands, isEmpty);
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
