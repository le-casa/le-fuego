import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/version.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/screens/about_screen.dart';
import 'package:lefuego/src/screens/pin_screen.dart';
import 'package:lefuego/src/theme/system_bars.dart';
import 'package:lefuego/src/theme/tokens.dart';
import 'package:lefuego/src/ui/kit.dart';

import 'support/harness.dart';
import 'support/screens.dart';

/// A colour's relative luminance, as WCAG 2 defines it.
double luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// [top] as it looks over [under], when it is partly see-through.
Color over(Color top, Color under) => Color.alphaBlend(top, under);

/// The WCAG contrast ratio of [text] on [background].
double contrast(Color text, Color background) {
  final a = luminance(over(text, background));
  final b = luminance(background);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// The rules every new screen keeps, on each phone and in both themes.
void main() {
  setUpAll(loadAppFonts);

  for (final screen in screenCases) {
    for (final phone in [
      Phone.iPhone12Mini,
      Phone.pixel3,
      Phone.prototype,
      Phone.large,
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets('${screen.name} fits ${phone.name}, ${brightness.name}', (
          tester,
        ) async {
          await openScreen(
            tester,
            screen,
            phone: phone,
            brightness: brightness,
          );
          final reason = '${screen.name} on ${phone.name}';
          expect(tester.takeException(), isNull, reason: reason);
          expectNoTextCutOff(tester, reason);
          expectTouchTargets(tester, reason);

          // The screen is in the theme's colours, edge to edge.
          final t = LeFuegoTokens.of(brightness);
          final frame = find.byType(ScreenFrame).last;
          expect(tester.getSize(frame), phone.size, reason: reason);
          expect(
            tester
                .widget<ColoredBox>(
                  find
                      .descendant(of: frame, matching: find.byType(ColoredBox))
                      .first,
                )
                .color,
            t.base,
            reason: reason,
          );

          // Its header sits at the top of the safe area, 20 px in, and
          // nothing fixed reaches under the system bars.
          final header = find.descendant(
            of: frame,
            matching: find.byType(ScreenHeader),
          );
          if (header.evaluate().isNotEmpty) {
            expect(
              tester.getRect(header),
              Rect.fromLTWH(20, phone.top, phone.size.width - 40, 44),
              reason: reason,
            );
          }
          final buttons = find.descendant(
            of: frame,
            matching: find.byType(BigButton),
          );
          for (final button in buttons.evaluate()) {
            final box = tester.getRect(find.byWidget(button.widget));
            expect(
              box.bottom,
              lessThanOrEqualTo(phone.size.height - phone.bottom),
              reason: reason,
            );
          }
        });
      }
    }
  }

  testWidgets('at 390 x 844 the PIN screen sits where the prototype puts it', (
    tester,
  ) async {
    await openScreen(tester, screenCases.firstWhere((s) => s.name == 'pin'));
    final screen = find.byType(PinScreen);
    Rect cell(int i) => tester.getRect(find.byKey(ValueKey('pin-cell-$i')));
    // Four 64 x 88 cells, 12 px apart, centred under the status block.
    expect(cell(0), const Rect.fromLTWH(49, 54 + 44 + 12 + 109 + 12, 64, 88));
    expect(cell(3).right, 390 - 49);
    // The button at the bottom of the safe area, the keypad 12 px above it
    // in rows of 60 px, 8 px apart.
    final button = tester.getRect(
      find.descendant(of: screen, matching: find.byType(BigButton)),
    );
    expect(button, const Rect.fromLTWH(20, 844 - 34 - 64, 350, 64));
    final zero = tester.getRect(find.bySemanticsLabel('0'));
    expect(zero.bottom, button.top - 12);
    expect(zero.height, 60);
    final one = tester.getRect(find.bySemanticsLabel('1'));
    expect(one.top, zero.top - 3 * 68);
    expect(one.left, 20);
  });

  test('text keeps a contrast of at least 4.5 to 1 in both themes', () {
    for (final t in [LeFuegoTokens.light, LeFuegoTokens.dark]) {
      final card = over(t.surface, t.base);
      final pairs = <String, (Color, Color)>{
        'ink on the background': (t.ink, t.base),
        'muted on the background': (t.muted, t.base),
        'ink on a card': (t.ink, card),
        'muted on a card': (t.muted, card),
        'a filled button': (t.base, t.ink),
        'forget this heater': (t.fault, t.base),
        'the forget button': (t.onAccent, t.fault),
        'a slider label on the plain track': (t.ink, over(t.track, t.base)),
        'heating, on its card': (t.heat, t.heatBg),
        'cooling, on its card': (t.cool, t.coolBg),
        'a fault, on its card': (t.fault, t.faultBg),
        for (final look in HeaterLook.values) ...{
          'ink on the ${look.name} wash': (t.ink, look.background(t)),
          'muted on the ${look.name} wash': (t.muted, look.background(t)),
        },
      };
      for (final MapEntry(key: what, value: (text, background))
          in pairs.entries) {
        expect(
          contrast(text, background),
          greaterThanOrEqualTo(4.5),
          reason: '$what, ${t.brightness.name}',
        );
      }
    }
  });

  group('system bars', () {
    test('icons and buttons are dark on light and light on dark', () {
      final light = systemBarStyle(
        LeFuegoTokens.light,
        LeFuegoTokens.light.base,
      );
      expect(light.statusBarIconBrightness, Brightness.dark);
      expect(light.systemNavigationBarIconBrightness, Brightness.dark);
      expect(light.systemNavigationBarColor, LeFuegoTokens.light.base);
      expect(light.systemNavigationBarContrastEnforced, isFalse);

      final dark = systemBarStyle(
        LeFuegoTokens.dark,
        LeFuegoTokens.dark.heatBg,
      );
      expect(dark.statusBarIconBrightness, Brightness.light);
      expect(dark.systemNavigationBarIconBrightness, Brightness.light);
      expect(dark.systemNavigationBarColor, LeFuegoTokens.dark.heatBg);
      // The buttons stand out from what is behind them.
      for (final style in [light, dark]) {
        final buttons =
            style.systemNavigationBarIconBrightness == Brightness.dark
            ? const Color(0xFF000000)
            : const Color(0xFFFFFFFF);
        expect(
          contrast(buttons, style.systemNavigationBarColor!),
          greaterThan(7),
        );
      }
    });

    for (final screen in screenCases) {
      testWidgets('${screen.name} sets them for its theme', (tester) async {
        for (final brightness in Brightness.values) {
          await openScreen(tester, screen, brightness: brightness);
          final t = LeFuegoTokens.of(brightness);
          final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find
                .descendant(
                  of: find.byType(ScreenFrame).last,
                  matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
                )
                .first,
          );
          expect(region.value, systemBarStyle(t, t.base));
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('an appearance set by hand also sets the bars', (tester) async {
      // The phone is light, the app is set to dark.
      final model = await openScreen(
        tester,
        screenCases.firstWhere((s) => s.name == 'settings'),
      );
      await tester.tap(find.text('Dark'));
      await settle(tester);
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find
            .descendant(
              of: find.byType(ScreenFrame).last,
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            )
            .first,
      );
      expect(region.value.systemNavigationBarIconBrightness, Brightness.light);
      expect(region.value.systemNavigationBarColor, LeFuegoTokens.dark.base);
      expect(model.appearance.name, 'dark');
    });
  });

  test('the About screen shows the version in pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':').last.trim().split('+').first, appVersion);
  });

  test('everything credited on the About screen is in NOTICE.md', () {
    final notice = File('NOTICE.md').readAsStringSync();
    final about = AboutScreen.notices.map((n) => '${n.$1} ${n.$2}').join(' ');
    for (final name in [
      '10 Pixel',
      'MagicType',
      'League Spartan',
      'Space Mono',
      'Lucide',
      'aio_cdh_dart',
      'bluetooth_low_energy',
      'Flutter',
      'shared_preferences',
      'url_launcher',
    ]) {
      expect(notice, contains(name), reason: '$name in NOTICE.md');
      expect(about, contains(name), reason: '$name on the About screen');
    }
  });
}
