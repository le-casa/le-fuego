import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../bluetooth/heater_driver.dart';
import '../debug/dev_gestures.dart';
import '../theme/system_bars.dart';
import '../theme/tokens.dart';
import 'dot_matrix.dart';
import 'fault_clock.dart';
import 'heater_icons.dart';
import 'heater_view.dart';
import 'run_clock.dart';
import 'setpoint_control.dart';
import 'slide_control.dart';
import 'tape_scale.dart';

/// What is at the other end of a heater screen. The line under the
/// heater's name says which, so a simulated heater is never taken for a
/// real one.
enum HeaterSource {
  /// A real heater over Bluetooth. Its line follows the link.
  real,

  /// The demo heater every build has.
  demo,

  /// A simulated heater from the developer scanner.
  simulated;

  /// The line under the heater's name, for a session whose link is [link].
  String label(HeaterLink link) => switch (this) {
    HeaterSource.demo => 'Demo heater',
    HeaterSource.simulated => 'Simulated heater',
    HeaterSource.real => switch (link) {
      HeaterLink.connected => 'Connected',
      HeaterLink.connecting => 'Connecting',
      HeaterLink.lost => 'Not connected',
    },
  };

  /// The dot beside [label]: green for a real heater that is connected,
  /// faint for one that is not, and the cool colour for a made-up one.
  Color dot(LeFuegoTokens t, HeaterLink link) => switch (this) {
    HeaterSource.demo || HeaterSource.simulated => t.cool,
    HeaterSource.real => link == HeaterLink.connected ? t.ok : t.ghost,
  };
}

/// A few words shown in place of the status sentence after a command did
/// not go through: a bold opening and what it means.
typedef CommandNotice = ({String lead, String text});

/// What to say when [command] ended in [error]. Short and plain, and never
/// more certain than the app can be: a command the library turned down was
/// not sent, and one that failed on the way may or may not have arrived.
CommandNotice commandNotice(HeaterCommand command, Object error) {
  if (error is CommandRejectedException) {
    return (
      lead: 'Not sent.',
      text: switch (error.reason) {
        CommandRejection.unsupported => 'This heater cannot do that.',
        CommandRejection.outOfRange =>
          'That is outside what this heater accepts.',
        CommandRejection.notAllowedNow =>
          'The heater cannot do that in the state it is in.',
      },
    );
  }
  if (error is HeaterLinkException) {
    return (lead: 'Not sent.', text: 'The heater is not connected.');
  }
  return (
    lead: 'Not confirmed.',
    text: command is StopHeater
        ? 'Stop may not have reached the heater. If it keeps running, use '
              'its own controller.'
        : 'That may not have reached the heater. Check what it shows '
              'before trying again.',
  );
}

/// What to say when a start sent in a fault left the heater in the fault:
/// it was written, and the heater did not take it up. Only for a heater
/// whose family has a known [holdOff], the time after a fault begins in
/// which it ignores a start.
///
/// When nobody saw the fault begin ([faultSeenToBegin] false), the
/// likeliest reason is that time, and the notice says how long it is.
/// When the app did see it begin, the slider was locked until the time
/// was up, so that is not the reason, and the notice claims none.
CommandNotice startNotTakenNotice(
  Duration holdOff, {
  required bool faultSeenToBegin,
}) => (
  lead: 'The heater did not start.',
  text: faultSeenToBegin
      ? 'Check what its own controller shows before trying again.'
      : 'After a fault it will not start for ${aboutHowLong(holdOff)}.',
);

/// [time] in round words, as `about two minutes`: to the nearest minute
/// from 45 seconds up, and in seconds below that.
String aboutHowLong(Duration time) {
  final seconds = time.inSeconds;
  if (seconds < 45) return 'about $seconds seconds';
  const words = ['a minute', 'two minutes', 'three minutes', 'four minutes'];
  final minutes = (seconds / 60).round();
  return minutes <= words.length
      ? 'about ${words[minutes - 1]}'
      : 'about $minutes minutes';
}

