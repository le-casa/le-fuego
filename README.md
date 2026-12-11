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

The app finds, adds and controls a real Hcalory heater over Bluetooth, on
the Hcalory driver of the `aio_cdh_dart` library. **None of that has run
against a heater yet.** It is tested with fakes only: a fake phone radio,
and a fake heater that answers with the frames the library captured from
a real one. The first real connection is still to be made; see "Before
the first real heater" below.

Every build also has the demo heater, which needs no hardware: the
library's simulated heater, going through starting, heating, cooling down
and fan only in a few seconds each. To run the app:

```
flutter pub get
flutter run
```

What the app does today:

- first run explains the Bluetooth request, asks the phone, and goes
  straight to Add a heater; the demo heater is one tap away;
- Add a heater searches for heaters nearby and lists the ones the library
  recognises, by their advertised name. Adding one asks for its PIN,
  connects, and saves the heater only once the heater has accepted the
  PIN;
- the heater screen shows the state, the cabin temperature, the setpoint
  with its scale and the four readings, starts and stops heating and fan
  only with the two-handle slider, and changes the target temperature or
  the heating level with the arrows. The slider is the only stop: a
  handle is engaged, and slides back to stop, whenever the heater is
  running, in standby or in a state the app cannot read;
- while a real heater is out of reach its screen says "Not connected" and
  shows no reading, and the app reconnects by itself. The connection is
  let go when the app goes to the background;
- what a heater cannot be asked is greyed out, and a command that does
  not go through is said in a few plain words and never sent again by the
  app;
- with two or more heaters saved, a list of them;
- Settings changes the heater's name and PIN, Celsius or Fahrenheit, the
  appearance (the phone's, light or dark) and thermostat or level
  control, and forgets the heater;
- About has the version, the licence and the open-source notices;
- saved heaters and the two display settings are kept between runs.

What it does not do yet: any heater but Hcalory's own Bluetooth module
(service `0xBD39`); setting the fan level, which the library cannot do
yet; and the heating settings the library has no command for (high
plateau mode, auto start and stop, the temperature offset, service mode),
which Settings shows greyed out. The four indicator icons are always off.

## Bluetooth, and where it lives

`lib/src/bluetooth/` holds all of it:

- `bluetooth_access.dart`, `heater_scanner.dart` and
  `heater_connector.dart`: the three interfaces the rest of the app sees.
  A connection is the library's `ByteTransport`;
- `radio.dart`: the phone's radio as a small interface in plain Dart
  types;
- `plugin_radio.dart`: that interface on the `bluetooth_low_energy`
  plugin. The only file that names a plugin type, so the plugin can be
  swapped by writing another. It cannot be run in a test, so it holds
  calls and no decisions;
- `radio_bluetooth.dart`: the permission flow, the search and connecting,
  on the radio interface;
- `real_heater_session.dart`: one heater's session across connections,
  with the reconnecting;
- `heater_driver.dart`: what the app needs to know about a protocol
  family, all of it taken from the library.

The rules for what is ever sent to a heater are in `docs/decisions.md`
under "Commands".

## Before the first real heater

Everything below the three interfaces has only ever met fakes. On a real
heater, read before commanding:

1. Add a heater: is the heater listed, under the name its controller
   shows? Nothing is connected or sent by looking.
2. Add it with its PIN. The app sends the PIN and then a clock message
   every three seconds, and nothing else.
3. With the heater off, compare what the screen shows with the heater's
   own controller: state, cabin temperature, supply voltage, altitude.
4. Change something on the heater's own controller and watch the screen
   follow.
5. Only then a command from the app, with a hand on the heater's own
   controller: Stop first, which the library built from a captured frame.
   The app offers a stop only while there is something to stop, so start
   the heater from its own controller and slide the engaged handle back.
   Starting heating and fan only use buttons the library knows from other
   projects and has not confirmed on hardware.

Developer extras exist in a debug build, and in any build made with the
developer flag, so a release-mode test build on a phone can have them:

```
flutter build ios --release --dart-define=LEFUEGO_DEV=true
```

- Add a heater also finds two simulated heaters, labelled as simulated,
  so the flow with several heaters can be tried with no hardware;
- a long press on the headline puts a simulated heater into a fault (each
  press shows the next of a few sample faults); it does nothing to a real
  one;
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
  is not listed. Then the heater's PIN, checked with the heater.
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
