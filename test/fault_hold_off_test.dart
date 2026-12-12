import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/app_model.dart';
import 'package:lefuego/src/app/saved_heater.dart';
import 'package:lefuego/src/heater/fault_clock.dart';
import 'package:lefuego/src/heater/heater_screen.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/slide_control.dart';

import 'support/bluetooth.dart';
import 'support/harness.dart';

Finder semantics(String label) => find.bySemanticsLabel(label);

SlideControl slider(WidgetTester tester) =>
    tester.widget<SlideControl>(find.byType(SlideControl));

Rect rectOf(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

const zones = ['zone-header', 'zone-status', 'zone-cabin', 'zone-readings'];

/// What an Hcalory heater can be asked to do, as its driver says. The
/// library gives it a restart hold-off of 135 seconds.
const HeaterCapabilities hcaloryCan = HcalorySession.heaterCapabilities;
const Duration holdOff = Duration(seconds: 135);

// The frames of 2026-12-11 that the library keeps, read by its driver:
// heating, the single shut-down frame that came before the fault, the first
// frame of that fault, and the first frame after a later fault cleared.
HeaterState heating() => hcaloryReading(statusHex(heating25C));
HeaterState stopping() => hcaloryReading(statusHex(stopBeforeFaultE08));
HeaterState fault() => hcaloryReading(statusHex(faultE08AsItBegan));
HeaterState starting() => hcaloryReading(statusHex(startAfterFault));

const flameOutAdvice =
    'Flame went out. The heater stopped. Check there is fuel in the tank, '
    'then try again.';

/// A stand-in session with a real heater's capabilities. It records what
/// it is sent and does not act on it, like a heater that ignores a start.
StubSession realStub(HeaterState state) => StubSession(
  state,
  capabilities: hcaloryCan,
  description: const HeaterDescription(
    family: 'hcalory',
    displayName: 'Heater0000',
  ),
);

/// After a fault begins a heater ignores a start for a while, and nothing
/// it reports says for how long. The library gives the time; the app counts
/// it from the moment it saw the fault begin, locks the slider until it is
/// up, and sends nothing by itself.
void main() {
  setUpAll(loadAppFonts);

  late DateTime now;
  DateTime clock() => now;
  setUp(() => now = DateTime(2026, 12, 11, 17, 9, 38));

  /// Lets [time] pass on the app's clock and the test's, a second at a
  /// time, as it passes on a phone.
  Future<void> wait(WidgetTester tester, Duration time) async {
    var left = time;
    while (left > Duration.zero) {
      final step = left < const Duration(seconds: 1)
          ? left
          : const Duration(seconds: 1);
      now = now.add(step);
      await tester.pump(step);
      left -= step;
    }
  }

  /// The screen of a heater that is heating and then goes into the fault,
  /// through the one shut-down frame the capture has.
  Future<StubSession> seeFaultBegin(
    WidgetTester tester, {
    Phone phone = Phone.prototype,
  }) async {
    final session = realStub(heating());
    await pumpHeaterScreen(
      tester,
      session,
      now: clock,
      phone: phone,
      source: HeaterSource.real,
    );
    session.emit(stopping());
    await wait(tester, const Duration(seconds: 1));
    session.emit(fault());
    await tester.pump();
    return session;
  }

  group('the clock that notes when a fault began', () {
    test('counts from a fault it sees begin', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      expect(faults.elapsed, isNull);
      expect(faults.holdOffLeft, isNull);
      faults.update(RunPhase.fault);
      expect(faults.elapsed, Duration.zero);
      expect(faults.holdOffLeft, holdOff);
      now = now.add(const Duration(seconds: 30));
      expect(faults.elapsed, const Duration(seconds: 30));
      expect(faults.holdOffLeft, const Duration(seconds: 105));
    });

    test('goes on counting through more fault readings', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      now = now.add(const Duration(seconds: 30));
      faults.update(RunPhase.fault);
      expect(faults.elapsed, const Duration(seconds: 30));
    });

    test('has nothing left once the hold-off is up, and none at the very '
        'moment', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      now = now.add(holdOff - const Duration(milliseconds: 1));
      expect(faults.holdOffLeft, const Duration(milliseconds: 1));
      now = now.add(const Duration(milliseconds: 1));
      expect(faults.holdOffLeft, isNull);
      expect(faults.elapsed, holdOff);
    });

    test('forgets the fault when the heater leaves it', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      faults.update(RunPhase.selfTest);
      expect(faults.elapsed, isNull);
      // The next fault is a new one.
      now = now.add(const Duration(minutes: 5));
      faults.update(RunPhase.fault);
      expect(faults.elapsed, Duration.zero);
    });

    test('a heater first seen in a fault: when it began is not known', () {
      final faults = FaultClock(RunPhase.fault, holdOff: holdOff, now: clock);
      expect(faults.elapsed, isNull);
      faults.update(RunPhase.fault);
      expect(faults.elapsed, isNull);
      expect(faults.holdOffLeft, isNull);
    });

    test('a real heater, not connected at first and then found in a fault: '
        'not known', () {
      final faults = FaultClock(
        RunPhase.unknown,
        holdOff: holdOff,
        now: clock,
        inSight: false,
      );
      // The reading arrives, then the word that the link is up.
      faults.update(RunPhase.fault);
      faults.linked(RunPhase.fault);
      expect(faults.elapsed, isNull);
      // From here on it is watched.
      faults.update(RunPhase.selfTest);
      faults.update(RunPhase.fault);
      expect(faults.elapsed, Duration.zero);
    });

    test('out of sight and back inside the hold-off: the same fault', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      now = now.add(const Duration(seconds: 20));
      faults.lost();
      now = now.add(const Duration(seconds: 40));
      faults.linked(RunPhase.fault);
      expect(faults.elapsed, const Duration(seconds: 60));
      expect(faults.holdOffLeft, const Duration(seconds: 75));
    });

    test('out of sight and back after the hold-off ran out: it may be '
        'another fault, so its start is not known', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      faults.lost();
      now = now.add(holdOff);
      faults.linked(RunPhase.fault);
      expect(faults.elapsed, isNull);
    });

    test('a fault that began while out of sight is not counted, whichever '
        'comes first, the reading or the link', () {
      for (final readingFirst in [true, false]) {
        final faults = FaultClock(
          RunPhase.running,
          holdOff: holdOff,
          now: clock,
        );
        faults.lost();
        now = now.add(const Duration(seconds: 5));
        if (readingFirst) faults.update(RunPhase.fault);
        faults.linked(RunPhase.fault);
        expect(faults.elapsed, isNull, reason: 'reading first: $readingFirst');
      }
    });

    test('out of sight in a fault and back running: no fault', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      faults.lost();
      faults.update(RunPhase.selfTest);
      faults.linked(RunPhase.selfTest);
      expect(faults.elapsed, isNull);
    });

    test('with no hold-off known nothing is left to wait for, and a fault '
        'is not carried over a lost link', () {
      final faults = FaultClock(RunPhase.running, now: clock);
      faults.update(RunPhase.fault);
      expect(faults.elapsed, Duration.zero);
      expect(faults.holdOffLeft, isNull);
      faults.lost();
      faults.linked(RunPhase.fault);
      expect(faults.elapsed, isNull);
    });

    test('told twice, by the app and by the screen, it says the same', () {
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock);
      faults.update(RunPhase.fault);
      now = now.add(const Duration(seconds: 10));
      faults.update(RunPhase.fault);
      faults.lost();
      faults.lost();
      now = now.add(const Duration(seconds: 10));
      faults.linked(RunPhase.fault);
      faults.linked(RunPhase.fault);
      expect(faults.elapsed, const Duration(seconds: 20));
    });
  });

  group('what the screen shows of it, as plain values', () {
    HeaterView view(Duration? restartIn, {HeaterState? state}) => HeaterView(
      state: state ?? fault(),
      capabilities: hcaloryCan,
      unit: TemperatureUnit.celsius,
      restartIn: restartIn,
    );

    test('the count is minutes and seconds, rounded up to the second', () {
      expect(view(holdOff).restartCount, '2:15');
      expect(view(const Duration(seconds: 105)).restartCount, '1:45');
      expect(view(const Duration(milliseconds: 104001)).restartCount, '1:45');
      expect(view(const Duration(seconds: 60)).restartCount, '1:00');
      expect(view(const Duration(seconds: 59)).restartCount, '0:59');
      expect(view(const Duration(milliseconds: 1)).restartCount, '0:01');
      expect(view(null).restartCount, '');
    });

    test('while it runs: locked, no retry offered, and the countdown in the '
        'sentence after the fault\'s name', () {
      final v = view(const Duration(seconds: 105));
      expect(v.holdingOff, isTrue);
      expect(v.controlsLocked, isTrue);
      expect(v.offersRetry, isFalse);
      expect(v.engaged, SliderEngaged.none);
      expect(v.headline, 'Error 08');
      expect(v.sentenceLead, 'Flame went out.');
      expect(v.sentence, 'Cooling down. Try again in\u00A01:45.');
    });

    test('with nothing to wait for: as a fault always was', () {
      final v = view(null);
      expect(v.holdingOff, isFalse);
      expect(v.controlsLocked, isFalse);
      expect(v.offersRetry, isTrue);
      expect(
        v.sentence,
        'The heater stopped. Check there is fuel in the tank, '
        'then try again.',
      );
      expect(v.sentenceSpoken, isNull);
    });

    test('a time left over from a fault means nothing in another state or '
        'with no link', () {
      final started = view(const Duration(seconds: 105), state: starting());
      expect(started.holdingOff, isFalse);
      expect(started.controlsLocked, isFalse);
      final gone = HeaterView(
        state: fault(),
        capabilities: hcaloryCan,
        unit: TemperatureUnit.celsius,
        link: HeaterLink.lost,
        restartIn: const Duration(seconds: 105),
      );
      expect(gone.holdingOff, isFalse);
      expect(gone.restartCount, '');
      expect(gone.headline, 'Not connected');
    });

    test('a screen reader hears minutes, so the zone is not read out again '
        'every second', () {
      expect(
        view(holdOff).sentenceSpoken,
        'Cooling down. Try again in about 3 minutes.',
      );
      expect(
        view(const Duration(seconds: 121)).sentenceSpoken,
        'Cooling down. Try again in about 3 minutes.',
      );
      expect(
        view(const Duration(seconds: 120)).sentenceSpoken,
        'Cooling down. Try again in about 2 minutes.',
      );
      expect(
        view(const Duration(seconds: 61)).sentenceSpoken,
        'Cooling down. Try again in about 2 minutes.',
      );
      expect(
        view(const Duration(seconds: 60)).sentenceSpoken,
        'Cooling down. Try again in under a minute.',
      );
    });

    test('a carbon monoxide alarm keeps its advice on the screen, and the '
        'slider is locked all the same', () {
      final v = view(
        const Duration(seconds: 105),
        state: fault().copyWith(
          error: const HeaterError(
            category: HeaterErrorCategory.carbonMonoxide,
            rawCode: 11,
            displayCode: 'E11',
          ),
        ),
      );
      expect(v.controlsLocked, isTrue);
      expect(v.offersRetry, isFalse);
      expect(v.sentence, startsWith('Open doors and windows'));
      expect(v.sentenceSpoken, isNull);
    });

    test('a fault with no code still counts down', () {
      final v = view(
        const Duration(seconds: 105),
        state: hcaloryReading(
          withByte(statusHex(faultE08AsItBegan), {21: 0x00}),
        ),
      );
      expect(v.headline, 'Error');
      expect(v.sentenceLead, 'Fault reported.');
      expect(v.sentence, 'Cooling down. Try again in\u00A01:45.');
    });

    test('how long is said in round words', () {
      expect(aboutHowLong(holdOff), 'about two minutes');
      expect(aboutHowLong(const Duration(seconds: 30)), 'about 30 seconds');
      expect(aboutHowLong(const Duration(seconds: 60)), 'about a minute');
      expect(aboutHowLong(const Duration(seconds: 200)), 'about three minutes');
      expect(aboutHowLong(const Duration(minutes: 10)), 'about 10 minutes');
    });
  });

  group('a fault the app sees begin', () {
    testWidgets('locks the slider and counts down under the fault\'s number '
        'and name', (tester) async {
      final session = await seeFaultBegin(tester);
      expect(find.text('Error 08'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Flame went out. Cooling down. Try again in 2:15.',
      );
      // Locked as while cooling down after a stop: both handles at rest
      // and grey, the track reading "Heat" and "Fan", no "Try again".
      expect(slider(tester).locked, isTrue);
      expect(slider(tester).fault, isFalse);
      expect(slider(tester).engaged, SliderEngaged.none);
      expect(find.text('Try again'), findsNothing);
      expect(semantics('Try heating again'), findsNothing);
      expect(find.text('Heat'), findsOneWidget);

      // Neither handle does anything.
      await slide(tester, 'Start heating', 1);
      await slide(tester, 'Run the fan only', -1);
      expect(session.sent, isEmpty);

      // The count turns over each second.
      await wait(tester, const Duration(seconds: 1));
      expect(sentenceText(tester), endsWith('Try again in 2:14.'));
      await wait(tester, const Duration(seconds: 1));
      expect(sentenceText(tester), endsWith('Try again in 2:13.'));
      await wait(tester, const Duration(seconds: 28));
      expect(sentenceText(tester), endsWith('Try again in 1:45.'));
      await wait(tester, const Duration(seconds: 45));
      expect(sentenceText(tester), endsWith('Try again in 1:00.'));
      await wait(tester, const Duration(seconds: 59));
      expect(
        sentenceText(tester),
        'Flame went out. Cooling down. Try again in 0:01.',
      );
      expect(slider(tester).locked, isTrue);
      expect(find.text('Error 08'), findsOneWidget);
      expect(session.sent, isEmpty);
    });

    testWidgets('the count goes on while status frames keep arriving', (
      tester,
    ) async {
      final session = await seeFaultBegin(tester);
      for (var second = 1; second <= 20; second++) {
        // In a fault the heater pushes a frame a second.
        session.emit(fault().copyWith(bodyTemperature: 64.0 - second));
        await wait(tester, const Duration(seconds: 1));
      }
      expect(sentenceText(tester), endsWith('Try again in 1:55.'));
      expect(slider(tester).locked, isTrue);
    });

    testWidgets('at zero the slider unlocks and offers "Try again", and '
        'nothing is sent by the count ending', (tester) async {
      final session = await seeFaultBegin(tester);
      await wait(tester, holdOff - const Duration(seconds: 1));
      expect(slider(tester).locked, isTrue);
      expect(sentenceText(tester), endsWith('Try again in 0:01.'));

      await wait(tester, const Duration(seconds: 1));
      expect(slider(tester).locked, isFalse);
      expect(slider(tester).fault, isTrue);
      expect(find.text('Try again'), findsOneWidget);
      expect(semantics('Try heating again'), findsOneWidget);
      expect(find.text('Error 08'), findsOneWidget);
      // The advice is back where the count was.
      expect(sentenceText(tester), flameOutAdvice);
      expect(session.sent, isEmpty);

      // Nor later: a start goes out only when the slider is slid.
      await wait(tester, const Duration(minutes: 3));
      expect(session.sent, isEmpty);
      await slide(tester, 'Try heating again', 1);
      expect(session.sent, [const StartHeating()]);
    });

    testWidgets('no timer is left running once the count has ended', (
      tester,
    ) async {
      await seeFaultBegin(tester);
      await wait(tester, holdOff);
      expect(slider(tester).locked, isFalse);
      // A timer still pending when the screen has gone fails the test.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the count turns over on time when the screen is opened '
        'part-way through a second', (tester) async {
      // A fault that began 30.4 s ago, noted by the app's own clock for
      // this heater while another screen was on show.
      final faults = FaultClock(RunPhase.running, holdOff: holdOff, now: clock)
        ..update(RunPhase.fault);
      now = now.add(const Duration(milliseconds: 30400));
      final session = realStub(fault());
      await pumpHeaterScreen(tester, session, now: clock, faults: faults);
      expect(sentenceText(tester), endsWith('Try again in 1:45.'));
      await wait(tester, const Duration(milliseconds: 500));
      expect(sentenceText(tester), endsWith('Try again in 1:45.'));
      await wait(tester, const Duration(milliseconds: 100));
      expect(sentenceText(tester), endsWith('Try again in 1:44.'));
      await wait(tester, const Duration(seconds: 104));
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('code 10, a start that never lit, is held the same way', (
      tester,
    ) async {
      final session = realStub(
        hcaloryReading(
          statusHex('Start-up step 4 (87): fan, glow plug and fuel pump'),
        ),
      );
      await pumpHeaterScreen(tester, session, now: clock);
      session.emit(hcaloryReading(statusHex(faultE10)));
      await tester.pump();
      expect(find.text('Error 10'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Failed to start. Cooling down. Try again in 2:15.',
      );
      expect(slider(tester).locked, isTrue);
    });

    testWidgets('no zone changes its height, on either test phone', (
      tester,
    ) async {
      for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
        final session = await seeFaultBegin(tester, phone: phone);
        final held = {
          for (final zone in zones) zone: rectOf(tester, zone),
          'slider': tester.getRect(find.byType(SlideControl)),
        };
        expectNoTextCutOff(tester, 'hold-off on ${phone.name}');
        // 44 px or more for what can be touched; the slider is 64.
        expect(held['slider']!.height, SlideControl.height);

        await wait(tester, holdOff);
        expect(slider(tester).locked, isFalse);
        final after = {
          for (final zone in zones) zone: rectOf(tester, zone),
          'slider': tester.getRect(find.byType(SlideControl)),
        };
        expect(after, held, reason: phone.name);
        expectNoTextCutOff(tester, 'after the hold-off on ${phone.name}');
        expect(session.sent, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a screen reader gets the wait in minutes and a slider that '
        'is switched off', (tester) async {
      await seeFaultBegin(tester);
      final sentence = tester.widget<Text>(
        find.byKey(const ValueKey('status-sentence')),
      );
      expect(
        sentence.semanticsLabel,
        'Flame went out. Cooling down. Try again in about 3 minutes.',
      );
      expect(
        tester
            .getSemantics(semantics('Start heating'))
            .flagsCollection
            .isEnabled
            .toString(),
        contains('isFalse'),
      );
    });
  });

  group('a fault already under way when the app first sees it', () {
    testWidgets('is not locked: "Try again" is offered, with the advice', (
      tester,
    ) async {
      final session = realStub(fault());
      await pumpHeaterScreen(tester, session, now: clock);
      expect(find.text('Error 08'), findsOneWidget);
      expect(sentenceText(tester), flameOutAdvice);
      expect(slider(tester).locked, isFalse);
      expect(slider(tester).fault, isTrue);
      expect(find.text('Try again'), findsOneWidget);
      await wait(tester, const Duration(seconds: 10));
      expect(sentenceText(tester), flameOutAdvice);
      expect(session.sent, isEmpty);
    });

    testWidgets('a real heater found in a fault as the link comes up: the '
        'same', (tester) async {
      final session = realStub(const HeaterState(phase: RunPhase.unknown))
        ..setLink(HeaterLink.lost);
      await pumpHeaterScreen(
        tester,
        session,
        now: clock,
        source: HeaterSource.real,
      );
      expect(find.text('Not connected'), findsOneWidget);
      session
        ..emit(fault())
        ..setLink(HeaterLink.connected);
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a start the heater does not take up is said in the '
        'sentence\'s place after six seconds, and is not sent again', (
      tester,
    ) async {
      final session = realStub(fault());
      await pumpHeaterScreen(tester, session, now: clock);
      await slide(tester, 'Try heating again', 1);
      expect(session.sent, [const StartHeating()]);

      // The heater goes on reporting the fault, as it did when it ignored
      // the on button.
      for (var second = 0; second < 5; second++) {
        session.emit(fault().copyWith(bodyTemperature: 60.0 - second));
        await wait(tester, const Duration(seconds: 1));
        expect(sentenceText(tester), flameOutAdvice);
      }
      await wait(tester, const Duration(seconds: 1));
      expect(
        sentenceText(tester),
        'The heater did not start. After a fault it will not start for '
        'about two minutes.',
      );
      // The screen is otherwise as it was, and "Try again" stays offered.
      expect(find.text('Error 08'), findsOneWidget);
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
      expectNoTextCutOff(tester, 'the notice');
      expect(session.sent, hasLength(1));

      // The notice goes after its six seconds; nothing follows it.
      await wait(tester, const Duration(seconds: 6));
      expect(sentenceText(tester), flameOutAdvice);
      await wait(tester, const Duration(minutes: 5));
      expect(session.sent, [const StartHeating()]);
    });

    testWidgets('a start the heater takes up says nothing', (tester) async {
      final session = realStub(fault());
      await pumpHeaterScreen(tester, session, now: clock);
      await slide(tester, 'Try heating again', 1);
      await wait(tester, const Duration(seconds: 2));
      session.emit(starting());
      await tester.pump();
      expect(find.text('Starting'), findsOneWidget);
      await wait(tester, const Duration(seconds: 10));
      expect(sentenceText(tester), isNot(contains('did not start')));
      expect(find.text('Starting'), findsOneWidget);
      expect(session.sent, [const StartHeating()]);
    });

    testWidgets('a heater that starts just after the notice takes the '
        'notice away', (tester) async {
      final session = realStub(fault());
      await pumpHeaterScreen(tester, session, now: clock);
      await slide(tester, 'Try heating again', 1);
      await wait(tester, const Duration(seconds: 6));
      expect(sentenceText(tester), startsWith('The heater did not start.'));
      session.emit(starting());
      await tester.pump();
      expect(find.text('Starting'), findsOneWidget);
      expect(sentenceText(tester), isNot(contains('did not start')));
      await wait(tester, const Duration(seconds: 10));
      expect(session.sent, hasLength(1));
    });

    testWidgets('a link lost before the six seconds are up: nothing is said '
        'about the start, then or when the heater is back', (tester) async {
      final session = realStub(fault());
      await pumpHeaterScreen(
        tester,
        session,
        now: clock,
        source: HeaterSource.real,
      );
      await slide(tester, 'Try heating again', 1);
      session.setLink(HeaterLink.lost);
      await wait(tester, const Duration(seconds: 10));
      expect(find.text('Not connected'), findsOneWidget);
      expect(sentenceText(tester), isNot(contains('did not start')));
      session.setLink(HeaterLink.connected);
      await wait(tester, const Duration(seconds: 10));
      expect(sentenceText(tester), flameOutAdvice);
      expect(session.sent, [const StartHeating()]);
    });

    testWidgets('a start that fails on the way is said as before, and is '
        'not watched', (tester) async {
      final session = realStub(fault())..failWith = StateError('write failed');
      await pumpHeaterScreen(tester, session, now: clock);
      await slide(tester, 'Try heating again', 1);
      expect(sentenceText(tester), startsWith('Not confirmed.'));
      await wait(tester, const Duration(seconds: 12));
      expect(sentenceText(tester), flameOutAdvice);
    });

    testWidgets('a fan start in a fault is not watched: nothing is known '
        'of what the heater does with one', (tester) async {
      final session = realStub(fault());
      await pumpHeaterScreen(tester, session, now: clock);
      await slide(tester, 'Run the fan only', -1);
      expect(session.sent, [const StartVentilation()]);
      await wait(tester, const Duration(seconds: 12));
      expect(sentenceText(tester), flameOutAdvice);
    });
  });

  group('the link dropping and returning', () {
    testWidgets('inside the hold-off it is the same fault: still locked, '
        'and the count has gone on', (tester) async {
      final session = await seeFaultBegin(tester);
      await wait(tester, const Duration(seconds: 20));
      expect(sentenceText(tester), endsWith('Try again in 1:55.'));

      session.setLink(HeaterLink.lost);
      await tester.pump();
      expect(find.text('Not connected'), findsOneWidget);
      expect(slider(tester).locked, isTrue);
      expect(sentenceText(tester), isNot(contains('Try again in')));
      await wait(tester, const Duration(seconds: 20));

      // Still in the fault when the link is back.
      session.setLink(HeaterLink.connected);
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Flame went out. Cooling down. Try again in 1:35.',
      );
      expect(slider(tester).locked, isTrue);
      await wait(tester, const Duration(seconds: 94));
      expect(sentenceText(tester), endsWith('Try again in 0:01.'));
      await wait(tester, const Duration(seconds: 1));
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
      expect(session.sent, isEmpty);
    });

    testWidgets('back with a new reading that is still the fault: the same', (
      tester,
    ) async {
      final session = await seeFaultBegin(tester);
      await wait(tester, const Duration(seconds: 20));
      session.setLink(HeaterLink.lost);
      await wait(tester, const Duration(seconds: 20));
      // The body has cooled meanwhile, so the reading differs: it arrives
      // first, then the word that the link is up.
      session
        ..emit(fault().copyWith(bodyTemperature: 54))
        ..setLink(HeaterLink.connected);
      await tester.pump();
      expect(sentenceText(tester), endsWith('Try again in 1:35.'));
      expect(slider(tester).locked, isTrue);
    });

    testWidgets('back after the hold-off has run out: "Try again", and a '
        'start that is not taken up is explained', (tester) async {
      final session = await seeFaultBegin(tester);
      session.setLink(HeaterLink.lost);
      await wait(tester, holdOff + const Duration(seconds: 30));
      session.setLink(HeaterLink.connected);
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      expect(slider(tester).locked, isFalse);
      expect(sentenceText(tester), flameOutAdvice);
      // It may be another fault by now: when it began is not known.
      await slide(tester, 'Try heating again', 1);
      await wait(tester, const Duration(seconds: 6));
      expect(sentenceText(tester), contains('for about two minutes'));
      expect(session.sent, [const StartHeating()]);
    });

    testWidgets('a fault that began while the heater was out of sight is '
        'not counted', (tester) async {
      final session = realStub(heating());
      await pumpHeaterScreen(
        tester,
        session,
        now: clock,
        source: HeaterSource.real,
      );
      session.setLink(HeaterLink.lost);
      await wait(tester, const Duration(seconds: 5));
      session
        ..emit(fault())
        ..setLink(HeaterLink.connected);
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
      expect(sentenceText(tester), flameOutAdvice);
    });

    test('the app keeps the time for each saved heater, whatever screen is '
        'on show', () async {
      final session = realStub(const HeaterState(phase: RunPhase.unknown))
        ..setLink(HeaterLink.lost);
      final live = LiveHeater(session, now: clock);
      addTearDown(live.close);
      session
        ..emit(heating())
        ..setLink(HeaterLink.connected);
      session.emit(fault());
      now = now.add(const Duration(seconds: 20));
      expect(live.faults.holdOffLeft, const Duration(seconds: 115));
      session.setLink(HeaterLink.lost);
      session.setLink(HeaterLink.connecting);
      now = now.add(const Duration(seconds: 20));
      session.setLink(HeaterLink.connected);
      expect(live.faults.holdOffLeft, const Duration(seconds: 95));
      session.emit(starting());
      expect(live.faults.elapsed, isNull);
    });
  });

  group('a heater with no known hold-off', () {
    testWidgets('behaves as before: not locked, "Try again" at once, and '
        'nothing said about a start the heater ignores', (tester) async {
      // The demo heater's capabilities, which give no hold-off.
      expect(FakeHeater.defaultCapabilities.restartHoldOff, isNull);
      final session = StubSession(sampleState(RunPhase.running));
      await pumpHeaterScreen(tester, session, now: clock);
      const flameOut = HeaterError(
        category: HeaterErrorCategory.flameOut,
        rawCode: 8,
        displayCode: 'E08',
      );
      session.emit(sampleState(RunPhase.fault, error: flameOut));
      await tester.pump();
      // The flame handle goes home from the far end.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Error 08'), findsOneWidget);
      expect(sentenceText(tester), flameOutAdvice);
      expect(slider(tester).locked, isFalse);
      expect(slider(tester).fault, isTrue);
      expect(find.text('Try again'), findsOneWidget);

      await slide(tester, 'Try heating again', 1);
      expect(session.sent, [const StartHeating()]);
      await wait(tester, const Duration(seconds: 30));
      expect(sentenceText(tester), flameOutAdvice);
      expect(session.sent, hasLength(1));
    });

    testWidgets('the demo heater tries again at once', (tester) async {
      final model = await makeModel(simulated: true, now: clock);
      await pumpApp(tester, model);
      await tester.tap(find.text('Try a demo heater instead'));
      await settle(tester);
      final heater = model.live(AppModel.demoId).session as FakeHeater;
      expect(heater.capabilities.restartHoldOff, isNull);
      await tester.longPress(find.text('Off'));
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('a simulated heater', () {
    testWidgets('has a short hold-off, so a long press on the headline shows '
        'the countdown and the unlock with no heater', (tester) async {
      const simulated = SavedHeater(
        id: 'sim-1',
        name: 'Workshop',
        kind: HeaterKind.simulated,
      );
      final model = await makeModel(
        simulated: true,
        now: clock,
        stored: storedHeaters([simulated]),
      );
      await pumpApp(tester, model);
      await settle(tester);
      final heater = model.live('sim-1').session as FakeHeater;
      expect(heater.capabilities.restartHoldOff, AppModel.simulatedHoldOff);
      expect(AppModel.simulatedHoldOff, const Duration(seconds: 30));
      expect(find.text('SIMULATED HEATER'), findsOneWidget);

      // The developer gesture: a sample fault.
      await tester.longPress(find.text('Off'));
      await tester.pump();
      expect(find.text('Error 08'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Flame went out. Cooling down. Try again in 0:30.',
      );
      expect(slider(tester).locked, isTrue);
      expect(find.text('Try again'), findsNothing);

      // The next sample fault is still the same spell in a fault.
      await wait(tester, const Duration(seconds: 10));
      await tester.longPress(find.text('Error 08'));
      await tester.pump();
      expect(find.text('Error 09'), findsOneWidget);
      expect(
        sentenceText(tester),
        'Temperature sensor fault. Cooling down. Try again in 0:20.',
      );

      await wait(tester, const Duration(seconds: 19));
      expect(sentenceText(tester), endsWith('Try again in 0:01.'));
      await wait(tester, const Duration(seconds: 1));
      expect(slider(tester).locked, isFalse);
      expect(find.text('Try again'), findsOneWidget);
      await slide(tester, 'Try heating again', 1);
      expect(heater.state.phase, RunPhase.selfTest);
    });
  });
}
