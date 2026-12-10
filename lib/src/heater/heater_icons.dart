import 'package:flutter/widgets.dart';

/// The app's line icons, drawn as paths with a round stroke, two units
/// wide unless the icon says otherwise.
///
/// Each icon is the prototype's SVG path, written out as [Path] calls, so
/// no SVG package is needed. The flame is from Lucide (ISC licence, see
/// `NOTICE.md`); the others are the prototype's own paths.
enum HeaterIcon {
  plus(24),
  gear(24),
  house(18),
  plateau(20),
  timer(20),
  frost(20),
  battery(20),
  chevronsLeft(20),
  chevronsRight(20),
  flame(24),
  fan(24),
  back(24),
  chevronRight(16),
  backspace(28),
  plusSmall(20, stroke: 2.5);

  const HeaterIcon(this.viewBox, {this.stroke = 2});

  /// The side of the square the path is drawn in.
  final double viewBox;

  /// The width of the line, in the path's own units.
  final double stroke;

  Path get path => switch (this) {
    // The back chevron, left of centre like the plus.
    HeaterIcon.back =>
      Path()
        ..moveTo(10, 5)
        ..relativeLineTo(-7, 7)
        ..relativeLineTo(7, 7),
    HeaterIcon.chevronRight =>
      Path()
        ..moveTo(6, 3)
        ..relativeLineTo(5, 5)
        ..relativeLineTo(-5, 5),
    HeaterIcon.backspace =>
      Path()
        ..moveTo(10, 6)
        ..relativeLineTo(13, 0)
        ..relativeArcToPoint(
          const Offset(2, 2),
          radius: const Radius.circular(2),
        )
        ..relativeLineTo(0, 12)
        ..relativeArcToPoint(
          const Offset(-2, 2),
          radius: const Radius.circular(2),
        )
        ..lineTo(10, 22)
        ..relativeLineTo(-7, -8)
        ..close()
        ..moveTo(13, 11)
        ..relativeLineTo(6, 6)
        ..moveTo(19, 11)
        ..relativeLineTo(-6, 6),
    HeaterIcon.plusSmall =>
      Path()
        ..moveTo(10, 4)
        ..relativeLineTo(0, 12)
        ..moveTo(4, 10)
        ..relativeLineTo(12, 0),
    // Sits left of centre in its box so it lines up with the screen edge.
    HeaterIcon.plus =>
      Path()
        ..moveTo(10, 5)
        ..relativeLineTo(0, 14)
        ..moveTo(3, 12)
        ..relativeLineTo(14, 0),
    HeaterIcon.gear => _gear(),
    HeaterIcon.house =>
      Path()
        ..moveTo(2.5, 8.5)
        ..lineTo(9, 3)
        ..relativeLineTo(6.5, 5.5)
        ..moveTo(4.5, 7.5)
        ..lineTo(4.5, 15)
        ..relativeLineTo(9, 0)
        ..lineTo(13.5, 7.5),
    HeaterIcon.plateau =>
      Path()
        ..moveTo(2, 16)
        ..relativeLineTo(5.5, -10)
        ..relativeLineTo(3.5, 6)
        ..relativeLineTo(2, -3)
        ..relativeLineTo(5, 7)
        ..close(),
    HeaterIcon.timer =>
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(10, 10), radius: 7.5))
        ..moveTo(10, 6)
        ..relativeLineTo(0, 4.5)
        ..relativeLineTo(3, 2),
    HeaterIcon.frost =>
      Path()
        ..moveTo(10, 2.5)
        ..relativeLineTo(0, 15)
        ..moveTo(3.5, 6.25)
        ..relativeLineTo(13, 7.5)
        ..moveTo(16.5, 6.25)
        ..relativeLineTo(-13, 7.5),
    HeaterIcon.battery =>
      Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 6, 14, 8),
            const Radius.circular(2),
          ),
        )
        ..moveTo(18.5, 9)
        ..relativeLineTo(0, 2)
        ..moveTo(5.5, 9)
        ..relativeLineTo(0, 2),
    HeaterIcon.chevronsLeft =>
      Path()
        ..moveTo(9.5, 5)
        ..relativeLineTo(-5, 5)
        ..relativeLineTo(5, 5)
        ..moveTo(15.5, 5)
        ..relativeLineTo(-5, 5)
        ..relativeLineTo(5, 5),
    HeaterIcon.chevronsRight =>
      Path()
        ..moveTo(4.5, 5)
        ..relativeLineTo(5, 5)
        ..relativeLineTo(-5, 5)
        ..moveTo(10.5, 5)
        ..relativeLineTo(5, 5)
        ..relativeLineTo(-5, 5),
    // Lucide "flame", as it was before its 2025 redraw. ISC licence.
    HeaterIcon.flame =>
      Path()
        ..moveTo(8.5, 14.5)
        ..arcToPoint(
          const Offset(11, 12),
          radius: const Radius.circular(2.5),
          clockwise: false,
        )
        ..relativeCubicTo(0, -1.38, -0.5, -2, -1, -3)
        ..relativeCubicTo(-1.072, -2.143, -0.224, -4.054, 2, -6)
        ..relativeCubicTo(0.5, 2.5, 2, 4.9, 4, 6.5)
        ..relativeCubicTo(2, 1.6, 3, 3.5, 3, 5.5)
        ..relativeArcToPoint(
          const Offset(-14, 0),
          radius: const Radius.circular(7),
          largeArc: true,
        )
        ..relativeCubicTo(0, -1.153, 0.433, -2.294, 1, -3)
        ..relativeArcToPoint(
          const Offset(2.5, 2.5),
          radius: const Radius.circular(2.5),
          clockwise: false,
        )
        ..close(),
    HeaterIcon.fan =>
      Path()
        ..moveTo(12, 12)
        ..cubicTo(12, 8, 13, 5, 16.5, 4)
        ..cubicTo(17.5, 7.5, 15, 10.5, 12, 12)
        ..close()
        ..moveTo(12, 12)
        ..cubicTo(16, 12, 19, 13, 20, 16.5)
        ..cubicTo(16.5, 17.5, 13.5, 15, 12, 12)
        ..close()
        ..moveTo(12, 12)
        ..cubicTo(12, 16, 11, 19, 7.5, 20)
        ..cubicTo(6.5, 16.5, 9, 13.5, 12, 12)
        ..close()
        ..moveTo(12, 12)
        ..cubicTo(8, 12, 5, 11, 4, 7.5)
        ..cubicTo(7.5, 6.5, 10.5, 9, 12, 12)
        ..close(),
  };

  static Path _gear() {
    const points = <Offset>[
      Offset(10.19, 5.24),
      Offset(10.68, 2.59),
      Offset(13.32, 2.59),
      Offset(13.81, 5.24),
      Offset(15.50, 5.94),
      Offset(17.72, 4.41),
      Offset(19.59, 6.28),
      Offset(18.06, 8.50),
      Offset(18.76, 10.19),
      Offset(21.41, 10.68),
      Offset(21.41, 13.32),
      Offset(18.76, 13.81),
      Offset(18.06, 15.50),
      Offset(19.59, 17.72),
      Offset(17.72, 19.59),
      Offset(15.50, 18.06),
      Offset(13.81, 18.76),
      Offset(13.32, 21.41),
      Offset(10.68, 21.41),
      Offset(10.19, 18.76),
      Offset(8.50, 18.06),
      Offset(6.28, 19.59),
      Offset(4.41, 17.72),
      Offset(5.94, 15.50),
      Offset(5.24, 13.81),
      Offset(2.59, 13.32),
      Offset(2.59, 10.68),
      Offset(5.24, 10.19),
      Offset(5.94, 8.50),
      Offset(4.41, 6.28),
      Offset(6.28, 4.41),
      Offset(8.50, 5.94),
    ];
    return Path()
      ..addPolygon(points, true)
      ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3));
  }
}

