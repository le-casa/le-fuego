import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/foundation.dart';

import 'heater_view.dart';

/// The setpoint while the owner is changing it: the value they have
/// chosen, shown at once, and the one command that carries it to the
/// heater when the gesture is over.
///
/// A heater's target and level commands carry the value itself, not a
/// step, so nothing has to wait for the heater between two taps. The
/// arrows and the scale only change the number on the screen. One command
/// goes out per finished gesture, with the final value:
///
/// - taps and a held arrow: [sendAfter] after the last change;
/// - a drag on the scale: when the finger lifts.
///
/// Until the heater reports that value the number is [pending]. If the
/// heater has not reported it [confirmWithin] after the command went out,
/// the screen goes back to the heater's own value and says "Not
/// confirmed".
///
/// The rules for commands hold here as everywhere. A command is sent only
/// because of a gesture. It is sent once, and never again by itself: not
/// when it fails, not when it is not confirmed. And when the setpoint can
/// no longer be changed before the command went out (the link is lost,
/// the heater changes mode or starts cooling down) the chosen value is
/// dropped and nothing is sent.
class SetpointControl {
  SetpointControl({
    required this.read,
    required this.send,
    required this.onChanged,
    required this.onFailed,
    this.sendAfter = defaultSendAfter,
    this.confirmWithin = defaultConfirmWithin,
  });

  /// How long after the last tap the command goes out. Longer than the
  /// gap between two unhurried taps (about 0.3 to 0.45 s), so a run of
  /// taps is one gesture and one command; short enough that the heater
  /// answers within about a second of the last tap.
  static const Duration defaultSendAfter = Duration(milliseconds: 600);

  /// How long the heater has to report the new value. The library's notes
  /// have a target answered in 0.1 to 0.2 s and a level in 0.3 to 0.5 s,
  /// with status frames every 1 to 2 s and now and then one missed,
  /// leaving 4 s between two. Five seconds covers a missed frame and the
  /// next.
  static const Duration defaultConfirmWithin = Duration(seconds: 5);

  /// The heater as it is now, without [pending].
  final HeaterView Function() read;

  /// Sends one command to the heater, once. It completes with an error
  /// when the command did not go out or may not have.
  final Future<void> Function(HeaterCommand command) send;

  /// Called when [pending] or [dragAt] changed, to draw again.
  final VoidCallback onChanged;

  /// Called when the command for the chosen value did not go through:
  /// with what [send] failed with, or with null when it went out and the
  /// heater did not report the value in time.
  final void Function(HeaterCommand command, Object? error) onFailed;

  final Duration sendAfter;
  final Duration confirmWithin;

  int? _value;

  /// What the value was chosen on: a setpoint chosen as a temperature in
  /// Celsius means nothing once the screen shows levels or Fahrenheit.
  (SetpointKind, TemperatureUnit)? _scale;
  double? _dragAt;
  Timer? _sendTimer;
  Timer? _confirmTimer;

  /// Counts the commands, so what an old one brings back late is dropped.
  int _sends = 0;
  bool _awaiting = false;
  bool _disposed = false;

  /// The value the owner chose, in the units the screen shows, until the
  /// heater confirms it. Null when the screen shows the heater's own.
  int? get pending => _value;

  /// Where the scale is under the finger while it is dragged, between two
  /// whole values. Null when it is not being dragged.
  double? get dragAt => _dragAt;

  /// An arrow was tapped, or is held and repeating: one step up or down
  /// from the value on the screen. The command goes out [sendAfter] after
  /// the last of these.
  void nudge(int delta) {
    final view = read();
    final from = _from(view);
    if (from == null || _dragAt != null) return;
    final next = view.stepFrom(from, delta);
    if (next == null) return;
    if (next == from) {
      // At the end of the range. A wait that is running starts over, since
      // the gesture is still going on; nothing new is chosen, so a tap here
      // never sends again what was sent before.
      if (_sendTimer != null) _wait();
      return;
    }
    _choose(view, next);
    _wait();
    onChanged();
  }

  void _wait() {
    _sendTimer?.cancel();
    _sendTimer = Timer(sendAfter, () => unawaited(_flush()));
  }

