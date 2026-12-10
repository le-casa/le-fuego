import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'error_copy.dart';

/// The unit temperatures are shown in. The library works in Celsius only,
/// so Fahrenheit is converted here.
enum TemperatureUnit {
  celsius('°C'),
  fahrenheit('°F');

  const TemperatureUnit(this.symbol);

  /// The unit as it is written after a number.
  final String symbol;

  /// [celsius] as a whole number of degrees in this unit.
  int show(double celsius) => switch (this) {
    TemperatureUnit.celsius => celsius.round(),
    TemperatureUnit.fahrenheit => (celsius * 9 / 5 + 32).round(),
  };
}

/// The handful of looks the screen has. Several run phases share one.
enum HeaterLook {
  off,
  starting,
  running,
  cooling,
  fan,
  fault;

  /// The look for [phase]. Standby looks like off. Priming and an unknown
  /// phase have no design yet and also take the off look.
  static HeaterLook of(RunPhase phase) => switch (phase) {
    RunPhase.off ||
    RunPhase.standby ||
    RunPhase.priming ||
    RunPhase.unknown => HeaterLook.off,
    RunPhase.selfTest || RunPhase.igniting => HeaterLook.starting,
    RunPhase.running => HeaterLook.running,
    RunPhase.coolingDown => HeaterLook.cooling,
    RunPhase.ventilating => HeaterLook.fan,
    RunPhase.fault => HeaterLook.fault,
  };

  /// The wash behind the whole screen.
  Color background(LeFuegoTokens t) => switch (this) {
    HeaterLook.off => t.base,
    HeaterLook.starting || HeaterLook.running => t.heatBg,
    HeaterLook.cooling || HeaterLook.fan => t.coolBg,
    HeaterLook.fault => t.faultBg,
  };

  /// The slider track's fill. It has no outline: over a wash the surface
  /// sets it apart, and on the plain background it takes a grey of its own.
  Color track(LeFuegoTokens t) => this == HeaterLook.off ? t.track : t.surface;

  /// The colour of the headline and the setpoint marker.
  Color accent(LeFuegoTokens t) => switch (this) {
    HeaterLook.off => t.ink,
    HeaterLook.starting || HeaterLook.running => t.heat,
    HeaterLook.cooling || HeaterLook.fan => t.cool,
    HeaterLook.fault => t.fault,
  };
}

/// What the slider's handles rest on.
enum SliderEngaged { none, heat, fan }

/// Which number the arrows change.
enum SetpointKind {
  temperature('Set to'),
  level('Level'),
  fanLevel('Fan level');

  const SetpointKind(this.label);

  /// The label above the value.
  final String label;
}

/// The scale on the right edge: which values it shows and how far apart.
@immutable
class TapeSpec {
  const TapeSpec({
    required this.lo,
    required this.hi,
    required this.pitch,
    required this.majorEvery,
    required this.value,
    this.cabin,
  });

  /// The lowest and highest value on the tape.
  final int lo;
  final int hi;

  /// The distance between two neighbouring values, in logical pixels.
  final double pitch;

  /// Every value that divides by this gets a long tick and a number.
  final int majorEvery;

  /// The value under the marker. The middle of the tape when the setpoint
  /// is not known.
  final double value;

  /// The cabin reading, marked on a temperature tape with a house.
  final int? cabin;

  bool isMajor(int v) => v % majorEvery == 0;

  /// Whether [v] carries its number. A number steps aside when the cabin
  /// marker lands on or near it: the house is drawn 16 px tall in the
  /// numbers' own column, and at less than 16 px between their centres the
  /// two touch.
  bool showsNumber(int v) {
    if (!isMajor(v)) return false;
    final c = cabin;
    return c == null || (v - c).abs() * pitch >= 16;
  }

  @override
  bool operator ==(Object other) =>
      other is TapeSpec &&
      other.lo == lo &&
      other.hi == hi &&
      other.pitch == pitch &&
      other.majorEvery == majorEvery &&
      other.value == value &&
      other.cabin == cabin;

  @override
  int get hashCode => Object.hash(lo, hi, pitch, majorEvery, value, cabin);
}

/// One of the four readings under the cabin zone.
typedef Reading = ({String label, String value, String spoken});

/// Everything the heater screen shows, worked out from one [HeaterState].
///
/// No widgets here, so the wording and the numbers can be tested alone.
@immutable
class HeaterView {
  const HeaterView({
    required this.state,
    required this.capabilities,
    required this.unit,
    this.runTime = Duration.zero,
  });

  final HeaterState state;
  final HeaterCapabilities capabilities;
  final TemperatureUnit unit;

  /// How long the heater has been running, counted by the app. Null when
  /// the app did not see the run start.
  final Duration? runTime;

  HeaterLook get look => HeaterLook.of(state.phase);

  bool get _fanOnly => state.phase == RunPhase.ventilating;

  HeatingMode? get _mode =>
      state.heatingMode ??
      (capabilities.targetTemperatureRange != null
          ? HeatingMode.temperature
          : (capabilities.levelRange != null ? HeatingMode.level : null));

