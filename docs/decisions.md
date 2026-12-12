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
  The two take the two ways in, so both can be tried with no hardware
  (2026-12-10): the first takes the usual PIN and is added after a moment
  of "Connecting"; the second turns it down, so the PIN screen follows,
  where any four digits will do.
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
- **The PIN to try first** (2026-12-10) is a fact about the protocol
  family, so it comes from the library (`HcalorySession.defaultPin`,
  `0000`), not from the app. The library says how far it goes: it is the
  PIN the one captured heater takes, not a promise about every heater.
- **Adding** (2026-12-10): a tap on a found heater connects with the PIN
  to try first straight away, on a plain "Connecting" screen with nothing
  on it but Back, and the heater is saved when it takes that PIN. The PIN
  screen comes only when the heater does not take it, or when the library
  has no PIN to try for the family; it then says that the usual PIN was
  not taken. Anything else that goes wrong (out of reach, Bluetooth off)
  is said on the "Connecting" screen with a "Try again" button, and no
  PIN is asked for. Nothing is saved until the heater has accepted a PIN,
  and the connection that checked it is the one the heater's screen then
  uses. Before this the PIN was always asked for, with a line saying the
  factory PIN is 0000 (2026-12-09).
- **A PIN that is not taken is tried three times, then no more**
  (2026-12-10): once, and twice more, 4 seconds apart, staying
  "Connecting" in between. Four seconds gives the heater time to be
  heard again after the link is let go, and three tries are over in about
  ten seconds when the heater answers. After the third the app
  stops, says why and asks for the PIN: on a heater's own screen the PIN
  screen comes up by itself, once; in the list the card says "PIN needed"
  and leads to the PIN screen. Nothing more is tried until a PIN is typed
  or changed in Settings: not after 30 seconds, not when the app comes
  back to the foreground. Leaving the PIN screen does not bring it
  straight back; the heater's screen then says why, and points to
  Settings. A PIN the owner types gets one try, since the owner is there
  to decide, and is kept only when the heater takes it.
- **What counts as "not taken"** (2026-12-10). The library can tell three
  things apart. The heater answered the PIN with "accepted": seen in
  captures, and whatever goes wrong after that is a lost link, not the
  PIN. The heater answered with something else: a refusal, known from a
  credited source only, never captured. Or the link ended, or stayed
  silent, before either answer and before any reading: this could be a
  wrong PIN the heater ignores or a heater at the edge of reach, and
  nothing tells which. The app takes the careful reading and counts that
  third case as a PIN that was not taken, so a heater is never worked on
  with PINs; the PIN screen then says it may be the PIN or the distance.
  A heater that is simply not heard, or cannot be connected, never counts
  and is looked for with the usual waits.
- **Connections belong to the app, not to a screen** (2026-12-10). Every
  saved real heater is connected, or being looked for, while the app is
  in the foreground, whichever screen is on show. So the list of all
  heaters is live, a real heater's card like a simulated one's, and
  going from a heater's screen to the list and back keeps the same link.
  All links are let go when the app goes to the background and opened
  again when it comes back. The app switcher or a system sheet is not the
  background. Before this a heater was connected only while its own
  screen was open (2026-12-09).
- **How many at once** (2026-12-10): four. The plugin keeps each device
  apart and sets no limit of its own. The phones do: Android has long
  allowed seven Bluetooth LE connections in all, across every app and the
  phone's own accessories, newer versions at least eight, and the
  Bluetooth chip may allow fewer; iOS publishes no number and says to
  expect a refused connection. Four leaves room for the rest. With more
  than four real heaters saved, the heater whose screen is open comes
  first and then the others in the order they were saved; a card past the
  fourth says "Open to connect", and opening it connects it in place of
  the last of the others. If the phone refuses a connection all the same,
  the card says "Can’t connect" and the app tries again with the usual
  waits. Connections are opened one at a time with the scan stopped, and
  the time the phone spends connecting one heater is not counted against
  another it is still listening for.