  /// A finger came down on the scale. Nothing is sent while it is down.
  void dragStart() {
    final view = read();
    final from = _from(view);
    if (from == null) return;
    _sendTimer?.cancel();
    _sendTimer = null;
    _dragAt = from.toDouble();
    // The drag belongs to the scale it started on, also before it has
    // chosen a value.
    _scale = (view.setpointKind, view.unit);
  }

  /// The finger has just moved the scale by [units] of it. The value
  /// follows, in whole units, and stops at the ends of the heater's range:
  /// from an end, the first move back the other way is felt at once.
  void dragBy(double units) {
    final from = _dragAt;
    if (from == null) return;
    final view = read();
    final range = view.setpointRange;
    if (range == null) return dragCancel();
    final at = (from + units).clamp(range.min, range.max).toDouble();
    _dragAt = at;
    final value = at.round();
    if (value != _from(view)) _choose(view, value);
    onChanged();
  }

  /// The finger lifted: the one command of this drag goes out now.
  void dragEnd() {
    if (_dragAt == null) return;
    _dragAt = null;
    if (_value == null) {
      // The finger never moved the scale a whole unit: nothing was chosen.
      _clear();
      onChanged();
      return;
    }
    onChanged();
    unawaited(_flush());
  }

  /// The drag was taken away, by the system for one of its own gestures:
  /// the screen goes back to the heater's value and nothing is sent.
  void dragCancel() {
    if (_dragAt == null) return;
    _clear();
    onChanged();
  }

  /// The heater reported something new, or the link or the screen's unit
  /// changed. The chosen value is dropped when it no longer applies, and
  /// is confirmed when the heater reports it. A report that changes
  /// neither what the setpoint is nor whether it can be set leaves a
  /// gesture that is under way alone: a heater reports every second or
  /// two.
  void heaterChanged() {
    if (_value == null && _dragAt == null) return;
    final view = read();
    if (!view.canStep || (view.setpointKind, view.unit) != _scale) {
      // Nothing is sent for it, and nothing is said: the screen shows what
      // happened instead.
      _clear();
      onChanged();
      return;
    }
    final value = _value;
    if (_awaiting && value != null && view.confirms(value)) {
      _clear();
      onChanged();
    }
  }

  void dispose() {
    _disposed = true;
    _clear();
  }

  /// The value a gesture starts from: the one already chosen, or the
  /// heater's own. Null when the setpoint cannot be changed now.
  int? _from(HeaterView view) {
    if (_disposed || !view.canStep) return null;
    final scale = (view.setpointKind, view.unit);
    if (_value != null && scale == _scale) return _value;
    return view.heaterSetpoint;
  }

  void _choose(HeaterView view, int value) {
    _sendTimer?.cancel();
    _sendTimer = null;
    _confirmTimer?.cancel();
    _confirmTimer = null;
    _awaiting = false;
    // A command already on its way is no longer the one to wait for.
    _sends++;
    _value = value;
    _scale = (view.setpointKind, view.unit);
  }

  /// Sends the chosen value, once.
  Future<void> _flush() async {
    _sendTimer?.cancel();
    _sendTimer = null;
    final value = _value;
    // Nothing chosen, or the chosen value has gone out already: a touch
    // that changed nothing never sends it a second time.
    if (value == null || _awaiting || _disposed) return;
    final view = read();
    final command = (view.setpointKind, view.unit) == _scale
        ? view.commandFor(value)
        : null;
    if (command == null) {
      // The heater already has it, or can no longer be told.
      _clear();
      onChanged();
      return;
    }
    final mine = ++_sends;
    _awaiting = true;
    try {
      await send(command);
    } on Object catch (e) {
      if (mine != _sends || _disposed) return;
      _clear();
      onChanged();
      onFailed(command, e);
      return;
    }
    if (mine != _sends || _disposed) return;
    if (read().confirms(value)) {
      _clear();
      onChanged();
      return;
    }
    _confirmTimer = Timer(confirmWithin, () {
      _clear();
      onChanged();
      onFailed(command, null);
    });
  }

  void _clear() {
    _sendTimer?.cancel();
    _sendTimer = null;
    _confirmTimer?.cancel();
    _confirmTimer = null;
    _sends++;
    _awaiting = false;
    _value = null;
    _scale = null;
    _dragAt = null;
  }
}
