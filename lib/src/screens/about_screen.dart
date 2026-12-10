import 'package:flutter/material.dart';

import '../app/version.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';

/// About: the app's name, version and licence, and the open-source work it
/// is built on. The notices follow `NOTICE.md`.
class AboutScreen extends StatelessWidget {
  const AboutScreen({
    super.key,
    required this.onBack,
    required this.onSource,
    required this.onLicences,
  });

  final VoidCallback onBack;

  /// Opens the page with the app's source.
  final VoidCallback onSource;

  /// Shows the full licence texts.
  final VoidCallback onLicences;

  /// The notices, in the order of `NOTICE.md`. The 10 Pixel credit stays
  /// even where the font file is not used, because the large digits are
  /// drawn from its patterns.
  static const notices = [
    (
      '10 Pixel',
      "The Le'Fuego name is set in 10 Pixel Bold, and the large digits are "
          'drawn from its patterns. Designed by MagicType. © 2023 The 10 '
          'Pixel Project Authors. SIL Open Font License 1.1.',
    ),
    (
      'League Spartan',
      'Text font. © 2020 The League Spartan Project Authors. SIL Open Font '
          'License 1.1.',
    ),
    (
      'Space Mono',
      'Label font. © 2016 The Space Mono Project Authors. SIL Open Font '
          'License 1.1.',
    ),
    ('Lucide', 'Flame icon. © Lucide Contributors. ISC License.'),
    (
      'aio_cdh_dart',
      'Heater library, shared with Le’Casa. GPL-3.0-or-later with the App '
          'Store exception. Heater protocol sources are credited in the '
          'library.',
    ),
    (
      'bluetooth_low_energy',
      'Bluetooth plugin, as Le’Casa uses. © 2025 zeekr.dev. MIT License.',
    ),
    (
      'Flutter, shared_preferences and url_launcher',
      'App framework, saved settings and opening links. © The Flutter '
          'Authors. BSD 3-Clause License.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final body = LeFuegoText.spartan(size: 15, lineHeight: 20, color: t.muted);
    return ScreenFrame(
      padBottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader(
            title: 'About',
            onBack: onBack,
            backLabel: 'Back to settings',
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(bottom: bottom > 12 ? bottom : 12),
              children: [
                SizedBox(
                  height: 58,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      header: true,
                      child: Text(
                        "Le'Fuego",
                        key: const ValueKey('about-name'),
                        maxLines: 1,
                        softWrap: false,
                        style: LeFuegoText.pixel(size: 57.14, color: t.ink),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                const SectionLabel('Version $appVersion'),
                const SizedBox(height: 10),
                Text(
                  'An independent app. Not made or endorsed by any heater '
                  'manufacturer.',
                  style: LeFuegoText.spartan(
                    size: 17,
                    lineHeight: 21,
                    color: t.muted,
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Licence'),
                const SizedBox(height: 12),
                CardGroup(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Text(
                        "Le'Fuego is free software. You may share and change "
                        'it under the GNU General Public License, version 3 '
                        'or later, with an exception that allows app store '
                        'distribution. It comes with no warranty.',
                        style: body,
                      ),
                    ),
                    CardRow(
                      label: 'Source code',
                      chevron: true,
                      onTap: onSource,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const SectionLabel('Open-source notices'),
                const SizedBox(height: 12),
                CardGroup(
                  children: [
                    for (final (name, text) in notices)
                      Semantics(
                        container: true,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  name,
                                  style: LeFuegoText.spartan(
                                    size: 17,
                                    lineHeight: 22,
                                    color: t.ink,
                                    bold: true,
                                  ),
                                ),
                              ),
                              Text(text, style: body),
                            ],
                          ),
                        ),
                      ),
                    CardRow(
                      label: 'Full licence texts',
                      chevron: true,
                      onTap: onLicences,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Flutter's own page of licence texts: every package's, plus the fonts'
/// and the flame icon's, which `registerLicences` adds.
void showLicenceTexts(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => const LicensePage(
        applicationName: "Le'Fuego",
        applicationVersion: appVersion,
        applicationLegalese: 'GPL-3.0-or-later with the App Store exception.',
      ),
    ),
  );
}