- **Reconnecting:** by itself, after 2, 4, 8, 16 and then every 30
  seconds, starting over once a link came up and at once when the app
  comes back to the foreground. That is for a link that is lost or a
  heater that is not found; a PIN that is not taken has its own rule
  above.
- **A heater's card when it is not connected** (2026-12-10) keeps the
  heater's name, shows no reading, and says why in a few words:
  "Connecting", "Out of reach", "Connection lost", "Can’t connect",
  "Bluetooth is off", "Bluetooth not allowed", "PIN needed".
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
- **One slide is one command, and the slide itself has to cross the
  line** (2026-12-11). After a slide the heater has not answered yet, so
  the handle springs back, and for a quarter of a second it is still on
  the far side of the line. A finger that came down on it there and
  lifted, a bounce on the glass for one, used to count as a second slide
  for a stop and for a fan start. Now a handle only acts when the touch
  that lets it go also carried it across. This was found while checking
  a snoop log of 2026-12-11 that has the on button written three times
  within two seconds from the fault screen, 1.1 and 0.9 seconds apart.
  Nothing in the app sends a start twice for one slide: no rebuild, no
  status frame arriving, no retry in the session, and the handle
  springing back does not fire. So those three writes were three slides,
  as far as the code shows.
- **Nothing is offered that the heater would turn down.** The arrows and
  the scale are inert unless the heater reports being in the mode their
  value belongs to, the value is known and the driver gives a range. So
  the fan level cannot be changed on an Hcalory heater, a target only in
  temperature mode and a level only in level mode. The control switch in
  Settings is locked the same way.
- **A setpoint is sent as a value, once per finished gesture**
  (2026-12-10). The heater's target and level commands carry the value
  itself, not a step, so the app does not wait for one step to be
  confirmed before the next. The arrows and the scale change the number
  on the screen at once; one command goes out with the final value: 0.6
  seconds after the last tap or the last repeat of a held arrow, or when
  the finger lifts from the scale. The 0.6 seconds are longer than the
  gap between two unhurried taps, so a run of taps is one command, and
  short enough that the heater answers within about a second. The rules
  above stand: the command is sent only because of a gesture, never again
  by itself, and not at all if the setpoint can no longer be changed by
  the time it would go out (link lost, heater cooling down or in another
  mode). A touch that changes nothing sends nothing.
- **Until the heater reports the new value it is "not confirmed"**
  (2026-12-10): shown in place of the heater's own, in the quieter
  colour, with the word "Setting" under it. A status frame that still
  carries the old value changes nothing. If the heater has not reported
  the value 5 seconds after the command went out, the screen goes back
  to the heater's value and says "Not confirmed". Five seconds because
  the library's notes have a target answered in 0.1 to 0.2 seconds and a
  level in 0.3 to 0.5, with a status frame every 1 to 2 seconds and now
  and then one missed, leaving 4 seconds between two.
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
  No heater this version knows is such a heater; the wording stays for a
  family whose codes are known and their meanings are not.
- **Hcalory's faults are established** (2026-12-11): the library's
  meanings are the maker's own table from its manual, and E08 has been
  seen on a heater, whose controller showed E08 while it sent code 8, a
  flame-out. So a real E08 is "Error 08" and "Flame went out." Codes 1
  and 2 are a supply voltage out of range, either way.
- **A fault with no code** is "Error" with no number, and says the heater
  gave no code, however well the heater's codes are known: there is
  nothing to name and nothing to look up.
- **In a fault a real heater reports no mode, level or target.** The set
  value is then two dashes, the arrows are grey, and nothing the heater
  was set to before stays on the screen.
- **No setpoint known, no marker on the scale** (2026-12-11). The scale
  then rests at its middle, and a marker there would point at a number
  nobody set. This holds in a fault and wherever else the setpoint is
  not known: off with no target, an unknown state, not connected.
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
    reading "Try again"; locked like cooling down while the heater would
    ignore a start, see "After a fault" below.
