import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/widgets.dart';

import '../bluetooth/heater_driver.dart';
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

  /// [degrees] of this unit in degrees Celsius.
  double toCelsius(num degrees) => switch (this) {
    TemperatureUnit.celsius => degrees.toDouble(),
    TemperatureUnit.fahrenheit => (degrees - 32) * 5 / 9,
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

  /// The look for [phase]. Standby looks like off, and so do priming and
  /// an unknown phase, which have no design of their own. What sets those
  /// three apart from off is the slider: see [SliderEngaged.hold].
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
enum SliderEngaged {
  /// Both handles at their own ends: the heater can be started.
  none,

  /// The flame handle at the far end, in the heating colours: the heater
  /// is starting or heating.
  heat,

  /// The flame handle at the far end, in neutral colours: the heater is
  /// switched on but not heating (standby, or priming), or it is in a state
  /// the app cannot read. Sliding the handle back switches the heater off;
  /// nothing can be started from here.
  hold,

  /// The fan handle at the far end: fan only.
  fan,
}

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
  /// is not known; the marker is then not drawn, see
  /// [HeaterView.setpointKnown].
  final double value;

  /// The cabin reading, marked on a temperature tape with a house.
  final int? cabin;

  bool isMajor(int v) => v % majorEvery == 0;

  /// The same scale with [value] under the marker: for the moments the
  /// tape follows a finger and sits between two whole values.
  TapeSpec at(double value) => TapeSpec(
    lo: lo,
    hi: hi,
    pitch: pitch,
    majorEvery: majorEvery,
    value: value,
    cabin: cabin,
  );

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

/// Everything the heater screen shows, worked out from one [HeaterState]
/// and how the session stands with its heater.
///
/// No widgets here, so the wording and the numbers can be tested alone.
@immutable
class HeaterView {
  const HeaterView({
    required HeaterState state,
    required this.capabilities,
    required this.unit,
    this._runTime = Duration.zero,
    this.link = HeaterLink.connected,
    this.problem,
    this.pinNeeded = false,
    this.held = false,
    this.heaterUnit,
    this.errorMeanings = ErrorMeanings.established,
    this._pending,
    this._restartIn,
  }) : _last = state;

  /// The session's last reading, current or not.
  final HeaterState _last;
  final HeaterCapabilities capabilities;
  final TemperatureUnit unit;
  final Duration? _runTime;

  /// How the session stands with its heater. Anything but connected and
  /// the screen shows no reading at all: what the session still holds is
  /// old, and an old reading looks just like a current one.
  final HeaterLink link;

  /// Why the heater is not connected, when the session says.
  final LinkProblem? problem;

  /// Whether the app has stopped trying because the heater did not take
  /// its PIN, and waits for another.
  final bool pinNeeded;

  /// Whether the heater is left unconnected because as many others as the
  /// app connects at once already are.
  final bool held;

  /// A setpoint the owner has chosen that the heater has not confirmed
  /// yet, in the units the screen shows. It is shown in place of the
  /// heater's own until the heater reports it, see [setpoint].
  final int? _pending;

  /// The unit the heater itself counts its target in, when its driver
  /// says. A step then always moves the heater's own number, whichever
  /// unit the app shows.
  final TemperatureUnit? heaterUnit;

  /// How sure the wording of a fault can be for this heater.
  final ErrorMeanings errorMeanings;

  /// How much is left of the time the heater ignores a start after a
  /// fault, as the app counted it from the moment it saw the fault begin.
  final Duration? _restartIn;

  bool get connected => link == HeaterLink.connected;

  /// What the screen draws from: the reading while connected, and nothing
  /// at all otherwise.
  HeaterState get state =>
      connected ? _last : const HeaterState(phase: RunPhase.unknown);

  /// How long the heater has been running, counted by the app. Null when
  /// the app did not see the run start, or the heater is not connected.
  Duration? get runTime => connected ? _runTime : null;

  HeaterLook get look =>
      connected ? HeaterLook.of(state.phase) : HeaterLook.off;

  bool get _fanOnly => state.phase == RunPhase.ventilating;

  HeatingMode? get _mode =>
      state.heatingMode ??
      (capabilities.targetTemperatureRange != null
          ? HeatingMode.temperature
          : (capabilities.levelRange != null ? HeatingMode.level : null));

  // Restart hold-off -----------------------------------------------------

  /// How long until the heater will take a start again, or null when
  /// nothing is being waited for: the heater is not in a fault, the app
  /// did not see the fault begin, no hold-off is known for the heater, or
  /// the time is up.
  Duration? get restartIn =>
      connected && state.phase == RunPhase.fault ? _restartIn : null;

  /// Whether the heater is in the time after a fault in which it ignores
  /// a start. The slider is then locked, as it is while the heater cools
  /// down after a stop, and "Try again" is not offered.
  bool get holdingOff => restartIn != null;

  /// Whether the slider offers "Try again": after a fault, once the
  /// heater will take a start, or when nobody knows how long the fault
  /// has lasted.
  bool get offersRetry => look == HeaterLook.fault && !holdingOff;

  /// What is left of the hold-off as minutes and seconds, `1:45`, counted
  /// in whole seconds and rounded up, so it reads `0:01` until the moment
  /// the slider unlocks. Empty when nothing is being waited for.
  String get restartCount {
    final left = restartIn;
    if (left == null) return '';
    final seconds = (left.inMilliseconds / 1000).ceil();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  /// The sentence while the hold-off runs, in place of the fault's advice.
  /// The count is tied to the word before it, so it never stands alone at
  /// the start of a line.
  String get _holdOffSentence =>
      'Cooling down. Try again in\u00A0$restartCount.';

  /// The hold-off sentence for a screen reader, or null when the sentence
  /// is read as written. It counts in minutes, not seconds, so the status
  /// zone is not announced afresh every second.
  String? get sentenceSpoken {
    final left = restartIn;
    if (left == null || !_waitShown) return null;
    final minutes = (left.inMilliseconds / 60000).ceil();
    final wait = minutes <= 1
        ? 'in under a minute'
        : 'in about $minutes minutes';
    return 'Cooling down. Try again $wait.';
  }

  /// Whether the sentence gives way to the countdown while the hold-off
  /// runs. Not for a carbon monoxide alarm: its advice is to get into
  /// fresh air, and nothing takes that off the screen.
  bool get _waitShown =>
      holdingOff && state.error?.category != HeaterErrorCategory.carbonMonoxide;

  // Status ---------------------------------------------------------------

  /// The headline: a word or two for the run phase, "Error NN", or how the
  /// link stands when there is no reading.
  String get headline => switch (link) {
    HeaterLink.connecting => 'Connecting',
    HeaterLink.lost => 'Not connected',
    HeaterLink.connected => _phaseHeadline,
  };

  String get _phaseHeadline => switch (state.phase) {
    RunPhase.off => 'Off',
    RunPhase.standby => 'Standby',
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
    if (!connected || state.phase != RunPhase.fault) return '';
    return _errorCopy.name;
  }

  /// A heater whose codes are not established gets wording that says so,
  /// and a fault that came with no code says that, whatever the heater.
  ErrorCopy get _errorCopy {
    final error = state.error;
    if (error == null) return noCodeErrorCopy;
    return switch (errorMeanings) {
      ErrorMeanings.established => errorCopyFor(error.category),
      ErrorMeanings.unconfirmed => unconfirmedErrorCopy(error),
    };
  }

  /// What to say while there is no reading. The heater is out of reach,
  /// not stopped, and the sentence must not suggest otherwise.
  String get _linkSentence {
    if (link == HeaterLink.connecting) {
      return 'Looking for the heater. It carries on as it was, so use its '
          'own controller if you need to stop it now.';
    }
    return switch (problem) {
      LinkProblem.bluetoothOff =>
        'Bluetooth is off on this phone. Switch it on to reach the heater, '
            'or use the heater’s own controller.',
      LinkProblem.bluetoothDenied =>
        'Le’Fuego is not allowed to use Bluetooth. Allow it in the '
            'phone’s settings, or use the heater’s own controller.',
      LinkProblem.bluetoothUnavailable =>
        'This phone’s Bluetooth is not answering. Until it does, use the '
            'heater’s own controller.',
      LinkProblem.pinRefused =>
        'The heater refused the PIN. Set the one from the heater’s own '
            'controller in Settings, under PIN.',
      _ when pinNeeded =>
        'The heater did not let the app in. Its PIN may be wrong: set the '
            'one from the heater’s own controller in Settings, under PIN.',
      LinkProblem.notAHeater =>
        'This device does not answer like a heater this version knows. Use '
            'the heater’s own controller.',
      LinkProblem.notFound ||
      LinkProblem.connectFailed ||
      LinkProblem.noAnswer ||
      LinkProblem.lost ||
      null =>
        'Can’t reach the heater. It carries on as it was, so use its own '
            'controller if you need to stop it.',
    };
  }

  /// The sentence under the headline. On a fault it follows [sentenceLead].
  String get sentence {
    if (!connected) return _linkSentence;
    switch (state.phase) {
      case RunPhase.off:
        return 'Slide the flame right for heat, or the fan left for air only.';
      case RunPhase.standby:
        return 'The thermostat is holding the heater off. It can start again '
            'by itself when the cabin cools.';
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
        return _waitShown ? _holdOffSentence : _errorCopy.advice;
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

  /// The state in a few words, for the heater's card in the list. A
  /// heater that is not connected says why, as plainly as the card allows.
  String get summary {
    if (!connected) return _linkSummary;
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

  String get _linkSummary {
    if (link == HeaterLink.connecting) return 'Connecting';
    if (pinNeeded) return 'PIN needed';
    if (held) return 'Open to connect';
    return switch (problem) {
      LinkProblem.bluetoothOff => 'Bluetooth is off',
      LinkProblem.bluetoothDenied => 'Bluetooth not allowed',
      LinkProblem.bluetoothUnavailable => 'No Bluetooth',
      LinkProblem.notAHeater => 'Not recognised',
      LinkProblem.connectFailed => 'Can’t connect',
      LinkProblem.lost => 'Connection lost',
      LinkProblem.notFound ||
      LinkProblem.noAnswer ||
      LinkProblem.pinRefused => 'Out of reach',
      null => 'Not connected',
    };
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

  /// The setpoint the heater itself reports, in the units the screen
  /// shows, or null when it is not known.
  int? get heaterSetpoint => switch (setpointKind) {
    SetpointKind.fanLevel => state.fanLevel,
    SetpointKind.level => state.heatingLevel,
    SetpointKind.temperature => switch (state.targetTemperature) {
      null => null,
      final target => unit.show(target),
    },
  };

  /// A setpoint the owner chose that the heater has not confirmed yet, or
  /// null when there is none. Only while the setpoint can be changed.
  int? get pending => canStep ? _pending : null;

  /// The setpoint as shown: the value on its way to the heater while there
  /// is one, the heater's own otherwise, or null when it is not known.
  int? get setpoint => pending ?? heaterSetpoint;

  /// Whether there is a setpoint to show. Without one the value is two
  /// dashes and the scale has no marker: the scale then rests at its
  /// middle, and a marker there would point at a number nobody set.
  bool get setpointKnown => setpoint != null;

  String get setpointSpoken {
    final v = setpoint;
    final label = setpointKind.label;
    if (v == null) return '$label: not known';
    final value = setpointKind == SetpointKind.temperature
        ? '$label $v ${unit.symbol}'
        : '$label $v';
    return pending == null ? value : '$value, not confirmed yet';
  }

  /// What the scale is called for a screen reader, and the value on it.
  String get scaleSpoken => switch (setpointKind) {
    SetpointKind.temperature => 'Target temperature',
    SetpointKind.level => 'Heating level',
    SetpointKind.fanLevel => 'Fan level',
  };

  /// The setpoint as a screen reader says it on the scale: as it is, or
  /// one step up ([delta] 1) or down ([delta] -1) from there.
  String scaleValueSpoken([int delta = 0]) {
    final shown = setpoint;
    final v = shown == null || delta == 0
        ? shown
        : (stepFrom(shown, delta) ?? shown);
    if (v == null) return 'not known';
    return setpointKind == SetpointKind.temperature
        ? '$v ${unit.symbol}'
        : '$v';
  }

  /// Whether the arrows and the scale do anything, so that a gesture on
  /// them is never something the heater then turns down: the controls are
  /// not locked, the value is known, the heater says what range it
  /// accepts, and for a heating setpoint the heater reports being in the
  /// mode that setpoint belongs to. A heater that cannot be told a fan
  /// level has no fan level range, and its arrows stay grey in fan only.
  bool get canStep =>
      !controlsLocked &&
      switch (setpointKind) {
        SetpointKind.fanLevel =>
          state.fanLevel != null && capabilities.fanLevelRange != null,
        SetpointKind.level =>
          state.heatingMode == HeatingMode.level &&
              state.heatingLevel != null &&
              capabilities.levelRange != null,
        SetpointKind.temperature =>
          state.heatingMode == HeatingMode.temperature &&
              state.targetTemperature != null &&
              capabilities.targetTemperatureRange != null,
      };

  /// Whether the heater can be switched between thermostat and level
  /// control now: it has both, is connected, and reports which one it is
  /// in.
  bool get canChangeMode =>
      connected &&
      capabilities.heatingModes.length == 2 &&
      state.heatingMode != null;

  /// The lowest and highest setpoint the heater's capabilities allow, in
  /// the units the screen shows, or null when the setpoint cannot be
  /// changed now. A temperature range is the heater's range in whole
  /// degrees of [unit].
  ({int min, int max})? get setpointRange {
    if (!canStep) return null;
    switch (setpointKind) {
      case SetpointKind.fanLevel:
        final range = capabilities.fanLevelRange!;
        return (min: range.min, max: range.max);
      case SetpointKind.level:
        final range = capabilities.levelRange!;
        return (min: range.min, max: range.max);
      case SetpointKind.temperature:
        final range = capabilities.targetTemperatureRange!;
        return (min: unit.show(range.min), max: unit.show(range.max));
    }
  }

  /// The unit the heater counts its target in: its own when the driver
  /// says, the app's otherwise.
  TemperatureUnit get _counts => heaterUnit ?? unit;

  /// The shown setpoint one step up ([delta] 1) or down ([delta] -1) from
  /// [from], held inside the heater's range, or null when the setpoint
  /// cannot be changed now.
  ///
  /// A step is one whole unit of what the screen shows: a degree of
  /// [unit], or a level. When the heater counts in the other unit
  /// ([heaterUnit]) and one shown degree from the heater's own value would
  /// round back to the number the heater already has, the step is one of
  /// the heater's own degrees instead, so an arrow never does nothing.
  int? stepFrom(int from, int delta) {
    final range = setpointRange;
    if (range == null) return null;
    var next = (from + delta).clamp(range.min, range.max);
    if (setpointKind == SetpointKind.temperature && from == heaterSetpoint) {
      final own = _counts;
      if (own != unit) {
        final limits = capabilities.targetTemperatureRange!;
        final has = own.show(state.targetTemperature!);
        if (own.show(unit.toCelsius(next)) == has) {
          final gets = (has + delta).clamp(
            own.show(limits.min),
            own.show(limits.max),
          );
          next = unit.show(own.toCelsius(gets));
        }
      }
    }
    return next;
  }

  /// The command that sets the setpoint to [value], given in the units
  /// the screen shows, or null when the heater already has it or the
  /// setpoint cannot be changed now.
  ///
  /// The command carries the value itself, not a step, so one command
  /// takes the heater to it from wherever it is. A temperature is sent in
  /// Celsius, as the whole degree of the heater's own unit nearest to
  /// [value], held inside the heater's range.
  HeaterCommand? commandFor(int value) {
    final limits = setpointRange;
    if (limits == null) return null;
    final wanted = value.clamp(limits.min, limits.max);
    switch (setpointKind) {
      case SetpointKind.fanLevel:
        return wanted == state.fanLevel ? null : SetFanLevel(wanted);
      case SetpointKind.level:
        return wanted == state.heatingLevel ? null : SetHeatingLevel(wanted);
      case SetpointKind.temperature:
        final range = capabilities.targetTemperatureRange!;
        final own = _counts;
        final gets = own.show(unit.toCelsius(wanted));
        if (gets == own.show(state.targetTemperature!)) return null;
        return SetTargetTemperature(
          own.toCelsius(gets).clamp(range.min, range.max).toDouble(),
        );
    }
  }

  /// Whether the heater reports the setpoint that [commandFor] of [value]
  /// asked for. A temperature is compared in the heater's own unit: the
  /// heater rounds to it, so the shown number may come back one off.
  bool confirms(int value) {
    if (!canStep) return false;
    switch (setpointKind) {
      case SetpointKind.fanLevel:
        return state.fanLevel == value;
      case SetpointKind.level:
        return state.heatingLevel == value;
      case SetpointKind.temperature:
        final own = _counts;
        return own.show(state.targetTemperature!) ==
            own.show(unit.toCelsius(value));
    }
  }

  /// The command that moves the setpoint one step up ([delta] 1) or down
  /// ([delta] -1) from the heater's own value, or null when it is already
  /// at that end of its range. See [stepFrom] and [commandFor].
  HeaterCommand? step(int delta) {
    final from = heaterSetpoint;
    if (from == null) return null;
    final next = stepFrom(from, delta);
    return next == null ? null : commandFor(next);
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

  /// Where the slider's handles rest. A handle is at the far end in every
  /// state where stopping means something, so the slider is always the way
  /// to stop: while the heater starts, heats or runs its fan, and also in
  /// standby, where the heater is still switched on and would start again
  /// by itself, and in a state the app cannot read.
  ///
  /// Both handles rest when the heater is off, after a fault, while it
  /// cools down (it is already stopping) and while it is not connected.
  /// After a fault the flame handle offers "Try again", see [offersRetry].
  SliderEngaged get engaged {
    if (!connected) return SliderEngaged.none;
    return switch (state.phase) {
      RunPhase.off ||
      RunPhase.coolingDown ||
      RunPhase.fault => SliderEngaged.none,
      RunPhase.selfTest ||
      RunPhase.igniting ||
      RunPhase.running => SliderEngaged.heat,
      RunPhase.standby ||
      RunPhase.priming ||
      RunPhase.unknown => SliderEngaged.hold,
      RunPhase.ventilating => SliderEngaged.fan,
    };
  }

  /// While the heater cools down nothing can be changed: the slider is
  /// locked and greyed, and the arrows are grey and do nothing. The
  /// maker's app holds its controls the same way. The same goes for a
  /// heater that is not connected: nothing can reach it. And for the time
  /// after a fault in which the heater ignores a start ([holdingOff]): a
  /// start sent then would do nothing.
  bool get controlsLocked =>
      !connected || look == HeaterLook.cooling || holdingOff;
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
