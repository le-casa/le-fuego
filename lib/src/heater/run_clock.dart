import 'package:aio_cdh_dart/aio_cdh_dart.dart';

/// Counts how long the heater has been running.
///
/// The heater does not report a run time, so the app counts from the moment
/// it sees heating or the fan start. The count carries on through cooling
/// down, holds still on a fault, and goes back to zero once the heater is
/// off. When the app first sees the heater already running, the start was
/// missed and the run time is not known.
class RunClock {
  RunClock(RunPhase initial, {this.now = DateTime.now})
    : _phase = initial,
      _known = !_busy(initial) && initial != RunPhase.fault;

  /// The clock the run time is counted on.
  final DateTime Function() now;
  RunPhase _phase;
  bool _known;
  DateTime? _started;
  Duration _held = Duration.zero;

  static bool _starts(RunPhase phase) =>
      phase == RunPhase.selfTest ||
      phase == RunPhase.igniting ||
      phase == RunPhase.running ||
      phase == RunPhase.ventilating;

  static bool _busy(RunPhase phase) =>
      _starts(phase) || phase == RunPhase.coolingDown;

  /// Whether the count is moving, so the screen knows to keep refreshing.
  bool get counting => _started != null;

  /// The run time so far, or null when the start was not seen.
  Duration? get elapsed {
    if (!_known) return null;
    final started = _started;
    return started == null ? _held : now().difference(started);
  }

  /// Starts over from [phase], as a new clock would. For a heater that was
  /// out of sight long enough for a run to have ended or begun unseen: if
  /// it is running now, when it started is not known.
  void reseed(RunPhase phase) {
    _phase = phase;
    _known = !_busy(phase) && phase != RunPhase.fault;
    _started = null;
    _held = Duration.zero;
  }

  /// Tells the clock the heater moved to [phase].
  void update(RunPhase phase) {
    final from = _phase;
    if (phase == from) return;
    _phase = phase;
    if (_starts(phase) && !_busy(from)) {
      // A fresh run: from off, or trying again after a fault.
      _known = true;
      _started = now();
    } else if (phase == RunPhase.fault) {
      final started = _started;
      if (started != null) _held = now().difference(started);
      _started = null;
    } else if (!_busy(phase)) {
      _known = true;
      _started = null;
      _held = Duration.zero;
    }
  }
}