- **After a fault the heater ignores a start for a while, and the screen
  counts that time down** (2026-12-11). The owner's Hcalory heater did
  not take the on button 24, 30 and 70 seconds after a fault began and
  took it after 135 and 151 seconds; nothing the heater reports says when
  the wait is over. The library gives the time for a family as
  `restartHoldOff`, 135 seconds for Hcalory, which is the earliest a
  start is known to have been taken and may be up to a minute more than
  the heater needs. What the app does with it:
  - It notes when it sees a heater go into a fault: a reading that is not
    a fault, then one that is, over a link that was up for both. The time
    is kept with the saved heater, not with a screen.
  - Until the time is up the slider is locked, as it is while the heater
    cools down after a stop: both handles grey, the track reading "Heat"
    and "Fan", no "Try again". The headline stays "Error NN" and the
    sentence keeps the error's name in bold; the advice after it gives
    way to `Cooling down. Try again in 1:45.`, which counts down each
    second. A screen reader hears it in minutes, so the zone is not read
    out again every second.
  - At zero the slider unlocks and offers "Try again", and the advice
    comes back. Nothing is sent when the count ends: a start goes out
    only when the slider is slid.
  - A carbon monoxide alarm keeps its advice, to get into fresh air, on
    the screen through the wait; the slider is locked all the same.
  - Through a loss of the link the time is kept: a heater that is still
    in a fault when it is back, before the time is up, is in the same
    fault, since a start takes minutes before it can end in another. Back
    after the time is up, or in a fault that began while it was out of
    sight, the start of the fault is not known.
  - When the start of the fault is not known (the app found the heater
    already in one) nothing is locked and "Try again" is offered as
    before. If the heater is still in the fault six seconds after a start
    was sent, the sentence gives way for six seconds to `The heater did
    not start. After a fault it will not start for about two minutes.`
    The start is not sent again. Six seconds because a heater that took
    the button showed it within 1.2 to 2.5 seconds, and once only after
    4.3. When the app did see the fault begin and the time was up, it
    says `The heater did not start. Check what its own controller shows
    before trying again.` instead, since the wait is then not the reason.
  - A family with no known time, and the demo heater, behave as before:
    "Try again" at once, and nothing said about a start the heater
    ignores.
  - A simulated heater has a time of 30 seconds, so the countdown and the
    unlock can be seen with no heater: a long press on the headline puts
    it in a fault.
- **Numbers:** one dot grid, 8 px pitch with 7 px dots. Large digits are
  the 10 Pixel Bold patterns; small digits are three by five with strokes
  one dot wide.
- **Setpoint:** up and down dot triangles around the value, with a scale
  on the right edge that slides under a fixed marker and fades at both
  ends. A number fades with its tick but is left out near either end,
  so none is ever drawn half-faded or cut by the edge.
- **Arrows** (2026-12-10): a tap is one step, at the moment the finger
  comes down. Held, an arrow repeats: after 0.45 seconds, slowly for
  eight steps (0.16 seconds apart) and then one every 0.07 seconds, which
  crosses the whole range in a few seconds.
- **Dragging the scale** (2026-12-10): the scale can be dragged up and
  down, and the tape moves with the finger, so dragging down brings
  higher values to the marker. The number snaps to whole units of what
  the screen shows (a degree Fahrenheit when the screen is in
  Fahrenheit, a level in level control) and stops at the ends of the
  range the heater's capabilities give, which is narrower than the tape
  that is drawn. The touch area is 56 px wide over the whole height of
  the zone, from the arrows' edge to 8 px from the edge of the screen;
  the cabin zone runs 12 px on into the screen's margin for it, and
  nothing that is drawn moved. Only a vertical drag is taken. Nothing
  else on the screen scrolls or takes a vertical drag. iOS has no system
  gesture on the right edge; Android's back swipe from the right edge is
  a sideways swipe, which the scale does not take, and if the system
  takes a touch away part-way, the number goes back and nothing is sent.
  A screen reader gets the scale as one adjustable value with increase
  and decrease, which work like the arrows.
