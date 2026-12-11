import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/bluetooth/radio.dart';
import 'package:lefuego/src/bluetooth/radio_bluetooth.dart';
import 'package:lefuego/src/bluetooth/real_heater_session.dart';

import 'support/bluetooth.dart';

/// Everything one test holds: the fake phone, the fake heater, and the
/// session under test on the real driver.
class Rig {
  Rig(this.async, {this.pin = '0000'}) {
    radio.nearby.add(hcaloryAdvert());
    radio.onConnect = heater.attach;
    final bluetooth = RadioBluetooth(radio);
    session = RealHeaterSession(
      description: const HeaterDescription(
        family: 'hcalory',
        displayName: heaterName,
      ),
      capabilities: hcalory.capabilities,
      connect: () => bluetooth.connect(heaterId, hcalory.gatt),
      open: (transport) => hcalory.open(transport, pin: pin, name: heaterName),
    );
    session.linkChanges.listen(links.add);
    session.states.listen(states.add);
  }

  final FakeAsync async;
  final FakeRadio radio = FakeRadio();
  final FakeHcalory heater = FakeHcalory(status: heating25C);
  late final RealHeaterSession session;
  String pin;
  final List<HeaterLink> links = [];
  final List<HeaterState> states = [];

  /// Wants the heater and lets the first connection come up.
  void connect() {
    session.want(true);
    async.elapse(const Duration(seconds: 1));
  }

  /// The error [command] ends in, or null when it was sent.
  Object? send(HeaterCommand command) {
    Object? error;
    session.send(command).catchError((Object e) => error = e);
    async.flushMicrotasks();
    return error;
  }

  /// Every command frame written on any link so far. The PIN and the
  /// clock, which the library's session sends to open and hold the link,
  /// are not commands.
  List<String> get commands => [
    for (final link in radio.links) ...link.commands,
  ];
}

void withRig(void Function(Rig rig) body, {String pin = '0000'}) {
  fakeAsync((async) {
    final rig = Rig(async, pin: pin);
    body(rig);
    rig.session.close();
    async.flushMicrotasks();
  });
}

