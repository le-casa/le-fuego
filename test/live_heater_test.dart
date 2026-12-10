import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/app/app_model.dart';
import 'package:lefuego/src/app/saved_heater.dart';

import 'support/harness.dart';

/// The run time is counted by the app, so it is only as good as what the
/// app saw. These check what it says after the heater was out of sight.
void main() {
  late DateTime now;
  DateTime clock() => now;
  void wait(Duration d) => now = now.add(d);

  setUp(() => now = DateTime(2026, 1, 1, 12));

  /// A heater first seen in [phase], as a real one is: not connected, then
  /// connected with its first reading.
  (StubSession, LiveHeater) seenIn(RunPhase phase) {
    final session = StubSession(const HeaterState(phase: RunPhase.unknown))
      ..setLink(HeaterLink.lost);
    final live = LiveHeater(session, now: clock);
    addTearDown(live.close);
    session
      ..emit(sampleState(phase))
      ..setLink(HeaterLink.connected);
    return (session, live);
  }

  test('found already running: when it started is not known', () async {
    final (_, live) = seenIn(RunPhase.running);
    await pumpEventQueue();
    wait(const Duration(minutes: 5));
    expect(live.clock.elapsed, isNull);
  });

  test('found off, then started: counted from the start', () async {
    final (session, live) = seenIn(RunPhase.off);
    await pumpEventQueue();
    expect(live.clock.elapsed, Duration.zero);
    session.emit(sampleState(RunPhase.selfTest));
    await pumpEventQueue();
    wait(const Duration(minutes: 3));
    expect(live.clock.elapsed, const Duration(minutes: 3));
  });

  test('out of reach for a moment: the same run, still counted', () async {
    final (session, live) = seenIn(RunPhase.off);
    await pumpEventQueue();
    session.emit(sampleState(RunPhase.running));
    await pumpEventQueue();
    wait(const Duration(minutes: 10));
    session.setLink(HeaterLink.lost);
    await pumpEventQueue();
    wait(const Duration(seconds: 20));
    session.setLink(HeaterLink.connected);
    await pumpEventQueue();
    wait(const Duration(seconds: 40));
    expect(live.clock.elapsed, const Duration(minutes: 11));
  });

  test(
    'out of sight for longer: a run under way has an unseen start',
    () async {
      final (session, live) = seenIn(RunPhase.off);
      await pumpEventQueue();
      session.emit(sampleState(RunPhase.running));
      await pumpEventQueue();
      session.setLink(HeaterLink.lost);
      await pumpEventQueue();
      // Long enough to have been stopped and started again unseen.
      wait(const Duration(hours: 2));
      session.setLink(HeaterLink.connected);
      await pumpEventQueue();
      expect(live.clock.elapsed, isNull);
    },
  );

  test('back after a long time and off: the count is at zero', () async {
    final (session, live) = seenIn(RunPhase.running);
    await pumpEventQueue();
    session.setLink(HeaterLink.lost);
    await pumpEventQueue();
    wait(const Duration(hours: 2));
    session
      ..emit(sampleState(RunPhase.off))
      ..setLink(HeaterLink.connected);
    await pumpEventQueue();
    expect(live.clock.elapsed, Duration.zero);
  });

  test('a simulated heater, always connected, counts as before', () async {
    final session = StubSession(sampleState(RunPhase.off));
    final live = LiveHeater(session, now: clock);
    addTearDown(live.close);
    session.emit(sampleState(RunPhase.running));
    await pumpEventQueue();
    wait(const Duration(minutes: 7));
    expect(live.clock.elapsed, const Duration(minutes: 7));
    expect(live.real, isNull);
    expect(live.heaterUnit, isNull);
  });

  test('a saved real heater without a family is not read back', () {
    expect(
      SavedHeater.fromJson({'id': 'a', 'name': 'A', 'kind': 'real'}),
      isNull,
    );
    const heater = SavedHeater(
      id: 'a',
      name: 'A',
      kind: HeaterKind.real,
      pin: '0000',
      family: 'hcalory',
    );
    expect(SavedHeater.fromJson(heater.toJson()), heater);
    expect(heater.copyWith(pin: '1234').family, 'hcalory');
  });
}
