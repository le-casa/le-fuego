import 'dart:math' as math;

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/heater/dot_matrix.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/setpoint_control.dart';
import 'package:lefuego/src/heater/tape_scale.dart';
import 'package:lefuego/src/theme/tokens.dart';

import 'support/harness.dart';

Finder semantics(String label) => find.bySemanticsLabel(label);

final Finder scale = find.byKey(const ValueKey('setpoint-scale'));
final Finder caption = find.byKey(const ValueKey('setpoint-pending'));

TapeScale tapeOf(WidgetTester tester) =>
    tester.widget<TapeScale>(find.byType(TapeScale));

List<Dot> setpointDotsOf(WidgetTester tester) => _painter(tester).dots;

Color setpointColorOf(WidgetTester tester) => _painter(tester).color;

DotMatrixPainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(find.byKey(const ValueKey('setpoint-value')))
            .painter!
        as DotMatrixPainter;

/// Just past the wait between the last tap and the command.
const afterTaps = Duration(milliseconds: 650);

/// The setpoint: the arrows, a held arrow and a drag on the scale. Each
/// changes the number at once and sends one command per finished gesture,
/// with the final value. The heater here is a stub that records what it is
/// sent and reports only what the test tells it to.
void main() {
  setUpAll(loadAppFonts);

  test('the two waits are what the decisions say', () {
    expect(SetpointControl.defaultSendAfter, const Duration(milliseconds: 600));
    expect(SetpointControl.defaultConfirmWithin, const Duration(seconds: 5));
  });

  group('the arrows', () {
    testWidgets('a tap changes the number at once, quietly marked as not '
        'confirmed; the command follows the last tap; the heater confirms', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(setpointColorOf(tester), LeFuegoTokens.light.ink);
      expect(caption, findsNothing);

      await tester.tap(semantics('Raise'));
      await tester.pump();
      expect(semantics('Set to 22 °C, not confirmed yet'), findsOneWidget);
      expect(setpointDotsOf(tester), setpointDots(value: 22, degree: true));
      expect(setpointColorOf(tester), LeFuegoTokens.light.muted);
      expect(caption, findsOneWidget);
      expect(tapeOf(tester).spec.value, 22);
      // The sentence still says what the heater is doing.
      expect(sentenceText(tester), contains('Heating the cabin to 21 °C'));
      expect(session.sent, isEmpty);

      await tester.pump(const Duration(milliseconds: 599));
      expect(session.sent, isEmpty);
      await tester.pump(const Duration(milliseconds: 2));
      expect(session.sent, const [SetTargetTemperature(22)]);
      // Sent, not yet confirmed.
      expect(semantics('Set to 22 °C, not confirmed yet'), findsOneWidget);

      session.emit(sampleState(RunPhase.running, target: 22));
      await tester.pump();
      expect(semantics('Set to 22 °C'), findsOneWidget);
      expect(setpointColorOf(tester), LeFuegoTokens.light.ink);
      expect(caption, findsNothing);
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, hasLength(1));
      expect(sentenceText(tester), isNot(contains('Not confirmed')));
    });

    testWidgets('a burst of twenty taps sends exactly one command, with the '
        'final value', (tester) async {
      final session = StubSession(sampleState(RunPhase.running, target: 10));
      await pumpHeaterScreen(tester, session);
      for (var i = 1; i <= 20; i++) {
        await tester.tap(semantics('Raise'));
        await tester.pump(const Duration(milliseconds: 110));
        expect(
          semantics('Set to ${10 + i} °C, not confirmed yet'),
          findsOneWidget,
        );
        expect(session.sent, isEmpty);
      }
      await tester.pump(afterTaps);
      expect(session.sent, const [SetTargetTemperature(30)]);
      session.emit(sampleState(RunPhase.running, target: 30));
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, const [SetTargetTemperature(30)]);
    });

    testWidgets('up and then down again to where the heater is sends '
        'nothing', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.tap(semantics('Raise'));
      await tester.tap(semantics('Lower'));
      await tester.tap(semantics('Lower'));
      await tester.pump(afterTaps);
      expect(session.sent, isEmpty);
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(caption, findsNothing);
    });

    testWidgets('a status frame that still carries the old value does not '
        'make the number jump back, before the send or after', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      for (var i = 0; i < 3; i++) {
        await tester.tap(semantics('Raise'));
        await tester.pump(const Duration(milliseconds: 150));
        // The heater reports again, with its old target and a new reading.
        session.emit(sampleState(RunPhase.running, cabin: 18.0 + i));
        await tester.pump();
        expect(
          semantics('Set to ${22 + i} °C, not confirmed yet'),
          findsOneWidget,
        );
      }
      await tester.pump(afterTaps);
      expect(session.sent, const [SetTargetTemperature(24)]);
      session.emit(sampleState(RunPhase.running, cabin: 22));
      await tester.pump();
      expect(semantics('Set to 24 °C, not confirmed yet'), findsOneWidget);
      session.emit(sampleState(RunPhase.running, target: 24));
      await tester.pump();
      expect(semantics('Set to 24 °C'), findsOneWidget);
    });

    testWidgets('held, an arrow repeats: slowly, then faster; one command '
        'when it is let go', (tester) async {
      final session = StubSession(sampleState(RunPhase.running, target: 10));
      await pumpHeaterScreen(tester, session);
      Future<void> shows(int value) async {
        await tester.pump();
        expect(
          semantics('Set to $value °C, not confirmed yet'),
          findsOneWidget,
        );
      }

      final finger = await tester.startGesture(
        tester.getCenter(semantics('Raise')),
      );
      // One step the moment the finger comes down.
      await shows(11);
      // Nothing more until it has been held for a moment.
      await tester.pump(const Duration(milliseconds: 440));
      await shows(11);
      await tester.pump(const Duration(milliseconds: 20));
      await shows(12);
      // Slowly at first: a step every 160 ms.
      await tester.pump(const Duration(milliseconds: 540));
      await shows(15);
      // The eighth repeat at 1.57 s, and then every 70 ms.
      await tester.pump(const Duration(milliseconds: 600));
      await shows(19);
      await tester.pump(const Duration(milliseconds: 400));
      await shows(25);
      // Held for two seconds, and nothing has been sent.
      expect(session.sent, isEmpty);

      await finger.up();
      await tester.pump(const Duration(milliseconds: 500));
      // It stopped repeating when the finger lifted.
      await shows(25);
      expect(session.sent, isEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      expect(session.sent, const [SetTargetTemperature(25)]);
      session.emit(sampleState(RunPhase.running, target: 25));
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, hasLength(1));
    });

    testWidgets('held at the end of the range it stays there, and still '
        'sends once', (tester) async {
      final session = StubSession(sampleState(RunPhase.running, target: 29));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(
        tester.getCenter(semantics('Raise')),
      );
      await tester.pump(const Duration(seconds: 4));
      // The heater's range ends at 32 °C.
      expect(semantics('Set to 32 °C, not confirmed yet'), findsOneWidget);
      expect(session.sent, isEmpty);
      await finger.up();
      await tester.pump(afterTaps);
      expect(session.sent, const [SetTargetTemperature(32)]);

      // Another tap at the end chooses nothing new, so nothing goes out
      // a second time.
      await tester.tap(semantics('Raise'));
      await tester.pump(const Duration(seconds: 2));
      expect(session.sent, hasLength(1));
      session.emit(sampleState(RunPhase.running, target: 32));
      await tester.pump();
    });

    testWidgets('a tap while one command is waiting to be confirmed sends '
        'the new value, once', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.pump(afterTaps);
      expect(session.sent, const [SetTargetTemperature(22)]);
      await tester.tap(semantics('Raise'));
      await tester.pump(afterTaps);
      expect(session.sent, const [
        SetTargetTemperature(22),
        SetTargetTemperature(23),
      ]);
      session.emit(sampleState(RunPhase.running, target: 23));
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, hasLength(2));
    });

    testWidgets('level control: the arrows set the heating level', (
      tester,
    ) async {
      final session = StubSession(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      await pumpHeaterScreen(tester, session);
      for (var i = 0; i < 3; i++) {
        await tester.tap(semantics('Raise'));
      }
      await tester.pump();
      expect(semantics('Level 9, not confirmed yet'), findsOneWidget);
      await tester.pump(afterTaps);
      expect(session.sent, const [SetHeatingLevel(9)]);
      session.emit(
        sampleState(
          RunPhase.running,
          heatingMode: HeatingMode.level,
          heatingLevel: 9,
        ),
      );
      await tester.pump();
      expect(semantics('Level 9'), findsOneWidget);
    });

    testWidgets('fan only: the fan level, where the heater takes one', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.ventilating));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Lower'));
      await tester.tap(semantics('Lower'));
      await tester.pump(afterTaps);
      expect(session.sent, const [SetFanLevel(3)]);
      session.emit(sampleState(RunPhase.ventilating, fanLevel: 3));
      await tester.pump();
      expect(semantics('Fan level 3'), findsOneWidget);
    });
  });

  group('dragging the scale', () {
    testWidgets('a long drag sends exactly one command, when the finger '
        'lifts, with the final value', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      // 12 px a degree. Down brings higher values to the marker.
      for (var i = 0; i < 20; i++) {
        await finger.moveBy(const Offset(0, 6));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(semantics('Set to 31 °C, not confirmed yet'), findsOneWidget);
      // And back up some of the way, taking its time.
      for (var i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(0, -6));
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(semantics('Set to 25 °C, not confirmed yet'), findsOneWidget);
      expect(caption, findsOneWidget);
      // Seven seconds with the finger down, and nothing has been sent.
      expect(session.sent, isEmpty);

      await finger.up();
      await tester.pump();
      expect(session.sent, const [SetTargetTemperature(25)]);
      session.emit(sampleState(RunPhase.running, target: 25));
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, const [SetTargetTemperature(25)]);
      expect(semantics('Set to 25 °C'), findsOneWidget);
    });

    testWidgets('the tape follows the finger between two values, the number '
        'snaps to whole ones, and the tape settles when it is let go', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(0, 4));
      await tester.pump();
      // A third of a degree: the tape has moved, the number has not.
      expect(tapeOf(tester).spec.value, closeTo(21 + 4 / 12, 0.001));
      expect(tapeOf(tester).following, isTrue);
      expect(semantics('Set to 21 °C'), findsOneWidget);
      await finger.moveBy(const Offset(0, 4));
      await tester.pump();
      expect(tapeOf(tester).spec.value, closeTo(21 + 8 / 12, 0.001));
      expect(semantics('Set to 22 °C, not confirmed yet'), findsOneWidget);

      await finger.up();
      await tester.pump();
      expect(tapeOf(tester).spec.value, 22);
      expect(tapeOf(tester).following, isFalse);
      expect(session.sent, const [SetTargetTemperature(22)]);
      session.emit(sampleState(RunPhase.running, target: 22));
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('the heater reporting while a finger is on the scale does '
        'not disturb the drag, before it has moved a whole unit or after', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await tester.pump();
      // A new reading, with the finger down and nothing moved yet.
      session.emit(sampleState(RunPhase.running, cabin: 18.5));
      await tester.pump();
      await finger.moveBy(const Offset(0, 3));
      await tester.pump();
      session.emit(sampleState(RunPhase.running, cabin: 19));
      await tester.pump();
      expect(tapeOf(tester).following, isTrue);
      expect(tapeOf(tester).spec.value, closeTo(21.25, 0.001));

      await finger.moveBy(const Offset(0, 33));
      await tester.pump();
      expect(semantics('Set to 24 °C, not confirmed yet'), findsOneWidget);
      session.emit(sampleState(RunPhase.running, cabin: 19.5));
      await tester.pump();
      expect(semantics('Set to 24 °C, not confirmed yet'), findsOneWidget);
      expect(tapeOf(tester).following, isTrue);
      await finger.moveBy(const Offset(0, 12));
      await finger.up();
      await tester.pump();
      expect(session.sent, const [SetTargetTemperature(25)]);
      session.emit(sampleState(RunPhase.running, target: 25));
      await tester.pump(const Duration(milliseconds: 400));
      expect(semantics('Set to 25 °C'), findsOneWidget);
    });

    testWidgets('it stops at both ends of the range the heater gives', (
      tester,
    ) async {
      // The simulated heater takes 8 to 32 °C; the tape itself is drawn
      // from -10 to 45.
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(0, 300));
      await tester.pump();
      expect(semantics('Set to 32 °C, not confirmed yet'), findsOneWidget);
      expect(tapeOf(tester).spec.value, 32);
      await finger.moveBy(const Offset(0, -900));
      await tester.pump();
      expect(semantics('Set to 8 °C, not confirmed yet'), findsOneWidget);
      expect(tapeOf(tester).spec.value, 8);
      await finger.up();
      await tester.pump();
      expect(session.sent, const [SetTargetTemperature(8)]);
      session.emit(sampleState(RunPhase.running, target: 8));
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('in Fahrenheit it moves in whole Fahrenheit degrees, and '
        'the command is the Celsius for the degree shown', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, unit: TemperatureUnit.fahrenheit);
      expect(semantics('Set to 70 °F'), findsOneWidget);
      final finger = await tester.startGesture(tester.getCenter(scale));
      // 8 px a degree Fahrenheit.
      await finger.moveBy(const Offset(0, 8));
      await tester.pump();
      expect(semantics('Set to 71 °F, not confirmed yet'), findsOneWidget);
      await finger.moveBy(const Offset(0, 16));
      await tester.pump();
      expect(semantics('Set to 73 °F, not confirmed yet'), findsOneWidget);
      // 8 to 32 °C is 46 to 90 °F.
      await finger.moveBy(const Offset(0, 400));
      await tester.pump();
      expect(semantics('Set to 90 °F, not confirmed yet'), findsOneWidget);
      await finger.moveBy(const Offset(0, -17 * 8));
      await tester.pump();
      expect(semantics('Set to 73 °F, not confirmed yet'), findsOneWidget);
      await finger.up();
      await tester.pump();
      final sent = session.sent.single as SetTargetTemperature;
      expect(sent.celsius, closeTo((73 - 32) * 5 / 9, 1e-9));
      session.emit(sampleState(RunPhase.running, target: sent.celsius));
      await tester.pump(const Duration(milliseconds: 400));
      expect(semantics('Set to 73 °F'), findsOneWidget);
    });

    testWidgets('level control: a level every 36 px', (tester) async {
      final session = StubSession(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(0, -36 * 3));
      await tester.pump();
      expect(semantics('Level 3, not confirmed yet'), findsOneWidget);
      await finger.moveBy(const Offset(0, -36 * 9));
      await tester.pump();
      expect(semantics('Level 1, not confirmed yet'), findsOneWidget);
      await finger.up();
      await tester.pump();
      expect(session.sent, const [SetHeatingLevel(1)]);
      session.emit(
        sampleState(
          RunPhase.running,
          heatingMode: HeatingMode.level,
          heatingLevel: 1,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('a touch that moves nothing sends nothing, also while a '
        'value is waiting to be confirmed', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(scale);
      await tester.pump(const Duration(seconds: 1));
      expect(session.sent, isEmpty);
      expect(caption, findsNothing);

      await tester.tap(semantics('Raise'));
      await tester.pump(afterTaps);
      expect(session.sent, hasLength(1));
      await tester.tap(scale);
      await tester.pump(const Duration(seconds: 1));
      expect(session.sent, hasLength(1));
      session.emit(sampleState(RunPhase.running, target: 22));
      await tester.pump();
    });

    testWidgets('a drag the system takes away sends nothing and puts the '
        'number back', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(0, 48));
      await tester.pump();
      expect(semantics('Set to 25 °C, not confirmed yet'), findsOneWidget);
      await finger.cancel();
      await tester.pump(const Duration(seconds: 10));
      expect(session.sent, isEmpty);
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(tapeOf(tester).spec.value, 21);
    });

    testWidgets('a sideways swipe over the scale is not a drag', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(-40, 0));
      await tester.pump();
      await finger.up();
      await tester.pump(const Duration(seconds: 1));
      expect(session.sent, isEmpty);
      expect(semantics('Set to 21 °C'), findsOneWidget);
    });

    for (final phone in [Phone.iPhone12Mini, Phone.pixel3, Phone.prototype]) {
      testWidgets('the touch area is comfortable and its own on '
          '${phone.name}', (tester) async {
        final session = StubSession(sampleState(RunPhase.running));
        await pumpHeaterScreen(tester, session, phone: phone);
        final area = tester.getRect(scale);
        expect(area.width, greaterThanOrEqualTo(44));
        expect(area.width, TapeDrag.width);
        expect(area.height, greaterThan(200));
        // On the screen, and clear of both arrows.
        expect(area.right, lessThanOrEqualTo(phone.size.width));
        expect(area.left, greaterThanOrEqualTo(0));
        for (final arrow in ['Raise', 'Lower']) {
          expect(
            tester.getRect(semantics(arrow)).right,
            lessThanOrEqualTo(area.left),
            reason: arrow,
          );
        }
        // It lies over the tape that is drawn, all of it.
        final tape = tester.getRect(find.byType(TapeScale));
        expect(area.left, lessThanOrEqualTo(tape.left));
        expect(area.right, tape.right);
        // An arrow next to it still takes its own taps.
        await tester.tapAt(
          tester.getRect(semantics('Raise')).centerRight - const Offset(2, 0),
        );
        await tester.pump();
        expect(semantics('Set to 22 °C, not confirmed yet'), findsOneWidget);
        session.emit(sampleState(RunPhase.running, target: 22));
        await tester.pump(afterTaps);
      });
    }
  });

  group('for a screen reader', () {
    testWidgets('the scale is one adjustable value, with increase and '
        'decrease', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      SemanticsData data() => tester.getSemantics(scale).getSemanticsData();
      expect(data().label, 'Target temperature');
      expect(data().value, '21 °C');
      expect(data().increasedValue, '22 °C');
      expect(data().decreasedValue, '20 °C');
      expect(data().hasAction(SemanticsAction.increase), isTrue);
      expect(data().hasAction(SemanticsAction.decrease), isTrue);

      final node = tester.getSemantics(scale);
      node.owner!.performAction(node.id, SemanticsAction.increase);
      node.owner!.performAction(node.id, SemanticsAction.increase);
      await tester.pump();
      expect(data().value, '23 °C');
      expect(semantics('Set to 23 °C, not confirmed yet'), findsOneWidget);
      node.owner!.performAction(node.id, SemanticsAction.decrease);
      await tester.pump(afterTaps);
      expect(session.sent, const [SetTargetTemperature(22)]);
      session.emit(sampleState(RunPhase.running, target: 22));
      await tester.pump();
    });

    testWidgets('where nothing can be set it offers nothing to do', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.coolingDown));
      await pumpHeaterScreen(tester, session);
      final data = tester.getSemantics(scale).getSemanticsData();
      expect(data.hasAction(SemanticsAction.increase), isFalse);
      expect(data.hasAction(SemanticsAction.decrease), isFalse);
      expect(data.label, 'Target temperature');
    });
  });

  group(
    'where a change is not allowed, the arrows and the scale are inert',
    () {
      Future<void> tryEverything(WidgetTester tester) async {
        await tester.tap(semantics('Raise'), warnIfMissed: false);
        await tester.tap(semantics('Lower'), warnIfMissed: false);
        final hold = await tester.startGesture(
          tester.getCenter(semantics('Raise')),
        );
        await tester.pump(const Duration(seconds: 2));
        await hold.up();
        final finger = await tester.startGesture(tester.getCenter(scale));
        await finger.moveBy(const Offset(0, 60));
        await tester.pump();
        await finger.moveBy(const Offset(0, -120));
        await tester.pump();
        await finger.up();
        await tester.pump(const Duration(seconds: 10));
        expect(caption, findsNothing);
        expect(tester.widget<TapeDrag>(scale).enabled, isFalse);
      }

      testWidgets('while the heater cools down', (tester) async {
        final session = StubSession(sampleState(RunPhase.coolingDown));
        await pumpHeaterScreen(tester, session);
        await tryEverything(tester);
        expect(session.sent, isEmpty);
        expect(semantics('Set to 21 °C'), findsOneWidget);
      });

      testWidgets('while the heater is not connected', (tester) async {
        final session = StubSession(sampleState(RunPhase.running));
        await pumpHeaterScreen(tester, session);
        session.setLink(HeaterLink.lost);
        await tester.pump();
        await tryEverything(tester);
        expect(session.sent, isEmpty);
        expect(semantics('Set to: not known'), findsOneWidget);
      });

      testWidgets('the fan level of a heater that cannot be told one', (
        tester,
      ) async {
        final session = StubSession(
          sampleState(RunPhase.ventilating),
          capabilities: HcalorySession.heaterCapabilities,
        );
        await pumpHeaterScreen(tester, session);
        await tryEverything(tester);
        expect(session.sent, isEmpty);
        expect(semantics('Fan level 5'), findsOneWidget);
      });

      testWidgets('a target while the heater does not say it is in thermostat '
          'control', (tester) async {
        final session = StubSession(
          const HeaterState(
            phase: RunPhase.off,
            targetTemperature: 21,
            cabinTemperature: 18,
          ),
        );
        await pumpHeaterScreen(tester, session);
        await tryEverything(tester);
        expect(session.sent, isEmpty);
      });
    },
  );

  group('when it does not go through', () {
    testWidgets('not confirmed within five seconds: back to the heater\'s '
        'value, "Not confirmed", and never sent again', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.tap(semantics('Raise'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(session.sent, const [SetTargetTemperature(23)]);
      // The heater goes on reporting 21.
      await tester.pump(const Duration(milliseconds: 4900));
      session.emit(sampleState(RunPhase.running, cabin: 19));
      await tester.pump();
      expect(semantics('Set to 23 °C, not confirmed yet'), findsOneWidget);
      expect(sentenceText(tester), isNot(contains('Not confirmed')));

      await tester.pump(const Duration(milliseconds: 200));
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(caption, findsNothing);
      expect(tapeOf(tester).spec.value, 21);
      expect(
        sentenceText(tester),
        'Not confirmed. That may not have reached the heater. Check what it '
        'shows before trying again.',
      );
      // The notice goes after its six seconds; the command never goes again.
      await tester.pump(const Duration(minutes: 5));
      expect(session.sent, const [SetTargetTemperature(23)]);
      expect(sentenceText(tester), contains('Heating the cabin to 21 °C'));
    });

    testWidgets('confirmed late, after the screen went back, it simply '
        'shows the heater\'s value', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.pump(const Duration(seconds: 6));
      expect(semantics('Set to 21 °C'), findsOneWidget);
      session.emit(sampleState(RunPhase.running, target: 22));
      await tester.pump();
      expect(semantics('Set to 22 °C'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, hasLength(1));
    });

    testWidgets('a write that fails: said, the number goes back, nothing is '
        'sent again', (tester) async {
      final session = StubSession(sampleState(RunPhase.running))
        ..failWith = StateError('the write failed');
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.pump(afterTaps);
      await tester.pump();
      expect(sentenceText(tester), startsWith('Not confirmed. That may not'));
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(caption, findsNothing);
      session.failWith = null;
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, isEmpty);
    });

    testWidgets('a command the library turns down is "Not sent"', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running))
        ..failWith = const CommandRejectedException(
          SetTargetTemperature(22),
          CommandRejection.notAllowedNow,
          'not now',
        );
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.pump(afterTaps);
      await tester.pump();
      expect(sentenceText(tester), startsWith('Not sent. The heater cannot'));
      expect(semantics('Set to 21 °C'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, isEmpty);
    });

    testWidgets('the link lost before the delayed send: no command, then or '
        'when the heater is back', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      for (var i = 0; i < 5; i++) {
        await tester.tap(semantics('Raise'));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(semantics('Set to 26 °C, not confirmed yet'), findsOneWidget);
      session.setLink(HeaterLink.lost);
      await tester.pump(const Duration(seconds: 10));
      expect(session.sent, isEmpty);
      expect(semantics('Set to: not known'), findsOneWidget);
      expect(sentenceText(tester), isNot(contains('Not')));

      session.setLink(HeaterLink.connected);
      await tester.pump(const Duration(minutes: 1));
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(session.sent, isEmpty);
    });

    testWidgets('the link lost under a finger on the scale: no command', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(0, 60));
      await tester.pump();
      session.setLink(HeaterLink.lost);
      await tester.pump();
      await finger.moveBy(const Offset(0, 24));
      await finger.up();
      await tester.pump(const Duration(seconds: 10));
      expect(session.sent, isEmpty);
    });

    testWidgets('the heater changing what the setpoint is, before the send, '
        'drops the value: a degree is never sent as a level', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.pump();
      session.emit(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      await tester.pump();
      expect(semantics('Level 6'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(session.sent, isEmpty);
    });

    testWidgets('the screen changing to the other unit before the send '
        'drops the value: a Celsius number is never sent as Fahrenheit', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await tester.tap(semantics('Raise'));
      await tester.pump();
      expect(semantics('Set to 23 °C, not confirmed yet'), findsOneWidget);
      await pumpHeaterScreen(tester, session, unit: TemperatureUnit.fahrenheit);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(semantics('Set to 70 °F'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(session.sent, isEmpty);
    });

    testWidgets('cooling down begins before the send: nothing is sent', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Lower'));
      await tester.pump(const Duration(milliseconds: 300));
      session.emit(sampleState(RunPhase.coolingDown));
      await tester.pump(const Duration(seconds: 10));
      expect(session.sent, isEmpty);
      expect(semantics('Set to 21 °C'), findsOneWidget);
    });
  });

  group('a heater that counts in the other unit', () {
    // An Hcalory heater takes whole degrees of its own unit. The app shows
    // Fahrenheit here and the heater counts in Celsius.
    Future<StubSession> pump(WidgetTester tester, double target) async {
      final session = StubSession(
        sampleState(RunPhase.running, target: target),
        capabilities: HcalorySession.heaterCapabilities,
      );
      await pumpHeaterScreen(
        tester,
        session,
        unit: TemperatureUnit.fahrenheit,
        heaterUnit: () => TemperatureUnit.celsius,
      );
      return session;
    }

    testWidgets('a single tap always moves the heater, also where one '
        'shown degree would round back', (tester) async {
      // 22 °C shows as 72 °F. 71 °F would round back to 22 °C.
      final session = await pump(tester, 22);
      expect(semantics('Set to 72 °F'), findsOneWidget);
      await tester.tap(semantics('Lower'));
      await tester.pump(afterTaps);
      expect(session.sent, const [SetTargetTemperature(21)]);
      session.emit(sampleState(RunPhase.running, target: 21));
      await tester.pump();
      expect(semantics('Set to 70 °F'), findsOneWidget);
    });

    testWidgets('a value between two of the heater\'s degrees is confirmed '
        'by the nearest one, and the screen then shows that', (tester) async {
      final session = await pump(tester, 21);
      expect(semantics('Set to 70 °F'), findsOneWidget);
      final finger = await tester.startGesture(tester.getCenter(scale));
      await finger.moveBy(const Offset(0, 8));
      await tester.pump();
      expect(semantics('Set to 71 °F, not confirmed yet'), findsOneWidget);
      await finger.up();
      await tester.pump();
      // 71 °F is 21.7 °C: the heater's nearest whole degree is 22.
      expect(session.sent, const [SetTargetTemperature(22)]);
      session.emit(sampleState(RunPhase.running, target: 22));
      await tester.pump(const Duration(milliseconds: 400));
      expect(semantics('Set to 72 °F'), findsOneWidget);
      expect(caption, findsNothing);
      await tester.pump(const Duration(minutes: 1));
      expect(session.sent, hasLength(1));
      expect(sentenceText(tester), isNot(contains('Not confirmed')));
    });
  });

  test('the quieter colour of a value on its way is readable on every wash, '
      'in light and dark', () {
    double luminance(Color c) {
      double channel(double v) => v <= 0.03928
          ? v / 12.92
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
      return 0.2126 * channel(c.r) +
          0.7152 * channel(c.g) +
          0.0722 * channel(c.b);
    }

    for (final t in [LeFuegoTokens.light, LeFuegoTokens.dark]) {
      for (final look in HeaterLook.values) {
        final a = luminance(t.muted);
        final b = luminance(look.background(t));
        final ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${look.name}, ${t.brightness.name}',
        );
      }
    }
  });

  group('nothing moves', () {
    for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
      for (final unit in TemperatureUnit.values) {
        testWidgets('when a value is waiting, on ${phone.name} in '
            '${unit.symbol}', (tester) async {
          final session = StubSession(sampleState(RunPhase.running));
          await pumpHeaterScreen(tester, session, phone: phone, unit: unit);
          const keys = [
            'zone-header',
            'zone-status',
            'zone-cabin',
            'zone-readings',
            'setpoint-cluster',
            'setpoint-value',
            'setpoint-marker',
            'setpoint-scale',
            'cabin-reading',
          ];
          Map<String, Rect> rects() => {
            for (final key in keys)
              key: tester.getRect(find.byKey(ValueKey(key))),
            'raise': tester.getRect(semantics('Raise')),
            'lower': tester.getRect(semantics('Lower')),
          };
          final home = rects();

          await tester.tap(semantics('Raise'));
          await tester.pump();
          expect(caption, findsOneWidget);
          expect(rects(), home);
          expectNoTextCutOff(tester, 'waiting on ${phone.name}');
          // The word sits in the cluster, clear of the lower arrow.
          final word = tester.getRect(caption);
          final cluster = home['setpoint-cluster']!;
          expect(word.left, greaterThanOrEqualTo(cluster.left));
          expect(word.right, lessThanOrEqualTo(cluster.right));
          expect(
            word.top,
            greaterThanOrEqualTo(home['setpoint-value']!.bottom),
          );
          expect(word.bottom, lessThanOrEqualTo(home['lower']!.top));

          final finger = await tester.startGesture(tester.getCenter(scale));
          await finger.moveBy(const Offset(0, 90));
          await tester.pump();
          expect(rects(), home);
          await finger.up();
          await tester.pump(const Duration(seconds: 6));
          // Not confirmed: the notice takes the sentence's place.
          expect(sentenceText(tester), startsWith('Not confirmed.'));
          expect(rects(), home);
          expectNoTextCutOff(tester, 'not confirmed on ${phone.name}');
          await tester.pump(const Duration(seconds: 7));
        });
      }
    }
  });
}
