import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../heater/heater_icons.dart';
import '../theme/system_bars.dart';
import '../theme/tokens.dart';

/// The tokens for the theme this [context] is shown in. The app's
/// appearance setting is applied above every screen, so this is the one
/// place a screen asks.
LeFuegoTokens tokensOf(BuildContext context) =>
    LeFuegoTokens.of(MediaQuery.platformBrightnessOf(context));

/// The frame every screen but the heater's sits in: the plain background
/// to the screen's edges, the system bars coloured to match, and the
/// content inside the safe area with 20 px at the sides.
///
/// Sizes are the prototype's fixed pixels, so text does not grow with the
/// system's text size.
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key, required this.child, this.padBottom = true});

  final Widget child;

  /// Whether the frame keeps the content above the bottom inset. A screen
  /// that scrolls to the very bottom does that itself.
  final bool padBottom;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return SystemBars(
      tokens: t,
      background: t.base,
      child: ColoredBox(
        color: t.base,
        child: MediaQuery.withNoTextScaling(
          child: SafeArea(
            bottom: padBottom,
            minimum: EdgeInsets.only(top: 8, bottom: padBottom ? 12 : 0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Something that can be tapped: a button to a screen reader, dimmed while
/// a finger is on it. With no [onTap] it is announced as unavailable.
class Tappable extends StatefulWidget {
  const Tappable({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.selected,
  });

  final VoidCallback? onTap;
  final Widget child;

  /// What a screen reader says. Without one it reads the text inside.
  final String? label;

  /// For one choice of several: whether this is the chosen one.
  final bool? selected;

  @override
  State<Tappable> createState() => _TappableState();
}

class _TappableState extends State<Tappable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        onTapDown: onTap == null ? null : (_) => _set(true),
        onTapUp: onTap == null ? null : (_) => _set(false),
        onTapCancel: onTap == null ? null : () => _set(false),
        child: AnimatedOpacity(
          opacity: _down ? 0.6 : 1,
          duration: const Duration(milliseconds: 80),
          child: widget.child,
        ),
      ),
    );
  }
}

/// The 44 px header: a back chevron where there is somewhere to go back
/// to, and the title centred.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.onBack,
    this.backLabel = 'Back',
    this.mono = false,
  });

  final String title;
  final VoidCallback? onBack;
  final String backLabel;

  /// Set the title in Space Mono, for a heater's own Bluetooth name.
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final onBack = this.onBack;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          if (onBack == null)
            const SizedBox(width: 44, height: 44)
          else
            Tappable(
              onTap: onBack,
              label: backLabel,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: HeaterIconView(
                    HeaterIcon.back,
                    size: 24,
                    color: t.ink,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: mono
                      ? LeFuegoText.mono(
                          size: 18,
                          lineHeight: 24,
                          color: t.ink,
                          bold: true,
                        )
                      : LeFuegoText.spartan(
                          size: 22,
                          lineHeight: 24,
                          color: t.ink,
                          bold: true,
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          const SizedBox(width: 44, height: 44),
        ],
      ),
    );
  }
}

/// A headline over a sentence of up to three lines, in the same fixed
/// 109 px as the heater screen's status.
class StatusBlock extends StatelessWidget {
  const StatusBlock({super.key, required this.headline, required this.body});

  final String headline;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: SizedBox(
        height: 109,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 44,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  header: true,
                  child: Text(
                    headline,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: LeFuegoText.spartan(
                      size: 38,
                      lineHeight: 44,
                      color: t.ink,
                      bold: true,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 63,
              child: Text(
                body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: LeFuegoText.spartan(
                  size: 17,
                  lineHeight: 21,
                  color: t.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small capital label over a group, as "FOUND NEARBY".
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return SizedBox(
      height: 16,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text.toUpperCase(),
          semanticsLabel: text,
          maxLines: 1,
          softWrap: false,
          style: LeFuegoText.mono(
            size: 11,
            lineHeight: 16,
            color: t.muted,
            tracking: 0.08,
          ),
        ),
      ),
    );
  }
}

/// How a [BigButton] is drawn.
enum BigButtonStyle {
  /// Filled with the ink colour: the one thing to do next.
  primary,

  /// Outlined, on the light surface.
  secondary,

  /// Filled with the fault colour: something that cannot be undone.
  danger,
}

/// The 64 px button at the bottom of a screen. With no [onPressed] it is
/// an outline in the locked colours and does nothing.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = BigButtonStyle.primary,
    this.icon,
    this.height = 64,
  });

  final String label;
  final VoidCallback? onPressed;
  final BigButtonStyle style;
  final HeaterIcon? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final enabled = onPressed != null;
    final (Color fill, Color line, Color ink) = !enabled
        ? (const Color(0x00000000), t.lockLine, t.muted)
        : switch (style) {
            BigButtonStyle.primary => (t.ink, t.ink, t.base),
            BigButtonStyle.secondary => (t.surface, t.ink, t.ink),
            BigButtonStyle.danger => (t.fault, t.fault, t.onAccent),
          };
    final icon = this.icon;
    return Tappable(
      onTap: onPressed,
      label: label,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: line, width: 2),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              HeaterIconView(icon, size: 20, color: ink),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: LeFuegoText.spartan(
                    size: 20,
                    lineHeight: 24,
                    color: ink,
                    bold: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An underlined link in a 44 px row, as "My heater is not listed".
class LinkButton extends StatelessWidget {
  const LinkButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return Tappable(
      onTap: onPressed,
      child: SizedBox(
        height: 44,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style:
                  LeFuegoText.spartan(
                    size: 16,
                    lineHeight: 20,
                    color: t.muted,
                    bold: true,
                  ).copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: t.muted,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded card on the light surface holding [children] one under the
/// other, with a hairline between them.
class CardGroup extends StatelessWidget {
  const CardGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: t.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed)
              i == 0
                  ? child
                  : DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: t.hair)),
                      ),
                      child: child,
                    ),
          ],
        ),
      ),
    );
  }
}

