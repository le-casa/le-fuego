import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'heater_icons.dart';
import 'heater_view.dart';

/// The scale on the right edge of the cabin zone.
///
/// The setpoint marker is fixed (the parent draws it at [markerY]) and the
/// tape slides under it, so the set value always sits at the marker. The
/// tape fades out towards the top and the bottom.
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
    final numbers = LeFuegoText.mono(
      size: 11,
      lineHeight: 12,
      color: tokens.muted,
    );
    const radius = Radius.circular(1);

    for (var v = spec.hi; v >= spec.lo; v--) {
      final y = _y(v);
      if (y < -8 || y > size.height + 8) continue;
      final long = spec.isMajor(v) || v == spec.cabin;
      canvas.drawRRect(
        RRect.fromLTRBR(right - (long ? 22 : 12), y - 1, right, y + 1, radius),
        long ? major : minor,
      );
      if (spec.showsNumber(v)) {
        final text = TextPainter(
          text: TextSpan(text: '$v', style: numbers),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        text.paint(canvas, Offset(right - 28 - text.width, y - 6));
        text.dispose();
      }
    }

    final cabinAt = this.cabinAt;
    final cabin = spec.cabin;
    if (cabinAt != null && cabin != null) {
      if (cabin >= spec.lo && cabin <= spec.hi) {
        HeaterIconPainter.paintIcon(
          canvas,
          HeaterIcon.house,
          Offset(right - 28 - 16, _y(cabinAt) - 8),
          16,
          tokens.ink,
        );
      }
    }

    // Fade to nothing over the top and bottom 22 %.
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
            const [0, 0.22, 0.78, 1],
          ),
      )
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(TapePainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.value != value ||
      oldDelegate.cabinAt != cabinAt ||
      oldDelegate.tokens != tokens ||
      oldDelegate.markerY != markerY;
}
