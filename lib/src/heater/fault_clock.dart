import 'package:aio_cdh_dart/aio_cdh_dart.dart';

/// Notes when the heater went into the fault it is in, and so how much of
/// its restart hold-off is left.
///
/// After a fault begins a heater may ignore a start for a while, and
/// nothing it reports says for how long: the library gives the time for a
/// family as `HeaterCapabilities.restartHoldOff`, counted from the moment
/// the fault begins. So the app can only count it for a fault it saw
/// begin: a reading that is not a fault, then one that is, over a link
/// that was up for both.
///
/// A fault the heater is already in when it is first seen, or when it
/// comes back after being out of sight, has a start nobody saw, with one
/// exception: a heater that went out of sight in a fault and is back in a
/// fault before the hold-off has run out is still in the same fault. It
/// cannot have started and failed again in that time; a start takes
/// minutes before it can end in a fault.
class FaultClock {
  FaultClock(
    RunPhase initial, {
    this.holdOff,
    this.now = DateTime.now,
    this._inSight = true,
  }) : _phase = initial;

  /// How long after a fault begins the heater ignores a start, or null
  /// when that is not known for the heater.
  final Duration? holdOff;

  /// The clock the time is counted on.
  final DateTime Function() now;

  RunPhase _phase;
  bool _inSight;
  DateTime? _began;

  /// How long ago the fault began, or null when the heater is not in a
  /// fault or nobody saw this fault begin.
  Duration? get elapsed {
    final began = _began;
    return began == null ? null : now().difference(began);
  }

  /// How much of the hold-off is left, or null when none is running: the
  /// heater is not in a fault, the fault's start was not seen, no hold-off
  /// is known for the heater, or the time is up.
  Duration? get holdOffLeft {
    final holdOff = this.holdOff;
    final since = elapsed;
    if (holdOff == null || since == null) return null;
    final left = holdOff - since;
    return left > Duration.zero ? left : null;
  }

  /// Tells the clock the heater reports [phase].
  void update(RunPhase phase) {
    if (!_inSight) return _resume(phase);
    final from = _phase;
    _phase = phase;
    if (phase != RunPhase.fault) {
      _began = null;
    } else if (from != RunPhase.fault) {
      _began = now();
    }
  }

  /// The link went away: what the heater does from here on is not seen.
  void lost() => _inSight = false;

  /// The link is up, and the heater reports [phase].
  void linked(RunPhase phase) {
    update(phase);
    _inSight = true;
  }

  /// The first reading after the heater was out of sight. A fault that
  /// began unseen has no known start; one that was being counted goes on
  /// only while its hold-off has not run out.
  void _resume(RunPhase phase) {
    final same =
        phase == RunPhase.fault &&
        _phase == RunPhase.fault &&
        holdOffLeft != null;
    if (!same) _began = null;
    _phase = phase;
  }
}
