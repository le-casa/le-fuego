import 'dart:ui' as ui;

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
  });

  final TapeSpec spec;
  final LeFuegoTokens tokens;

  /// Where the marker's centre is, in logical pixels from the top.
  final double markerY;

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
      duration: const Duration(milliseconds: 300),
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
