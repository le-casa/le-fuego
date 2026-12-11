import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'heater_icons.dart';
import 'heater_view.dart';

/// The scale on the right edge of the cabin zone.
///
/// The setpoint marker is fixed (the parent draws it at [markerY]) and the
/// tape slides under it, so the set value always sits at the marker. The
/// ticks fade out towards the top and the bottom; a number fades with its
/// tick and is left out near either end, see [TapePainter.labelOpacity].
class TapeScale extends StatelessWidget {
  const TapeScale({
    super.key,
    required this.spec,
    required this.tokens,
    required this.markerY,
    this.following = false,
  });

  final TapeSpec spec;
  final LeFuegoTokens tokens;

  /// Where the marker's centre is, in logical pixels from the top.
  final double markerY;

  /// Whether the tape is under a finger. It then sits exactly where
  /// [spec] puts it, with no slide of its own.
  final bool following;

  /// The width of the strip: 22 px of ticks, a gap, then the numbers.
  static const double width = 50;

  @override
  Widget build(BuildContext context) {
    // A new scale (degrees to levels, °C to °F) snaps into place; a new
    // value on the same scale slides.
    final scaleKey = ValueKey((spec.lo, spec.hi, spec.pitch));
    return TweenAnimationBuilder<double>(
      key: scaleKey,
      tween: Tween<double>(end: spec.value),
      duration: following ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.ease,
      builder: (context, value, _) {
        return TweenAnimationBuilder<double>(
          // The house appears in place; after that it slides.
          key: ValueKey(spec.cabin == null),
          tween: Tween<double>(end: (spec.cabin ?? 0).toDouble()),
          duration: const Duration(milliseconds: 400),
          curve: Curves.ease,
          builder: (context, cabin, _) {
            return CustomPaint(
              painter: TapePainter(
                spec: spec,
                value: value,
                cabinAt: spec.cabin == null ? null : cabin,
                tokens: tokens,
                markerY: markerY,
              ),
              size: Size.infinite,
            );
          },
        );
      },
    );
  }
}

/// The touch area over the scale: drag it up or down and the setpoint
/// follows the finger.
///
/// The tape moves with the finger, so dragging down brings higher values
/// to the marker. Only a vertical drag is taken, and it is taken from the
/// moment the finger comes down, so the tape never lags behind it. If the
/// system takes the touch away for a gesture of its own (the phone's edge
/// swipe, a call coming in), [onCancel] is called and nothing comes of the
/// drag.
///
/// A screen reader gets the scale as one adjustable value, with increase
/// and decrease.
class TapeDrag extends StatefulWidget {
  const TapeDrag({
    super.key,
    required this.pitch,
    required this.enabled,
    required this.label,
    required this.value,
    required this.increasedValue,
    required this.decreasedValue,
    required this.onStart,
    required this.onDrag,
    required this.onEnd,
    required this.onCancel,
    required this.onStep,
  });

  /// The width of the touch area. The scale itself is narrower; the rest
  /// is room for a thumb.
  static const double width = 56;

  /// The distance between two neighbouring values, in logical pixels.
  final double pitch;

  /// Whether the setpoint can be changed now. When it cannot, the area
  /// takes no touch and offers a screen reader nothing to do.
  final bool enabled;

  /// What the scale sets and what it stands at, for a screen reader, and
  /// what it would stand at one step up and one step down.
  final String label;
  final String value;
  final String increasedValue;
  final String decreasedValue;

  final VoidCallback onStart;

  /// Called with how far the finger has just moved the tape, in values:
  /// positive towards higher ones.
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;
  final VoidCallback onCancel;

  /// One step up (1) or down (-1), for a screen reader.
  final ValueChanged<int> onStep;

  @override
  State<TapeDrag> createState() => _TapeDragState();
}