/// The main screen for one heater.
///
/// Top to bottom: header, status headline and sentence, the cabin reading
/// with the setpoint and its scale, four readings, and the slider. Every
/// zone has a fixed height except the cabin zone, which takes what is left,
/// so no text or state change moves anything else.
class HeaterScreen extends StatefulWidget {
  const HeaterScreen({
    super.key,
    required this.session,
    required this.unit,
    this.name,
    this.source = HeaterSource.real,
    this.problem,
    this.pinNeeded,
    this.heaterUnit,
    this.errorMeanings = ErrorMeanings.established,
    this.several = false,
    this.onLead,
    this.onSettings,
    this.clock,
    this.faults,
    this.now = DateTime.now,
    this.devGestures = devGesturesEnabled,
    this.onDebugFault,
    this.onDebugToggleUnit,
  });

  /// The heater this screen shows and controls.
  final HeaterSession session;

  final TemperatureUnit unit;

  /// The heater's name as the user saved it. Without one the heater's own
  /// name is shown.
  final String? name;

  /// What [session] is: a real heater, the demo heater or a simulated one.
  final HeaterSource source;

  /// Why a real heater is not connected, as its session says.
  final ValueListenable<LinkProblem?>? problem;

  /// Whether a real heater's session has stopped trying because the
  /// heater did not take its PIN.
  final ValueListenable<bool>? pinNeeded;

  /// The unit the heater itself counts its target in, asked each time the
  /// screen is drawn. Null when nothing says.
  final TemperatureUnit? Function()? heaterUnit;

  /// How sure the wording of a fault can be for this heater.
  final ErrorMeanings errorMeanings;

  /// Whether two or more heaters are saved. The header then leads with a
  /// back chevron to the list of them, instead of a plus.
  final bool several;

  /// Called by the header's left button: back to all heaters when there
  /// are [several], add a heater otherwise.
  final VoidCallback? onLead;

  /// Called by the gear.
  final VoidCallback? onSettings;

  /// The run clock to show. It outlives the screen when the caller keeps
  /// it, so the run time is still known after a visit to another screen.
  /// Without one the screen counts on a clock of its own.
  final RunClock? clock;

  /// The clock that notes when a fault began. Like [clock], it outlives
  /// the screen when the caller keeps it, so a fault is still the same
  /// fault after a visit to another screen. Without one the screen keeps
  /// a clock of its own.
  final FaultClock? faults;

  /// The clock the run time and the time since a fault are counted on,
  /// when the screen keeps its own [RunClock] and [FaultClock].
  final DateTime Function() now;

  /// Whether the two developer gestures below are live. They exist only
  /// where [devGesturesEnabled] is true (a debug build, or a build made
  /// with `--dart-define=LEFUEGO_DEV=true`); this cannot add them to a
  /// build that left them out. Tests set it to false to see the screen as
  /// a plain release build has it.
  final bool devGestures;

  /// Developer gesture: called on a long press on the headline.
  final VoidCallback? onDebugFault;

  /// Developer gesture: called on a long press on the cabin reading.
  final VoidCallback? onDebugToggleUnit;

  @override
  State<HeaterScreen> createState() => _HeaterScreenState();
}

class _HeaterScreenState extends State<HeaterScreen> {
  late HeaterState _state;
  late RunClock _clock;
  late FaultClock _faults;
  StreamSubscription<HeaterState>? _changes;
  StreamSubscription<HeaterLink>? _links;
  ValueListenable<LinkProblem?>? _problem;
  ValueListenable<bool>? _pinNeeded;
  Timer? _refresh;

  /// The setpoint while the owner is changing it.
  late SetpointControl _setpoint;

  /// What to say about the last command that did not go through, for a
  /// few seconds.
  CommandNotice? _notice;
  Timer? _noticeTimer;

  /// How long a notice stays.
  static const Duration _noticeFor = Duration(seconds: 6);

  /// Wakes the screen at each whole second of a restart hold-off, so the
  /// count turns over on time and the slider unlocks at zero.
  Timer? _holdOffTick;

  /// Waits for the heater to leave a fault after a start was sent in one.
  Timer? _startWatch;

  /// The notice shown when that wait ran out, while it is on the screen.
  CommandNotice? _notStarted;

