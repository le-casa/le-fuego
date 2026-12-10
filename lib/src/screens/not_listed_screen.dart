import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import '../ui/kit.dart';

/// What to try when the search does not show a heater, and two ways on:
/// the demo heater, or telling us about the heater.
class NotListedScreen extends StatelessWidget {
  const NotListedScreen({
    super.key,
    required this.onBack,
    required this.onDemo,
    required this.onTellUs,
  });

  final VoidCallback onBack;
  final VoidCallback onDemo;

  /// Opens the page where a heater can be reported.
  final VoidCallback onTellUs;

  static const _steps = [
    (
      'Close other heater apps',
      "A heater talks to one phone at a time. While its maker's app or "
          'another phone is connected, it stays hidden.',
    ),
    (
      'Wake the controller',
      "Switch the heater's controller on and stand within a few metres of "
          'it.',
    ),
    (
      'Check it has Bluetooth',
      'Not every controller does. Look for the Bluetooth symbol on it or in '
          'its manual.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return ScreenFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader(
            title: 'Not listed?',
            onBack: onBack,
            backLabel: 'Back to the search',
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, (title, body)) in _steps.indexed) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Semantics(
                      container: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: t.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 20,
                              child: Text(
                                '${i + 1}',
                                style: LeFuegoText.mono(
                                  size: 15,
                                  lineHeight: 22,
                                  color: t.muted,
                                  bold: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      title,
                                      style: LeFuegoText.spartan(
                                        size: 17,
                                        lineHeight: 22,
                                        color: t.ink,
                                        bold: true,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    body,
                                    style: LeFuegoText.spartan(
                                      size: 15,
                                      lineHeight: 20,
                                      color: t.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          LinkButton(label: 'Try the demo heater', onPressed: onDemo),
          const SizedBox(height: 12),
          BigButton(
            label: 'Tell us about your heater',
            style: BigButtonStyle.secondary,
            onPressed: onTellUs,
          ),
        ],
      ),
    );
  }
}