  // Status ---------------------------------------------------------------

  /// The headline: a word or two for the run phase, or "Error NN".
  String get headline => switch (state.phase) {
    RunPhase.off || RunPhase.standby => 'Off',
    RunPhase.selfTest => 'Starting',
    RunPhase.igniting => 'Igniting',
    RunPhase.running => 'Heating',
    RunPhase.coolingDown => 'Cooling down',
    RunPhase.ventilating => 'Fan only',
    RunPhase.priming => 'Priming',
    RunPhase.unknown => 'Unknown state',
    RunPhase.fault => _faultHeadline,
  };

  String get _faultHeadline {
    final error = state.error;
    return error == null ? 'Error' : 'Error ${errorNumber(error)}';
  }

  /// The bold opening of the sentence: the error's name on a fault, empty
  /// otherwise.
  String get sentenceLead {
    if (state.phase != RunPhase.fault) return '';
    return errorCopyFor(state.error?.category ?? HeaterErrorCategory.unknown)
        .name;
  }

  /// The sentence under the headline. On a fault it follows [sentenceLead].
  String get sentence {
    switch (state.phase) {
      case RunPhase.off || RunPhase.standby:
        return 'Slide the flame right for heat, or the fan left for air only.';
      case RunPhase.selfTest:
        return 'The glow plug is warming. Heat in a few minutes.';
      case RunPhase.igniting:
        return 'Fuel is flowing. Heat in a few minutes.';
      case RunPhase.running:
        return '$_runningSentence Runs until you stop it.';
      case RunPhase.coolingDown:
        return 'The fan runs for a few minutes. Keep the power connected.';
      case RunPhase.ventilating:
        final level = state.fanLevel;
        final max = capabilities.fanLevelRange?.max;
        final at = level == null
            ? ''
            : (max == null
                  ? ', at fan level $level'
                  : ', at fan level $level of $max');
        return 'Moving air with no heat$at. Runs until you stop it.';
      case RunPhase.priming:
        return 'The fuel pump is filling the fuel line.';
      case RunPhase.unknown:
        return 'The heater reports a state this app does not know.';
      case RunPhase.fault:
        return errorCopyFor(
          state.error?.category ?? HeaterErrorCategory.unknown,
        ).advice;
    }
  }

  String get _runningSentence {
    if (_mode == HeatingMode.level) {
      final level = state.heatingLevel;
      final max = capabilities.levelRange?.max;
      if (level == null) return 'Heating.';
      return max == null
          ? 'Running at level $level.'
          : 'Running at level $level of $max.';
    }
    final target = state.targetTemperature;
    if (target == null) return 'Heating the cabin.';
    return 'Heating the cabin to ${unit.show(target)} ${unit.symbol}.';
  }

  /// The state in a few words, for the heater's card in the list.
  String get summary {
    if (state.phase != RunPhase.running) return headline;
    if (_mode == HeatingMode.level) {
      final level = state.heatingLevel;
      return level == null ? 'Heating' : 'Heating at level $level';
    }
    final target = state.targetTemperature;
    return target == null
        ? 'Heating'
        : 'Heating to ${unit.show(target)} ${unit.symbol}';
  }

  // Cabin ----------------------------------------------------------------

  /// The cabin temperature in whole degrees of [unit], or null when the
  /// heater does not report one.
  int? get cabin {
    final c = state.cabinTemperature;
    return c == null ? null : unit.show(c);
  }

  String get cabinSpoken {
    final c = cabin;
    return c == null ? 'Cabin: no reading' : 'Cabin: $c ${unit.symbol}';
  }

  // Setpoint -------------------------------------------------------------

  /// In fan only the arrows set the fan level, whatever the heating mode.
  /// Otherwise they set the target temperature or the heating level.
  SetpointKind get setpointKind {
    if (_fanOnly) return SetpointKind.fanLevel;
    return _mode == HeatingMode.level
        ? SetpointKind.level
        : SetpointKind.temperature;
  }

  /// The setpoint as shown, or null when it is not known.
  int? get setpoint => switch (setpointKind) {
    SetpointKind.fanLevel => state.fanLevel,
    SetpointKind.level => state.heatingLevel,
    SetpointKind.temperature => switch (state.targetTemperature) {
      null => null,
      final target => unit.show(target),
    },
  };

  String get setpointSpoken {
    final v = setpoint;
    final label = setpointKind.label;
    if (v == null) return '$label: not known';
    return setpointKind == SetpointKind.temperature
        ? '$label $v ${unit.symbol}'
        : '$label $v';
  }

  /// Whether the arrows do anything: the controls are not locked, the
  /// value is known and the heater says what range it accepts.
  bool get canStep =>
      !controlsLocked &&
      switch (setpointKind) {
        SetpointKind.fanLevel =>
          state.fanLevel != null && capabilities.fanLevelRange != null,
        SetpointKind.level =>
          state.heatingLevel != null && capabilities.levelRange != null,
        SetpointKind.temperature =>
          state.targetTemperature != null &&
              capabilities.targetTemperatureRange != null,
      };

