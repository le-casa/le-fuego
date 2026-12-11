import 'dart:io';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/heater/error_copy.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/run_clock.dart';
import 'package:lefuego/src/theme/tokens.dart';

import 'support/harness.dart';

HeaterView viewOf(
  HeaterState state, {
  TemperatureUnit unit = TemperatureUnit.celsius,
  HeaterCapabilities capabilities = FakeHeater.defaultCapabilities,
  Duration? runTime = Duration.zero,
}) => HeaterView(
  state: state,
  capabilities: capabilities,
  unit: unit,
  runTime: runTime,
);

void main() {
  group('headline and sentence', () {
    test('each run phase has the prototype\'s wording', () {
      const expected = {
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
          'Moving air with no heat, at fan level 5 of 10. '
              'Runs until you stop it.',
        ),
      };
      expected.forEach((phase, text) {
        final view = viewOf(sampleState(phase));
        expect(view.headline, text.$1, reason: '$phase');
        expect(view.sentence, text.$2, reason: '$phase');
        expect(view.sentenceLead, isEmpty, reason: '$phase');
      });
    });

    test('a level heater says its level while running', () {
      final view = viewOf(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      expect(
        view.sentence,
        'Running at level 6 of 10. Runs until you stop it.',
      );
    });

    test('phases with no design yet still say what is happening', () {
      expect(viewOf(sampleState(RunPhase.priming)).headline, 'Priming');
      expect(viewOf(sampleState(RunPhase.unknown)).headline, 'Unknown state');
      expect(viewOf(sampleState(RunPhase.priming)).look, HeaterLook.off);
    });

    test('the slider holds a handle wherever stopping means something', () {
      const expected = {
        RunPhase.off: SliderEngaged.none,
        RunPhase.standby: SliderEngaged.hold,
        RunPhase.selfTest: SliderEngaged.heat,
        RunPhase.igniting: SliderEngaged.heat,
        RunPhase.running: SliderEngaged.heat,
        RunPhase.coolingDown: SliderEngaged.none,
        RunPhase.ventilating: SliderEngaged.fan,
        RunPhase.priming: SliderEngaged.hold,
        RunPhase.fault: SliderEngaged.none,
        RunPhase.unknown: SliderEngaged.hold,
      };
      expect(expected.keys, containsAll(RunPhase.values));
      expected.forEach((phase, engaged) {
        final view = viewOf(sampleState(phase));
        expect(view.engaged, engaged, reason: phase.name);
        expect(
          view.controlsLocked,
          phase == RunPhase.coolingDown,
          reason: phase.name,
        );
        // Held without heating, the screen keeps the plain look.
        if (engaged == SliderEngaged.hold) {
          expect(view.look, HeaterLook.off, reason: phase.name);
        }
        // Out of reach there is nothing to hold: locked, both at rest.
        for (final link in [HeaterLink.connecting, HeaterLink.lost]) {
          final away = HeaterView(
            state: sampleState(phase),
            capabilities: FakeHeater.defaultCapabilities,
            unit: TemperatureUnit.celsius,
            link: link,
          );
          expect(away.engaged, SliderEngaged.none, reason: phase.name);
          expect(away.controlsLocked, isTrue, reason: phase.name);
        }
      });
    });

    test('a fault shows the number from the display code', () {
      HeaterView fault(String displayCode) => viewOf(
        sampleState(
          RunPhase.fault,
          error: HeaterError(
            category: HeaterErrorCategory.flameOut,
            rawCode: 3,
            displayCode: displayCode,
          ),
        ),
      );
      expect(fault('E08').headline, 'Error 08');
      expect(fault('E-10').headline, 'Error 10');
      expect(fault('7').headline, 'Error 7');
      expect(fault('ERR').headline, 'Error ERR');
    });

    test('the fault wording follows the category, never the number', () {
      // The same number, three different faults.
      for (final category in [
        HeaterErrorCategory.voltageLow,
        HeaterErrorCategory.overheat,
        HeaterErrorCategory.ignitionFailure,
      ]) {
        final view = viewOf(
          sampleState(
            RunPhase.fault,
            error: HeaterError(
              category: category,
              rawCode: 8,
              displayCode: 'E08',
            ),
          ),
        );
        expect(view.headline, 'Error 08');
        expect(view.sentenceLead, errorCopyFor(category).name);
        expect(view.sentence, errorCopyFor(category).advice);
      }
      expect(
        errorCopyFor(HeaterErrorCategory.overheat).name,
        isNot(errorCopyFor(HeaterErrorCategory.voltageLow).name),
      );
    });

    test('the ten draft errors are the prototype\'s, in category order', () {
      final source = File('design/prototype/Main.dc.html').readAsStringSync();
      final rows = RegExp(r"\['(\d\d)', '([^']+)', ' ([^']+)'\]")
          .allMatches(source)
          .toList();
      expect(rows, hasLength(10));
      const order = [
        HeaterErrorCategory.voltageLow,
        HeaterErrorCategory.voltageHigh,
        HeaterErrorCategory.glowPlug,
        HeaterErrorCategory.fuelPump,
        HeaterErrorCategory.overheat,
        HeaterErrorCategory.fan,
        HeaterErrorCategory.communication,
        HeaterErrorCategory.flameOut,
        HeaterErrorCategory.sensor,
        HeaterErrorCategory.ignitionFailure,
      ];
      for (var i = 0; i < order.length; i++) {
        final copy = errorCopyFor(order[i]);
        expect(copy.name, rows[i].group(2), reason: '${order[i]}');
        expect(copy.advice, rows[i].group(3), reason: '${order[i]}');
      }
    });

    test('every category has a name and advice', () {
      for (final category in HeaterErrorCategory.values) {
        final copy = errorCopyFor(category);
        expect(copy.name, endsWith('.'));
        expect(copy.advice, endsWith('.'));
      }
    });
  });

  group('colours', () {
    test('wash and accent per look', () {
      const t = LeFuegoTokens.light;
      Color bg(RunPhase p) => HeaterLook.of(p).background(t);
      Color accent(RunPhase p) => HeaterLook.of(p).accent(t);
      expect(bg(RunPhase.off), t.base);
      expect(accent(RunPhase.off), t.ink);
      expect(bg(RunPhase.standby), t.base);
      for (final p in [
        RunPhase.selfTest,
        RunPhase.igniting,
        RunPhase.running,
      ]) {
        expect(bg(p), t.heatBg);
        expect(accent(p), t.heat);
      }
      for (final p in [RunPhase.coolingDown, RunPhase.ventilating]) {
        expect(bg(p), t.coolBg);
        expect(accent(p), t.cool);
      }
      expect(bg(RunPhase.fault), t.faultBg);
      expect(accent(RunPhase.fault), t.fault);
    });

    test('the slider track is grey on the plain background only', () {
      for (final t in [LeFuegoTokens.light, LeFuegoTokens.dark]) {
        for (final p in RunPhase.values) {
          final look = HeaterLook.of(p);
          expect(
            look.track(t),
            look.background(t) == t.base ? t.track : t.surface,
            reason: '$p',
          );
        }
      }
    });

    test('the tokens are the prototype\'s, light and dark', () {
      final source = File('design/prototype/Main.dc.html').readAsStringSync();
      final blocks = RegExp(
        r'const t = dark \? \{(.*?)\} : \{(.*?)\};',
        dotAll: true,
      ).firstMatch(source)!;

      Map<String, Color> parse(String block) {
        final out = <String, Color>{};
        for (final m in RegExp(
          r"(\w+): '(#[0-9A-Fa-f]{6}|rgba\(([^)]+)\))'",
        ).allMatches(block)) {
          final value = m.group(2)!;
          if (value.startsWith('#')) {
            out[m.group(1)!] = Color(
              0xFF000000 | int.parse(value.substring(1), radix: 16),
            );
          } else {
            final parts = m.group(3)!.split(',').map((s) => s.trim()).toList();
            out[m.group(1)!] = Color.fromRGBO(
              int.parse(parts[0]),
              int.parse(parts[1]),
              int.parse(parts[2]),
              double.parse(parts[3]),
            );
          }
        }
        return out;
      }

      Map<String, Color> mine(LeFuegoTokens t) => {
        'ink': t.ink,
        'muted': t.muted,
        'base': t.base,
        'surface': t.surface,
        'track': t.track,
        'faint': t.faint,
        'ghost': t.ghost,
        'lockLine': t.lockLine,
        'lockFill': t.lockFill,
        'ok': t.ok,
        'heatBg': t.heatBg,
        'heat': t.heat,
        'coolBg': t.coolBg,
        'cool': t.cool,
        'faultBg': t.faultBg,
        'fault': t.fault,
        'onAccent': t.onAccent,
        'heatTint': t.heatTint,
        'coolTint': t.coolTint,
      };

      expect(mine(LeFuegoTokens.dark), parse(blocks.group(1)!));
      expect(mine(LeFuegoTokens.light), parse(blocks.group(2)!));
    });
  });

  group('setpoint', () {
    test('temperature mode steps the target by one degree', () {
      final view = viewOf(sampleState(RunPhase.off));
      expect(view.setpointKind, SetpointKind.temperature);
      expect(view.setpointKind.label, 'Set to');
      expect(view.setpoint, 21);
      expect(view.step(1), const SetTargetTemperature(22));
      expect(view.step(-1), const SetTargetTemperature(20));
    });

    test('level mode steps the heating level', () {
      final view = viewOf(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      expect(view.setpointKind, SetpointKind.level);
      expect(view.setpointKind.label, 'Level');
      expect(view.setpoint, 6);
      expect(view.step(1), const SetHeatingLevel(7));
      expect(view.step(-1), const SetHeatingLevel(5));
    });

    test('fan only steps the fan level, whatever the heating mode', () {
      for (final mode in HeatingMode.values) {
        final view = viewOf(
          sampleState(RunPhase.ventilating, heatingMode: mode),
        );
        expect(view.setpointKind, SetpointKind.fanLevel);
        expect(view.setpointKind.label, 'Fan level');
        expect(view.setpoint, 5);
        expect(view.step(1), const SetFanLevel(6));
        expect(view.step(-1), const SetFanLevel(4));
        expect((view.tape.lo, view.tape.hi, view.tape.pitch), (1, 10, 36.0));
        expect(view.tape.cabin, isNull);
      }
    });

    test('the setpoint is the heating one in every other phase', () {
      for (final phase in RunPhase.values) {
        if (phase == RunPhase.ventilating) continue;
        expect(
          viewOf(sampleState(phase)).setpointKind,
          SetpointKind.temperature,
          reason: '$phase',
        );
      }
    });

    test('nothing is sent at the end of a range', () {
      expect(viewOf(sampleState(RunPhase.off, target: 32)).step(1), isNull);
      expect(viewOf(sampleState(RunPhase.off, target: 8)).step(-1), isNull);
      expect(
        viewOf(
          sampleState(
            RunPhase.off,
            heatingMode: HeatingMode.level,
            heatingLevel: 10,
          ),
        ).step(1),
        isNull,
      );
      expect(
        viewOf(sampleState(RunPhase.ventilating, fanLevel: 1)).step(-1),
        isNull,
      );
    });

    test('nothing can be stepped while the heater cools down', () {
      final view = viewOf(sampleState(RunPhase.coolingDown));
      expect(view.controlsLocked, isTrue);
      expect(view.setpoint, 21);
      expect(view.canStep, isFalse);
      expect(view.step(1), isNull);
      expect(view.step(-1), isNull);
      for (final p in RunPhase.values) {
        if (p == RunPhase.coolingDown) continue;
        expect(viewOf(sampleState(p)).controlsLocked, isFalse, reason: '$p');
      }
    });

    test('an unknown setpoint cannot be stepped', () {
      final view = viewOf(sampleState(RunPhase.off, target: null));
      expect(view.setpoint, isNull);
      expect(view.canStep, isFalse);
      expect(view.step(1), isNull);
    });
  });

  group('Fahrenheit', () {
    const f = TemperatureUnit.fahrenheit;

    test('readings are converted and rounded', () {
      expect(f.show(21), 70);
      expect(f.show(12), 54);
      expect(f.show(-10), 14);
      expect(f.show(45), 113);
      expect(f.show(164), 327);
      final view = viewOf(sampleState(RunPhase.running), unit: f);
      expect(view.cabin, 64);
      expect(view.setpoint, 70);
      expect(view.body.value, '327 °F');
      expect(
        view.sentence,
        'Heating the cabin to 70 °F. Runs until you stop it.',
      );
    });

    test('the tape covers the same span at 8 px per degree', () {
      final tape = viewOf(sampleState(RunPhase.running), unit: f).tape;
      expect((tape.lo, tape.hi, tape.pitch), (14, 113, 8.0));
      expect(tape.value, 70);
      expect(tape.cabin, 64);
      final c = viewOf(sampleState(RunPhase.running)).tape;
      expect((c.lo, c.hi, c.pitch), (-10, 45, 12.0));
    });

    test('an arrow moves the target by one degree Fahrenheit', () {
      final view = viewOf(sampleState(RunPhase.off), unit: f);
      final up = view.step(1) as SetTargetTemperature;
      final down = view.step(-1) as SetTargetTemperature;
      expect(up.celsius, closeTo((71 - 32) * 5 / 9, 1e-9));
      expect(down.celsius, closeTo((69 - 32) * 5 / 9, 1e-9));
      expect(f.show(up.celsius), 71);
      expect(f.show(down.celsius), 69);
    });

    test('stepping walks the whole range, 46 to 90, and stops there', () {
      var target = 8.0;
      final seen = <int>[f.show(target)];
      while (true) {
        final command = viewOf(
          sampleState(RunPhase.off, target: target),
          unit: f,
        ).step(1);
        if (command == null) break;
        target = (command as SetTargetTemperature).celsius;
        expect(target, inInclusiveRange(8, 32));
        seen.add(f.show(target));
      }
      expect(seen, [for (var v = 46; v <= 90; v++) v]);
      while (true) {
        final command = viewOf(
          sampleState(RunPhase.off, target: target),
          unit: f,
        ).step(-1);
        if (command == null) break;
        target = (command as SetTargetTemperature).celsius;
      }
      expect(f.show(target), 46);
    });
  });

  group('tape', () {
    test('long ticks and numbers every five degrees', () {
      final tape = viewOf(sampleState(RunPhase.off, cabin: 12)).tape;
      expect(tape.isMajor(20), isTrue);
      expect(tape.isMajor(-10), isTrue);
      expect(tape.isMajor(21), isFalse);
      expect(tape.showsNumber(20), isTrue);
      expect(tape.showsNumber(21), isFalse);
    });

    test('a number steps aside when the cabin marker lands near it', () {
      // 12 px per degree: one degree away is too close, two is clear.
      expect(
        viewOf(sampleState(RunPhase.off, cabin: 15)).tape.showsNumber(15),
        isFalse,
      );
      expect(
        viewOf(sampleState(RunPhase.off, cabin: 14)).tape.showsNumber(15),
        isFalse,
      );
      expect(
        viewOf(sampleState(RunPhase.off, cabin: 13)).tape.showsNumber(15),
        isTrue,
      );
    });

    test('every level has a number', () {
      final tape = viewOf(
        sampleState(RunPhase.off, heatingMode: HeatingMode.level),
      ).tape;
      for (var v = 1; v <= 10; v++) {
        expect(tape.showsNumber(v), isTrue);
      }
    });
  });

  group('readings', () {
    test('formats', () {
      final view = viewOf(
        sampleState(RunPhase.running),
        runTime: const Duration(hours: 1, minutes: 58, seconds: 40),
      );
      expect(view.supply.value, '13.1 V');
      expect(view.body.value, '164 °C');
      expect(view.run.value, '1:58');
      expect(view.altitude.value, '2,140 m');
    });

    test('the first minute of a run counts in seconds', () {
      Reading run(Duration t) =>
          viewOf(sampleState(RunPhase.selfTest), runTime: t).run;
      // Nothing has run yet: hours and minutes, at zero.
      expect(run(Duration.zero).value, '0:00');
      expect(run(const Duration(seconds: 1)).value, '1 s');
      expect(run(const Duration(seconds: 42, milliseconds: 900)).value, '42 s');
      expect(run(const Duration(seconds: 42)).spoken, 'Run time: 42 seconds');
      expect(run(const Duration(seconds: 59)).value, '59 s');
      expect(run(const Duration(minutes: 1)).value, '0:01');
      expect(run(const Duration(minutes: 61)).value, '1:01');
    });

    test('the state in a few words, for the list of heaters', () {
      expect(viewOf(sampleState(RunPhase.off)).summary, 'Off');
      expect(viewOf(sampleState(RunPhase.running)).summary, 'Heating to 21 °C');
      expect(
        viewOf(sampleState(RunPhase.running, heatingMode: HeatingMode.level))
            .summary,
        'Heating at level 6',
      );
      expect(viewOf(sampleState(RunPhase.coolingDown)).summary, 'Cooling down');
      expect(
        viewOf(
          sampleState(
            RunPhase.fault,
            error: const HeaterError(
              category: HeaterErrorCategory.flameOut,
              rawCode: 8,
              displayCode: 'E08',
            ),
          ),
        ).summary,
        'Error 08',
      );
    });

    test('missing readings show dashes', () {
      final view = viewOf(
        const HeaterState(phase: RunPhase.off),
        runTime: null,
      );
      expect(view.supply.value, '--');
      expect(view.body.value, '--');
      expect(view.run.value, '--');
      expect(view.altitude.value, '--');
      expect(view.cabin, isNull);
    });

    test('altitude without a thousands comma', () {
      expect(
        viewOf(sampleState(RunPhase.off, altitude: 310)).altitude.value,
        '310 m',
      );
      expect(
        viewOf(sampleState(RunPhase.off, altitude: 0)).altitude.value,
        '0 m',
      );
    });
  });

  group('run time', () {
    late DateTime now;
    DateTime clock() => now;
    void pass(Duration d) => now = now.add(d);

    setUp(() => now = DateTime(2026, 12, 8, 9));

    test('counts from the start of heating, through cooling, to off', () {
      final run = RunClock(RunPhase.off, now: clock);
      expect(run.elapsed, Duration.zero);
      expect(run.counting, isFalse);

      run.update(RunPhase.selfTest);
      pass(const Duration(minutes: 1));
      run.update(RunPhase.igniting);
      pass(const Duration(minutes: 2));
      run.update(RunPhase.running);
      pass(const Duration(minutes: 39));
      expect(run.elapsed, const Duration(minutes: 42));
      expect(run.counting, isTrue);

      run.update(RunPhase.coolingDown);
      pass(const Duration(minutes: 3));
      expect(run.elapsed, const Duration(minutes: 45));

      run.update(RunPhase.off);
      expect(run.elapsed, Duration.zero);
      expect(run.counting, isFalse);
    });

    test('counts from the start of the fan', () {
      final run = RunClock(RunPhase.off, now: clock);
      run.update(RunPhase.ventilating);
      pass(const Duration(minutes: 12));
      expect(run.elapsed, const Duration(minutes: 12));
      run.update(RunPhase.off);
      expect(run.elapsed, Duration.zero);
    });

    test('holds still on a fault and starts again from zero', () {
      final run = RunClock(RunPhase.off, now: clock);
      run.update(RunPhase.selfTest);
      pass(const Duration(minutes: 17));
      run.update(RunPhase.fault);
      pass(const Duration(minutes: 30));
      expect(run.elapsed, const Duration(minutes: 17));
      expect(run.counting, isFalse);

      run.update(RunPhase.selfTest);
      pass(const Duration(minutes: 1));
      expect(run.elapsed, const Duration(minutes: 1));
    });

    test('is not known when the heater was already running', () {
      final run = RunClock(RunPhase.running, now: clock);
      expect(run.elapsed, isNull);
      run.update(RunPhase.coolingDown);
      expect(run.elapsed, isNull);
      run.update(RunPhase.off);
      expect(run.elapsed, Duration.zero);
    });
  });

  group('a setpoint by value', () {
    final heatingTo21 = sampleState(RunPhase.running);

    test('the range is the heater\'s, in what the screen shows', () {
      expect(viewOf(heatingTo21).setpointRange, (min: 8, max: 32));
      expect(
        viewOf(heatingTo21, unit: TemperatureUnit.fahrenheit).setpointRange,
        (min: 46, max: 90),
      );
      expect(
        viewOf(sampleState(RunPhase.running, heatingMode: HeatingMode.level))
            .setpointRange,
        (min: 1, max: 10),
      );
      // Nothing can be set while the heater cools down.
      expect(viewOf(sampleState(RunPhase.coolingDown)).setpointRange, isNull);
    });

    test('a step is one whole unit, held inside the range', () {
      final view = viewOf(heatingTo21);
      expect(view.stepFrom(21, 1), 22);
      expect(view.stepFrom(21, -1), 20);
      expect(view.stepFrom(32, 1), 32);
      expect(view.stepFrom(8, -1), 8);
      expect(viewOf(sampleState(RunPhase.coolingDown)).stepFrom(21, 1), isNull);
    });

    test('the command carries the value itself, from wherever the heater '
        'is', () {
      final view = viewOf(heatingTo21);
      expect(view.commandFor(30), const SetTargetTemperature(30));
      expect(view.commandFor(8), const SetTargetTemperature(8));
      // What the heater already has needs no command.
      expect(view.commandFor(21), isNull);
      // Outside the range it is the nearest end.
      expect(view.commandFor(99), const SetTargetTemperature(32));
      final level = viewOf(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      expect(level.commandFor(10), const SetHeatingLevel(10));
      expect(level.commandFor(6), isNull);
      final fan = viewOf(sampleState(RunPhase.ventilating));
      expect(fan.commandFor(1), const SetFanLevel(1));
      expect(viewOf(sampleState(RunPhase.coolingDown)).commandFor(25), isNull);
    });

    test('in Fahrenheit the command is the Celsius for the degree shown', () {
      final view = viewOf(heatingTo21, unit: TemperatureUnit.fahrenheit);
      final command = view.commandFor(75) as SetTargetTemperature;
      expect(command.celsius, closeTo((75 - 32) * 5 / 9, 1e-9));
      expect(view.commandFor(70), isNull);
    });

    test('the heater confirms a value by reporting it', () {
      expect(viewOf(heatingTo21).confirms(21), isTrue);
      expect(viewOf(heatingTo21).confirms(22), isFalse);
      final level = viewOf(
        sampleState(RunPhase.running, heatingMode: HeatingMode.level),
      );
      expect(level.confirms(6), isTrue);
      expect(level.confirms(21), isFalse);
      expect(viewOf(sampleState(RunPhase.coolingDown)).confirms(21), isFalse);
    });

    test('a heater that counts in the other unit confirms with its nearest '
        'whole degree', () {
      // The heater counts in Celsius; the screen shows Fahrenheit.
      HeaterView view(double target) => HeaterView(
        state: sampleState(RunPhase.running, target: target),
        capabilities: HcalorySession.heaterCapabilities,
        unit: TemperatureUnit.fahrenheit,
        heaterUnit: TemperatureUnit.celsius,
      );
      // 71 °F is 21.7 °C, which the heater takes as 22.
      expect(view(21).commandFor(71), const SetTargetTemperature(22));
      expect(view(22).confirms(71), isTrue);
      expect(view(21).confirms(71), isFalse);
      // From 72 °F (22 °C) one shown degree down would round back to 22:
      // the step is one of the heater's own degrees, to 70 °F.
      expect(view(22).stepFrom(72, -1), 70);
      expect(view(22).stepFrom(72, 1), 73);
      // From a value the heater does not have, a step is one shown degree.
      expect(view(22).stepFrom(75, -1), 74);
      // The range in Fahrenheit is the heater's 0 to 40 °C.
      expect(view(22).setpointRange, (min: 32, max: 104));
    });

    test('a value on its way is shown in place of the heater\'s own, and '
        'said to be unconfirmed', () {
      final view = HeaterView(
        state: heatingTo21,
        capabilities: FakeHeater.defaultCapabilities,
        unit: TemperatureUnit.celsius,
        pending: 25,
      );
      expect(view.heaterSetpoint, 21);
      expect(view.pending, 25);
      expect(view.setpoint, 25);
      expect(view.setpointSpoken, 'Set to 25 °C, not confirmed yet');
      expect(view.tape.value, 25);
      expect(view.scaleValueSpoken(), '25 °C');
      expect(view.scaleValueSpoken(1), '26 °C');
      expect(view.scaleValueSpoken(-1), '24 °C');
      // The sentence goes on saying what the heater is doing.
      expect(view.sentence, contains('Heating the cabin to 21 °C'));
      // And nothing is pending where nothing can be set.
      final locked = HeaterView(
        state: sampleState(RunPhase.coolingDown),
        capabilities: FakeHeater.defaultCapabilities,
        unit: TemperatureUnit.celsius,
        pending: 25,
      );
      expect(locked.pending, isNull);
      expect(locked.setpoint, 21);
    });
  });

  group('a heater that is not connected, on its card', () {
    HeaterView card({
      HeaterLink link = HeaterLink.lost,
      LinkProblem? problem,
      bool pinNeeded = false,
      bool held = false,
    }) => HeaterView(
      state: sampleState(RunPhase.running),
      capabilities: FakeHeater.defaultCapabilities,
      unit: TemperatureUnit.celsius,
      link: link,
      problem: problem,
      pinNeeded: pinNeeded,
      held: held,
    );

    test('says why in a few plain words', () {
      expect(card(link: HeaterLink.connecting).summary, 'Connecting');
      expect(card(problem: LinkProblem.notFound).summary, 'Out of reach');
      expect(card(problem: LinkProblem.lost).summary, 'Connection lost');
      expect(card(problem: LinkProblem.connectFailed).summary, 'Can’t connect');
      expect(
        card(problem: LinkProblem.bluetoothOff).summary,
        'Bluetooth is off',
      );
      expect(
        card(problem: LinkProblem.bluetoothDenied).summary,
        'Bluetooth not allowed',
      );
      expect(
        card(problem: LinkProblem.bluetoothUnavailable).summary,
        'No Bluetooth',
      );
      expect(card(problem: LinkProblem.notAHeater).summary, 'Not recognised');
      expect(
        card(problem: LinkProblem.pinRefused, pinNeeded: true).summary,
        'PIN needed',
      );
      expect(
        card(problem: LinkProblem.noAnswer, pinNeeded: true).summary,
        'PIN needed',
      );
      expect(card(held: true).summary, 'Open to connect');
      expect(card().summary, 'Not connected');
    });

    test('shows no reading, whatever the session still holds', () {
      for (final problem in LinkProblem.values) {
        final view = card(problem: problem);
        expect(view.cabin, isNull, reason: problem.name);
        expect(view.look, HeaterLook.off, reason: problem.name);
      }
    });

    test('on its own screen, a PIN that was not taken points to Settings', () {
      expect(
        card(problem: LinkProblem.pinRefused, pinNeeded: true).sentence,
        contains('refused the PIN'),
      );
      final notLetIn = card(problem: LinkProblem.noAnswer, pinNeeded: true);
      expect(notLetIn.sentence, contains('did not let the app in'));
      expect(notLetIn.sentence, contains('in Settings, under PIN'));
    });
  });
}
