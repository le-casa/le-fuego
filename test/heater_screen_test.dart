import 'dart:ui' show Tristate;

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/debug/dev_gestures.dart';
import 'package:lefuego/src/heater/dot_matrix.dart';
import 'package:lefuego/src/heater/heater_icons.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/slide_control.dart';
import 'package:lefuego/src/heater/tape_scale.dart';
import 'package:lefuego/src/theme/tokens.dart';

import 'support/harness.dart';

const flameOut = HeaterError(
  category: HeaterErrorCategory.flameOut,
  rawCode: 8,
  displayCode: 'E08',
);

Finder semantics(String label) => find.bySemanticsLabel(label);

List<Dot> dotsOf(WidgetTester tester, String key) {
  final paint = tester.widget<CustomPaint>(find.byKey(ValueKey(key)));
  return (paint.painter! as DotMatrixPainter).dots;
}

TapeSpec tapeOf(WidgetTester tester) =>
    tester.widget<TapeScale>(find.byType(TapeScale)).spec;

Color washOf(WidgetTester tester) {
  final container = tester.widget<AnimatedContainer>(
    find
        .descendant(
          of: find.byType(RepaintBoundary),
          matching: find.byType(AnimatedContainer),
        )
        .first,
  );
  return (container.decoration! as BoxDecoration).color!;
}

Color markerOf(WidgetTester tester) {
  final marker = tester.widget<AnimatedContainer>(
    find.byKey(const ValueKey('setpoint-marker')),
  );
  return (marker.decoration! as BoxDecoration).color!;
}

