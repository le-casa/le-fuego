# Decisions

What has been settled for Le'Fuego, and what has not. Dates are when the
decision was made.

## Product

- **Name:** Le'Fuego (2026-12-08). Part of the Le'Casa family; its own
  design language.
- **First run:** request Bluetooth, then go straight to Add a heater
  (2026-12-08).
- **All heaters list:** not used until two or more heaters are saved.
  With one heater, the heater screen's header leads with a plus that
  opens Add a heater, where the back chevron would be (2026-12-08).
- **Demo heater:** required, so an app store reviewer can use the app
  with no hardware (2026-12-08). In the prototype it is reachable from
  first run and from Add a heater; that placement is a proposal.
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
  plus or back chevron on the left; a gear on the right.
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
  ends.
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
- What "Tell us about your heater" does on the not-listed screen.
- Which Bluetooth plugin the app uses. Le'Casa uses `bluetooth_low_energy`.
- First-run screen has the name only; no logo or brand artwork yet.
