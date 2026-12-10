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

Every screen of the app runs, on simulated heaters. There is no Bluetooth
yet: a heater is the demo heater from the `aio_cdh_dart` library, which
goes through starting, heating, cooling down and fan only in a few
seconds each. To run it:

```
flutter pub get
flutter run
```

What the app does today:

- first run explains the Bluetooth request and goes straight to Add a
  heater; the demo heater is one tap away and needs no hardware;
- the heater screen shows the state, the cabin temperature, the setpoint
  with its scale and the four readings, starts and stops heating and fan
  only with the two-handle slider, and changes the target temperature,
  the heating level or the fan level with the arrows;
- with two or more heaters saved, a list of them, each with its state;
- Settings changes the heater's name and PIN, Celsius or Fahrenheit, the
  appearance (the phone's, light or dark) and thermostat or level
  control, and forgets the heater;
- About has the version, the licence and the open-source notices;
- saved heaters and the two display settings are kept between runs.

What it does not do yet: talk to a real heater. Scanning and the
Bluetooth permission sit behind two interfaces in `lib/src/bluetooth/`
with stand-ins. In a plain release build the list of heaters found
nearby is empty and says so. The four indicator icons are always off, and
the heating settings the library cannot change yet (high plateau mode,
auto start and stop, the temperature offset, service mode) are shown
greyed out.

Developer extras exist in a debug build, and in any build made with the
developer flag, so a release-mode test build on a phone can have them:

```
flutter build ios --release --dart-define=LEFUEGO_DEV=true
```

- Add a heater finds two simulated heaters, labelled as simulated, so the
  flow with several heaters can be tried;
- a long press on the headline puts the heater into a fault (each press
  shows the next of a few sample faults);
- a long press on the cabin temperature switches between Celsius and
  Fahrenheit.

A plain release build has none of them.

`flutter test` runs the tests. To draw every screen at the two test
phones' sizes, in light and dark, into a folder of pictures:

```
LEFUEGO_SHOTS_DIR=/some/folder flutter test test/screenshots_test.dart
```

The pictures in `docs/screenshots/` come from the same test renderer, so
they have no status bar. To draw them again after a change:

```
LEFUEGO_DOCS_DIR=docs/screenshots flutter test test/screenshots_test.dart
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