/// Draws a [HeaterIcon] at [size] logical pixels in [color].
class HeaterIconView extends StatelessWidget {
  const HeaterIconView(
    this.icon, {
    super.key,
    required this.size,
    required this.color,
  });

  final HeaterIcon icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: HeaterIconPainter(icon: icon, color: color),
    );
  }
}

class HeaterIconPainter extends CustomPainter {
  const HeaterIconPainter({required this.icon, required this.color});

  final HeaterIcon icon;
  final Color color;

  /// Paints [icon] into a [size] square whose top-left is at [origin].
  static void paintIcon(
    Canvas canvas,
    HeaterIcon icon,
    Offset origin,
    double size,
    Color color,
  ) {
    final scale = size / icon.viewBox;
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale)
      ..drawPath(
        icon.path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = icon.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    paintIcon(canvas, icon, Offset.zero, size.shortestSide, color);
  }

  @override
  bool shouldRepaint(HeaterIconPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}

/// The setpoint arrows: a triangle of nine dots on the 8 px grid, pointing
/// up or down.
class DotTrianglePainter extends CustomPainter {
  const DotTrianglePainter({required this.up, required this.color});

  final bool up;
  final Color color;

  /// The box the triangle fills.
  static const Size box = Size(40, 24);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var row = 0; row < 3; row++) {
      // Row 0 is the tip of an up arrow and the base of a down arrow.
      final count = up ? 1 + row * 2 : 5 - row * 2;
      final first = (5 - count) ~/ 2;
      for (var i = 0; i < count; i++) {
        canvas.drawCircle(
          Offset((first + i) * 8 + 3.5, row * 8 + 3.5),
          3.5,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(DotTrianglePainter oldDelegate) =>
      oldDelegate.up != up || oldDelegate.color != color;
}
