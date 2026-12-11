import 'dart:ui' show Tristate;

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/heater/error_copy.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/slide_control.dart';
import 'package:lefuego/src/theme/tokens.dart';

import 'support/harness.dart';

Finder semantics(String label) => find.bySemanticsLabel(label);

Rect rectOf(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

const zones = ['zone-header', 'zone-status', 'zone-cabin', 'zone-readings'];

/// What an Hcalory heater can be asked to do, as its driver says: levels,
/// targets and fan only, but no fan level.
const HeaterCapabilities hcaloryCan = HcalorySession.heaterCapabilities;

/// A fault as an Hcalory heater would report it: `E` and two digits.
HeaterError code(int number, HeaterErrorCategory category) => HeaterError(
  category: category,
  rawCode: number,
  displayCode: 'E${number.toString().padLeft(2, '0')}',
);

/// A stand-in session with a real heater's capabilities.
StubSession realStub(HeaterState state) => StubSession(
  state,
  capabilities: hcaloryCan,
  description: const HeaterDescription(
    family: 'hcalory',
    displayName: 'Heater0000',
  ),
);

/// The heater screen of a real heater: what it shows as the link comes and
/// goes, what it lets the owner tap, and what it says when a command does
/// not go through. The session is a stand-in whose state the test sets.
void main() {
  setUpAll(loadAppFonts);

  bool enabled(WidgetTester tester, String label) =>
      tester.getSemantics(semantics(label)).flagsCollection.isEnabled ==
      Tristate.isTrue;

  group('the link', () {
    testWidgets('connected: the reading, a green dot and "Connected"', (
      tester,
    ) async {
      final session = realStub(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(find.text('Heating'), findsOneWidget);
      expect(semantics('Cabin: 18 °C'), findsOneWidget);
      expect(
        HeaterSource.real.dot(LeFuegoTokens.light, HeaterLink.connected),
        LeFuegoTokens.light.ok,
      );
    });

    for (final link in [HeaterLink.connecting, HeaterLink.lost]) {
      testWidgets('${link.name}: dashes, grey arrows, locked slider', (
        tester,
      ) async {
        // The session still holds its last reading: heating at 18 °C.
        final session = realStub(sampleState(RunPhase.running));
        await pumpHeaterScreen(tester, session, source: HeaterSource.real);
        session.setLink(link);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        final connecting = link == HeaterLink.connecting;
        expect(
          find.text(connecting ? 'Connecting' : 'Not connected'),
          findsOneWidget,
        );
        expect(
          find.text(connecting ? 'CONNECTING' : 'NOT CONNECTED'),
          findsOneWidget,
        );
        expect(find.text('CONNECTED'), findsNothing);
        expect(find.text('Heating'), findsNothing);
        // No old reading anywhere.
        expect(semantics('Cabin: no reading'), findsOneWidget);
        expect(semantics('Set to: not known'), findsOneWidget);
        expect(find.text('--'), findsNWidgets(4));
        expect(find.textContaining('13.1'), findsNothing);
        // The plain background, not the heating wash.
        final t = LeFuegoTokens.light;
        expect(
          HeaterView(
            state: session.state,
            capabilities: hcaloryCan,
            unit: TemperatureUnit.celsius,
            link: link,
          ).look.background(t),
          t.base,
        );
        // Nothing can be asked of a heater that is not there.
        expect(enabled(tester, 'Raise'), isFalse);
        expect(enabled(tester, 'Lower'), isFalse);
        expect(
          tester.widget<SlideControl>(find.byType(SlideControl)).locked,
          isTrue,
        );
        await tester.tap(semantics('Raise'), warnIfMissed: false);
        expect(session.sent, isEmpty);
        // The sentence does not say the heater stopped.
        expect(sentenceText(tester), contains('carries on as it was'));
      });
    }

    testWidgets('back in reach, the reading returns', (tester) async {
      final session = realStub(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      session.setLink(HeaterLink.lost);
      await tester.pump();
      expect(find.text('Not connected'), findsOneWidget);
      session.emit(sampleState(RunPhase.off, cabin: 16));
      session.setLink(HeaterLink.connected);
      await tester.pump();
      expect(find.text('Off'), findsOneWidget);
      expect(semantics('Cabin: 16 °C'), findsOneWidget);
      expect(
        tester.widget<SlideControl>(find.byType(SlideControl)).locked,
        isFalse,
      );
    });

    testWidgets('why it is not connected is said in plain words', (
      tester,
    ) async {
      final problem = ValueNotifier<LinkProblem?>(null);
      addTearDown(problem.dispose);
      final session = realStub(sampleState(RunPhase.off));
      await pumpHeaterScreen(
        tester,
        session,
        source: HeaterSource.real,
        problem: problem,
      );
      session.setLink(HeaterLink.lost);
      const says = {
        LinkProblem.bluetoothOff: 'Bluetooth is off on this phone',
        LinkProblem.bluetoothDenied: 'not allowed to use Bluetooth',
        LinkProblem.bluetoothUnavailable: 'Bluetooth is not answering',
        LinkProblem.pinRefused: 'refused the PIN',
        LinkProblem.notAHeater: 'does not answer like a heater',
        LinkProblem.notFound: 'Can’t reach the heater',
        LinkProblem.connectFailed: 'Can’t reach the heater',
        LinkProblem.noAnswer: 'Can’t reach the heater',
        LinkProblem.lost: 'Can’t reach the heater',
      };
      expect(says.keys, containsAll(LinkProblem.values));
      for (final MapEntry(key: why, value: words) in says.entries) {
        problem.value = why;
        await tester.pump();
        expect(sentenceText(tester), contains(words), reason: why.name);
        expect(find.text('Not connected'), findsOneWidget);
        expectNoTextCutOff(tester, why.name);
      }
    });

    testWidgets('the demo heater has no link line of its own', (tester) async {
      final session = StubSession(sampleState(RunPhase.off));
      await pumpHeaterScreen(tester, session);
      expect(find.text('DEMO HEATER'), findsOneWidget);
    });
  });

  group('no separate stop key', () {
    testWidgets('the headline has the full width in every phase, and the '
        'slider is the only thing that stops', (tester) async {
      final session = realStub(sampleState(RunPhase.off));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      for (final phase in RunPhase.values) {
        for (final mode in HeatingMode.values) {
          session.emit(sampleState(phase, heatingMode: mode));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('Stop'), findsNothing, reason: phase.name);
          expect(semantics('Stop the heater'), findsNothing);
          final zone = rectOf(tester, 'zone-status');
          expect(zone.height, 109, reason: phase.name);
          // The headline's box runs from one edge of the zone to the
          // other, and nothing sits beside it.
          final view = HeaterView(
            state: session.state,
            capabilities: hcaloryCan,
            unit: TemperatureUnit.celsius,
          );
          final headline = tester.getRect(
            find.ancestor(
              of: find.text(view.headline),
              matching: find.byType(Align),
            ),
          );
          expect(headline.left, zone.left, reason: phase.name);
          expect(headline.right, zone.right, reason: phase.name);
          expect(headline.height, 44, reason: phase.name);
        }
      }
      // Tapping where the key was does nothing.
      session.emit(sampleState(RunPhase.running));
      await tester.pump();
      final zone = rectOf(tester, 'zone-status');
      await tester.tapAt(Offset(zone.right - 38, zone.top + 22));
      await tester.pump();
      expect(session.sent, isEmpty);
    });
  });

  group('what the heater cannot be asked is not offered', () {
    testWidgets('fan only: the level is shown, the arrows are grey', (
      tester,
    ) async {
      // An Hcalory heater reports its fan level but cannot be told one.
      final session = realStub(
        const HeaterState(phase: RunPhase.ventilating, fanLevel: 10),
      );
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(find.text('FAN LEVEL'), findsOneWidget);
      expect(semantics('Fan level 10'), findsOneWidget);
      expect(enabled(tester, 'Raise'), isFalse);
      expect(enabled(tester, 'Lower'), isFalse);
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      await tester.tap(semantics('Lower'), warnIfMissed: false);
      expect(session.sent, isEmpty);
      // And the sentence promises no "of 10" it could not set.
      expect(sentenceText(tester), contains('at fan level 10.'));
    });

    testWidgets('temperature mode: the arrows set the target', (tester) async {
      final session = realStub(
        const HeaterState(
          phase: RunPhase.running,
          heatingMode: HeatingMode.temperature,
          targetTemperature: 25,
        ),
      );
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(find.text('SET TO'), findsOneWidget);
      await tester.tap(semantics('Raise'));
      await tester.pump(const Duration(milliseconds: 650));
      expect(session.sent, const [SetTargetTemperature(26)]);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('level mode: the arrows set the level, never a target', (
      tester,
    ) async {
      final session = realStub(
        const HeaterState(
          phase: RunPhase.running,
          heatingMode: HeatingMode.level,
          heatingLevel: 5,
        ),
      );
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(find.text('LEVEL'), findsOneWidget);
      await tester.tap(semantics('Lower'));
      await tester.pump(const Duration(milliseconds: 650));
      expect(session.sent, const [SetHeatingLevel(4)]);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('a heater that does not say which mode it is in gets no '
        'setpoint change', (tester) async {
      // An Hcalory heater in standby after an auto stop: the target is
      // still shown, but the driver takes a target in temperature mode
      // only, and the heater reports no mode.
      final session = realStub(
        const HeaterState(phase: RunPhase.standby, targetTemperature: 22),
      );
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(find.text('Standby'), findsOneWidget);
      expect(semantics('Set to 22 °C'), findsOneWidget);
      expect(enabled(tester, 'Raise'), isFalse);
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      expect(session.sent, isEmpty);
      // It is still switched on, so the slider can switch it off, and
      // offers no second start.
      final control = tester.widget<SlideControl>(find.byType(SlideControl));
      expect(control.locked, isFalse);
      expect(control.engaged, SliderEngaged.hold);
      expect(semantics('Start heating'), findsNothing);
      await slide(tester, 'Switch the heater off', -1);
      expect(session.sent, const [StopHeater()]);
    });

    testWidgets('off with no target known: dashes and grey arrows', (
      tester,
    ) async {
      final session = realStub(const HeaterState(phase: RunPhase.off));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(semantics('Set to: not known'), findsOneWidget);
      expect(enabled(tester, 'Raise'), isFalse);
      expect(enabled(tester, 'Lower'), isFalse);
    });

    testWidgets('a heater with no fan only has no fan handle', (tester) async {
      final session = StubSession(
        sampleState(RunPhase.off),
        capabilities: const HeaterCapabilities(
          levelRange: LevelRange(1, 10),
          targetTemperatureRange: TemperatureRange(0, 40),
        ),
      );
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      expect(semantics('Run the fan only'), findsNothing);
      expect(semantics('Start heating'), findsOneWidget);
    });

    test('every gate agrees with what the driver would take', () {
      // For each state an Hcalory heater reports, a command the view
      // offers must be one the driver's rules allow.
      HeaterView view(HeaterState state) => HeaterView(
        state: state,
        capabilities: hcaloryCan,
        unit: TemperatureUnit.celsius,
      );
      const off = HeaterState(phase: RunPhase.off);
      const standby = HeaterState(
        phase: RunPhase.standby,
        targetTemperature: 22,
      );
      const fan = HeaterState(phase: RunPhase.ventilating, fanLevel: 5);
      const heatingTo = HeaterState(
        phase: RunPhase.running,
        heatingMode: HeatingMode.temperature,
        targetTemperature: 25,
      );
      const heatingAt = HeaterState(
        phase: RunPhase.running,
        heatingMode: HeatingMode.level,
        heatingLevel: 5,
      );
      for (final state in [off, standby, fan]) {
        expect(view(state).canStep, isFalse, reason: '$state');
        expect(view(state).step(1), isNull, reason: '$state');
        expect(view(state).canChangeMode, isFalse, reason: '$state');
      }
      expect(view(heatingTo).step(1), const SetTargetTemperature(26));
      expect(view(heatingAt).step(1), const SetHeatingLevel(6));
      expect(view(heatingTo).canChangeMode, isTrue);
      expect(view(heatingAt).canChangeMode, isTrue);
      // At the ends of the range there is nothing to send.
      expect(view(heatingAt.copyWith(heatingLevel: 10)).step(1), isNull);
      expect(view(heatingTo.copyWith(targetTemperature: 40)).step(1), isNull);
      expect(view(heatingTo.copyWith(targetTemperature: 0)).step(-1), isNull);
    });
  });

  group('a command that does not go through', () {
    testWidgets('a failed write is said, and the screen stays as it was', (
      tester,
    ) async {
      final session = realStub(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      final before = {for (final key in zones) key: rectOf(tester, key)};
      session.failWith = StateError('the write failed');
      await slide(tester, 'Stop heating', -1);

      expect(
        sentenceText(tester),
        'Not confirmed. Stop may not have reached the heater. If it keeps '
        'running, use its own controller.',
      );
      // The heater's own state is still what is shown.
      expect(find.text('Heating'), findsOneWidget);
      expect(semantics('Cabin: 18 °C'), findsOneWidget);
      expect(semantics('Stop heating'), findsOneWidget);
      for (final key in zones) {
        expect(rectOf(tester, key), before[key], reason: key);
      }
      expectNoTextCutOff(tester, 'failed stop');

      // It is not sent again, and the words go away by themselves.
      session.failWith = null;
      await tester.pump(const Duration(seconds: 7));
      expect(session.sent, isEmpty);
      expect(sentenceText(tester), startsWith('Heating the cabin'));
    });

    testWidgets('a command the heater turns down is said as not sent', (
      tester,
    ) async {
      final session = realStub(
        const HeaterState(
          phase: RunPhase.running,
          heatingMode: HeatingMode.temperature,
          targetTemperature: 25,
        ),
      );
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      session.failWith = const CommandRejectedException(
        SetTargetTemperature(26),
        CommandRejection.notAllowedNow,
        'for a developer',
      );
      await tester.tap(semantics('Raise'));
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(
        sentenceText(tester),
        'Not sent. The heater cannot do that in the state it is in.',
      );
      expect(sentenceText(tester), isNot(contains('developer')));
      expect(semantics('Set to 25 °C'), findsOneWidget);
    });

    testWidgets('a link that went away under the finger', (tester) async {
      final session = realStub(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      session.failWith = const HeaterLinkException(HeaterLink.lost, 'gone');
      await slide(tester, 'Stop heating', -1);
      expect(sentenceText(tester), 'Not sent. The heater is not connected.');
    });

    test('every kind of failure has plain words, never the library\'s own', () {
      const commands = <HeaterCommand>[
        StartHeating(),
        StopHeater(),
        StartVentilation(),
        SetHeatingMode(HeatingMode.level),
        SetHeatingLevel(3),
        SetTargetTemperature(20),
        SetFanLevel(2),
      ];
      for (final command in commands) {
        for (final reason in CommandRejection.values) {
          final notice = commandNotice(
            command,
            CommandRejectedException(command, reason, 'INTERNAL'),
          );
          expect(notice.lead, 'Not sent.');
          expect(notice.text, isNot(contains('INTERNAL')));
        }
        final failed = commandNotice(command, StateError('INTERNAL'));
        expect(failed.lead, 'Not confirmed.');
        expect(failed.text, contains('may not have reached'));
        expect(failed.text, isNot(contains('INTERNAL')));
      }
    });

    testWidgets('a command that goes through says nothing', (tester) async {
      final session = realStub(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, source: HeaterSource.real);
      await slide(tester, 'Stop heating', -1);
      expect(session.sent, const [StopHeater()]);
      expect(sentenceText(tester), startsWith('Heating the cabin'));
    });
  });

  group('units', () {
    HeaterView view(
      double target, {
      required TemperatureUnit app,
      TemperatureUnit? heater,
    }) => HeaterView(
      state: HeaterState(
        phase: RunPhase.running,
        heatingMode: HeatingMode.temperature,
        targetTemperature: target,
      ),
      capabilities: hcaloryCan,
      unit: app,
      heaterUnit: heater,
    );

    double? sends(HeaterView view, int delta) =>
        (view.step(delta) as SetTargetTemperature?)?.celsius;

    test('the app shows its own unit, whatever the heater counts in', () {
      // The heater is in Fahrenheit and at 104 °F: the library says 40 °C.
      final celsius = view(
        40,
        app: TemperatureUnit.celsius,
        heater: TemperatureUnit.fahrenheit,
      );
      expect(celsius.setpoint, 40);
      expect(celsius.setpointSpoken, 'Set to 40 °C');
      final fahrenheit = view(
        40,
        app: TemperatureUnit.fahrenheit,
        heater: TemperatureUnit.celsius,
      );
      expect(fahrenheit.setpoint, 104);
      expect(fahrenheit.setpointSpoken, 'Set to 104 °F');
    });

    test('both in Celsius: one degree a step', () {
      final v = view(
        25,
        app: TemperatureUnit.celsius,
        heater: TemperatureUnit.celsius,
      );
      expect(sends(v, 1), 26);
      expect(sends(v, -1), 24);
    });

    test('app in Fahrenheit, heater in Celsius: an arrow always moves the '
        "heater's number", () {
      // 21 °C is shown as 70 °F. One degree Fahrenheit down is 20.6 °C,
      // which the heater would round back to 21: nothing would happen.
      // The step is then one of the heater's own degrees.
      final v = view(
        21,
        app: TemperatureUnit.fahrenheit,
        heater: TemperatureUnit.celsius,
      );
      expect(v.setpoint, 70);
      expect(sends(v, -1), 20);
      expect(sends(v, 1), 22);
      // Every whole Celsius target moves both ways, across the range.
      for (var target = 1; target < 40; target++) {
        final at = view(
          target.toDouble(),
          app: TemperatureUnit.fahrenheit,
          heater: TemperatureUnit.celsius,
        );
        expect(sends(at, 1)!.round(), target + 1, reason: '$target up');
        expect(sends(at, -1)!.round(), target - 1, reason: '$target down');
      }
    });

    test('app in Celsius, heater in Fahrenheit: one shown degree a step', () {
      // 70 °F is 21.1 °C, shown as 21.
      final v = view(
        21.1,
        app: TemperatureUnit.celsius,
        heater: TemperatureUnit.fahrenheit,
      );
      expect(v.setpoint, 21);
      // What is sent is a whole degree of the heater's own: 72 and 68 °F,
      // which the app shows as 22 and 20.
      expect(sends(v, 1), closeTo(22.22, 0.01));
      expect(sends(v, -1), 20);
    });

    test('with no word from the driver, the app steps in its own unit', () {
      final v = view(22, app: TemperatureUnit.fahrenheit);
      expect(v.setpoint, 72);
      expect(sends(v, 1), closeTo((73 - 32) * 5 / 9, 1e-9));
    });

    test('the ends of the range hold in either unit', () {
      final top = view(
        40,
        app: TemperatureUnit.fahrenheit,
        heater: TemperatureUnit.celsius,
      );
      expect(sends(top, 1), isNull);
      final bottom = view(
        0,
        app: TemperatureUnit.fahrenheit,
        heater: TemperatureUnit.celsius,
      );
      expect(sends(bottom, -1), isNull);
    });
  });

  group('a fault whose meaning is not established', () {
    testWidgets('shows the code the heater reported, and a careful "may"', (
      tester,
    ) async {
      final session = realStub(
        sampleState(
          RunPhase.fault,
          error: code(3, HeaterErrorCategory.overheat),
        ),
      );
      await pumpHeaterScreen(
        tester,
        session,
        source: HeaterSource.real,
        errorMeanings: ErrorMeanings.unconfirmed,
      );
      expect(find.text('Error 03'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Fault code E03. It may mean overheating; that is not confirmed for '
        'this heater. Check its own display and manual.',
      );
      // Not the confident wording a simulated heater gets.
      expect(sentenceText(tester), isNot(contains('The heater got too hot')));
      // As after any fault: both handles at rest, the flame to try again.
      expect(semantics('Try heating again'), findsOneWidget);
      expect(semantics('Run the fan only'), findsOneWidget);
    });

    test('no category is stated as a fact', () {
      for (final category in HeaterErrorCategory.values) {
        final copy = unconfirmedErrorCopy(code(7, category));
        expect(copy.name, 'Fault code E07.', reason: category.name);
        if (category == HeaterErrorCategory.unknown) {
          expect(copy.advice, contains('no name for this code'));
        } else {
          expect(copy.advice, contains('may'), reason: category.name);
          expect(
            copy.advice,
            contains('not confirmed for this heater'),
            reason: category.name,
          );
        }
        // The confident name of the fault is never borrowed.
        expect(
          copy.advice,
          isNot(contains(errorCopyFor(category).advice)),
          reason: category.name,
        );
      }
    });

    test('a possible carbon monoxide alarm errs on the safe side', () {
      final copy = unconfirmedErrorCopy(
        code(10, HeaterErrorCategory.carbonMonoxide),
      );
      expect(copy.advice, contains('may be a carbon monoxide alarm'));
      expect(copy.advice, contains('get fresh air'));
    });

    test('a fault with no code says so', () {
      final copy = unconfirmedErrorCopy(null);
      expect(copy.name, 'Fault reported.');
      expect(copy.advice, contains('gave no code'));
    });

    test('a simulated heater keeps the established wording', () {
      final view = HeaterView(
        state: sampleState(
          RunPhase.fault,
          error: code(3, HeaterErrorCategory.overheat),
        ),
        capabilities: FakeHeater.defaultCapabilities,
        unit: TemperatureUnit.celsius,
      );
      expect(view.sentenceLead, 'Overheating.');
    });
  });

  group('layout', () {
    for (final phone in [Phone.iPhone12Mini, Phone.pixel3, Phone.prototype]) {
      for (final unit in TemperatureUnit.values) {
        testWidgets('nothing moves or is cut off on ${phone.name}, '
            '${unit.symbol}, whatever the link, the fault or the notice', (
          tester,
        ) async {
          final problem = ValueNotifier<LinkProblem?>(null);
          addTearDown(problem.dispose);
          final session = realStub(sampleState(RunPhase.off));
          await pumpHeaterScreen(
            tester,
            session,
            phone: phone,
            unit: unit,
            source: HeaterSource.real,
            problem: problem,
            errorMeanings: ErrorMeanings.unconfirmed,
          );
          Map<String, Rect> where() => {
            for (final key in [...zones, 'setpoint-cluster'])
              key: rectOf(tester, key),
            'slider': tester.getRect(find.byType(SlideControl)),
          };
          final home = where();
          expect(home['zone-status']!.height, 109);

          Future<void> check(String reason) async {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            expect(tester.takeException(), isNull, reason: reason);
            expectNoTextCutOff(tester, '$reason on ${phone.name}');
            final now = where();
            for (final MapEntry(:key, :value) in now.entries) {
              expect(value, home[key], reason: '$key: $reason');
            }
          }

          // Every phase, connected.
          for (final phase in RunPhase.values) {
            for (final mode in HeatingMode.values) {
              session.emit(sampleState(phase, heatingMode: mode));
              await check('${phase.name}, ${mode.name}');
            }
          }
          // Every fault, in the careful wording.
          for (final category in HeaterErrorCategory.values) {
            session.emit(
              sampleState(RunPhase.fault, error: code(11, category)),
            );
            await check('fault ${category.name}');
          }
          session.emit(sampleState(RunPhase.fault));
          await check('fault with no code');

          // Every notice, over the longest state.
          session.emit(sampleState(RunPhase.running));
          await check('heating again');
          for (final failure in <Object>[
            StateError('x'),
            const HeaterLinkException(HeaterLink.lost, 'x'),
            for (final reason in CommandRejection.values)
              CommandRejectedException(const StopHeater(), reason, 'x'),
          ]) {
            session.failWith = failure;
            await slide(tester, 'Stop heating', -1);
            await check('notice for $failure');
          }
          session.failWith = StateError('x');
          await tester.tap(semantics('Raise'));
          await check('notice for a failed setting');
          session.failWith = null;
          await tester.pump(const Duration(seconds: 7));

          // Not connected: nothing has moved.
          for (final link in [HeaterLink.connecting, HeaterLink.lost]) {
            session.setLink(link);
            for (final why in [null, ...LinkProblem.values]) {
              problem.value = why;
              await check('${link.name}, ${why?.name}');
            }
          }
        });
      }
    }
  });
}