  /// The command that moves the setpoint one step up ([delta] 1) or down
  /// ([delta] -1), or null when it is already at that end of its range.
  ///
  /// A temperature steps by one whole degree of [unit], and is sent in
  /// Celsius, held inside the heater's range.
  HeaterCommand? step(int delta) {
    if (!canStep) return null;
    switch (setpointKind) {
      case SetpointKind.fanLevel:
        final range = capabilities.fanLevelRange!;
        final next = (state.fanLevel! + delta).clamp(range.min, range.max);
        return next == state.fanLevel ? null : SetFanLevel(next);
      case SetpointKind.level:
        final range = capabilities.levelRange!;
        final next = (state.heatingLevel! + delta).clamp(range.min, range.max);
        return next == state.heatingLevel ? null : SetHeatingLevel(next);
      case SetpointKind.temperature:
        final range = capabilities.targetTemperatureRange!;
        final current = state.targetTemperature!;
        final shown = unit.show(current) + delta;
        final wanted = unit == TemperatureUnit.fahrenheit
            ? (shown - 32) * 5 / 9
            : shown.toDouble();
        final next = wanted.clamp(range.min, range.max).toDouble();
        if (unit.show(next) == unit.show(current)) return null;
        return SetTargetTemperature(next);
    }
  }

  // Tape -----------------------------------------------------------------

  /// The scale beside the setpoint: -10 to 45 °C at 12 px per degree, the
  /// same span in °F at 8 px per degree, or the levels at 36 px each.
  TapeSpec get tape {
    final value = setpoint;
    switch (setpointKind) {
      case SetpointKind.temperature:
        final f = unit == TemperatureUnit.fahrenheit;
        final lo = f ? 14 : -10;
        final hi = f ? 113 : 45;
        return TapeSpec(
          lo: lo,
          hi: hi,
          pitch: f ? 8 : 12,
          majorEvery: 5,
          value: value?.toDouble() ?? (lo + hi) / 2,
          cabin: cabin,
        );
      case SetpointKind.level || SetpointKind.fanLevel:
        final range = setpointKind == SetpointKind.fanLevel
            ? capabilities.fanLevelRange
            : capabilities.levelRange;
        final lo = range?.min ?? 1;
        final hi = range?.max ?? 10;
        return TapeSpec(
          lo: lo,
          hi: hi,
          pitch: 36,
          majorEvery: 1,
          value: value?.toDouble() ?? (lo + hi) / 2,
        );
    }
  }

  // Readings -------------------------------------------------------------

  Reading get supply {
    final v = state.supplyVoltage;
    return (
      label: 'Supply',
      value: v == null ? '--' : '${v.toStringAsFixed(1)} V',
      spoken: v == null
          ? 'Supply: no reading'
          : 'Supply: ${v.toStringAsFixed(1)} volts',
    );
  }

  Reading get body {
    final c = state.bodyTemperature;
    final shown = c == null ? null : '${unit.show(c)} ${unit.symbol}';
    return (
      label: 'Heater body',
      value: shown ?? '--',
      spoken: 'Heater body: ${shown ?? 'no reading'}',
    );
  }

  /// Hours and minutes, as `0:42`. The first minute counts in seconds, as
  /// `42 s`, so the clock is seen to move as soon as the heater starts.
  Reading get run {
    final t = runTime;
    if (t == null) {
      return (label: 'Run time', value: '--', spoken: 'Run time: not known');
    }
    if (t >= const Duration(seconds: 1) && t < const Duration(minutes: 1)) {
      final seconds = t.inSeconds;
      return (
        label: 'Run time',
        value: '$seconds s',
        spoken: 'Run time: $seconds seconds',
      );
    }
    final hours = t.inHours;
    final minutes = t.inMinutes % 60;
    return (
      label: 'Run time',
      value: '$hours:${minutes.toString().padLeft(2, '0')}',
      spoken: 'Run time: $hours hours $minutes minutes',
    );
  }

  /// Metres, with a comma at the thousands, as `2,140 m`.
  Reading get altitude {
    final m = state.altitude;
    return (
      label: 'Altitude',
      value: m == null ? '--' : '${_thousands(m)} m',
      spoken: m == null ? 'Altitude: no reading' : 'Altitude: $m metres',
    );
  }

  // Slider ---------------------------------------------------------------

  SliderEngaged get engaged => switch (look) {
    HeaterLook.starting || HeaterLook.running => SliderEngaged.heat,
    HeaterLook.fan => SliderEngaged.fan,
    HeaterLook.off ||
    HeaterLook.cooling ||
    HeaterLook.fault => SliderEngaged.none,
  };

  /// While the heater cools down nothing can be changed: the slider is
  /// locked and greyed, and the arrows are grey and do nothing. The
  /// maker's app holds its controls the same way.
  bool get controlsLocked => look == HeaterLook.cooling;
}

String _thousands(int value) {
  final digits = value.abs().toString();
  final out = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}
