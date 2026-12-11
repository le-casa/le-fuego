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
  there. A plain release build lists only real heaters under "Found
  nearby". A debug build, or one made with
  `--dart-define=LEFUEGO_DEV=true`, also finds two simulated heaters, and
  each is labelled "Simulated heater" wherever it is shown (2026-12-09).
- **A reading is current or it is not shown:** while a real heater is not
  connected its screen shows dashes, not the last reading, and says the
  heater carries on as it was (2026-12-09).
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

## Bluetooth

- **Plugin:** `bluetooth_low_energy` (MIT), the one Le'Casa uses
  (2026-12-09). It supports Android 7 and later, with Android 12's own
  Bluetooth permissions, and iOS 13 and later. It brings a Linux package
  with two MPL-2.0 dependencies, which the GPL allows; see `NOTICE.md`.
- **One file names the plugin:** `lib/src/bluetooth/plugin_radio.dart`.
  It sits behind `BleRadio`, a small interface in plain Dart types, and
  holds calls only. Everything with a decision in it (the permission
  flow, the search, connecting) is in `RadioBluetooth` on top, tested
  with a fake radio. The rest of the app sees `BluetoothAccess`,
  `HeaterScanner`, and `HeaterConnector`, which hands out the library's
  `ByteTransport`. The third interface is new: connecting had no seam
  before.
- **Permission:** asked for on first run, by Allow Bluetooth, and never
  from a connection made in the background of the app. Refused, switched
  off and "no Bluetooth" are three different answers with their own
  words. When refused, the button under Add a heater opens the phone's
  settings, and the screen looks again when the app comes back.
- **Android:** `BLUETOOTH_SCAN`, declared `neverForLocation`, and
  `BLUETOOTH_CONNECT`. No location permission on Android 12 and later.
  Android 11 and earlier cannot scan without location, so the old
  Bluetooth and location permissions are declared for those versions
  only (`maxSdkVersion` 30).
- **Which devices are listed:** an advertisement is scored by the
  library and listed from a score of 50 of 100, which today means the
  heater's own service was advertised. A matching name alone scores 30
  and is not listed: the driver needs that service. The name shown is the
  advertised one.
- **Adding:** a found heater asks for its PIN, with a line saying the
  factory PIN is 0000. The app connects and signs in, and saves the
  heater only when the heater accepts the PIN. A refusal says so, clears
  the digits and saves nothing. The connection that checked the PIN is
  the one the heater's screen then uses.
- **When a heater is connected:** while its own screen is open, or a
  screen opened from it, and the app is in the foreground. The connection
  is let go when the app goes to the background and in the list of all
  heaters. The app switcher or a system sheet is not the background.
- **Reconnecting:** by itself, after 2, 4, 8, 16 and then every 30
  seconds, starting over once a link came up and at once when the app
  comes back to the foreground. A refused PIN is not tried again until it
  is changed or the app comes back to the foreground.
- **Before connecting the app listens for the heater.** iOS can only
  connect a device a scan has heard since the app started, and hearing it
  says it is in reach. A heater that another phone or the maker's app is
  connected to does not advertise, so it is "not found".

## Commands

A heater burns diesel in someone's home, so these are rules, not
defaults.

- **A command frame is sent only as the direct result of a gesture** by
  the person holding the phone: never on connecting, never on
  reconnecting, never from a timer, never to put a heater back as it was.
  What goes out without a gesture is what the library's session sends to
  open and hold the link: the PIN and the clock message.
- **No retries.** A command that failed or was not confirmed is not sent
  again. The screen says so in a few plain words and the person decides.
  A command the library turned down is "Not sent"; one that failed on the
  way is "Not confirmed", because it may have arrived.
- **The slider is the only stop, and it stops in every state where
  stopping means something** (2026-12-10). There is no separate stop key:
  the screen has one control for starting and stopping, and a second one
  that is always there breaks that. A Stop key beside the headline was
  tried on a real heater's screen (2026-12-09) and taken out again. A
  handle is engaged, and sliding it back sends one stop, while the heater
  starts, heats or runs its fan, in standby, while priming, and in a
  state the app cannot read. One slide sends one stop; it is never sent
  again and never sent by itself. Nothing can be stopped while the heater
  is off, after a fault, while it cools down (it is already stopping) or
  while it is not connected; out of reach, the heater's own controller is
  the way to stop it, and the screen says so.
- **Nothing is offered that the heater would turn down.** The arrows are
  grey unless the heater reports being in the mode their value belongs
  to, the value is known and the driver gives a range. So the fan level
  cannot be changed on an Hcalory heater, a target only in temperature
  mode and a level only in level mode. The control switch in Settings is
  locked the same way.
- **A packet that does not fit the link is not handed to the phone,**
  which might cut it short.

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
  in bold. After a command that did not go through, the sentence gives
  way to a few words about it for six seconds; nothing else changes.
- **Standby** has its own headline, not "Off": the thermostat is holding
  the heater and it can start again by itself (2026-12-09). The heater is
  still switched on, so the flame handle is engaged; see the slider
  (2026-12-10).
