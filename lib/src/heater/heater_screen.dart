import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../debug/dev_gestures.dart';
import '../theme/tokens.dart';
import 'dot_matrix.dart';
import 'heater_icons.dart';
import 'heater_view.dart';
import 'run_clock.dart';
import 'slide_control.dart';
import 'tape_scale.dart';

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
    this.demo = false,
    this.now = DateTime.now,
    this.devGestures = devGesturesEnabled,
    this.onDebugFault,
    this.onDebugToggleUnit,
  });

  /// The heater this screen shows and controls.
  final HeaterSession session;

  final TemperatureUnit unit;

  /// Whether [session] is the simulated demo heater; the line under the
  /// heater's name says so.
  final bool demo;

  /// The clock the run time is counted on.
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
  StreamSubscription<HeaterState>? _changes;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(HeaterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _detach();
      _attach();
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
    _clock = RunClock(_state.phase, now: widget.now);
    _changes = session.states.listen((next) {
      _clock.update(next.phase);
      _syncRefresh();
      setState(() => _state = next);
    });
    _syncRefresh();
  }

  void _detach() {
    _changes?.cancel();
    _changes = null;
    _refresh?.cancel();
    _refresh = null;
  }

  /// While the run time is counting, redraw once a second so the minutes
  /// turn over on time.
  void _syncRefresh() {
    if (_clock.counting) {
      _refresh ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _refresh?.cancel();
      _refresh = null;
    }
  }

  Future<void> _send(HeaterCommand command) async {
    try {
      await widget.session.send(command);
    } on CommandRejectedException catch (e) {
      // The heater said no. The screen keeps showing the heater's own
      // state, so there is nothing to undo.
      debugPrint('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LeFuegoTokens.of(MediaQuery.platformBrightnessOf(context));
    final view = HeaterView(
      state: _state,
      capabilities: widget.session.capabilities,
      unit: widget.unit,
      runTime: _clock.elapsed,
    );
    final look = view.look;
    final accent = look.accent(t);

    void step(int delta) {
      final command = view.step(delta);
      if (command != null) unawaited(_send(command));
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (t.brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: const Color(0x00000000),
                systemNavigationBarColor: look.background(t),
                systemNavigationBarIconBrightness:
                    t.brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
              ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.ease,
        color: look.background(t),
        // The slots are sized in fixed pixels, so the text cannot grow
        // with the system's text size without being cut off.
        child: MediaQuery.withNoTextScaling(
          child: SafeArea(
            minimum: const EdgeInsets.only(top: 8, bottom: 12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KeyedSubtree(
                    key: const ValueKey('zone-header'),
                    child: _Header(
                      tokens: t,
                      name: widget.session.description.displayName,
                      demo: widget.demo,
                    ),
                  ),
                  const SizedBox(height: 12),
                  KeyedSubtree(
                    key: const ValueKey('zone-status'),
                    child: _Status(
                      tokens: t,
                      accent: accent,
                      view: view,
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
                      onRaise: () => step(1),
                      onLower: () => step(-1),
                      onLongPressCabin: devGesturesEnabled && widget.devGestures
                          ? widget.onDebugToggleUnit
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  KeyedSubtree(
                    key: const ValueKey('zone-readings'),
                    child: _Readings(tokens: t, view: view),
                  ),
                  const SizedBox(height: 12),
                  SlideControl(
                    tokens: t,
                    track: look.track(t),
                    engaged: view.engaged,
                    locked: view.controlsLocked,
                    fault: look == HeaterLook.fault,
                    fanAvailable: widget.session.capabilities.ventilation,
                    onStartHeating: () =>
                        unawaited(_send(const StartHeating())),
                    onStartFan: () =>
                        unawaited(_send(const StartVentilation())),
                    onStop: () => unawaited(_send(const StopHeater())),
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

/// Plus on the left, the heater's name over its connection line, gear on
/// the right. The two icons do nothing yet.
class _Header extends StatelessWidget {
  const _Header({required this.tokens, required this.name, required this.demo});

  final LeFuegoTokens tokens;
  final String name;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final connection = demo ? 'Demo heater' : 'Connected';
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          _HeaderIcon(
            icon: HeaterIcon.plus,
            label: 'Add a heater',
            alignment: Alignment.centerLeft,
            color: t.ink,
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
                        color: demo ? t.cool : t.ok,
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
  });

  final HeaterIcon icon;
  final String label;
  final Alignment alignment;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // A button that leads nowhere yet, so it is announced as unavailable.
    return Semantics(
      container: true,
      button: true,
      enabled: false,
      label: label,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Align(
          alignment: alignment,
          child: HeaterIconView(icon, size: 24, color: color),
        ),
      ),
    );
  }
}

/// The headline and a sentence of up to three lines, in a fixed 109 px.
class _Status extends StatelessWidget {
  const _Status({
    required this.tokens,
    required this.accent,
    required this.view,
    required this.onLongPress,
  });

  final LeFuegoTokens tokens;
  final Color accent;
  final HeaterView view;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final sentence = LeFuegoText.spartan(
      size: 17,
      lineHeight: 21,
      color: t.muted,
    );
    final lead = view.sentenceLead;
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
                    TextSpan(text: view.sentence),
                  ],
                ),
                key: const ValueKey('status-sentence'),
                style: sentence,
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
    required this.onRaise,
    required this.onLower,
    required this.onLongPressCabin,
  });

  final LeFuegoTokens tokens;
  final Color accent;
  final HeaterView view;
  final VoidCallback onRaise;
  final VoidCallback onLower;
  final VoidCallback? onLongPressCabin;

  // The prototype's zone: 10 px clear on the left, 40 px on the right for
  // the tape, and 1 px under the content.
  static const double _padLeft = 10;
  static const double _padRight = 40;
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
                  onRaise: onRaise,
                  onLower: onLower,
                ),
              ),
            ),
            Positioned(
              right: -12,
              top: 0,
              width: TapeScale.width,
              height: height,
              child: ExcludeSemantics(
                child: TapeScale(spec: view.tape, tokens: t, markerY: markerY),
              ),
            ),
            Positioned(
              right: -12,
              top: markerY - 2,
              width: 26,
              height: 4,
              child: AnimatedContainer(
                key: const ValueKey('setpoint-marker'),
                duration: const Duration(milliseconds: 300),
                curve: Curves.ease,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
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
    required this.onRaise,
    required this.onLower,
  });

  final LeFuegoTokens tokens;
  final HeaterView view;
  final VoidCallback onRaise;
  final VoidCallback onLower;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final kind = view.setpointKind;
    final enabled = view.canStep;
    return Column(
      children: [
        _StepButton(
          up: true,
          label: 'Raise',
          tokens: t,
          onPressed: enabled ? onRaise : null,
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
              color: t.ink,
            ),
          ),
        ),
        const SizedBox(height: 4 + 16 + 8),
        _StepButton(
          up: false,
          label: 'Lower',
          tokens: t,
          onPressed: enabled ? onLower : null,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.up,
    required this.label,
    required this.tokens,
    required this.onPressed,
  });

  final bool up;
  final String label;
  final LeFuegoTokens tokens;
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
          width: 72,
          height: 72,
          child: Stack(
            children: [
              Positioned(
                left: 16,
                top: 28,
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(
                    end: onPressed == null ? tokens.ghost : tokens.ink,
                  ),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.ease,
                  builder: (context, color, _) => CustomPaint(
                    size: DotTrianglePainter.box,
                    painter: DotTrianglePainter(up: up, color: color!),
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