/// A real heater's session across connections: opening the link, losing
/// it, finding it again, and what is and is not written along the way.
void main() {
  group('opening the link', () {
    test('wanted, it connects, signs in and reads the heater', () {
      withRig((rig) {
        expect(rig.session.link, HeaterLink.lost);
        rig.connect();
        expect(rig.links, [HeaterLink.connecting, HeaterLink.connected]);
        expect(rig.session.problem.value, isNull);
        // The captured frame: heating in temperature mode, target 25 °C.
        expect(rig.session.state.phase, RunPhase.running);
        expect(rig.session.state.targetTemperature, 25);
        expect(rig.session.state.cabinTemperature, 19);
        // The first packet is the captured PIN frame, byte for byte.
        expect(rig.radio.links.single.writes.first, commandHex(pinVector));
      });
    });

    test('not wanted, it does nothing at all', () {
      withRig((rig) {
        rig.async.elapse(const Duration(minutes: 5));
        expect(rig.radio.stateAsked, 0);
        expect(rig.radio.scansStarted, 0);
        expect(rig.radio.connects, isEmpty);
      });
    });

    test('the PIN typed is the PIN sent', () {
      withRig((rig) {
        rig.connect();
        // Data point 0C: 01, then one byte per digit.
        expect(
          rig.radio.links.single.writes.first,
          withByte(commandHex(pinVector), {13: 4, 14: 0, 15: 7, 16: 1}),
        );
      }, pin: '4071');
    });
  });

  group('nothing is sent without a gesture', () {
    test('connecting writes only the PIN and the clock', () {
      withRig((rig) {
        rig.connect();
        rig.async.elapse(const Duration(seconds: 30));
        final writes = rig.radio.links.single.writes;
        expect(writes.length, greaterThan(5));
        expect(rig.commands, isEmpty);
        for (final hex in writes.skip(1)) {
          // Data point 0A, the clock: the same shape as the captured one.
          expect(
            hex.substring(0, 24),
            commandHex(clockVector).substring(0, 24),
          );
        }
      });
    });

    test('whatever state the heater is found in, nothing is sent to it', () {
      for (final label in [
        offAfterManualStop,
        standbyAfterAutoStop,
        heating25C,
        gearLevel5,
        shutDownManual,
        fanOnlyLevel10,
      ]) {
        withRig((rig) {
          rig.heater.status = label;
          rig.connect();
          rig.async.elapse(const Duration(seconds: 20));
          expect(rig.session.link, HeaterLink.connected, reason: label);
          expect(rig.commands, isEmpty, reason: label);
        });
      }
    });

    test('a command is not repeated after the link is lost and found', () {
      withRig((rig) {
        rig.connect();
        expect(rig.send(const SetTargetTemperature(27)), isNull);
        expect(rig.commands, hasLength(1));

        // The heater goes away while it was heating to 25, and comes back
        // off: the app must not put it back as it was, or send 27 again.
        rig.radio.links.last.drop();
        rig.heater.status = offAfterManualStop;
        rig.async.elapse(const Duration(seconds: 10));
        expect(rig.session.link, HeaterLink.connected);
        expect(rig.session.state.phase, RunPhase.off);
        expect(rig.radio.links, hasLength(2));
        rig.async.elapse(const Duration(minutes: 2));
        expect(rig.radio.links.last.commands, isEmpty);
        expect(rig.commands, hasLength(1));
      });
    });
  });

  group('commands', () {
    test('a command is written once, as the captured frame', () {
      withRig((rig) {
        rig.connect();
        expect(rig.send(const SetTargetTemperature(27)), isNull);
        expect(rig.commands, [commandHex('Set target temperature 27 C')]);
        expect(rig.send(const StopHeater()), isNull);
        expect(rig.commands.last, commandHex(buttonOffVector));
        expect(rig.commands, hasLength(2));
      });
    });

    test('a write that fails is reported and not tried again', () {
      withRig((rig) {
        rig.connect();
        final link = rig.radio.links.single;
        link.writeError = StateError('the write failed');
        expect(rig.send(const StopHeater()), isStateError);
        link.writeError = null;
        rig.async.elapse(const Duration(minutes: 1));
        expect(rig.commands, isEmpty);
      });
    });

    test('stop is taken in every state the heater can be found in', () {
      for (final label in [
        offAfterManualStop,
        standbyAfterAutoStop,
        heating25C,
        gearLevel5,
        shutDownManual,
        fanOnlyLevel10,
      ]) {
        withRig((rig) {
          rig.heater.status = label;
          rig.connect();
          expect(rig.send(const StopHeater()), isNull, reason: label);
          expect(rig.commands, [commandHex(buttonOffVector)], reason: label);
        });
      }
    });

    test('with no link nothing is written, and the caller is told', () {
      withRig((rig) {
        final before = rig.send(const StopHeater());
        expect(before, isA<HeaterLinkException>());
        rig.connect();
        rig.session.want(false);
        rig.async.flushMicrotasks();
        expect(rig.send(const StartHeating()), isA<HeaterLinkException>());
        expect(rig.commands, isEmpty);
      });
    });

    test('what the driver does not allow is turned down, not written', () {
      withRig((rig) {
        // Gear mode, level 5.
        rig.heater.status = gearLevel5;
        rig.connect();
        for (final (command, reason) in <(HeaterCommand, CommandRejection)>[
          (const SetFanLevel(3), CommandRejection.unsupported),
          (const SetTargetTemperature(22), CommandRejection.notAllowedNow),
          (const SetTargetTemperature(60), CommandRejection.outOfRange),
          (const SetHeatingLevel(11), CommandRejection.outOfRange),
          (const StartVentilation(), CommandRejection.notAllowedNow),
        ]) {
          final error = rig.send(command);
          expect(error, isA<CommandRejectedException>(), reason: '$command');
          expect((error! as CommandRejectedException).reason, reason);
        }
        expect(rig.commands, isEmpty);
      });
    });
  });

  group('losing the link', () {
    test('a dropped connection is lost, then found again by itself', () {
      withRig((rig) {
        rig.connect();
        final first = rig.radio.links.single;
        first.drop();
        rig.async.flushMicrotasks();
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.lost);
        // The last reading is kept, for whoever knows it is old.
        expect(rig.session.state.phase, RunPhase.running);
        expect(first.closed, isTrue);

        // Two seconds later it tries again and gets through.
        rig.async.elapse(const Duration(milliseconds: 1900));
        expect(rig.session.link, HeaterLink.lost);
        rig.async.elapse(const Duration(seconds: 1));
        expect(rig.session.link, HeaterLink.connected);
        expect(rig.session.problem.value, isNull);
        expect(rig.radio.links, hasLength(2));
        expect(rig.links, [
          HeaterLink.connecting,
          HeaterLink.connected,
          HeaterLink.lost,
          HeaterLink.connecting,
          HeaterLink.connected,
        ]);
      });
    });

    test('status frames that stop lose the link', () {
      withRig((rig) {
        rig.connect();
        // The heater sends nothing more. The driver gives it ten seconds.
        rig.heater.keepsTalking = false;
        rig.async.elapse(const Duration(seconds: 8));
        expect(rig.session.link, HeaterLink.connected);
        rig.async.elapse(const Duration(seconds: 2));
        expect(rig.links, contains(HeaterLink.lost));
        expect(rig.radio.links.first.closed, isTrue);
      });
    });

    test('the waits between tries grow: 2, 4, 8, 16, then 30 seconds', () {
      withRig((rig) {
        rig.radio.nearby.clear();
        rig.session.want(true);
        rig.async.flushMicrotasks();
        // Each try listens for ten seconds, then waits.
        final starts = <int>[];
        var scans = 0;
        for (var second = 0; second <= 170; second++) {
          if (rig.radio.scansStarted > scans) {
            scans = rig.radio.scansStarted;
            starts.add(second);
          }
          rig.async.elapse(const Duration(seconds: 1));
        }
        expect(starts, [0, 12, 26, 44, 70, 110, 150]);
        expect(rig.session.problem.value, LinkProblem.notFound);
        expect(rig.radio.connects, isEmpty);
      });
    });

    test('a link that came up starts the waits over', () {
      withRig((rig) {
        rig.radio.nearby.clear();
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 60));
        // Back in reach: found on the next try.
        rig.radio.nearby.add(hcaloryAdvert());
        rig.async.elapse(const Duration(seconds: 30));
        expect(rig.session.link, HeaterLink.connected);
        rig.radio.links.single.drop();
        rig.async.elapse(const Duration(milliseconds: 2500));
        expect(rig.session.link, HeaterLink.connected);
        expect(rig.radio.links, hasLength(2));
      });
    });

    test('Bluetooth switched off is said, and tried again', () {
      withRig((rig) {
        rig.radio.radioState = RadioState.off;
        rig.session.want(true);
        rig.async.flushMicrotasks();
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.bluetoothOff);
        expect(rig.radio.authorizeAsked, 0);
        rig.radio.radioState = RadioState.on;
        rig.async.elapse(const Duration(seconds: 3));
        expect(rig.session.link, HeaterLink.connected);
      });
    });
  });

  group('the PIN', () {
    test('a refused PIN is tried three times, four seconds apart, and then '
        'no more', () {
      withRig((rig) {
        rig.heater.acceptsPin = false;
        final asked = <bool>[];
        rig.session.pinNeeded.addListener(
          () => asked.add(rig.session.pinNeeded.value),
        );
        rig.session.want(true);
        // The first try: heard after 0.1 s, refused at once.
        rig.async.elapse(const Duration(seconds: 1));
        expect(rig.radio.links, hasLength(1));
        expect(rig.radio.links.first.closed, isTrue);
        // Between the tries it is still "connecting", with nothing to say.
        expect(rig.session.link, HeaterLink.connecting);
        expect(rig.session.problem.value, isNull);
        expect(rig.session.pinNeeded.value, isFalse);

        // The second, four seconds after the first was turned down.
        rig.async.elapse(const Duration(seconds: 3));
        expect(rig.radio.links, hasLength(1));
        rig.async.elapse(const Duration(seconds: 2));
        expect(rig.radio.links, hasLength(2));
        expect(rig.session.link, HeaterLink.connecting);

        // The third and last.
        rig.async.elapse(const Duration(seconds: 5));
        expect(rig.radio.links, hasLength(3));
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.pinRefused);
        expect(rig.session.pinNeeded.value, isTrue);
        expect(asked, [true]);
        expect(rig.links, [HeaterLink.connecting, HeaterLink.lost]);

        // Nothing more, however long the session stays wanted: not every
        // 30 seconds, not ever.
        rig.async.elapse(const Duration(hours: 1));
        expect(rig.radio.links, hasLength(3));
        expect(rig.radio.scanning, isFalse);
        for (final link in rig.radio.links) {
          expect(link.closed, isTrue);
          // Each try wrote the PIN once and nothing else.
          expect(link.writes, [commandHex(pinVector)]);
        }
        expect(rig.commands, isEmpty);
      });
    });

    test('a heater that takes the connection and never answers the PIN '
        'counts the same: three tries, then no more', () {
      withRig((rig) {
        rig.heater.answers = false;
        rig.session.want(true);
        // Each try waits the driver's ten seconds for a reading.
        rig.async.elapse(const Duration(seconds: 11));
        expect(rig.session.link, HeaterLink.connecting);
        expect(rig.session.problem.value, isNull);
        rig.async.elapse(const Duration(seconds: 40));
        expect(rig.radio.links, hasLength(3));
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.noAnswer);
        expect(rig.session.pinNeeded.value, isTrue);
        rig.async.elapse(const Duration(hours: 1));
        expect(rig.radio.links, hasLength(3));
      });
    });

    test('a connection that goes away before the PIN is answered counts '
        'too: nothing says it was not the PIN', () {
      withRig((rig) {
        rig.heater.answers = false;
        rig.radio.onConnect = (link) {
          rig.heater.attach(link);
          // The heater hangs up 3.5 s later, as the library's capture saw
          // it do with a link that had not signed in.
          Timer(const Duration(milliseconds: 3500), link.drop);
        };
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 30));
        expect(rig.radio.links, hasLength(3));
        expect(rig.session.problem.value, LinkProblem.noAnswer);
        expect(rig.session.pinNeeded.value, isTrue);
      });
    });

    test('a link that goes away after the heater accepted the PIN is a '
        'lost link, not a PIN matter: it is tried again as before', () {
      withRig((rig) {
        rig.radio.onConnect = (link) {
          // Accepts the PIN, with the captured reply, and then goes away
          // before its first reading.
          link.onWrite = (hex) {
            if (hex.substring(16, 18) != '0c') return;
            link.notify(replyHex(pinVector));
            Timer(const Duration(milliseconds: 200), link.drop);
          };
        };
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 1));
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.lost);
        // On through the usual waits, well past three tries.
        rig.async.elapse(const Duration(minutes: 3));
        expect(rig.radio.links.length, greaterThan(5));
        expect(rig.session.pinNeeded.value, isFalse);
      });
    });

    test('a lost link in between does not use up the three tries, and a '
        'link that came up starts them over', () {
      withRig((rig) {
        rig.connect();
        expect(rig.session.link, HeaterLink.connected);
        // Out of reach for a while: looked for with the usual waits.
        rig.radio.nearby.clear();
        rig.radio.links.single.drop();
        rig.async.elapse(const Duration(minutes: 5));
        expect(rig.session.pinNeeded.value, isFalse);
        expect(rig.radio.links, hasLength(1));
        // Back, and now it refuses the PIN: three tries from here.
        rig.heater.acceptsPin = false;
        rig.radio.nearby.add(hcaloryAdvert());
        rig.async.elapse(const Duration(minutes: 1));
        expect(rig.radio.links, hasLength(4));
        expect(rig.session.pinNeeded.value, isTrue);
      });
    });

    test('the second try gets through: no PIN is asked for', () {
      withRig((rig) {
        rig.heater.acceptsPin = false;
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 1));
        rig.heater.acceptsPin = true;
        rig.async.elapse(const Duration(seconds: 5));
        expect(rig.session.link, HeaterLink.connected);
        expect(rig.session.pinNeeded.value, isFalse);
        expect(rig.links, [HeaterLink.connecting, HeaterLink.connected]);
      });
    });

    test('after the PIN is changed it tries again, with the new one', () {
      withRig((rig) {
        rig.heater.acceptsPin = false;
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 15));
        expect(rig.session.pinNeeded.value, isTrue);
        rig.heater.acceptsPin = true;
        rig.pin = '1234';
        rig.session.tryPin();
        expect(rig.session.pinNeeded.value, isFalse);
        rig.async.elapse(const Duration(seconds: 1));
        expect(rig.session.link, HeaterLink.connected);
        expect(
          rig.radio.links.last.writes.first,
          withByte(commandHex(pinVector), {13: 1, 14: 2, 15: 3, 16: 4}),
        );
      });
    });

    test('a PIN the owner typed gets one try', () {
      withRig((rig) {
        rig.heater.acceptsPin = false;
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 15));
        expect(rig.radio.links, hasLength(3));
        rig.session.tryPin(once: true);
        rig.async.elapse(const Duration(seconds: 1));
        expect(rig.radio.links, hasLength(4));
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.pinRefused);
        expect(rig.session.pinNeeded.value, isTrue);
        rig.async.elapse(const Duration(hours: 1));
        expect(rig.radio.links, hasLength(4));
      });
    });

    test('a typed PIN that could not be tried leaves the session waiting '
        'for a PIN, not trying the old one', () {
      withRig((rig) {
        rig.heater.acceptsPin = false;
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 15));
        rig.radio.nearby.clear();
        rig.session.tryPin(once: true);
        rig.async.elapse(const Duration(seconds: 11));
        expect(rig.session.problem.value, LinkProblem.notFound);
        expect(rig.session.pinNeeded.value, isTrue);
        rig.radio.nearby.add(hcaloryAdvert());
        rig.async.elapse(const Duration(hours: 1));
        expect(rig.radio.links, hasLength(3));
      });
    });

    test('coming back to the foreground does not try a refused PIN again', () {
      withRig((rig) {
        rig.heater.acceptsPin = false;
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 15));
        expect(rig.session.pinNeeded.value, isTrue);
        rig.session.want(false);
        expect(rig.session.problem.value, isNull);
        rig.async.elapse(const Duration(minutes: 10));
        rig.session.want(true);
        rig.async.elapse(const Duration(minutes: 10));
        expect(rig.radio.links, hasLength(3));
        // It still says why, and still waits for a PIN.
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.pinRefused);
        expect(rig.session.pinNeeded.value, isTrue);
      });
    });

    test('a saved PIN the driver cannot send is not tried at all', () {
      withRig((rig) {
        rig.connect();
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, LinkProblem.pinRefused);
        expect(rig.session.pinNeeded.value, isTrue);
        // The connection was let go with nothing written on it.
        expect(rig.radio.links.single.closed, isTrue);
        expect(rig.radio.links.single.writes, isEmpty);
        rig.async.elapse(const Duration(minutes: 5));
        expect(rig.radio.links, hasLength(1));
      }, pin: '12a');
    });
  });

  group('letting go', () {
    test('not wanted any more: the connection is closed and stays closed', () {
      withRig((rig) {
        rig.connect();
        final link = rig.radio.links.single;
        final written = link.writes.length;
        rig.session.want(false);
        rig.async.flushMicrotasks();
        expect(link.closed, isTrue);
        expect(rig.session.link, HeaterLink.lost);
        expect(rig.session.problem.value, isNull);
        rig.async.elapse(const Duration(minutes: 5));
        expect(rig.radio.links, hasLength(1));
        // Not even the clock is written after that.
        expect(link.writes, hasLength(written));
      });
    });

    test('let go while looking: the search stops', () {
      withRig((rig) {
        rig.radio.nearby.clear();
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 3));
        expect(rig.radio.scanning, isTrue);
        rig.session.want(false);
        rig.async.flushMicrotasks();
        expect(rig.radio.scanning, isFalse);
        rig.async.elapse(const Duration(minutes: 5));
        expect(rig.radio.scansStarted, 1);
      });
    });

    test('wanted again, it connects at once', () {
      withRig((rig) {
        rig.connect();
        rig.session.want(false);
        rig.async.elapse(const Duration(minutes: 30));
        rig.session.want(true);
        rig.async.elapse(const Duration(seconds: 1));
        expect(rig.session.link, HeaterLink.connected);
        expect(rig.radio.links, hasLength(2));
        expect(rig.commands, isEmpty);
      });
    });
  });
}
