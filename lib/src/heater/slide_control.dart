import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'heater_icons.dart';
import 'heater_view.dart';

/// The two-handle slider at the bottom of the heater screen.
///
/// The flame handle rests at the left end and slides right to start
/// heating; the fan handle rests at the right end and slides left for fan
/// only. A handle let go at least [engageAt] of the way across starts its
/// function, and the other handle fades out. The engaged handle then rests
/// at the far end, and sliding it back to within [releaseAt] of its own end
/// stops the heater. Let go anywhere else, a handle springs back.
///
/// The flame handle also rests at the far end, in neutral colours, while
/// the heater is switched on without heating or is in a state the app
/// cannot read ([SliderEngaged.hold]). Sliding it back stops the heater
/// just the same. This slider is the only stop control the screen has.
class SlideControl extends StatefulWidget {
  const SlideControl({
    super.key,
    required this.tokens,
    required this.track,
    required this.engaged,
    required this.locked,
    required this.fault,
    required this.onStartHeating,
    required this.onStartFan,
    required this.onStop,
    this.fanAvailable = true,
  });

  final LeFuegoTokens tokens;

  /// The track's fill. The track has no outline, so this is what sets it
  /// apart from the screen behind it.
  final Color track;

  /// Which handle the heater's state holds at the far end, and whether
  /// the flame handle is there in the heating colours or in neutral ones.
  final SliderEngaged engaged;

  /// Locked and greyed: nothing can be started or stopped.
  final bool locked;

  /// After a fault the flame handle takes the fault colour and its label
  /// reads "Try again". Not while the heater would ignore a start: the
  /// slider is then [locked] and reads as it does while cooling down.
  final bool fault;

  /// Whether the heater can run its fan alone. Without it there is no fan
  /// handle.
  final bool fanAvailable;

  final VoidCallback onStartHeating;
  final VoidCallback onStartFan;
  final VoidCallback onStop;

  /// How far across a resting handle must be let go to start.
  static const double engageAt = 0.75;

  /// How near its own end an engaged handle must be let go to stop.
  static const double releaseAt = 0.25;

  static const double height = 64;
  static const double _handleWidth = 56;
  static const double _handleHeight = 52;
  static const double _inset = 6;

  /// How far a handle travels in a track [trackWidth] wide.
  static double travelFor(double trackWidth) =>
      trackWidth - _handleWidth - 2 * _inset;

  @override
  State<SlideControl> createState() => _SlideControlState();
}

enum _Handle { heat, fan }