- **Pending without movement:** the word "Setting" appears in a 16 px
  slot under the value that was already there as a spacer.
- **Run time:** hours and minutes, counted by the app. The first minute
  counts in seconds, as `42 s`, so the clock is seen to start
  (2026-12-09). A real heater found already running shows `--`: nobody
  saw it start. Out of reach for under a minute, it is still the same
  run; for longer, the count is not known until the next start.
- **Units:** the library gives and takes Celsius; the app's own setting
  decides what is shown. A step is one degree of the app's unit, unless
  the heater counts in the other unit and that step would round back to
  the number it already has: then it is one of the heater's own degrees,
  so an arrow always does something. A value chosen between two of the
  heater's own degrees is confirmed by the nearest one, and the screen
  then shows what the heater has (2026-12-10).
- **Fan only:** the setpoint is a fan level, 1 to 10, whatever the
  heating mode. Seen on an Hcalory heater (2026-12-08); other makes
  unchecked.
- **Not connected:** dashes for the reading and the setpoint, grey
  arrows, an inert scale, slider locked. The same while connecting. The
  sentence says why when the app knows: Bluetooth off or not allowed, the
  PIN refused or not answered, or the heater out of reach.
- **Cooling down:** the slider is locked and the arrows are grey until
  the heater has finished, as in the maker's app. The same while a heater
  in a fault would ignore a start.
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
- The owner has used the app on one real Hcalory heater (2026-12-10).
  What came after that is tested with fakes only and has not met a
  heater: trying the usual PIN first, the limit on PIN tries, several
  connections at once, and a setpoint sent as one value after a run of
  taps or a drag.
- Holding a connection to every saved heater keeps the maker's app and
  any other phone out of all of them while Le'Fuego is in front: a
  heater takes only one phone. Whether that is what an owner of several
  heaters wants is not known.
- The limit of four connections at once is a guess at what leaves a
  phone room. It has not been tried on either test phone with more than
  one heater.
- A heater that is switched off or out of reach shows "Connecting" on
  its card for ten seconds of each try and "Out of reach" in between.
  Whether the card should settle on one of the two.
- The sign-in tries are counted from when the app starts. A heater with
  a wrong saved PIN is tried three times each time the app is started
  afresh.
- The word for a value on its way, "Setting", and the times of a held
  arrow, are proposals.
- The words on the neutral engaged handle. It reads "Switch off" in
  standby, in an unknown state and while priming; "Stop heating" would be
  wrong where nothing is burning. A proposal.
- Priming is treated like an unknown state on the slider. No heater the
  app talks to reports it yet.
- What a heater does with a wrong PIN. The library reads a refusal from
  its reply, which has not been captured. Until it is, a heater that
  drops the link or says nothing before its first reading counts as a
  PIN that was not taken; see Bluetooth above.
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
- The wait after a fault (2026-12-11) is tested with fakes only and has
  not met a heater. Its wording is a proposal: "Cooling down" is the
  owner's word for it, though the captures show the wait following the
  time and not the heater's temperature. The 135 seconds are the
  library's, from five presses on one heater; the real wait may be as
  short as 70 seconds, and then the slider stays locked longer than it
  need be.
- The time a fault began is kept only while the app runs. Started afresh
  with the heater in a fault, the app does not know how long the fault
  has lasted and offers "Try again" at once.
- A fan start sent in a fault is not watched. Whether a heater ignores
  it after a fault as it ignores a start is not known; the fan button has
  never been sent to a heater.
- First-run screen has the name only; no logo or brand artwork yet.
