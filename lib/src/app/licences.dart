import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the licences of what the app bundles outside of packages to
/// Flutter's licence registry, so "Full licence texts" on the About screen
/// shows them beside the packages' own: the three fonts (the SIL Open Font
/// License asks for its text to travel with the font files) and the flame
/// icon.
void registerLicences() {
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [
      ('10 Pixel', 'OFL-10Pixel.txt'),
      ('League Spartan', 'OFL-LeagueSpartan.txt'),
      ('Space Mono', 'OFL-SpaceMono.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/$file'));
    }
    yield const LicenseEntryWithLineBreaks(['Lucide (flame icon)'], _lucide);
  });
}

/// From the `LICENSE` file of lucide-icons/lucide at commit `ec567e5`, the
/// part that covers the flame icon. The same text is in `NOTICE.md`.
const String _lucide = '''
ISC License

Copyright (c) for portions of Lucide are held by Cole Bemis 2013-2023 as part of Feather (MIT). All other copyright (c) for Lucide are held by Lucide Contributors 2025.

Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted, provided that the above copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.''';
