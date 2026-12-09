# Le'Fuego

A phone app for diesel air heaters, over Bluetooth. One app for the many
heater brands that each ship their own.

Le'Fuego is the first breakout app of the Le'Casa family: a place to get
one category of device right before what is learned flows back into
Le'Casa, the Bluetooth-first home dashboard. It has its own design
language; the ideas carry over to Le'Casa's cards.

The protocol work lives in a separate library, `aio_cdh_dart`, which
both apps use.

## Status

The heater screen runs, on a simulated heater. There is no Bluetooth yet:
the app starts straight on a demo heater from the `aio_cdh_dart` library,
which goes through starting, heating, cooling down and fan only in a few
seconds each. To run it:

```
flutter pub get
flutter run
```

What the screen does today:

- shows the state, the cabin temperature, the setpoint with its scale and
  the four readings, in light and dark, following the system setting;
- starts and stops heating and fan only with the two-handle slider;
- changes the target temperature, the heating level or the fan level
  with the arrows.

What it does not do yet: the plus and the gear lead nowhere, the four
indicator icons are always off, and there is no settings screen, so the
units stay on Celsius.

Two developer gestures: a long press on the headline puts the demo heater
into a fault (each press shows the next of a few sample faults), and a
long press on the cabin temperature switches between Celsius and
Fahrenheit. They exist in a debug build, and in any build made with the
developer flag, so a release-mode test build on a phone can have them:

```
flutter build ios --release --dart-define=LEFUEGO_DEV=true
```

A plain release build has neither.

`flutter test` runs the tests. To draw the screen in every state at the
two test phones' sizes, into a folder of pictures:

```
LEFUEGO_SHOTS_DIR=/some/folder flutter test test/screenshots_test.dart
```

What else exists:

- `design/prototype/`: the source of the interactive screen prototypes;
- `docs/decisions.md`: what has been decided about the product and the
  interface, and what is still open;
- `assets/fonts/`: the fonts and their licences;
- `NOTICE.md`: third-party credits.

## Licence

GPL-3.0-or-later with the App Store exception in `LICENSE-EXCEPTION`, the
same terms as Le'Casa. Third-party work is listed in `NOTICE.md`.
Contributions are accepted under the same terms, see `CONTRIBUTING.md`.

## The screens

- **Heater:** status headline and sentence, cabin temperature in large
  dot-matrix digits, a setpoint with up and down arrows beside a sliding
  scale, four readings, and a two-handle slider at the bottom (flame
  right for heat, fan left for air only).
- **First run:** one request for Bluetooth, then straight to adding a
  heater.
- **Add a heater:** nearby heaters, a demo heater, and help when a heater
  is not listed. Then the heater's PIN.
- **All heaters:** only once two or more heaters are saved.
- **Settings** and **About**.

Light and dark, Celsius and Fahrenheit.

## The prototype files

`design/prototype/` holds one `.dc.html` file per screen plus
`canvas.json`, exported from the design canvas they were built on. They
need that canvas's runtime to render, so read them as a specification:
layout sizes, colours, copy and state logic are all in `Main.dc.html` and
its sibling screens. The dark copies and state copies are small wrappers
around those.
