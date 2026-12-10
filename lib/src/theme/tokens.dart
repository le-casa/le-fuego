import 'package:flutter/widgets.dart';

/// The colour tokens every Le'Fuego screen carries, one set for light and
/// one for dark. The values are the prototype's
/// (`design/prototype/Main.dc.html` and its sibling screens).
@immutable
class LeFuegoTokens {
  const LeFuegoTokens({
    required this.brightness,
    required this.ink,
    required this.muted,
    required this.base,
    required this.surface,
    required this.track,
    required this.faint,
    required this.ghost,
    required this.hair,
    required this.lockLine,
    required this.lockFill,
    required this.ok,
    required this.heatBg,
    required this.heat,
    required this.coolBg,
    required this.cool,
    required this.faultBg,
    required this.fault,
    required this.onAccent,
    required this.heatTint,
    required this.coolTint,
  });

  /// The tokens for [brightness].
  factory LeFuegoTokens.of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const LeFuegoTokens light = LeFuegoTokens(
    brightness: Brightness.light,
    ink: Color(0xFF14202A),
    muted: Color(0xFF4E5C66),
    base: Color(0xFFF4F7F8),
    surface: Color.fromRGBO(255, 255, 255, 0.55),
    track: Color.fromRGBO(20, 32, 42, 0.08),
    faint: Color.fromRGBO(20, 32, 42, 0.45),
    ghost: Color.fromRGBO(20, 32, 42, 0.22),
    hair: Color.fromRGBO(20, 32, 42, 0.14),
    lockLine: Color.fromRGBO(20, 32, 42, 0.35),
    lockFill: Color.fromRGBO(20, 32, 42, 0.14),
    ok: Color(0xFF1B7548),
    heatBg: Color(0xFFFBEAD3),
    heat: Color(0xFF9A4A06),
    coolBg: Color(0xFFE0EDF3),
    cool: Color(0xFF2B6A88),
    faultBg: Color(0xFFFBE5E1),
    fault: Color(0xFFB0352A),
    onAccent: Color(0xFFFFFFFF),
    heatTint: Color.fromRGBO(154, 74, 6, 0.22),
    coolTint: Color.fromRGBO(43, 106, 136, 0.24),
  );

  static const LeFuegoTokens dark = LeFuegoTokens(
    brightness: Brightness.dark,
    ink: Color(0xFFEEF2F4),
    muted: Color(0xFFA7B4BC),
    base: Color(0xFF10171C),
    surface: Color.fromRGBO(255, 255, 255, 0.07),
    track: Color.fromRGBO(255, 255, 255, 0.07),
    faint: Color.fromRGBO(238, 242, 244, 0.45),
    ghost: Color.fromRGBO(238, 242, 244, 0.24),
    hair: Color.fromRGBO(238, 242, 244, 0.16),
    lockLine: Color.fromRGBO(238, 242, 244, 0.35),
    lockFill: Color.fromRGBO(238, 242, 244, 0.14),
    ok: Color(0xFF5FCB93),
    heatBg: Color(0xFF2B1D0F),
    heat: Color(0xFFF0A860),
    coolBg: Color(0xFF10232F),
    cool: Color(0xFF8CC7E6),
    faultBg: Color(0xFF2E1512),
    fault: Color(0xFFF2958A),
    onAccent: Color(0xFF10171C),
    heatTint: Color.fromRGBO(240, 168, 96, 0.22),
    coolTint: Color.fromRGBO(140, 199, 230, 0.22),
  );

  final Brightness brightness;

  /// Main text and the dots.
  final Color ink;

  /// Secondary text and labels.
  final Color muted;

  /// The screen background when nothing is running.
  final Color base;

  /// Cards, and the slider track over a wash.
  final Color surface;

  /// The slider track on the plain background, where the light surface
  /// would not show.
  final Color track;

  /// Minor ticks on the tape scale.
  final Color faint;

  /// Indicator icons that are off, and controls that cannot be used.
  final Color ghost;

  /// The line between two rows of a card.
  final Color hair;

  /// The outline of a control that cannot be used yet.
  final Color lockLine;

  /// A slider handle while it is locked.
  final Color lockFill;

  /// The dot beside "Connected".
  final Color ok;

  final Color heatBg;
  final Color heat;
  final Color coolBg;
  final Color cool;
  final Color faultBg;
  final Color fault;

  /// Icons drawn on a handle.
  final Color onAccent;

  /// The slider track's fill as the flame handle crosses it.
  final Color heatTint;

  /// The slider track's fill as the fan handle crosses it.
  final Color coolTint;
}

/// Text styles. Sizes and line heights are the prototype's CSS pixels.
abstract final class LeFuegoText {
  static const String spartanFamily = 'League Spartan';
  static const String monoFamily = 'Space Mono';
  static const String pixelFamily = 'TenPixel';

  /// 10 Pixel Bold, for the app's name only. The line is as tall as the
  /// type, as the prototype sets it.
  static TextStyle pixel({required double size, required Color color}) {
    return TextStyle(
      fontFamily: pixelFamily,
      fontSize: size,
      height: 1,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: FontWeight.w700,
      color: color,
      decoration: TextDecoration.none,
    );
  }

  /// League Spartan, the text face. [weight] is 500 or 700, the two weights
  /// the app uses; the font file is variable, so the weight is also set on
  /// its `wght` axis.
  static TextStyle spartan({
    required double size,
    required double lineHeight,
    required Color color,
    bool bold = false,
  }) {
    return TextStyle(
      fontFamily: spartanFamily,
      fontSize: size,
      height: lineHeight / size,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      fontVariations: [FontVariation('wght', bold ? 700 : 500)],
      color: color,
      decoration: TextDecoration.none,
    );
  }

  /// Space Mono, for labels and readings. [tracking] is the letter spacing
  /// in em, as the prototype gives it.
  static TextStyle mono({
    required double size,
    required double lineHeight,
    required Color color,
    bool bold = false,
    double tracking = 0,
  }) {
    return TextStyle(
      fontFamily: monoFamily,
      fontSize: size,
      height: lineHeight / size,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      letterSpacing: tracking * size,
      color: color,
      decoration: TextDecoration.none,
    );
  }
}
