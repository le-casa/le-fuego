import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// The colours of the system's status bar and navigation bar for a screen
/// whose background is [background], drawn with the tokens [t].
///
/// The icons and the navigation buttons are dark on the light theme and
/// light on the dark theme, whatever the phone's own setting, so they keep
/// their contrast when the app's appearance is set by hand.
///
/// On Android up to 14 the navigation bar is filled with [background]. From
/// Android 15 the system draws no bar of its own and the app's background
/// shows through; the contrast scrim the system would add behind the
/// buttons is switched off, because the screen already paints a plain
/// background there and the buttons' brightness is set to suit it.
SystemUiOverlayStyle systemBarStyle(LeFuegoTokens t, Color background) {
  final dark = t.brightness == Brightness.dark;
  final icons = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: const Color(0x00000000),
    statusBarIconBrightness: icons,
    // iOS names the bar's own brightness, not its icons'.
    statusBarBrightness: t.brightness,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: background,
    systemNavigationBarDividerColor: background,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// Sets the system bars for the screen below it. Every screen has one.
class SystemBars extends StatelessWidget {
  const SystemBars({
    super.key,
    required this.tokens,
    required this.background,
    required this.child,
  });

  final LeFuegoTokens tokens;
  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarStyle(tokens, background),
      child: child,
    );
  }
}