/// One 56 px row of a [CardGroup]: a label, then a value, a control or a
/// chevron on the right.
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.label,
    this.value,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.available = true,
  });

  final String label;

  /// Muted text on the right, as "Change".
  final String? value;

  /// A control on the right, in place of [value].
  final Widget? trailing;

  final VoidCallback? onTap;

  /// Whether the row ends in a chevron, because it leads somewhere.
  final bool chevron;

  /// False for a row whose function this version does not have: its
  /// chevron is faint and a screen reader calls it unavailable.
  final bool available;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final value = this.value;
    final trailing = this.trailing;
    final row = SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: LeFuegoText.spartan(
                    size: 17,
                    lineHeight: 22,
                    color: t.ink,
                  ),
                ),
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    value,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: LeFuegoText.spartan(
                      size: 15,
                      lineHeight: 20,
                      color: t.muted,
                    ),
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 12), trailing],
            if (chevron) ...[
              const SizedBox(width: 12),
              HeaterIconView(
                HeaterIcon.chevronRight,
                size: 16,
                color: available ? t.muted : t.ghost,
              ),
            ],
          ],
        ),
      ),
    );
    if (trailing != null) return row;
    if (!available) {
      return Semantics(
        container: true,
        button: true,
        enabled: false,
        child: row,
      );
    }
    return onTap == null
        ? Semantics(container: true, child: row)
        : Tappable(onTap: onTap, child: row);
  }
}

/// Two or three choices side by side in one outlined box; the chosen one
/// is filled. The box is 40 px tall and each choice takes a 44 px touch.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.choices,
    required this.value,
    required this.onChanged,
  });

  final List<(T, String)> choices;
  final T? value;

  /// Null when the choice cannot be made: the box is drawn in the locked
  /// colours and nothing is filled.
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    final line = enabled ? t.ink : t.lockLine;
    return SizedBox(
      height: 44,
      child: Stack(
        children: [
          Positioned.fill(
            top: 2,
            bottom: 2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: line, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, (choice, label)) in choices.indexed)
                  Tappable(
                    onTap: enabled ? () => onChanged(choice) : null,
                    selected: enabled && choice == value,
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        widthFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 52),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: enabled && choice == value ? t.ink : null,
                              borderRadius: BorderRadius.horizontal(
                                left: Radius.circular(i == 0 ? 10 : 0),
                                right: Radius.circular(
                                  i == choices.length - 1 ? 10 : 0,
                                ),
                              ),
                            ),
                            child: SizedBox(
                              height: 36,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  2,
                                  12,
                                  0,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: LeFuegoText.spartan(
                                      size: 15,
                                      lineHeight: 18,
                                      color: !enabled
                                          ? t.muted
                                          : (choice == value ? t.base : t.ink),
                                      bold: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// An on/off switch, 52 by 32 in a 44 px touch. With no [onChanged] it is
/// drawn in the locked colours and does nothing.
class ToggleSwitch extends StatelessWidget {
  const ToggleSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    final on = enabled && value;
    return Semantics(
      container: true,
      label: label,
      toggled: on,
      enabled: enabled,
      onTap: enabled ? () => onChanged(!value) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: enabled ? () => onChanged(!value) : null,
        child: SizedBox(
          width: 52,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.ease,
              width: 52,
              height: 32,
              decoration: BoxDecoration(
                color: on ? t.ink : const Color(0x00000000),
                border: Border.all(
                  color: enabled ? t.ink : t.lockLine,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.ease,
                alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: !enabled ? t.ghost : (on ? t.base : t.ink),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The three signal bars beside a heater that was found.
class SignalBars extends StatelessWidget {
  const SignalBars({super.key, required this.bars});

  /// How many of the three bars are lit, 1 to 3.
  final int bars;

  static const _names = ['Weak signal', 'Medium signal', 'Strong signal'];

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return Semantics(
      container: true,
      image: true,
      label: _names[bars.clamp(1, 3) - 1],
      child: CustomPaint(
        size: const Size.square(20),
        painter: _SignalPainter(bars: bars, lit: t.ink, unlit: t.ghost),
      ),
    );
  }
}

class _SignalPainter extends CustomPainter {
  const _SignalPainter({
    required this.bars,
    required this.lit,
    required this.unlit,
  });

  final int bars;
  final Color lit;
  final Color unlit;

  @override
  void paint(Canvas canvas, Size size) {
    const tops = [13.0, 9.0, 4.0];
    for (var i = 0; i < 3; i++) {
      final x = 4.0 + i * 6;
      canvas.drawLine(
        Offset(x, 16),
        Offset(x, tops[i]),
        Paint()
          ..color = i < bars ? lit : unlit
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SignalPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.lit != lit ||
      oldDelegate.unlit != unlit;
}

/// A dashed, rounded outline, for the demo heater's row.
class DashedBorder extends StatelessWidget {
  const DashedBorder({
    super.key,
    required this.color,
    required this.radius,
    required this.child,
  });

  final Color color;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedPainter(color: color, radius: radius),
      child: child,
    );
  }
}

class _DashedPainter extends CustomPainter {
  const _DashedPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    // A 2 px line just inside the box, in 6 px dashes 4 px apart.
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          Radius.circular(radius - 1),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color;
    for (final ui.PathMetric metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 10) {
        canvas.drawPath(metric.extractPath(at, at + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