  /// How long a heater in a fault has to take a start up before the screen
  /// says it did not. A heater that took the on button showed a start-up
  /// state 1.2 to 2.5 seconds later, and once only after 4.3 seconds, with
  /// two status frames missed (the library's notes, 2026-12-11).
  static const Duration _startWithin = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(HeaterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session) ||
        !identical(oldWidget.clock, widget.clock) ||
        !identical(oldWidget.faults, widget.faults) ||
        !identical(oldWidget.problem, widget.problem) ||
        !identical(oldWidget.pinNeeded, widget.pinNeeded)) {
      _detach();
      _attach();
    } else {
      // A value chosen in one unit means nothing in the other.
      _setpoint.heaterChanged();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  void _attach() {
    final session = widget.session;
    _state = session.state;
    _clock = widget.clock ?? RunClock(_state.phase, now: widget.now);
    _faults =
        widget.faults ??
        FaultClock(
          _state.phase,
          holdOff: session.capabilities.restartHoldOff,
          now: widget.now,
          inSight: session.link == HeaterLink.connected,
        );
    _setpoint = SetpointControl(
      read: _view,
      send: (command) async {
        await widget.session.send(command);
        _showNotice(null);
      },
      onChanged: _redraw,
      onFailed: (command, error) {
        debugPrint('$command: ${error ?? 'not confirmed in time'}');
        _showNotice(
          commandNotice(
            command,
            error ?? TimeoutException('The heater did not report it.'),
          ),
        );
      },
    );
    _changes = session.states.listen((next) {
      _clock.update(next.phase);
      _faults.update(next.phase);
      if (next.phase != RunPhase.fault) _startTakenUp();
      _syncRefresh();
      setState(() => _state = next);
      _setpoint.heaterChanged();
    });
    _links = session.linkChanges.listen((link) {
      if (link == HeaterLink.connected) {
        _faults.linked(session.state.phase);
      } else {
        _faults.lost();
      }
      _syncRefresh();
      setState(() => _state = session.state);
      _setpoint.heaterChanged();
    });
    _problem = widget.problem?..addListener(_redraw);
    _pinNeeded = widget.pinNeeded?..addListener(_redraw);
    _syncRefresh();
  }

  /// Everything the screen shows, from the heater's last state. [pending]
  /// is a setpoint the owner chose that the heater has not confirmed yet.
  HeaterView _view({int? pending}) => HeaterView(
    state: _state,
    capabilities: widget.session.capabilities,
    unit: widget.unit,
    runTime: _clock.elapsed,
    link: widget.session.link,
    problem: widget.problem?.value,
    pinNeeded: widget.pinNeeded?.value ?? false,
    heaterUnit: widget.heaterUnit?.call(),
    errorMeanings: widget.errorMeanings,
    pending: pending,
    restartIn: _faults.holdOffLeft,
  );

  void _detach() {
    _changes?.cancel();
    _changes = null;
    _links?.cancel();
    _links = null;
    _problem?.removeListener(_redraw);
    _problem = null;
    _pinNeeded?.removeListener(_redraw);
    _pinNeeded = null;
    _setpoint.dispose();
    _refresh?.cancel();
    _refresh = null;
    _holdOffTick?.cancel();
    _holdOffTick = null;
    _startWatch?.cancel();
    _startWatch = null;
    _noticeTimer?.cancel();
    _noticeTimer = null;
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// While the run time is counting, redraw once a second so the minutes
  /// turn over on time.
  void _syncRefresh() {
    if (_clock.counting && widget.session.link == HeaterLink.connected) {
      _refresh ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _refresh?.cancel();
      _refresh = null;
    }
    _syncHoldOff();
  }

  /// While a restart hold-off runs, redraw at each whole second of what is
  /// left: the count turns over, and at zero the slider unlocks and offers
  /// "Try again". That is all the timer does. Nothing is sent when the
  /// count ends; a start goes out only when the slider is slid.
  void _syncHoldOff() {
    _holdOffTick?.cancel();
    _holdOffTick = null;
    final left = widget.session.link == HeaterLink.connected
        ? _faults.holdOffLeft
        : null;
    if (left == null) return;
    final part = left.inMicroseconds % Duration.microsecondsPerSecond;
    _holdOffTick = Timer(
      part == 0 ? const Duration(seconds: 1) : Duration(microseconds: part),
      () {
        _holdOffTick = null;
        if (!mounted) return;
        setState(() {});
        _syncHoldOff();
      },
    );
  }

  /// Sends [command] once, because the person holding the phone asked for
  /// it just now. It is never sent again from here: if it did not go
  /// through, the screen says so and the person decides what to do.
  ///
  /// The screen shows the heater's own state throughout, so there is
  /// nothing to undo when a command fails.
  Future<void> _send(HeaterCommand command) async {
    // A start sent in a fault may be one the heater ignores.
    final inFault = command is StartHeating && _view().look == HeaterLook.fault;
    try {
      await widget.session.send(command);
      _showNotice(null);
      if (inFault) _watchStart();
    } on Object catch (e) {
      debugPrint('$command: $e');
      _showNotice(commandNotice(command, e));
    }
  }

  /// A start was written to a heater in a fault. A heater ignores one for
  /// a while after a fault begins, with no reply, and nothing it reports
  /// says so. If it is still in the fault after [_startWithin], the screen
  /// says the heater did not start and why that may be. The start is not
  /// sent again: the person decides.
  ///
  /// Only for a heater whose family has a known hold-off. For any other
  /// nothing is known about a start in a fault, and nothing is said.
  void _watchStart() {
    final holdOff = widget.session.capabilities.restartHoldOff;
    if (holdOff == null) return;
    _startWatch?.cancel();
    _startWatch = Timer(_startWithin, () {
      _startWatch = null;
      if (!mounted || _view().look != HeaterLook.fault) return;
      final notice = startNotTakenNotice(
        holdOff,
        faultSeenToBegin: _faults.elapsed != null,
      );
      _showNotice(notice);
      _notStarted = notice;
    });
  }

  /// The heater left the fault: a start sent in it was taken up, or the
  /// fault is over some other way. Nothing is left to wait for, and a
  /// notice that said the heater did not start is no longer true.
  void _startTakenUp() {
    _startWatch?.cancel();
    _startWatch = null;
    if (_notStarted != null) _showNotice(null);
  }

  void _showNotice(CommandNotice? notice) {
    _noticeTimer?.cancel();
    _noticeTimer = null;
    _notStarted = null;
    if (!mounted) return;
    if (notice == null && _notice == null) return;
    setState(() => _notice = notice);
    if (notice != null) {
      _noticeTimer = Timer(_noticeFor, () => _showNotice(null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LeFuegoTokens.of(MediaQuery.platformBrightnessOf(context));
    final link = widget.session.link;
    final view = _view(pending: _setpoint.pending);
    final look = view.look;
    final accent = look.accent(t);

    return SystemBars(
      tokens: t,
      background: look.background(t),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.ease,
        color: look.background(t),
        // The slots are sized in fixed pixels, so the text cannot grow
        // with the system's text size without being cut off.
        child: MediaQuery.withNoTextScaling(
          child: SafeArea(
            minimum: const EdgeInsets.only(top: 8, bottom: 12),
            // 20 px clear on both sides, except that the cabin zone runs
            // on to 8 px from the right edge: the scale sits in that
            // margin, and a touch is only felt inside a zone's own box.
            child: Padding(
              padding: const EdgeInsets.only(left: 20, right: _edge),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Inset(
                    zone: const ValueKey('zone-header'),
                    child: _Header(
                      tokens: t,
                      name:
                          widget.name ?? widget.session.description.displayName,
                      connection: widget.source.label(link),
                      dot: widget.source.dot(t, link),
                      several: widget.several,
                      onLead: widget.onLead,
                      onSettings: widget.onSettings,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Inset(
                    zone: const ValueKey('zone-status'),
                    child: _Status(
                      tokens: t,
                      accent: accent,
                      view: view,
                      notice: _notice,
                      onLongPress: devGesturesEnabled && widget.devGestures
                          ? widget.onDebugFault
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    key: const ValueKey('zone-cabin'),
                    child: _CabinZone(
                      tokens: t,
                      accent: accent,
                      view: view,
                      setpoint: _setpoint,
                      onLongPressCabin: devGesturesEnabled && widget.devGestures
                          ? widget.onDebugToggleUnit
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Inset(
                    zone: const ValueKey('zone-readings'),
                    child: _Readings(tokens: t, view: view),
                  ),
                  const SizedBox(height: 12),
                  // The one control that starts and stops the heater, the
                  // same for a real heater and a made-up one.
                  _Inset(
                    child: SlideControl(
                      tokens: t,
                      track: look.track(t),
                      engaged: view.engaged,
                      locked: view.controlsLocked,
                      fault: view.offersRetry,
                      fanAvailable: widget.session.capabilities.ventilation,
                      onStartHeating: () =>
                          unawaited(_send(const StartHeating())),
                      onStartFan: () =>
                          unawaited(_send(const StartVentilation())),
                      onStop: () => unawaited(_send(const StopHeater())),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How near the cabin zone comes to the right edge of the screen, and how
/// much further in every other zone stops.
const double _edge = 8;
const double _gutter = 20 - _edge;

/// A zone that keeps the screen's full 20 px margin on the right.
class _Inset extends StatelessWidget {
  const _Inset({this.zone, required this.child});

  /// The key the zone inside is found by, margin not included.
  final Key? zone;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: _gutter),
    child: KeyedSubtree(key: zone, child: child),
  );
}

/// Plus or back chevron on the left, the heater's name over its connection
/// line, gear on the right.
class _Header extends StatelessWidget {
  const _Header({
    required this.tokens,
    required this.name,
    required this.connection,
    required this.dot,
    required this.several,
    required this.onLead,
    required this.onSettings,
  });

  final LeFuegoTokens tokens;
  final String name;

  /// The line under the name, and the colour of the dot beside it.
  final String connection;
  final Color dot;
  final bool several;
  final VoidCallback? onLead;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          _HeaderIcon(
            icon: several ? HeaterIcon.back : HeaterIcon.plus,
            label: several ? 'Back to all heaters' : 'Add a heater',
            alignment: Alignment.centerLeft,
            color: t.ink,
            onPressed: onLead,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Semantics(
                    header: true,
                    child: Text(
                      name,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: LeFuegoText.spartan(
                        size: 22,
                        lineHeight: 24,
                        color: t.ink,
                        bold: true,
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dot,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      connection.toUpperCase(),
                      semanticsLabel: connection,
                      maxLines: 1,
                      softWrap: false,
                      style: LeFuegoText.mono(
                        size: 11,
                        lineHeight: 14,
                        color: t.muted,
                        tracking: 0.04,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _HeaderIcon(
            icon: HeaterIcon.gear,
            label: 'Settings',
            alignment: Alignment.centerRight,
            color: t.ink,
            onPressed: onSettings,
          ),
        ],
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.label,
    required this.alignment,
    required this.color,
    required this.onPressed,
  });

  final HeaterIcon icon;
  final String label;
  final Alignment alignment;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final onPressed = this.onPressed;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        excludeFromSemantics: true,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Align(
            alignment: alignment,
            child: HeaterIconView(icon, size: 24, color: color),
          ),
        ),
      ),
    );
  }
}

/// The headline, across the full width, and a sentence of up to three
/// lines, in a fixed 109 px. After a command that did not go through, the
/// sentence gives way to a few words about it for a moment.
class _Status extends StatelessWidget {
  const _Status({
    required this.tokens,
    required this.accent,
    required this.view,
    required this.notice,
    required this.onLongPress,
  });

  final LeFuegoTokens tokens;
  final Color accent;
  final HeaterView view;
  final CommandNotice? notice;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final sentence = LeFuegoText.spartan(
      size: 17,
      lineHeight: 21,
      color: t.muted,
    );
    final notice = this.notice;
    final lead = notice?.lead ?? view.sentenceLead;
    final body = notice?.text ?? view.sentence;
    // A countdown is read out in minutes, so that a screen reader does
    // not announce this zone again every second.
    final spoken = notice == null ? view.sentenceSpoken : null;
    Widget headline = SizedBox(
      height: 44,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          header: true,
          child: Text(
            view.headline,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: LeFuegoText.spartan(
              size: 38,
              lineHeight: 44,
              color: accent,
              bold: true,
            ),
          ),
        ),
      ),
    );
    final onLongPress = this.onLongPress;
    if (onLongPress != null) {
      headline = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: onLongPress,
        child: headline,
      );
    }
    return Semantics(
      container: true,
      liveRegion: true,
      child: SizedBox(
        height: 109,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            headline,
            const SizedBox(height: 2),
            SizedBox(
              height: 63,
              child: Text.rich(
                TextSpan(
                  children: [
                    if (lead.isNotEmpty)
                      TextSpan(
                        text: '$lead ',
                        style: LeFuegoText.spartan(
                          size: 17,
                          lineHeight: 21,
                          color: t.ink,
                          bold: true,
                        ),
                      ),
                    TextSpan(text: body),
                  ],
                ),
                key: const ValueKey('status-sentence'),
                semanticsLabel: spoken == null ? null : '$lead $spoken',
                // A notice is set in the ink colour, so it is seen to be
                // something else than the usual sentence.
                style: notice == null
                    ? sentence
                    : sentence.copyWith(color: t.ink),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The cabin reading on the left, the setpoint cluster to its right and
/// the tape scale on the right edge. This is the one zone whose height
/// varies: everything in it stays centred and the tape shows fewer ticks.
class _CabinZone extends StatelessWidget {
  const _CabinZone({
    required this.tokens,
    required this.accent,
    required this.view,
    required this.setpoint,
    required this.onLongPressCabin,
  });

  final LeFuegoTokens tokens;
  final Color accent;
  final HeaterView view;

  /// The setpoint while it is being changed: the arrows and the scale
  /// both work through it.
  final SetpointControl setpoint;
  final VoidCallback? onLongPressCabin;

  // The prototype's zone: 10 px clear on the left, 40 px on the right for
  // the tape, and 1 px under the content. The zone itself runs on into
  // the screen's margin, where the tape is drawn.
  static const double _padLeft = 10;
  static const double _padRight = 40 + _gutter;
  static const double _padBottom = 1;

  /// The cabin column: label, reading and icon row, 8 px apart.
  static const double _cabinHeight = 22 + 8 + 96 + 8 + 22;

  /// The setpoint cluster: arrow, label, value, spacer, arrow.
  static const double _clusterHeight = 72 + 8 + 80 + 8 + 72;
  static const double _clusterWidth = 88;

  /// The cluster sits 8 px lower than centred, which puts the set value's
  /// middle 4 px under the zone's middle, level with the marker.
  static const double _clusterDrop = 8;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final cabin = CabinDots.layout(
      value: view.cabin,
      fahrenheit: view.unit == TemperatureUnit.fahrenheit,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight - _padBottom;
        final markerY = height / 2 + _clusterDrop / 2;
        final dragAt = setpoint.dragAt;
        final clusterLeft = width - _padRight - _clusterWidth;

        // A three-digit reading is wider than its slot. On the prototype's
        // 390 px it just clears the setpoint; on a narrower screen it moves
        // left by what is missing, as far as the screen edge allows.
        var cabinLeft = _padLeft;
        if (cabin.wide) {
          final overlap = cabinLeft + cabin.contentRight + 5 - clusterLeft;
          if (overlap > 0) cabinLeft = (cabinLeft - overlap).clamp(-16.0, 10.0);
        }

        Widget reading = Semantics(
          container: true,
          image: true,
          label: view.cabinSpoken,
          child: CustomPaint(
            key: const ValueKey('cabin-reading'),
            size: CabinDots.slot,
            painter: DotMatrixPainter(
              dots: cabin.dots,
              color: t.ink,
              topInset: CabinDots.topInset,
            ),
          ),
        );
        final onLongPressCabin = this.onLongPressCabin;
        if (onLongPressCabin != null) {
          reading = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: onLongPressCabin,
            child: reading,
          );
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: cabinLeft,
              top: (height - _cabinHeight) / 2,
              width: CabinDots.slot.width,
              height: _cabinHeight,
              // Read out before the setpoint beside it: the reading, then
              // its indicators, then the arrows and the set value.
              child: Semantics(
                sortKey: const OrdinalSortKey(0),
                explicitChildNodes: true,
                child: Column(
                  key: const ValueKey('cabin-column'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The label and the icon row run from the first digit's
                    // left edge to the unit's right edge.
                    Padding(
                      padding: EdgeInsets.only(left: cabin.contentLeft),
                      child: SizedBox(
                        width: cabin.contentWidth,
                        height: 22,
                        child: ExcludeSemantics(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              HeaterIconView(
                                HeaterIcon.house,
                                size: 16,
                                color: t.muted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'CABIN',
                                style: LeFuegoText.mono(
                                  size: 11,
                                  lineHeight: 22,
                                  color: t.muted,
                                  tracking: 0.08,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    reading,
                    const SizedBox(height: 8),
                    Padding(
                      padding: EdgeInsets.only(left: cabin.contentLeft),
                      child: SizedBox(
                        width: cabin.contentWidth,
                        height: 22,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Nothing reports these yet, so all four are
                            // drawn in their faint "off" colour.
                            for (final (icon, what) in const [
                              (HeaterIcon.plateau, 'High plateau mode'),
                              (HeaterIcon.timer, 'Timer'),
                              (HeaterIcon.frost, 'Frost protection'),
                              (
                                HeaterIcon.battery,
                                'Low supply voltage warning',
                              ),
                            ])
                              Semantics(
                                container: true,
                                image: true,
                                label: '$what: off',
                                child: HeaterIconView(
                                  icon,
                                  size: 22,
                                  color: t.ghost,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: clusterLeft,
              top: (height - _clusterHeight - _clusterDrop) / 2 + _clusterDrop,
              width: _clusterWidth,
              height: _clusterHeight,
              child: Semantics(
                sortKey: const OrdinalSortKey(1),
                explicitChildNodes: true,
                child: _SetpointCluster(
                  key: const ValueKey('setpoint-cluster'),
                  tokens: t,
                  view: view,
                  onStep: setpoint.nudge,
                ),
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              width: TapeScale.width,
              height: height,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: TapeScale(
                    spec: dragAt == null ? view.tape : view.tape.at(dragAt),
                    tokens: t,
                    markerY: markerY,
                    following: dragAt != null,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 0,
              top: markerY - 2,
              width: 26,
              height: 4,
              child: IgnorePointer(
                child: AnimatedContainer(
                  key: const ValueKey('setpoint-marker'),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.ease,
                  decoration: BoxDecoration(
                    // With no setpoint known there is nothing to mark.
                    color: view.setpointKnown
                        ? accent
                        : accent.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            // The touch area over the scale, from the arrows' edge to the
            // zone's: drag up or down and the setpoint follows the finger.
            // Read out after the arrows and the set value.
            Positioned(
              right: 0,
              top: 0,
              width: TapeDrag.width,
              height: height,
              child: Semantics(
                sortKey: const OrdinalSortKey(2),
                child: TapeDrag(
                  key: const ValueKey('setpoint-scale'),
                  pitch: view.tape.pitch,
                  enabled: view.canStep,
                  label: view.scaleSpoken,
                  value: view.scaleValueSpoken(),
                  increasedValue: view.scaleValueSpoken(1),
                  decreasedValue: view.scaleValueSpoken(-1),
                  onStart: setpoint.dragStart,
                  onDrag: setpoint.dragBy,
                  onEnd: setpoint.dragEnd,
                  onCancel: setpoint.dragCancel,
                  onStep: setpoint.nudge,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Up arrow, label, value in small dots, down arrow.
class _SetpointCluster extends StatelessWidget {
  const _SetpointCluster({
    super.key,
    required this.tokens,
    required this.view,
    required this.onStep,
  });

  final LeFuegoTokens tokens;
  final HeaterView view;

  /// One step up (1) or down (-1).
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final kind = view.setpointKind;
    final enabled = view.canStep;
    // A value on its way to the heater is drawn in the quieter colour,
    // with a word under it in a slot that is always there, so nothing
    // moves when it comes and goes.
    final pending = view.pending != null;
    return Column(
      children: [
        _StepButton(
          up: true,
          label: 'Raise',
          tokens: t,
          onStep: enabled ? () => onStep(1) : null,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 16,
          child: ExcludeSemantics(
            child: Text(
              kind.label.toUpperCase(),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: LeFuegoText.mono(
                size: 11,
                lineHeight: 16,
                color: t.muted,
                tracking: 0.08,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          container: true,
          image: true,
          label: view.setpointSpoken,
          child: CustomPaint(
            key: const ValueKey('setpoint-value'),
            size: setpointSlot,
            painter: DotMatrixPainter(
              dots: setpointDots(
                value: view.setpoint,
                degree: kind == SetpointKind.temperature,
              ),
              color: pending ? t.muted : t.ink,
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 16,
          child: pending
              ? ExcludeSemantics(
                  child: Text(
                    'SETTING',
                    key: const ValueKey('setpoint-pending'),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: LeFuegoText.mono(
                      size: 11,
                      lineHeight: 16,
                      color: t.muted,
                      tracking: 0.08,
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 8),
        _StepButton(
          up: false,
          label: 'Lower',
          tokens: t,
          onStep: enabled ? () => onStep(-1) : null,
        ),
      ],
    );
  }
}

/// One of the two arrows. A tap is one step, at the moment the finger
/// comes down. Held, it repeats: after a pause, slowly at first and then
/// faster, until the finger lifts.
class _StepButton extends StatefulWidget {
  const _StepButton({
    required this.up,
    required this.label,
    required this.tokens,
    required this.onStep,
  });

  final bool up;
  final String label;
  final LeFuegoTokens tokens;

  /// One step. Null while the setpoint cannot be changed: the arrow is
  /// grey and does nothing.
  final VoidCallback? onStep;

  /// How long an arrow is held before it starts repeating: longer than a
  /// tap, so a tap is never two steps.
  static const Duration holdFor = Duration(milliseconds: 450);

  /// The first repeats, slow enough to stop on a number.
  static const Duration slow = Duration(milliseconds: 160);
  static const int slowSteps = 8;

  /// After those, fast enough to cross the whole range in a few seconds.
  static const Duration fast = Duration(milliseconds: 70);

  @override
  State<_StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<_StepButton> {
  Timer? _repeat;
  int _repeats = 0;

  @override
  void didUpdateWidget(_StepButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onStep == null) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    final onStep = widget.onStep;
    if (onStep == null) return;
    _stop();
    onStep();
    _repeats = 0;
    _repeat = Timer(_StepButton.holdFor, _again);
  }

  void _again() {
    final onStep = widget.onStep;
    if (onStep == null || !mounted) return _stop();
    onStep();
    _repeats++;
    _repeat = Timer(
      _repeats < _StepButton.slowSteps ? _StepButton.slow : _StepButton.fast,
      _again,
    );
  }

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  Widget build(BuildContext context) {
    final onStep = widget.onStep;
    final tokens = widget.tokens;
    return Semantics(
      container: true,
      button: true,
      enabled: onStep != null,
      label: widget.label,
      onTap: onStep,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: (_) => _stop(),
        onPointerCancel: (_) => _stop(),
        child: SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            children: [
              Positioned(
                left: 16,
                top: 28,
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(
                    end: onStep == null ? tokens.ghost : tokens.ink,
                  ),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.ease,
                  builder: (context, color, _) => CustomPaint(
                    size: DotTrianglePainter.box,
                    painter: DotTrianglePainter(up: widget.up, color: color!),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Supply, heater body, run time and altitude, in four equal columns.
class _Readings extends StatelessWidget {
  const _Readings({required this.tokens, required this.view});

  final LeFuegoTokens tokens;
  final HeaterView view;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final readings = [view.supply, view.body, view.run, view.altitude];
    return SizedBox(
      height: 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, reading) in readings.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                container: true,
                label: reading.spoken,
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reading.label.toUpperCase(),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: LeFuegoText.mono(
                          size: 10,
                          lineHeight: 14,
                          color: t.muted,
                          tracking: 0.08,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        reading.value,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: LeFuegoText.mono(
                          size: 16,
                          lineHeight: 22,
                          color: t.ink,
                          bold: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