- **Faults on a heater whose codes are not established:** the headline is
  the code the heater sent, and the sentence opens "Fault code E03." and
  says what it may mean, as a lead that is not confirmed for this heater.
  A possible carbon monoxide alarm says to get fresh air all the same.
  Hcalory is such a heater: the library knows the codes E01 to E11 from
  another project, not what each means, and no fault has been captured.
- **Slider:** two handles in one track. The flame handle rests at the
  left and slides right to start heating; the fan handle rests at the
  right and slides left for air only. Sliding a handle back to its own
  end stops it. The track has no outline: over a wash it is the light
  surface, and on the plain background (off) it is a grey of its own, so
  it still stands apart in light mode.
- **Slider, state by state** (2026-12-10), the same for a real heater,
  the demo heater and a simulated one:
  - off: both handles at rest;
  - starting, igniting, heating: the flame handle engaged in the heating
    colour, "Stop heating";
  - fan only: the fan handle engaged, "Stop fan";
  - standby: the flame handle engaged in neutral colours (ink on the
    plain grey track, no amber), "Switch off". The heater is switched on
    and will start again by itself, so it must be possible to switch it
    off, and a second start must not be offered;
  - a state the app cannot read, and priming: the same neutral engaged
    handle. Neither heat nor fan is offered on top of a state the app
    does not understand;
  - cooling down, connecting, not connected: locked, both handles at
    rest;
  - fault: both handles at rest, the flame handle in the fault colour
    reading "Try again".
- **Numbers:** one dot grid, 8 px pitch with 7 px dots. Large digits are
  the 10 Pixel Bold patterns; small digits are three by five with strokes
  one dot wide.
- **Setpoint:** up and down dot triangles around the value, with a scale
  on the right edge that slides under a fixed marker and fades at both
  ends. A number fades with its tick but is left out near either end,
  so none is ever drawn half-faded or cut by the edge.
- **Run time:** hours and minutes, counted by the app. The first minute
  counts in seconds, as `42 s`, so the clock is seen to start
  (2026-12-09). A real heater found already running shows `--`: nobody
  saw it start. Out of reach for under a minute, it is still the same
  run; for longer, the count is not known until the next start.
- **Units:** the library gives and takes Celsius; the app's own setting
  decides what is shown. A step is one degree of the app's unit, unless
  the heater counts in the other unit and that step would round back to
  the number it already has: then it is one of the heater's own degrees,
  so an arrow always does something.
- **Fan only:** the setpoint is a fan level, 1 to 10, whatever the
  heating mode. Seen on an Hcalory heater (2026-12-08); other makes
  unchecked.
- **Not connected:** dashes for the reading and the setpoint, grey
  arrows, slider locked. The same while connecting. The
  sentence says why when the app knows: Bluetooth off or not allowed, the
  PIN refused, or the heater out of reach.
- **Cooling down:** the slider is locked and the arrows are grey until
  the heater has finished, as in the maker's app.
- **Colours:** a wash behind the whole screen per state (amber heating,
  blue cooling and fan, red fault), in light and dark.

## Open

- Error names and advice are draft wording, and the prototype uses one
  error table for every heater; tables differ by protocol family. The
  careful wording for Hcalory is a draft too.
- Whether the timer indicator icon stays, now that schedules are deferred.
- What "Tell us about your heater" does on the not-listed screen. For now
  it opens the new-issue page of the heater library in the browser,
  `https://github.com/le-casa/aio_cdh_dart/issues/new`. That target is a
  proposal: it needs a GitHub account, and a form or an email address may
  suit heater owners better.
- Nothing in the app has talked to a heater yet. `plugin_radio.dart` has
  never run against hardware, and the library's driver has not either.
  The first connection is the owner's to make.
- Whether the list of all heaters should connect to every real heater so
  each card shows a reading. For now a real heater's card says "Not
  connected" until it is opened: one connection at a time, and a heater
  takes only one phone.
- The words on the neutral engaged handle. It reads "Switch off" in
  standby, in an unknown state and while priming; "Stop heating" would be
  wrong where nothing is burning. A proposal.
- Priming is treated like an unknown state on the slider. No heater the
  app talks to reports it yet.
- What a heater does with a wrong PIN. The library reads a refusal from
  its reply, which has not been captured; a heater that just drops the
  link shows as "Not let in", and a saved heater in that state is tried
  again with the same PIN every 30 seconds while its screen is open.
- Whether the app should set the heater's own unit to match the app's.
  It does not: the buttons exist in the library's notes but have no
  command yet.
- The heating settings the library cannot change yet: high plateau mode,
  auto start and stop, the temperature offset, and service mode. Settings
  shows them as in the prototype, greyed out, with a line saying they are
  not in this version.
- Where a heater's PIN is kept. It is saved with the heater in the app's
  preferences, in plain text; a real heater's PIN may belong in the
  phone's keychain. Unchanged now that real heaters are saved.
- What "PIN: Change" means for the demo heater, which checks no PIN. For
  now the keypad opens and says any four digits will do.
- A scale number still hides when the cabin marker is within a degree of
  it; the two would touch otherwise.
- First-run screen has the name only; no logo or brand artwork yet.