class _SlideControlState extends State<SlideControl>
    with TickerProviderStateMixin {
  static const _settle = Duration(milliseconds: 250);

  /// How far each handle is from its own end, 0 to 1.
  late final AnimationController _heat = AnimationController(
    vsync: this,
    value: _rest(_Handle.heat),
  );
  late final AnimationController _fan = AnimationController(
    vsync: this,
    value: _rest(_Handle.fan),
  );

  _Handle? _held;
  int? _pointer;
  double _downX = 0;
  double _downAt = 0;
  double _travel = 1;

  AnimationController _progress(_Handle h) => h == _Handle.heat ? _heat : _fan;

  /// Whether the flame handle is held at the far end in neutral colours.
  bool get _hold => widget.engaged == SliderEngaged.hold;

  /// Whether the track last filled, or would now fill, without the heating
  /// tint. It outlasts [_hold] until the flame handle is next used, so the
  /// handle springing home after a stop does not flash amber on its way.
  late bool _plain = _hold;

  double _rest(_Handle h) => switch (h) {
    _Handle.heat => widget.engaged == SliderEngaged.heat || _hold ? 1 : 0,
    _Handle.fan => widget.engaged == SliderEngaged.fan ? 1 : 0,
  };

  /// A handle cannot be used while the slider is locked or while the other
  /// handle is engaged.
  bool _off(_Handle h) {
    if (widget.locked) return true;
    if (h == _Handle.fan && !widget.fanAvailable) return true;
    return _rest(h == _Handle.heat ? _Handle.fan : _Handle.heat) == 1;
  }

  @override
  void didUpdateWidget(SlideControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.engaged != widget.engaged) {
      if (_hold) {
        _plain = true;
      } else if (widget.engaged == SliderEngaged.heat) {
        _plain = false;
      }
      for (final h in _Handle.values) {
        if (_held != h) _spring(h);
      }
    }
    final held = _held;
    if (held != null && _off(held)) {
      // The heater changed under the finger: let go.
      _held = null;
      _pointer = null;
      _spring(held);
    }
  }

  @override
  void dispose() {
    _heat.dispose();
    _fan.dispose();
    super.dispose();
  }

  void _spring(_Handle h) {
    _progress(h).animateTo(_rest(h), duration: _settle, curve: Curves.ease);
  }

  void _down(_Handle h, PointerDownEvent event) {
    if (_off(h) || _held != null) return;
    final progress = _progress(h)..stop();
    setState(() {
      if (h == _Handle.heat && !_hold) _plain = false;
      _held = h;
      _pointer = event.pointer;
      _downX = event.position.dx;
      _downAt = progress.value;
    });
  }

  void _move(_Handle h, PointerMoveEvent event) {
    if (_held != h || _pointer != event.pointer) return;
    final direction = h == _Handle.heat ? 1 : -1;
    final dx = event.position.dx - _downX;
    _progress(h).value = (_downAt + direction * dx / _travel).clamp(0.0, 1.0);
  }

  void _up(_Handle h, PointerUpEvent event) {
    if (_held != h || _pointer != event.pointer) return;
    final at = _progress(h).value;
    setState(() {
      _held = null;
      _pointer = null;
    });
    _settleAt(h, at, from: _downAt);
    _spring(h);
  }

  void _cancel(_Handle h, PointerCancelEvent event) {
    if (_held != h || _pointer != event.pointer) return;
    setState(() {
      _held = null;
      _pointer = null;
    });
    _spring(h);
  }

  /// Acts on a handle picked up [from] that far from its own end and let
  /// go [at] that far from it.
  ///
  /// The touch itself has to carry the handle over the line. After a slide
  /// the heater has not answered yet, so the handle springs back, and for
  /// a moment it is still on the far side of the line. A finger that comes
  /// down on it there and lifts has not slid it, and sends nothing: one
  /// slide is one command.
  void _settleAt(_Handle h, double at, {required double from}) {
    final engaged = widget.engaged;
    final across = from < SlideControl.engageAt && at >= SlideControl.engageAt;
    final back = from > SlideControl.releaseAt && at <= SlideControl.releaseAt;
    if (engaged == SliderEngaged.none && across) {
      if (h == _Handle.heat) {
        widget.onStartHeating();
      } else {
        widget.onStartFan();
      }
    } else if (h == _Handle.heat &&
        (engaged == SliderEngaged.heat || engaged == SliderEngaged.hold) &&
        back) {
      widget.onStop();
    } else if (h == _Handle.fan && engaged == SliderEngaged.fan && back) {
      widget.onStop();
    }
  }

  /// What a screen reader's activate does: the same as a full slide.
  void _activate(_Handle h) {
    if (_off(h)) return;
    final rest = _rest(h);
    _settleAt(h, rest == 1 ? 0 : 1, from: rest);
  }

  String _label(_Handle h) => switch (h) {
    _Handle.heat =>
      _rest(h) == 1
          ? (_hold ? 'Switch the heater off' : 'Stop heating')
          : (widget.fault ? 'Try heating again' : 'Start heating'),
    _Handle.fan => _rest(h) == 1 ? 'Stop the fan' : 'Run the fan only',
  };

  String _hint(_Handle h) {
    final forward = h == _Handle.heat ? 'right' : 'left';
    final back = h == _Handle.heat ? 'left' : 'right';
    return 'Slide ${_rest(h) == 1 ? back : forward}, or activate';
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tokens;
    final locked = widget.locked;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // What an engaged handle leaves free for the label beside it.
        final beside = width - SlideControl._handleWidth - SlideControl._inset;
        _travel = SlideControl.travelFor(constraints.maxWidth);
        final label = LeFuegoText.spartan(
          size: 20,
          lineHeight: 24,
          color: t.ink,
          bold: true,
        );
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.ease,
          height: SlideControl.height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: widget.track,
            borderRadius: BorderRadius.circular(18),
          ),
          child: AnimatedBuilder(
            animation: Listenable.merge([_heat, _fan]),
            builder: (context, _) {
              final heat = _heat.value;
              final fan = _fan.value;
              final engaged = widget.engaged;
              final idle = engaged == SliderEngaged.none
                  ? (1 - 2 * (heat > fan ? heat : fan)).clamp(0.0, 1.0) *
                        (locked ? 0.4 : 1)
                  : 0.0;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // The track fills with colour as a handle crosses it.
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Opacity(
                              opacity: heat,
                              // No heating tint under a handle that is not
                              // heating.
                              child: AnimatedOpacity(
                                opacity: _plain ? 0 : 1,
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.ease,
                                child: ColoredBox(color: t.heatTint),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: Opacity(
                              opacity: fan,
                              child: ColoredBox(color: t.coolTint),
                            ),
                          ),
                          if (widget.fanAvailable)
                            Positioned(
                              right: 70,
                              top: 0,
                              bottom: 0,
                              child: Opacity(
                                opacity: idle,
                                child: _TrackLabel(
                                  text: 'Fan',
                                  style: label,
                                  chevron: HeaterIcon.chevronsLeft,
                                  chevronFirst: true,
                                  chevronColor: t.muted,
                                ),
                              ),
                            ),
                          Positioned(
                            left: 70,
                            top: 0,
                            bottom: 0,
                            child: Opacity(
                              opacity: idle,
                              child: _TrackLabel(
                                text: widget.fault ? 'Try again' : 'Heat',
                                style: label,
                                chevron: HeaterIcon.chevronsRight,
                                chevronFirst: false,
                                chevronColor: t.muted,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            width: beside,
                            top: 0,
                            bottom: 0,
                            child: Opacity(
                              opacity: engaged == SliderEngaged.heat || _hold
                                  ? heat
                                  : 0,
                              child: Center(
                                child: _TrackLabel(
                                  text: _hold ? 'Switch off' : 'Stop heating',
                                  style: label,
                                  chevron: HeaterIcon.chevronsLeft,
                                  chevronFirst: true,
                                  chevronColor: t.muted,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            width: beside,
                            top: 0,
                            bottom: 0,
                            child: Opacity(
                              opacity: engaged == SliderEngaged.fan ? fan : 0,
                              child: Center(
                                child: _TrackLabel(
                                  text: 'Stop fan',
                                  style: label,
                                  chevron: HeaterIcon.chevronsRight,
                                  chevronFirst: false,
                                  chevronColor: t.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildHandle(
                    _Handle.heat,
                    left: SlideControl._inset + heat * _travel,
                    // A handle fades out as the other one crosses the track.
                    opacity: (1 - fan * 2.5).clamp(0.0, 1.0),
                  ),
                  if (widget.fanAvailable)
                    _buildHandle(
                      _Handle.fan,
                      left:
                          width -
                          SlideControl._inset -
                          SlideControl._handleWidth -
                          fan * _travel,
                      opacity: (1 - heat * 2.5).clamp(0.0, 1.0),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildHandle(
    _Handle h, {
    required double left,
    required double opacity,
  }) {
    final t = widget.tokens;
    final off = _off(h);
    final gone = _rest(h == _Handle.heat ? _Handle.fan : _Handle.heat) == 1;
    // Held on without heating, the flame handle is ink on the plain
    // track: plainly a live control, and plainly not the heating amber.
    final plain = h == _Handle.heat && _hold;
    final fill = widget.locked
        ? t.lockFill
        : (h == _Handle.fan
              ? t.cool
              : (plain ? t.ink : (widget.fault ? t.fault : t.heat)));
    Widget handle = Opacity(
      opacity: opacity,
      child: AnimatedContainer(
        key: ValueKey(h == _Handle.heat ? 'heat-handle' : 'fan-handle'),
        duration: const Duration(milliseconds: 300),
        curve: Curves.ease,
        width: SlideControl._handleWidth,
        height: SlideControl._handleHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: HeaterIconView(
          h == _Handle.heat ? HeaterIcon.flame : HeaterIcon.fan,
          size: 26,
          color: widget.locked ? t.muted : (plain ? t.base : t.onAccent),
        ),
      ),
    );
    handle = Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _down(h, e),
      onPointerMove: (e) => _move(h, e),
      onPointerUp: (e) => _up(h, e),
      onPointerCancel: (e) => _cancel(h, e),
      child: handle,
    );
    return Positioned(
      key: ValueKey(h),
      left: left,
      top: SlideControl._inset,
      child: IgnorePointer(
        ignoring: off,
        child: gone
            ? ExcludeSemantics(child: handle)
            : Semantics(
                container: true,
                button: true,
                enabled: !off,
                label: _label(h),
                hint: off ? null : _hint(h),
                onTap: off ? null : () => _activate(h),
                child: handle,
              ),
      ),
    );
  }
}

/// A label lying in the track: a word with a pair of chevrons beside it,
/// pointing the way the handle slides.
class _TrackLabel extends StatelessWidget {
  const _TrackLabel({
    required this.text,
    required this.style,
    required this.chevron,
    required this.chevronFirst,
    required this.chevronColor,
  });

  final String text;
  final TextStyle style;
  final HeaterIcon chevron;
  final bool chevronFirst;
  final Color chevronColor;

  @override
  Widget build(BuildContext context) {
    final arrows = HeaterIconView(chevron, size: 18, color: chevronColor);
    final word = Padding(
      // League Spartan sits high in its line; this centres it by eye.
      padding: const EdgeInsets.only(top: 3),
      child: Text(text, style: style, maxLines: 1, softWrap: false),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: chevronFirst
          ? [arrows, const SizedBox(width: 6), word]
          : [word, const SizedBox(width: 6), arrows],
    );
  }
}