void main() {
  setUpAll(loadAppFonts);

  group('status', () {
    const wording = {
      RunPhase.off: (
        'Off',
        'Slide the flame right for heat, or the fan left for air only.',
      ),
      RunPhase.standby: (
        'Standby',
        'The thermostat is holding the heater off. It can start again '
            'by itself when the cabin cools.',
      ),
      RunPhase.selfTest: (
        'Starting',
        'The glow plug is warming. Heat in a few minutes.',
      ),
      RunPhase.igniting: (
        'Igniting',
        'Fuel is flowing. Heat in a few minutes.',
      ),
      RunPhase.running: (
        'Heating',
        'Heating the cabin to 21 °C. Runs until you stop it.',
      ),
      RunPhase.coolingDown: (
        'Cooling down',
        'The fan runs for a few minutes. Keep the power connected.',
      ),
      RunPhase.ventilating: (
        'Fan only',
        'Moving air with no heat, at fan level 5 of 10. Runs until you stop it.',
      ),
      RunPhase.fault: (
        'Error 08',
        'Flame went out. The heater stopped. '
            'Check there is fuel in the tank, then try again.',
      ),
    };

    for (final MapEntry(key: phase, value: (headline, sentence))
        in wording.entries) {
      testWidgets('${phase.name} shows "$headline"', (tester) async {
        final session = StubSession(
          sampleState(phase, error: phase == RunPhase.fault ? flameOut : null),
        );
        await pumpHeaterScreen(tester, session);
        expect(find.text(headline), findsOneWidget);
        expect(sentenceText(tester), sentence);
      });
    }

    testWidgets('a fault opens the sentence with the error name in bold', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.fault, error: flameOut));
      await pumpHeaterScreen(tester, session);
      final text = tester.widget<Text>(
        find.byKey(const ValueKey('status-sentence')),
      );
      final spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans.first.text, 'Flame went out. ');
      expect(spans.first.style!.fontWeight, FontWeight.w700);
      expect(spans.first.style!.color, LeFuegoTokens.light.ink);
      expect(spans.last.style, isNull);
    });

    testWidgets('the wash and the accent follow the state', (tester) async {
      const t = LeFuegoTokens.light;
      final session = StubSession(sampleState(RunPhase.off));
      await pumpHeaterScreen(tester, session);
      expect(washOf(tester), t.base);
      expect(markerOf(tester), t.ink);

      for (final (phase, wash, accent) in [
        (RunPhase.selfTest, t.heatBg, t.heat),
        (RunPhase.running, t.heatBg, t.heat),
        (RunPhase.coolingDown, t.coolBg, t.cool),
        (RunPhase.ventilating, t.coolBg, t.cool),
        (RunPhase.fault, t.faultBg, t.fault),
      ]) {
        session.emit(
          sampleState(phase, error: phase == RunPhase.fault ? flameOut : null),
        );
        await tester.pump();
        expect(washOf(tester), wash, reason: '$phase');
        expect(markerOf(tester), accent, reason: '$phase');
        final headline = tester.widget<Text>(
          find.text(
            HeaterView(
              state: session.state,
              capabilities: session.capabilities,
              unit: TemperatureUnit.celsius,
            ).headline,
          ),
        );
        expect(headline.style!.color, accent, reason: '$phase');
      }
    });

    testWidgets('dark mode takes the dark tokens', (tester) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, brightness: Brightness.dark);
      expect(washOf(tester), LeFuegoTokens.dark.heatBg);
      expect(markerOf(tester), LeFuegoTokens.dark.heat);
    });
  });

  group('header', () {
    testWidgets('name, demo line and the two icons', (tester) async {
      await pumpHeaterScreen(tester, StubSession(sampleState(RunPhase.off)));
      expect(find.text('Demo heater'), findsOneWidget);
      expect(find.text('DEMO HEATER'), findsOneWidget);
      expect(semantics('Add a heater'), findsOneWidget);
      expect(semantics('Settings'), findsOneWidget);
    });
  });

  group('header buttons', () {
    Future<List<String>> pump(
      WidgetTester tester, {
      required bool several,
      HeaterSource source = HeaterSource.demo,
      String? name,
    }) async {
      final pressed = <String>[];
      final session = StubSession(sampleState(RunPhase.off));
      setPhone(tester, Phone.prototype);
      await tester.pumpWidget(
        MaterialApp(
          home: HeaterScreen(
            session: session,
            unit: TemperatureUnit.celsius,
            name: name,
            source: source,
            several: several,
            onLead: () => pressed.add('lead'),
            onSettings: () => pressed.add('settings'),
          ),
        ),
      );
      addTearDown(session.close);
      return pressed;
    }

    testWidgets('with one heater the left button is a plus', (tester) async {
      final pressed = await pump(tester, several: false);
      expect(semantics('Back to all heaters'), findsNothing);
      await tester.tap(semantics('Add a heater'));
      await tester.tap(semantics('Settings'));
      expect(pressed, ['lead', 'settings']);
      // Both keep a 44 px touch target at the screen's edges.
      expect(
        tester.getRect(semantics('Add a heater')),
        const Rect.fromLTWH(20, 54, 44, 44),
      );
      expect(
        tester.getRect(semantics('Settings')),
        const Rect.fromLTWH(390 - 20 - 44, 54, 44, 44),
      );
    });

    testWidgets('with several it is a back chevron to all heaters', (
      tester,
    ) async {
      final pressed = await pump(tester, several: true);
      expect(semantics('Add a heater'), findsNothing);
      await tester.tap(semantics('Back to all heaters'));
      expect(pressed, ['lead']);
      expect(
        tester.getRect(semantics('Back to all heaters')),
        const Rect.fromLTWH(20, 54, 44, 44),
      );
    });

    testWidgets('the saved name is shown, and what the heater is', (
      tester,
    ) async {
      await pump(
        tester,
        several: false,
        source: HeaterSource.simulated,
        name: 'Workshop',
      );
      expect(find.text('Workshop'), findsOneWidget);
      expect(find.text('Demo heater'), findsNothing);
      expect(find.text('SIMULATED HEATER'), findsOneWidget);
    });
  });

  group('cabin zone', () {
    testWidgets('the reading and the setpoint are drawn in dots', (
      tester,
    ) async {
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.running, cabin: 18.4)),
      );
      expect(
        dotsOf(tester, 'cabin-reading'),
        CabinDots.layout(value: 18, fahrenheit: false).dots,
      );
      expect(
        dotsOf(tester, 'setpoint-value'),
        setpointDots(value: 21, degree: true),
      );
      expect(semantics('Cabin: 18 °C'), findsOneWidget);
      expect(semantics('Set to 21 °C'), findsOneWidget);
      expect(find.text('SET TO'), findsOneWidget);
      expect(find.text('CABIN'), findsOneWidget);
    });

    testWidgets('the four indicators are present and off', (tester) async {
      await pumpHeaterScreen(tester, StubSession(sampleState(RunPhase.off)));
      for (final what in [
        'High plateau mode',
        'Timer',
        'Frost protection',
        'Low supply voltage warning',
      ]) {
        expect(semantics('$what: off'), findsOneWidget);
      }
    });

    testWidgets('the four readings', (tester) async {
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.off, body: 12)),
      );
      for (final text in [
        'SUPPLY',
        '13.1 V',
        'HEATER BODY',
        '12 °C',
        'RUN TIME',
        '0:00',
        'ALTITUDE',
        '2,140 m',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(semantics('Supply: 13.1 volts'), findsOneWidget);
      expect(semantics('Altitude: 2140 metres'), findsOneWidget);
    });

    testWidgets('altitude shows dashes when the heater reports none', (
      tester,
    ) async {
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.off, altitude: null)),
      );
      expect(find.text('--'), findsOneWidget);
      expect(semantics('Altitude: no reading'), findsOneWidget);
    });
  });

  // What the arrows and the scale do in full is in setpoint_test.dart.
  group('setpoint arrows', () {
    /// Lets the command go out after the last tap.
    Future<void> sent(WidgetTester tester) =>
        tester.pump(const Duration(milliseconds: 650));

    /// Lets everything a tap started run out: the stub never reports the
    /// new value, so the screen goes back and says so for a few seconds.
    Future<void> rest(WidgetTester tester) =>
        tester.pump(const Duration(seconds: 12));

    testWidgets('do nothing while the heater cools down', (tester) async {
      final session = StubSession(sampleState(RunPhase.coolingDown));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      await tester.tap(semantics('Lower'), warnIfMissed: false);
      await sent(tester);
      expect(session.sent, isEmpty);
    });

    testWidgets('temperature mode sends a target temperature', (tester) async {
      final session = StubSession(sampleState(RunPhase.off));
      await pumpHeaterScreen(tester, session);
      await tester.tap(semantics('Raise'));
      await sent(tester);
      expect(session.sent, const [SetTargetTemperature(22)]);
      await rest(tester);
      await tester.tap(semantics('Lower'));
      await sent(tester);
      expect(session.sent, const [
        SetTargetTemperature(22),
        SetTargetTemperature(20),
      ]);
      await rest(tester);
    });

    testWidgets('level mode sends a heating level', (tester) async {
      final session = StubSession(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      await pumpHeaterScreen(tester, session);
      expect(find.text('LEVEL'), findsOneWidget);
      expect(
        dotsOf(tester, 'setpoint-value'),
        setpointDots(value: 6, degree: false),
      );
      expect((tapeOf(tester).lo, tapeOf(tester).hi), (1, 10));
      await tester.tap(semantics('Raise'));
      await sent(tester);
      await rest(tester);
      await tester.tap(semantics('Lower'));
      await sent(tester);
      expect(session.sent, const [SetHeatingLevel(7), SetHeatingLevel(5)]);
      await rest(tester);
    });

    testWidgets('fan only sends a fan level and shows a 1 to 10 tape', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.ventilating));
      await pumpHeaterScreen(tester, session);
      expect(find.text('FAN LEVEL'), findsOneWidget);
      expect(semantics('Fan level 5'), findsOneWidget);
      expect(
        dotsOf(tester, 'setpoint-value'),
        setpointDots(value: 5, degree: false),
      );
      expect((tapeOf(tester).lo, tapeOf(tester).hi), (1, 10));
      await tester.tap(semantics('Raise'));
      await sent(tester);
      await rest(tester);
      await tester.tap(semantics('Lower'));
      await sent(tester);
      expect(session.sent, const [SetFanLevel(6), SetFanLevel(4)]);
      await rest(tester);
    });

    testWidgets('the arrows work on the simulated heater, which confirms '
        'what it is sent', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await tester.tap(semantics('Raise'));
      await tester.pump();
      // Shown at once, sent after the last tap, confirmed by the heater.
      expect(semantics('Set to 22 °C, not confirmed yet'), findsOneWidget);
      expect(heater.state.targetTemperature, 21);
      await sent(tester);
      expect(heater.state.targetTemperature, 22);
      expect(semantics('Set to 22 °C'), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      expect(sentenceText(tester), isNot(contains('Not confirmed')));
    });

    testWidgets('an unknown setpoint shows dashes and greys the arrows', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.off, target: null));
      await pumpHeaterScreen(tester, session);
      expect(
        dotsOf(tester, 'setpoint-value'),
        setpointDots(value: null, degree: true),
      );
      await tester.tap(semantics('Raise'), warnIfMissed: false);
      await sent(tester);
      expect(session.sent, isEmpty);
    });
  });

  group('Fahrenheit', () {
    testWidgets('readings, setpoint, sentence and tape are converted', (
      tester,
    ) async {
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, unit: TemperatureUnit.fahrenheit);
      expect(
        dotsOf(tester, 'cabin-reading'),
        CabinDots.layout(value: 64, fahrenheit: true).dots,
      );
      expect(
        dotsOf(tester, 'setpoint-value'),
        setpointDots(value: 70, degree: true),
      );
      expect(semantics('Cabin: 64 °F'), findsOneWidget);
      expect(semantics('Set to 70 °F'), findsOneWidget);
      expect(find.text('327 °F'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Heating the cabin to 70 °F. Runs until you stop it.',
      );
      final tape = tapeOf(tester);
      expect((tape.lo, tape.hi, tape.pitch), (14, 113, 8.0));

      await tester.tap(semantics('Raise'));
      await tester.pump(const Duration(milliseconds: 650));
      final sent = session.sent.single as SetTargetTemperature;
      expect(sent.celsius, closeTo(21.6667, 0.0001));
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('a cabin of 100 °F and over uses the three-digit layout', (
      tester,
    ) async {
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.off, cabin: 40)),
        unit: TemperatureUnit.fahrenheit,
      );
      expect(
        dotsOf(tester, 'cabin-reading'),
        CabinDots.layout(value: 104, fahrenheit: true).dots,
      );
    });
  });

  group('slider', () {
    testWidgets('a 74 % drag of the flame springs back', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      final rest = tester.getTopLeft(semantics('Start heating'));
      await slide(tester, 'Start heating', 0.74);
      expect(heater.state.phase, RunPhase.off);
      expect(find.text('Off'), findsOneWidget);
      expect(tester.getTopLeft(semantics('Start heating')), rest);
    });

    testWidgets('a 76 % drag of the flame starts heating', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      final rest = tester.getTopLeft(semantics('Start heating'));
      final track = tester.getSize(find.byType(SlideControl)).width;
      await slide(tester, 'Start heating', 0.76);
      expect(heater.state.phase, RunPhase.selfTest);
      expect(find.text('Starting'), findsOneWidget);
      // The handle rests at the far end and the fan handle is gone.
      expect(
        tester.getTopLeft(semantics('Stop heating')).dx,
        rest.dx + SlideControl.travelFor(track),
      );
      expect(semantics('Run the fan only'), findsNothing);
    });

    testWidgets('dragging the engaged flame back 74 % keeps heating', (
      tester,
    ) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await slide(tester, 'Start heating', 1);
      expect(heater.state.phase, RunPhase.selfTest);
      final far = tester.getTopLeft(semantics('Stop heating'));
      await slide(tester, 'Stop heating', -0.74);
      expect(heater.state.phase, RunPhase.selfTest);
      expect(tester.getTopLeft(semantics('Stop heating')), far);
    });

    testWidgets('dragging the engaged flame back 76 % stops, then locks', (
      tester,
    ) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await slide(tester, 'Start heating', 1);
      await slide(tester, 'Stop heating', -0.76);
      expect(heater.state.phase, RunPhase.coolingDown);
      expect(find.text('Cooling down'), findsOneWidget);

      // Locked while cooling down: neither handle does anything.
      await slide(tester, 'Start heating', 1);
      expect(heater.state.phase, RunPhase.coolingDown);
      await slide(tester, 'Run the fan only', -1);
      expect(heater.state.phase, RunPhase.coolingDown);
      final control = tester.widget<SlideControl>(find.byType(SlideControl));
      expect(control.locked, isTrue);

      // Cooling down ends by itself, and the slider works again.
      await tester.pump(const Duration(seconds: 6));
      expect(heater.state.phase, RunPhase.off);
      await tester.pump(const Duration(milliseconds: 400));
      await slide(tester, 'Start heating', 1);
      expect(heater.state.phase, RunPhase.selfTest);
    });

    testWidgets('a 74 % drag of the fan springs back', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await slide(tester, 'Run the fan only', -0.74);
      expect(heater.state.phase, RunPhase.off);
    });

    testWidgets('a 76 % drag of the fan starts fan only', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await slide(tester, 'Run the fan only', -0.76);
      expect(heater.state.phase, RunPhase.ventilating);
      expect(find.text('Fan only'), findsOneWidget);
      expect(find.text('FAN LEVEL'), findsOneWidget);
      expect(semantics('Start heating'), findsNothing);
    });

    testWidgets('dragging the engaged fan back 74 % keeps it, 76 % stops', (
      tester,
    ) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await slide(tester, 'Run the fan only', -1);
      await slide(tester, 'Stop the fan', 0.74);
      expect(heater.state.phase, RunPhase.ventilating);
      await slide(tester, 'Stop the fan', 0.76);
      expect(heater.state.phase, RunPhase.off);
      expect(find.text('Off'), findsOneWidget);
    });

    testWidgets('the track says what a slide will do', (tester) async {
      final session = StubSession(sampleState(RunPhase.off));
      await pumpHeaterScreen(tester, session);
      expect(find.text('Heat'), findsOneWidget);
      expect(find.text('Fan'), findsOneWidget);
      expect(find.text('Stop heating'), findsOneWidget);
      expect(find.text('Stop fan'), findsOneWidget);

      double opacityOf(String text) => tester
          .widget<Opacity>(
            find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
          )
          .opacity;

      expect(opacityOf('Heat'), 1);
      expect(opacityOf('Stop heating'), 0);

      session.emit(sampleState(RunPhase.running));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(opacityOf('Heat'), 0);
      expect(opacityOf('Stop heating'), 1);
      expect(opacityOf('Stop fan'), 0);

      session.emit(sampleState(RunPhase.fault, error: flameOut));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Try again'), findsOneWidget);
      expect(semantics('Try heating again'), findsOneWidget);
    });

    testWidgets('a screen reader can start and stop without dragging', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);

      tester.semantics.tap(find.semantics.byLabel('Start heating'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(heater.state.phase, RunPhase.selfTest);

      tester.semantics.tap(find.semantics.byLabel('Stop heating'));
      await tester.pump();
      expect(heater.state.phase, RunPhase.coolingDown);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 400));

      tester.semantics.tap(find.semantics.byLabel('Run the fan only'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(heater.state.phase, RunPhase.ventilating);

      tester.semantics.tap(find.semantics.byLabel('Stop the fan'));
      await tester.pump();
      expect(heater.state.phase, RunPhase.off);
      await tester.pump(const Duration(milliseconds: 400));
      handle.dispose();
    });
  });

  // What the slider shows and what sliding a handle back sends, state by
  // state. The same for a real heater, the demo heater and a simulated
  // one: the slider is the only control that stops a heater.
  for (final source in HeaterSource.values) {
    group('the slider in each state, ${source.name} heater:', () {
      const t = LeFuegoTokens.light;
      const stop = [StopHeater()];

      Future<StubSession> open(
        WidgetTester tester,
        HeaterState state, {
        HeaterLink link = HeaterLink.connected,
      }) async {
        final session = StubSession(
          state,
          capabilities: source == HeaterSource.real
              ? HcalorySession.heaterCapabilities
              : FakeHeater.defaultCapabilities,
        );
        if (link != HeaterLink.connected) session.setLink(link);
        await pumpHeaterScreen(tester, session, source: source);
        await tester.pump(const Duration(milliseconds: 400));
        return session;
      }

      SlideControl control(WidgetTester tester) =>
          tester.widget<SlideControl>(find.byType(SlideControl));

      bool enabled(WidgetTester tester, String label) =>
          tester.getSemantics(semantics(label)).flagsCollection.isEnabled ==
          Tristate.isTrue;

      /// The fill of the handle labelled [label], and the colour of the
      /// icon on it.
      (Color, Color) handle(WidgetTester tester, String label) {
        final box = tester.widget<AnimatedContainer>(
          find.descendant(
            of: semantics(label),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final icon = tester.widget<HeaterIconView>(
          find.descendant(
            of: semantics(label),
            matching: find.byType(HeaterIconView),
          ),
        );
        return ((box.decoration! as BoxDecoration).color!, icon.color);
      }

      double opacityOf(WidgetTester tester, String text) => tester
          .widget<Opacity>(
            find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
          )
          .opacity;

      /// Whether the track would fill with the heating tint under the
      /// flame handle.
      bool tinted(WidgetTester tester) =>
          tester
              .widget<AnimatedOpacity>(
                find.descendant(
                  of: find.byType(SlideControl),
                  matching: find.byType(AnimatedOpacity),
                ),
              )
              .opacity ==
          1;

      testWidgets('off: both handles at rest, and nothing to stop', (
        tester,
      ) async {
        final session = await open(tester, sampleState(RunPhase.off));
        expect(control(tester).engaged, SliderEngaged.none);
        expect(control(tester).locked, isFalse);
        expect(enabled(tester, 'Start heating'), isTrue);
        expect(enabled(tester, 'Run the fan only'), isTrue);
        expect(handle(tester, 'Start heating'), (t.heat, t.onAccent));
        expect(handle(tester, 'Run the fan only'), (t.cool, t.onAccent));
        expect(opacityOf(tester, 'Heat'), 1);
        expect(opacityOf(tester, 'Fan'), 1);
        // A resting handle slid towards its own end sends nothing.
        await slide(tester, 'Start heating', -1);
        await slide(tester, 'Run the fan only', 1);
        expect(session.sent, isEmpty);
      });

      for (final phase in [
        RunPhase.selfTest,
        RunPhase.igniting,
        RunPhase.running,
      ]) {
        testWidgets('${phase.name}: the flame handle is engaged, and sliding '
            'it back sends one stop', (tester) async {
          final session = await open(tester, sampleState(phase));
          expect(control(tester).engaged, SliderEngaged.heat);
          expect(control(tester).locked, isFalse);
          expect(handle(tester, 'Stop heating'), (t.heat, t.onAccent));
          expect(tinted(tester), isTrue);
          expect(opacityOf(tester, 'Stop heating'), 1);
          expect(opacityOf(tester, 'Heat'), 0);
          // Nothing else is offered.
          expect(semantics('Start heating'), findsNothing);
          expect(semantics('Run the fan only'), findsNothing);

          await slide(tester, 'Stop heating', -0.74);
          expect(session.sent, isEmpty);
          await slide(tester, 'Stop heating', -0.76);
          expect(session.sent, stop);
          // Once, and never again by itself.
          await tester.pump(const Duration(minutes: 1));
          expect(session.sent, stop);
        });
      }

      testWidgets('fan only: the fan handle is engaged, and sliding it back '
          'sends one stop', (tester) async {
        final session = await open(tester, sampleState(RunPhase.ventilating));
        expect(control(tester).engaged, SliderEngaged.fan);
        expect(control(tester).locked, isFalse);
        expect(handle(tester, 'Stop the fan'), (t.cool, t.onAccent));
        expect(opacityOf(tester, 'Stop fan'), 1);
        expect(semantics('Start heating'), findsNothing);
        expect(semantics('Run the fan only'), findsNothing);

        await slide(tester, 'Stop the fan', 0.74);
        expect(session.sent, isEmpty);
        await slide(tester, 'Stop the fan', 0.76);
        expect(session.sent, stop);
        await tester.pump(const Duration(minutes: 1));
        expect(session.sent, stop);
      });

      // Still switched on, or not readable: the flame handle is engaged in
      // neutral colours, so the heater can be switched off and nothing can
      // be started on top of what it is doing.
      for (final (phase, headline) in [
        (RunPhase.standby, 'Standby'),
        (RunPhase.unknown, 'Unknown state'),
        (RunPhase.priming, 'Priming'),
      ]) {
        testWidgets('${phase.name}: the flame handle is engaged in neutral '
            'colours, and sliding it back sends one stop', (tester) async {
          final session = await open(tester, sampleState(phase));
          expect(find.text(headline), findsOneWidget);
          expect(control(tester).engaged, SliderEngaged.hold);
          expect(control(tester).locked, isFalse);
          // The plain look, not the heating one: no wash, a grey track, an
          // ink handle and no amber under it.
          expect(washOf(tester), t.base);
          expect(control(tester).track, t.track);
          expect(handle(tester, 'Switch the heater off'), (t.ink, t.base));
          expect(tinted(tester), isFalse);
          expect(opacityOf(tester, 'Switch off'), 1);
          expect(find.text('Stop heating'), findsNothing);
          expect(opacityOf(tester, 'Heat'), 0);
          expect(opacityOf(tester, 'Fan'), 0);
          // No start and no fan from here.
          expect(semantics('Start heating'), findsNothing);
          expect(semantics('Run the fan only'), findsNothing);
          expect(enabled(tester, 'Switch the heater off'), isTrue);
          // The handle is a full touch target at the far end of the track.
          final size = tester.getSize(semantics('Switch the heater off'));
          expect(size.shortestSide, greaterThanOrEqualTo(44));

          await slide(tester, 'Switch the heater off', -0.74);
          expect(session.sent, isEmpty);
          await slide(tester, 'Switch the heater off', -0.76);
          expect(session.sent, stop);
          await tester.pump(const Duration(minutes: 1));
          expect(session.sent, stop);
        });
      }

      testWidgets('cooling down: locked, and no slide sends anything', (
        tester,
      ) async {
        final session = await open(tester, sampleState(RunPhase.coolingDown));
        expect(control(tester).engaged, SliderEngaged.none);
        expect(control(tester).locked, isTrue);
        expect(enabled(tester, 'Start heating'), isFalse);
        expect(enabled(tester, 'Run the fan only'), isFalse);
        expect(handle(tester, 'Start heating'), (t.lockFill, t.muted));
        for (final fraction in [1.0, -1.0]) {
          await slide(tester, 'Start heating', fraction);
          await slide(tester, 'Run the fan only', fraction);
        }
        await tester.pump(const Duration(minutes: 1));
        expect(session.sent, isEmpty);
      });

      testWidgets('fault: both handles at rest, the flame to try again, and '
          'nothing to stop', (tester) async {
        final session = await open(
          tester,
          sampleState(RunPhase.fault, error: flameOut),
        );
        expect(control(tester).engaged, SliderEngaged.none);
        expect(control(tester).locked, isFalse);
        expect(control(tester).fault, isTrue);
        expect(handle(tester, 'Try heating again'), (t.fault, t.onAccent));
        expect(enabled(tester, 'Try heating again'), isTrue);
        expect(enabled(tester, 'Run the fan only'), isTrue);
        expect(find.text('Try again'), findsOneWidget);
        // Slid towards its own end the flame sends nothing.
        await slide(tester, 'Try heating again', -1);
        expect(session.sent, isEmpty);
        await slide(tester, 'Try heating again', 1);
        expect(session.sent, const [StartHeating()]);
      });

      for (final link in [HeaterLink.connecting, HeaterLink.lost]) {
        testWidgets('${link.name}: locked, whatever the heater was last seen '
            'doing', (tester) async {
          final session = await open(
            tester,
            sampleState(RunPhase.running),
            link: link,
          );
          for (final phase in RunPhase.values) {
            session.emit(sampleState(phase));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(control(tester).locked, isTrue, reason: phase.name);
            expect(
              control(tester).engaged,
              SliderEngaged.none,
              reason: phase.name,
            );
            expect(enabled(tester, 'Start heating'), isFalse);
            expect(enabled(tester, 'Run the fan only'), isFalse);
            for (final fraction in [1.0, -1.0]) {
              await slide(tester, 'Start heating', fraction);
              await slide(tester, 'Run the fan only', fraction);
            }
          }
          await tester.pump(const Duration(minutes: 1));
          expect(session.sent, isEmpty);
        });
      }

      testWidgets('reaching the target leaves the handle where it is, in '
          'neutral colours; switched off, it goes home without a flash of '
          'amber', (tester) async {
        final session = await open(tester, sampleState(RunPhase.running));
        final far = tester.getTopLeft(semantics('Stop heating'));
        session.emit(sampleState(RunPhase.standby));
        await tester.pump();
        expect(tester.getTopLeft(semantics('Switch the heater off')), far);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.getTopLeft(semantics('Switch the heater off')), far);
        expect(handle(tester, 'Switch the heater off'), (t.ink, t.base));
        expect(tinted(tester), isFalse);

        session.emit(sampleState(RunPhase.off));
        await tester.pump();
        expect(tinted(tester), isFalse);
        await tester.pump(const Duration(milliseconds: 400));
        expect(handle(tester, 'Start heating'), (t.heat, t.onAccent));
        expect(enabled(tester, 'Run the fan only'), isTrue);
        // The next start fills the track with amber as it always did.
        await slide(tester, 'Start heating', 1);
        expect(tinted(tester), isTrue);
        expect(session.sent, const [StartHeating()]);
      });

      testWidgets('a screen reader can switch a held heater off', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final session = await open(tester, sampleState(RunPhase.standby));
        tester.semantics.tap(find.semantics.byLabel('Switch the heater off'));
        await tester.pump();
        expect(session.sent, stop);
        await tester.pump(const Duration(milliseconds: 400));
        handle.dispose();
      });
    });
  }

  group('run time', () {
    testWidgets('counts in the app from the moment heating starts', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 8, 9);
      final session = StubSession(sampleState(RunPhase.off));
      await pumpHeaterScreen(tester, session, now: () => now);
      expect(find.text('0:00'), findsOneWidget);

      session.emit(sampleState(RunPhase.selfTest));
      now = now.add(const Duration(minutes: 42, seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('0:42'), findsOneWidget);

      session.emit(sampleState(RunPhase.running));
      now = now.add(const Duration(hours: 1, minutes: 16));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('1:58'), findsOneWidget);

      session.emit(sampleState(RunPhase.off));
      await tester.pump();
      expect(find.text('0:00'), findsOneWidget);
    });
  });

  group('developer gestures', () {
    test('exist in a debug build, which is what the tests run as', () {
      // The other way in is --dart-define=LEFUEGO_DEV=true; the gate is
      // one or the other.
      expect(devGesturesEnabled, isTrue);
      expect(devFlag, const bool.fromEnvironment('LEFUEGO_DEV'));
    });

    testWidgets('a long press on the headline injects a fault', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(
        tester,
        heater,
        onDebugFault: () => heater.injectFault(flameOut),
      );
      await tester.longPress(find.text('Off'));
      await tester.pump();
      expect(heater.state.phase, RunPhase.fault);
      expect(find.text('Error 08'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      // Trying again clears the fault.
      await slide(tester, 'Try heating again', 1);
      expect(heater.state.phase, RunPhase.selfTest);
    });

    testWidgets('a long press on the cabin reading asks for the other unit', (
      tester,
    ) async {
      var toggles = 0;
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.off)),
        onDebugToggleUnit: () => toggles++,
      );
      await tester.longPress(find.byKey(const ValueKey('cabin-reading')));
      await tester.pump();
      expect(toggles, 1);
    });

    testWidgets('with no callback a long press does nothing', (tester) async {
      final heater = FakeHeater();
      await pumpHeaterScreen(tester, heater);
      await tester.longPress(find.text('Off'));
      await tester.longPress(find.byKey(const ValueKey('cabin-reading')));
      await tester.pump();
      expect(heater.state.phase, RunPhase.off);
    });

    testWidgets('switched off, as in a plain release build, neither is there', (
      tester,
    ) async {
      final heater = FakeHeater();
      var toggles = 0;
      await pumpHeaterScreen(
        tester,
        heater,
        devGestures: false,
        onDebugFault: () => heater.injectFault(flameOut),
        onDebugToggleUnit: () => toggles++,
      );
      await tester.longPress(find.text('Off'));
      await tester.longPress(find.byKey(const ValueKey('cabin-reading')));
      await tester.pump();
      expect(heater.state.phase, RunPhase.off);
      expect(find.text('Off'), findsOneWidget);
      expect(toggles, 0);
    });
  });
}