class _TapeDragState extends State<TapeDrag> {
  /// Whether the touch under way was taken away by the system. The drag
  /// recognizer ends a drag the same way whether the finger lifted or the
  /// touch was cancelled, so the pointer is watched here to tell.
  bool _takenAway = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return Semantics(
      container: true,
      slider: true,
      enabled: enabled,
      label: widget.label,
      value: widget.value,
      increasedValue: enabled ? widget.increasedValue : null,
      decreasedValue: enabled ? widget.decreasedValue : null,
      onIncrease: enabled ? () => widget.onStep(1) : null,
      onDecrease: enabled ? () => widget.onStep(-1) : null,
      child: Listener(
        onPointerDown: (_) => _takenAway = false,
        onPointerCancel: (_) => _takenAway = true,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          gestures: {
            if (enabled)
              VerticalDragGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    VerticalDragGestureRecognizer
                  >(VerticalDragGestureRecognizer.new, (recognizer) {
                    recognizer
                      ..dragStartBehavior = DragStartBehavior.down
                      ..onStart = (_) {
                        widget.onStart();
                      }
                      ..onUpdate = (details) {
                        widget.onDrag(details.delta.dy / widget.pitch);
                      }
                      ..onEnd = (_) {
                        if (_takenAway) {
                          widget.onCancel();
                        } else {
                          widget.onEnd();
                        }
                      }
                      ..onCancel = widget.onCancel;
                  }),
          },
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class TapePainter extends CustomPainter {
  TapePainter({
    required this.spec,
    required this.value,
    required this.cabinAt,
    required this.tokens,
    required this.markerY,
  });

  final TapeSpec spec;

  /// The value under the marker right now, part-way between two values
  /// while the tape slides.
  final double value;

  /// Where the house sits right now, as a value on the tape.
  final double? cabinAt;
  final LeFuegoTokens tokens;
  final double markerY;

  /// The y of [v]'s tick centre.
  double _y(num v) => markerY + (value - v) * spec.pitch;

  /// The share of the tape's height that fades out at each end.
  static const double fade = 0.22;

  /// How strongly a tick at [y] is drawn on a tape [height] tall: full in
  /// the middle, fading to nothing over the top and bottom [fade].
  static double tickOpacity(double y, double height) {
    final edge = y < height - y ? y : height - y;
    return (edge / (fade * height)).clamp(0.0, 1.0);
  }

  /// How strongly a number or the house at [y] is drawn.
  ///
  /// It fades with its tick, but all of it at one strength, and it is left
  /// out altogether once the tick is under a quarter strength. A number
  /// that close to an end used to be drawn through the fade, a faint shape
  /// with its lower half missing, which read as a clipped label; on a
  /// Pixel 3 that was the "5" at the bottom. It is also never drawn where
  /// its box would cross the tape's edge.
  static double labelOpacity(double y, double height) {
    final edge = y < height - y ? y : height - y;
    if (edge < labelMargin) return 0;
    final tick = tickOpacity(y, height);
    return tick * ((tick - 0.25) / 0.1).clamp(0.0, 1.0);
  }

  /// The nearest a number's or the house's centre comes to an end of the
  /// tape. The house is 16 px tall, so this keeps all of it inside.
  static const double labelMargin = 10;

  /// Where the number of [v] is drawn on a tape of [size], whether it is
  /// shown or not.
  Rect numberBox(int v, Size size) {
    final y = _y(v);
    return Rect.fromLTRB(0, y - 6, size.width - 28, y + 6);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(bounds)
      ..saveLayer(bounds, Paint());

    final right = size.width;
    final major = Paint()..color = tokens.ink;
    final minor = Paint()..color = tokens.faint;
    const radius = Radius.circular(1);

    for (var v = spec.hi; v >= spec.lo; v--) {
      final y = _y(v);
      if (y < -8 || y > size.height + 8) continue;
      final long = spec.isMajor(v) || v == spec.cabin;
      canvas.drawRRect(
        RRect.fromLTRBR(right - (long ? 22 : 12), y - 1, right, y + 1, radius),
        long ? major : minor,
      );
    }

    // The ticks fade to nothing over the top and bottom of the tape.
    canvas
      ..drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            bounds.topCenter,
            bounds.bottomCenter,
            const [
              Color(0x00000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            const [0, fade, 1 - fade, 1],
          ),
      )
      ..restore();

    // The numbers and the house are drawn over the faded ticks, each at
    // one strength, so none is ever cut through by the fade or the edge.
    for (var v = spec.hi; v >= spec.lo; v--) {
      if (!spec.showsNumber(v)) continue;
      final y = _y(v);
      final opacity = labelOpacity(y, size.height);
      if (opacity == 0) continue;
      final text = TextPainter(
        text: TextSpan(
          text: '$v',
          style: LeFuegoText.mono(
            size: 11,
            lineHeight: 12,
            color: tokens.muted.withValues(alpha: tokens.muted.a * opacity),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      text.paint(canvas, Offset(right - 28 - text.width, y - 6));
      text.dispose();
    }

    final cabinAt = this.cabinAt;
    final cabin = spec.cabin;
    if (cabinAt != null && cabin != null) {
      if (cabin >= spec.lo && cabin <= spec.hi) {
        final y = _y(cabinAt);
        final opacity = labelOpacity(y, size.height);
        if (opacity > 0) {
          HeaterIconPainter.paintIcon(
            canvas,
            HeaterIcon.house,
            Offset(right - 28 - 16, y - 8),
            16,
            tokens.ink.withValues(alpha: tokens.ink.a * opacity),
          );
        }
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(TapePainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.value != value ||
      oldDelegate.cabinAt != cabinAt ||
      oldDelegate.tokens != tokens ||
      oldDelegate.markerY != markerY;
}
