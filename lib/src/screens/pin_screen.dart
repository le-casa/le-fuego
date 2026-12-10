import 'package:flutter/widgets.dart';

import '../heater/dot_matrix.dart';
import '../heater/heater_icons.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';

/// The heater's 4-digit PIN, typed on a keypad of the app's own.
///
/// Used twice: before a found heater is added, and from Settings to change
/// the PIN of a saved one. The button under the keypad comes alive once
/// four digits are in.
class PinScreen extends StatefulWidget {
  const PinScreen({
    super.key,
    required this.title,
    required this.body,
    required this.action,
    required this.onBack,
    required this.onDone,
    this.backLabel = 'Back',
    this.monoTitle = false,
  });

  /// The header: the heater's name.
  final String title;

  /// The sentence under "Heater PIN".
  final String body;

  /// The button's label, as "Add this heater".
  final String action;

  final VoidCallback onBack;
  final String backLabel;

  /// Called with the four digits when the button is pressed.
  final ValueChanged<String> onDone;

  /// Set the header in Space Mono, for a heater's own Bluetooth name.
  final bool monoTitle;

  static const int length = 4;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _pin = '';

  void _type(String digit) {
    if (_pin.length < PinScreen.length) setState(() => _pin += digit);
  }

  void _delete() {
    if (_pin.isNotEmpty) {
      setState(() => _pin = _pin.substring(0, _pin.length - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final done = _pin.length == PinScreen.length;
    return ScreenFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader(
            title: widget.title,
            onBack: widget.onBack,
            backLabel: widget.backLabel,
            mono: widget.monoTitle,
          ),
          const SizedBox(height: 12),
          StatusBlock(headline: 'Heater PIN', body: widget.body),
          const SizedBox(height: 12),
          Semantics(
            container: true,
            image: true,
            liveRegion: true,
            label: '${_pin.length} of ${PinScreen.length} digits entered',
            child: SizedBox(
              height: 88,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < PinScreen.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    _Cell(
                      key: ValueKey('pin-cell-$i'),
                      tokens: t,
                      digit: i < _pin.length ? _pin[i] : null,
                      // The next empty cell carries the accent; filled
                      // cells are solid and later ones faint.
                      line: i == _pin.length
                          ? t.cool
                          : (i < _pin.length ? t.ink : t.lockLine),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Spacer(),
          const SizedBox(height: 12),
          for (final row in const ['123', '456', '789', ' 0<']) ...[
            Row(
              children: [
                for (final (i, key) in row.split('').indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: switch (key) {
                      ' ' => const SizedBox(height: 60),
                      '<' => _Key(
                        tokens: t,
                        label: 'Delete the last digit',
                        onTap: _delete,
                        child: HeaterIconView(
                          HeaterIcon.backspace,
                          size: 28,
                          color: t.ink,
                        ),
                      ),
                      _ => _Key(
                        tokens: t,
                        label: key,
                        filled: true,
                        onTap: () => _type(key),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            key,
                            style: LeFuegoText.spartan(
                              size: 26,
                              lineHeight: 30,
                              color: t.ink,
                              bold: true,
                            ),
                          ),
                        ),
                      ),
                    },
                  ),
                ],
              ],
            ),
            SizedBox(height: row == ' 0<' ? 12 : 8),
          ],
          BigButton(
            label: widget.action,
            onPressed: done ? () => widget.onDone(_pin) : null,
          ),
        ],
      ),
    );
  }
}

/// One of the four boxes: the digit typed into it, in small dots.
class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.tokens,
    required this.digit,
    required this.line,
  });

  final LeFuegoTokens tokens;
  final String? digit;
  final Color line;

  @override
  Widget build(BuildContext context) {
    final digit = this.digit;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 64,
        height: 88,
        decoration: BoxDecoration(
          color: tokens.surface,
          border: Border.all(color: line, width: 2),
          borderRadius: BorderRadius.circular(14),
        ),
        // A three by five glyph, centred in the 60 by 84 inside the line.
        child: digit == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: 18, top: 22),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: CustomPaint(
                    size: const Size(23, 39),
                    painter: DotMatrixPainter(
                      dots: pinDigitDots(digit),
                      color: tokens.ink,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.tokens,
    required this.label,
    required this.onTap,
    required this.child,
    this.filled = false,
  });

  final LeFuegoTokens tokens;
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tappable(
      onTap: onTap,
      label: label,
      child: Container(
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? tokens.surface : null,
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      ),
    );
  }
}
