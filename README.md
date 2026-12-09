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

Design stage. A placeholder Flutter project exists (iOS and Android): one
screen with the app's name, no heater features yet. To run it:

```
flutter pub get
flutter run
```

What else exists:

- `design/prototype/`: the source of the interactive screen prototypes;
- `docs/decisions.md`: what has been decided about the product and the
  interface, and what is still open;
- `assets/fonts/`: the 10 Pixel font and its licence;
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
