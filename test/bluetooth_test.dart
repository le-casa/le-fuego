import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/bluetooth/bluetooth_access.dart';
import 'package:lefuego/src/bluetooth/heater_connector.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/bluetooth/heater_scanner.dart';
import 'package:lefuego/src/bluetooth/radio.dart';
import 'package:lefuego/src/bluetooth/radio_bluetooth.dart';

import 'support/bluetooth.dart';

/// The app's Bluetooth on a fake radio: asking for permission, searching,
/// and connecting. Nothing here touches a phone's Bluetooth.
void main() {
  /// Runs [body] on a fake clock with a radio and the Bluetooth on top.
  void withRadio(
    void Function(FakeAsync async, FakeRadio radio, RadioBluetooth bluetooth)
    body, {
    RadioState state = RadioState.on,
  }) {
    fakeAsync((async) {
      final radio = FakeRadio(radioState: state);
      body(async, radio, RadioBluetooth(radio));
    });
  }

  group('permission', () {
    BluetoothAnswer? ask(FakeAsync async, RadioBluetooth bluetooth) {
      BluetoothAnswer? answer;
      bluetooth.request().then((a) => answer = a);
      async.elapse(const Duration(seconds: 5));
      return answer;
    }

    test('allowed and switched on needs no request', () {
      withRadio((async, radio, bluetooth) {
        expect(ask(async, bluetooth), BluetoothAnswer.allowed);
        expect(radio.authorizeAsked, 0);
      });
    });

    test('not yet allowed: the system is asked, once', () {
      withRadio((async, radio, bluetooth) {
        expect(ask(async, bluetooth), BluetoothAnswer.allowed);
        expect(radio.authorizeAsked, 1);
        // Asking again only reports.
        expect(ask(async, bluetooth), BluetoothAnswer.allowed);
        expect(radio.authorizeAsked, 1);
      }, state: RadioState.unauthorized);
    });

    test('refused is reported as denied', () {
      withRadio((async, radio, bluetooth) {
        radio.grants = false;
        expect(ask(async, bluetooth), BluetoothAnswer.denied);
      }, state: RadioState.unauthorized);
    });

    test('where the system has no request to show and stays unauthorized, '
        'it is denied', () {
      withRadio((async, radio, bluetooth) {
        // As on iOS after a refusal: nothing to ask, and no change.
        radio.afterGrant = RadioState.unauthorized;
        expect(ask(async, bluetooth), BluetoothAnswer.denied);
      }, state: RadioState.unauthorized);
    });

    test('allowed but switched off is its own answer', () {
      withRadio((async, radio, bluetooth) {
        expect(ask(async, bluetooth), BluetoothAnswer.off);
        expect(radio.authorizeAsked, 0);
      }, state: RadioState.off);
    });

    test('given, then found switched off', () {
      withRadio((async, radio, bluetooth) {
        radio.afterGrant = RadioState.off;
        expect(ask(async, bluetooth), BluetoothAnswer.off);
      }, state: RadioState.unauthorized);
    });

    test('no Bluetooth, or none that answers', () {
      for (final state in [RadioState.unsupported, RadioState.unknown]) {
        withRadio((async, radio, bluetooth) {
          expect(ask(async, bluetooth), BluetoothAnswer.unavailable);
        }, state: state);
      }
    });

    test('opening the settings is passed on', () {
      withRadio((async, radio, bluetooth) {
        bluetooth.openSettings();
        async.flushMicrotasks();
        expect(radio.settingsOpened, 1);
      });
    });
  });

  group('search', () {
    test('lists a heater the library recognises, by its advertised name', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        var done = false;
        bluetooth.search().listen(results.add, onDone: () => done = true);
        async.flushMicrotasks();
        expect(radio.scanning, isTrue);

        radio.hear(hcaloryAdvert(rssi: -50));
        async.flushMicrotasks();
        expect(results.last, hasLength(1));
        final found = results.last.single;
        expect(found.id, heaterId);
        expect(found.name, heaterName);
        expect(found.family, 'hcalory');
        expect(found.simulated, isFalse);
        // The PIN to try first is the library's for this family.
        expect(found.defaultPin, HcalorySession.defaultPin);
        expect(found.signal, SignalStrength.strong);
        expect(found.note, 'Recognised. Ready to add.');

        // The search ends by itself and the scan stops.
        async.elapse(const Duration(seconds: 8));
        expect(done, isTrue);
        expect(radio.scanning, isFalse);
      });
    });

    test('anything else nearby is not listed', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        bluetooth.search().listen(results.add);
        async.flushMicrotasks();
        // Headphones, a tracker with no name, a thermometer.
        radio.hear(
          hcaloryAdvert(
            id: 'a',
            name: 'Headphones',
            services: ['0000180f-0000-1000-8000-00805f9b34fb'],
          ),
        );
        radio.hear(hcaloryAdvert(id: 'b', name: null, services: []));
        radio.hear(
          hcaloryAdvert(
            id: 'c',
            name: 'Thermo',
            services: ['0000fff0-0000-1000-8000-00805f9b34fb'],
          ),
        );
        async.elapse(const Duration(seconds: 8));
        expect(results, isEmpty);
      });
    });

    test('a matching name without the heater service is not enough', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        bluetooth.search().listen(results.add);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert(services: []));
        async.flushMicrotasks();
        expect(results, isEmpty);
        // The library scores it, but under what the app lists from.
        expect(
          hcalory.score(serviceUuids: const [], localName: heaterName),
          lessThan(HeaterDriver.listedFrom),
        );
      });
    });

    test('a heater whose advertisement has no name is listed under its '
        'family until the name arrives', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        bluetooth.search().listen(results.add);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert(name: null));
        async.flushMicrotasks();
        expect(results.last.single.name, 'Hcalory heater');
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        expect(results.last.single.name, heaterName);
        // The name stays when a later advertisement leaves it out.
        radio.hear(hcaloryAdvert(name: null));
        async.flushMicrotasks();
        expect(results.last.single.name, heaterName);
        expect(results, hasLength(2));
      });
    });

    test('signal strength follows the strongest advertisement heard', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        bluetooth.search().listen(results.add);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert(rssi: -90));
        async.flushMicrotasks();
        expect(results.last.single.signal, SignalStrength.weak);
        radio.hear(hcaloryAdvert(rssi: -72));
        async.flushMicrotasks();
        expect(results.last.single.signal, SignalStrength.medium);
        radio.hear(hcaloryAdvert(rssi: -85));
        async.flushMicrotasks();
        expect(results, hasLength(2));
      });
    });

    test('two heaters are both listed, in the order they were heard', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        bluetooth.search().listen(results.add);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert(id: 'one', name: 'Heater1111'));
        radio.hear(hcaloryAdvert(id: 'two', name: 'Heater2222'));
        radio.hear(hcaloryAdvert(id: 'one', name: 'Heater1111'));
        async.flushMicrotasks();
        expect(results.last.map((h) => h.name), ['Heater1111', 'Heater2222']);
      });
    });

    test('cancelling the search stops the scan', () {
      withRadio((async, radio, bluetooth) {
        final subscription = bluetooth.search().listen((_) {});
        async.flushMicrotasks();
        expect(radio.scanning, isTrue);
        subscription.cancel();
        async.flushMicrotasks();
        expect(radio.scanning, isFalse);
        async.elapse(const Duration(seconds: 20));
        expect(radio.scansStarted, 1);
      });
    });

    test('a scan that cannot start ends the search', () {
      withRadio((async, radio, bluetooth) {
        radio.scanError = StateError('scan failed');
        var done = false;
        bluetooth.search().listen((_) {}, onDone: () => done = true);
        async.flushMicrotasks();
        expect(done, isTrue);
        expect(radio.scanning, isFalse);
      });
    });

    test('searching writes nothing and connects to nothing', () {
      withRadio((async, radio, bluetooth) {
        bluetooth.search().listen((_) {});
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.elapse(const Duration(seconds: 8));
        expect(radio.connects, isEmpty);
        expect(radio.links, isEmpty);
      });
    });
  });

  group('connect', () {
    /// Starts a connection and collects what comes of it.
    ({
      ConnectAttempt attempt,
      List<HeaterConnection> opened,
      List<ConnectFailure> failed,
    })
    start(RadioBluetooth bluetooth) {
      final opened = <HeaterConnection>[];
      final failed = <ConnectFailure>[];
      final attempt = bluetooth.connect(heaterId, hcalory.gatt);
      attempt.connection.then(
        opened.add,
        onError: (Object e) => failed.add(e as ConnectFailure),
      );
      return (attempt: attempt, opened: opened, failed: failed);
    }

    test('waits to hear the heater, stops the scan, then connects', () {
      withRadio((async, radio, bluetooth) {
        final run = start(bluetooth);
        async.flushMicrotasks();
        // Nothing is connected until the heater has been heard.
        expect(radio.scanning, isTrue);
        expect(radio.connects, isEmpty);

        radio.hear(hcaloryAdvert(id: 'someone-else'));
        async.flushMicrotasks();
        expect(radio.connects, isEmpty);

        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        expect(radio.connects, [heaterId]);
        expect(radio.connectedWhileScanning, isFalse);
        expect(run.opened, hasLength(1));
        expect(run.failed, isEmpty);
        expect(radio.scanning, isFalse);
        // Connecting wrote nothing to the heater.
        expect(radio.links.single.writes, isEmpty);
      });
    });

    test('a heater that is not heard is not found', () {
      withRadio((async, radio, bluetooth) {
        final run = start(bluetooth);
        async.elapse(const Duration(seconds: 10));
        expect(run.failed.single.problem, LinkProblem.notFound);
        expect(radio.connects, isEmpty);
        expect(radio.scanning, isFalse);
      });
    });

    test('never asks for permission, and says why it cannot connect', () {
      for (final (state, problem) in [
        (RadioState.off, LinkProblem.bluetoothOff),
        (RadioState.unauthorized, LinkProblem.bluetoothDenied),
        (RadioState.unsupported, LinkProblem.bluetoothUnavailable),
        (RadioState.unknown, LinkProblem.bluetoothUnavailable),
      ]) {
        withRadio((async, radio, bluetooth) {
          final run = start(bluetooth);
          async.flushMicrotasks();
          expect(run.failed.single.problem, problem);
          expect(radio.authorizeAsked, 0);
          expect(radio.scansStarted, 0);
        }, state: state);
      }
    });

    test('a connection the phone cannot make is a failure', () {
      withRadio((async, radio, bluetooth) {
        radio.connectError = const RadioException(RadioFailure.connectFailed);
        final run = start(bluetooth);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        expect(run.failed.single.problem, LinkProblem.connectFailed);
      });
    });

    test('a device without the heater service is not a heater', () {
      withRadio((async, radio, bluetooth) {
        radio.connectError = const RadioException(
          RadioFailure.missingCharacteristic,
        );
        final run = start(bluetooth);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        expect(run.failed.single.problem, LinkProblem.notAHeater);
      });
    });

    test('called off while listening: nothing is connected', () {
      withRadio((async, radio, bluetooth) {
        final run = start(bluetooth);
        async.flushMicrotasks();
        run.attempt.cancel();
        async.flushMicrotasks();
        expect(run.failed.single.cancelled, isTrue);
        expect(radio.scanning, isFalse);
        radio.hear(hcaloryAdvert());
        async.elapse(const Duration(seconds: 20));
        expect(radio.connects, isEmpty);
      });
    });

    test('called off while the phone connects: the link is closed again', () {
      withRadio((async, radio, bluetooth) {
        radio.connectGate = Completer<void>();
        final run = start(bluetooth);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        expect(radio.connects, [heaterId]);
        run.attempt.cancel();
        radio.connectGate!.complete();
        async.flushMicrotasks();
        expect(run.opened, isEmpty);
        expect(run.failed.single.cancelled, isTrue);
        expect(radio.links.single.closed, isTrue);
        expect(radio.links.single.writes, isEmpty);
      });
    });

    test('a search on screen carries on around a connection', () {
      withRadio((async, radio, bluetooth) {
        final results = <List<FoundHeater>>[];
        bluetooth.search().listen(results.add);
        async.flushMicrotasks();
        radio.connectGate = Completer<void>();
        final run = start(bluetooth);
        async.flushMicrotasks();
        // One scan serves both.
        expect(radio.scansStarted, 1);

        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        expect(results.last.single.name, heaterName);
        // While the phone connects, it does not scan.
        expect(radio.scanning, isFalse);
        expect(radio.connectedWhileScanning, isFalse);

        radio.connectGate!.complete();
        async.flushMicrotasks();
        expect(run.opened, hasLength(1));
        // Then the search has its scan back.
        expect(radio.scanning, isTrue);
        expect(radio.scansStarted, 2);
      });
    });

    test('with two heaters, the time the phone spends connecting one is '
        'not counted against the other', () {
      withRadio((async, radio, bluetooth) {
        radio.connectGate = Completer<void>();
        final first = start(bluetooth);
        final second = <Object>[];
        bluetooth
            .connect('test-heater-2', hcalory.gatt)
            .connection
            .then(second.add, onError: second.add);
        async.flushMicrotasks();
        expect(radio.scansStarted, 1);

        // The first is heard and the phone starts connecting it, slowly.
        // The scan is stopped meanwhile, so the second cannot be heard.
        radio.hear(hcaloryAdvert());
        async.elapse(const Duration(seconds: 25));
        expect(radio.connects, [heaterId]);
        expect(radio.scanning, isFalse);
        // Not listening is not "not found".
        expect(second, isEmpty);

        radio.connectGate!.complete();
        radio.connectGate = null;
        async.flushMicrotasks();
        expect(first.opened, hasLength(1));
        expect(radio.scanning, isTrue);
        // The 25 seconds were not listening time: it still has its ten.
        async.elapse(const Duration(seconds: 9));
        expect(second, isEmpty);
        radio.hear(hcaloryAdvert(id: 'test-heater-2'));
        async.flushMicrotasks();
        expect(radio.connects, [heaterId, 'test-heater-2']);
        expect(second.single, isA<HeaterConnection>());
        // Two connections are open at once.
        expect(radio.links.where((link) => !link.closed), hasLength(2));
      });
    });

    test('a heater that is still not heard once the phone listens again is '
        'not found', () {
      withRadio((async, radio, bluetooth) {
        radio.connectGate = Completer<void>();
        start(bluetooth);
        final second = <Object>[];
        bluetooth
            .connect('test-heater-2', hcalory.gatt)
            .connection
            .then(second.add, onError: second.add);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.elapse(const Duration(seconds: 25));
        radio.connectGate!.complete();
        async.elapse(const Duration(seconds: 11));
        expect((second.single as ConnectFailure).problem, LinkProblem.notFound);
        expect(radio.scanning, isFalse);
      });
    });

    test('the connection carries packets both ways and closes', () {
      withRadio((async, radio, bluetooth) {
        final run = start(bluetooth);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        final connection = run.opened.single;
        final link = radio.links.single;

        final heard = <String>[];
        var ended = false;
        connection.notifications.listen(
          (bytes) => heard.add(hexOf(bytes)),
          onDone: () => ended = true,
        );
        link.notify(statusHex(heating25C));
        connection.write(bytesOf(commandHex(pinVector)), withResponse: false);
        async.flushMicrotasks();
        expect(heard, [statusHex(heating25C)]);
        expect(link.writes, [commandHex(pinVector)]);

        connection.close();
        connection.close();
        async.flushMicrotasks();
        expect(link.closed, isTrue);
        expect(ended, isTrue);
      });
    });

    test('a packet longer than the link carries is never handed over', () {
      withRadio((async, radio, bluetooth) {
        final run = start(bluetooth);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        final link = radio.links.single;
        Object? error;
        // 245 bytes on a link that carries 244.
        run.opened.single
            .write(bytesOf('00' * 245), withResponse: false)
            .catchError((Object e) => error = e);
        async.flushMicrotasks();
        expect(error, isStateError);
        expect(link.writes, isEmpty);
      });
    });

    test('a write the phone never answers fails after a few seconds', () {
      withRadio((async, radio, bluetooth) {
        final run = start(bluetooth);
        async.flushMicrotasks();
        radio.hear(hcaloryAdvert());
        async.flushMicrotasks();
        radio.links.single.hangs = true;
        Object? error;
        run.opened.single
            .write(bytesOf(commandHex(buttonOffVector)), withResponse: false)
            .catchError((Object e) => error = e);
        async.elapse(const Duration(seconds: 4));
        expect(error, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(error, isA<TimeoutException>());
      });
    });
  });
}
