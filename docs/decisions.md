# Decisions

What has been settled for Le'Fuego, and what has not. Dates are when the
decision was made.

## Product

- **Name:** Le'Fuego (2026-12-08). Part of the Le'Casa family; its own
  design language.
- **First run:** request Bluetooth, then go straight to Add a heater
  (2026-12-08). Shown only while no heater is saved; forgetting the last
  heater brings it back.
- **All heaters list:** not used until two or more heaters are saved.
  With one heater, the heater screen's header leads with a plus that
  opens Add a heater, where the back chevron would be (2026-12-08).
- **Demo heater:** required, so an app store reviewer can use the app
  with no hardware (2026-12-08). In the prototype it is reachable from
  first run and from Add a heater; that placement is a proposal. It is
  called "Demo heater", asks for no PIN and is saved once (2026-12-09).
- **No pretend hardware:** a screen never shows a heater that is not
  there. Until the app has Bluetooth, a plain release build lists nothing
  under "Found nearby" and says it cannot search yet. A debug build, or
  one made with `--dart-define=LEFUEGO_DEV=true`, finds two simulated
  heaters, and each is labelled "Simulated heater" wherever it is shown
  (2026-12-09).
- **Times in status sentences:** no minute counts. Start-up and cooldown
  times differ between heaters (one real heater took about 2 minutes to
  start and about 6 to cool), so the sentences say "a few minutes"
  (2026-12-09).
- **Appearance:** follows the phone, or light or dark by choice in
  Settings (2026-12-09).
- **Schedules:** none run from the phone. Timers stored in the heater may
  come later (2026-12-08).
- **Units:** Celsius and Fahrenheit. Altitude stays in metres for now.
- **Repositories:** the app and the heater library (`aio_cdh_dart`) are
  separate repositories in the `le-casa` organisation, both public
  (2026-12-08).
- **Licence:** GPL-3.0-or-later with the App Store exception, as Le'Casa
  uses (2026-12-08).
- **Test devices:** first versions run on an iPhone 12 mini and a Pixel 3;
  builds are made on a Mac (2026-12-08).

## Heater screen

- **No layout movement:** every zone has a fixed height. A fault or a
  long sentence never pushes anything down.
- **Order, top to bottom:** header, status headline and sentence, cabin
  temperature with the setpoint and scale, four readings, the slider.
- **Header:** heater name centred with the connection state under it; a
  plus or back chevron on the left; a gear on the right. The plus opens
  Add a heater, the chevron goes back to all heaters, the gear opens
  Settings.
- **Status:** a headline and a sentence of up to three lines. On a fault
  the headline is "Error NN" and the sentence opens with the error's name
  in bold.
- **Slider:** two handles in one track. The flame handle rests at the
  left and slides right to start heating; the fan handle rests at the
  right and slides left for air only. Sliding a handle back to its own
  end stops it. The track has no outline: over a wash it is the light
  surface, and on the plain background (off) it is a grey of its own, so
  it still stands apart in light mode.
- **Numbers:** one dot grid, 8 px pitch with 7 px dots. Large digits are
  the 10 Pixel Bold patterns; small digits are three by five with strokes
  one dot wide.
- **Setpoint:** up and down dot triangles around the value, with a scale
  on the right edge that slides under a fixed marker and fades at both
  ends. A number fades with its tick but is left out near either end,
  so none is ever drawn half-faded or cut by the edge.
- **Run time:** hours and minutes, counted by the app. The first minute
  counts in seconds, as `42 s`, so the clock is seen to start
  (2026-12-09).
- **Fan only:** the setpoint is a fan level, 1 to 10, whatever the
  heating mode. Seen on an Hcalory heater (2026-12-08); other makes
  unchecked.
- **Not connected:** dashes for the reading and the setpoint, grey
  arrows, slider locked.
- **Cooling down:** the slider is locked and the arrows are grey until
  the heater has finished, as in the maker's app.
- **Colours:** a wash behind the whole screen per state (amber heating,
  blue cooling and fan, red fault), in light and dark.

## Open

- Error names and advice are draft wording, and the prototype uses one
  error table for every heater; tables differ by protocol family.
- Whether the timer indicator icon stays, now that schedules are deferred.
- What "Tell us about your heater" does on the not-listed screen. For now
  it opens the new-issue page of the heater library in the browser,
  `https://github.com/le-casa/aio_cdh_dart/issues/new`. That target is a
  proposal: it needs a GitHub account, and a form or an email address may
  suit heater owners better.
- Which Bluetooth plugin the app uses. Le'Casa uses `bluetooth_low_energy`.
  Scanning and the permission request sit behind two interfaces
  (`lib/src/bluetooth/`) with stand-ins, ready for it.
- The heating settings the library cannot change yet: high plateau mode,
  auto start and stop, the temperature offset, and service mode. Settings
  shows them as in the prototype, greyed out, with a line saying they are
  not in this version.
- Where a heater's PIN is kept. It is saved with the heater in the app's
  preferences, in plain text; a real heater's PIN may belong in the
  phone's keychain.
- What "PIN: Change" means for the demo heater, which checks no PIN. For
  now the keypad opens and says any four digits will do.
- A scale number still hides when the cabin marker is within a degree of
  it; the two would touch otherwise.
- First-run screen has the name only; no logo or brand artwork yet.
