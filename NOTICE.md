# Third-party notices

| What | Where it came from | Licence |
| --- | --- | --- |
| 10 Pixel Bold (`assets/fonts/10Pixel-Bold.ttf`): the Le'Fuego name is set in it, and the large temperature digits are dot patterns derived from it (`lib/src/heater/dot_matrix.dart`) | Designed by MagicType (www.magictype.in). Copyright 2023 The 10 Pixel Project Authors, [magictype/10-pixel](https://github.com/magictype/10-pixel) | SIL Open Font License 1.1 (`assets/fonts/OFL-10Pixel.txt`) |
| League Spartan (`assets/fonts/LeagueSpartan-VariableFont_wght.ttf`): text. One variable file holding every weight; the app uses 500 and 700 | Copyright 2020 The League Spartan Project Authors ([theleagueof/league-spartan](https://github.com/theleagueof/league-spartan)). The file is `ofl/leaguespartan/LeagueSpartan[wght].ttf` from [google/fonts](https://github.com/google/fonts) at commit `1179807`, unchanged apart from its file name | SIL Open Font License 1.1 (`assets/fonts/OFL-LeagueSpartan.txt`) |
| Space Mono Regular and Bold (`assets/fonts/SpaceMono-Regular.ttf`, `assets/fonts/SpaceMono-Bold.ttf`): labels and readings | Copyright 2016 The Space Mono Project Authors ([googlefonts/spacemono](https://github.com/googlefonts/spacemono)). The files are from `ofl/spacemono` in [google/fonts](https://github.com/google/fonts) at commit `1179807`, unchanged | SIL Open Font License 1.1 (`assets/fonts/OFL-SpaceMono.txt`) |
| Flame icon on the heat handle (the path in `lib/src/heater/heater_icons.dart`) | The `flame` icon of [Lucide](https://lucide.dev), as it was in [lucide-icons/lucide](https://github.com/lucide-icons/lucide) until its redraw in September 2025 (`icons/flame.svg` at commit `ec567e5`) | ISC, the text below. Lucide's licence file sets apart the icons it took from Feather, which are under the MIT licence; `flame` is not one of them |
| `aio_cdh_dart`: the heater library, with the Hcalory driver and the simulated heater behind the demo | [le-casa/aio_cdh_dart](https://github.com/le-casa/aio_cdh_dart), copyright the aio_cdh_dart authors | GPL-3.0-or-later with the App Store exception, the app's own terms |
| `bluetooth_low_energy` and its platform packages (`_android`, `_darwin`, `_linux`, `_windows`, `_platform_interface`): the Bluetooth plugin, the one Le'Casa uses. Only `lib/src/bluetooth/plugin_radio.dart` imports it | Copyright 2025 zeekr.dev ([yanshouwang/bluetooth_low_energy](https://github.com/yanshouwang/bluetooth_low_energy)) | MIT |
| `logging`, which the plugin brings | Copyright 2013 the Dart project authors ([dart-lang/core](https://github.com/dart-lang/core)) | BSD 3-Clause |
| `bluez` and `dbus`, which the plugin's Linux package brings. Le'Fuego is built for iOS and Android, where that package is not registered and its code is not run | Canonical ([canonical/bluez.dart](https://github.com/canonical/bluez.dart), [canonical/dbus.dart](https://github.com/canonical/dbus.dart)) | MPL-2.0 |
| `xml` and `petitparser`, which `dbus` brings | Copyright 2006-2026 Lukas Renggli ([renggli/dart-xml](https://github.com/renggli/dart-xml), [petitparser/dart-petitparser](https://github.com/petitparser/dart-petitparser)) | MIT |
| Flutter: the app framework, and Dart packages it brings | Copyright The Flutter Authors ([flutter/flutter](https://github.com/flutter/flutter)) | BSD 3-Clause |
| `shared_preferences` and its platform packages: keeps the saved heaters and the two display settings | Copyright 2013 The Flutter Authors ([flutter/packages](https://github.com/flutter/packages)) | BSD 3-Clause |
| `url_launcher` and its platform packages: opens web pages in the browser | Copyright 2013 The Flutter Authors ([flutter/packages](https://github.com/flutter/packages)) | BSD 3-Clause |

The BSD 3-Clause, MIT and ISC licences are compatible with
GPL-3.0-or-later, and so is the MPL-2.0, whose section 3.3 allows its
files in a larger work under the GPL. The full text of every package's
licence is in the app, under About, "Full licence texts", together with
the three font licences and the Lucide licence below.

The heater library's test vectors (frames captured from a real heater)
are read by this app's tests from the library's own folder; they are not
copied here.

The 10 Pixel credit stays even where the font file itself is not used,
because the digit patterns come from it.

The other icons are the prototype's own paths
(`design/prototype/Main.dc.html`), drawn in code. The app uses no icon or
SVG package.

Heater protocol sources are credited in the `aio_cdh_dart` library.

## Lucide licence

From the `LICENSE` file of lucide-icons/lucide at commit `ec567e5`, the
part that covers the flame icon:

```
ISC License

Copyright (c) for portions of Lucide are held by Cole Bemis 2013-2023 as part of Feather (MIT). All other copyright (c) for Lucide are held by Lucide Contributors 2025.

Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
```
