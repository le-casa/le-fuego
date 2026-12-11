import 'dart:async';

import 'package:flutter/foundation.dart';

import 'bluetooth_access.dart';
import 'heater_connector.dart';
import 'heater_driver.dart';
import 'heater_scanner.dart';
import 'radio.dart';

/// The app's Bluetooth, on a [BleRadio]: the permission request, the
/// search for heaters and the connection to one.
///
/// Every decision is made here and none in the radio, so all of it runs in
/// tests against a fake radio.
///
/// It never writes to a heater. A search listens, and a connection is
/// opened with notifications switched on; what is written over it comes
/// from the library's session.
class RadioBluetooth
    implements BluetoothAccess, HeaterScanner, HeaterConnector {
  RadioBluetooth(
    this.radio, {
    this.drivers = HeaterDriver.all,
    this.searchFor = const Duration(seconds: 8),
    this.findFor = const Duration(seconds: 10),
    this.settleStep = const Duration(milliseconds: 200),
    this.settleTries = 10,
    this.writeLimit = const Duration(seconds: 5),
  });

  final BleRadio radio;

  /// The protocol families an advertisement is scored against.
  final List<HeaterDriver> drivers;

  /// How long one search listens.
  final Duration searchFor;

  /// How long a connection waits to hear the heater before giving up.
  final Duration findFor;

  /// After a permission is given, the radio is asked again this often,
  /// [settleTries] times at most, until it has noticed.
  final Duration settleStep;
  final int settleTries;

  /// How long one write may take before it counts as failed.
  final Duration writeLimit;

  // Permission -----------------------------------------------------------

  @override
  Future<BluetoothAnswer> request() async {
    try {
      var state = await radio.state();
      if (state == RadioState.unauthorized) {
        if (!await radio.authorize()) return BluetoothAnswer.denied;
        // The radio takes a moment to see a permission that was just given.
        for (
          var i = 0;
          i < settleTries && state == RadioState.unauthorized;
          i++
        ) {
          await Future<void>.delayed(settleStep);
          state = await radio.state();
        }
      }
      return switch (state) {
        RadioState.on => BluetoothAnswer.allowed,
        RadioState.off => BluetoothAnswer.off,
        RadioState.unauthorized => BluetoothAnswer.denied,
        RadioState.unsupported ||
        RadioState.unknown => BluetoothAnswer.unavailable,
      };
    } on Exception catch (e) {
      debugPrint('bluetooth: request failed: $e');
      return BluetoothAnswer.unavailable;
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await radio.openSettings();
    } on Exception catch (e) {
      debugPrint('bluetooth: settings did not open: $e');
    }
  }

  // The one scan ---------------------------------------------------------

  // The phone scans once however many are listening: a search on screen
  // and a connection looking for its heater share it. It stops when nobody
  // listens, and while a connection is being opened.

  final Set<_ScanUser> _users = {};
  StreamSubscription<RadioAdvert>? _scan;
  int _paused = 0;
  Future<void> _scanWork = Future<void>.value();

  void _join(_ScanUser user) {
    _users.add(user);
    unawaited(_syncScan());
  }

  void _leave(_ScanUser user) {
    if (_users.remove(user)) unawaited(_syncScan());
  }

  /// Starts or stops the scan to match who is listening. Starts and stops
  /// run one after the other, never across each other.
  Future<void> _syncScan() {
    final done = _scanWork.then((_) async {
      final wanted = _users.isNotEmpty && _paused == 0;
      if (wanted && _scan == null) {
        _scan = radio.scan().listen(
          (advert) {
            for (final user in _users.toList()) {
              user.heard(advert);
            }
          },
          onError: (Object e) {
            debugPrint('bluetooth: the scan failed: $e');
            final scan = _scan;
            _scan = null;
            unawaited(scan?.cancel());
            for (final user in _users.toList()) {
              user.failed();
            }
          },
        );
      } else if (!wanted && _scan != null) {
        final scan = _scan!;
        _scan = null;
        await scan.cancel();
      }
    });
    _scanWork = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  // Search ---------------------------------------------------------------

  @override
  bool get canSearch => true;

  @override
  Stream<List<FoundHeater>> search() {
    late final StreamController<List<FoundHeater>> out;
    final seen = <String, _Seen>{};
    var listed = const <FoundHeater>[];
    Timer? timer;
    late final _ScanUser user;

    void finish() {
      timer?.cancel();
      _leave(user);
      if (!out.isClosed) unawaited(out.close());
    }

    user = _ScanUser(
      heard: (advert) {
        seen.putIfAbsent(advert.id, _Seen.new).take(advert);
        final next = [
          for (final MapEntry(key: id, value: device) in seen.entries)
            ?device.found(id, drivers),
        ];
        if (!listEquals(next, listed)) {
          listed = next;
          out.add(next);
        }
      },
      failed: finish,
    );
    out = StreamController<List<FoundHeater>>(
      onListen: () {
        timer = Timer(searchFor, finish);
        _join(user);
      },
      onCancel: () {
        timer?.cancel();
        _leave(user);
      },
    );
    return out.stream;
  }

  // Connect --------------------------------------------------------------

  Future<void> _connectWork = Future<void>.value();

  @override
  ConnectAttempt connect(String id, GattPipe gatt) {
    final attempt = _Attempt();
    return ConnectAttempt(_connect(id, gatt, attempt), attempt.cancel);
  }

  Future<HeaterConnection> _connect(
    String id,
    GattPipe gatt,
    _Attempt attempt,
  ) async {
    // Never asks: a connection made by itself must not put a permission
    // request on the screen.
    final RadioState state;
    try {
      state = await radio.state();
    } on Exception catch (e) {
      throw ConnectFailure(LinkProblem.bluetoothUnavailable, '$e');
    }
    switch (state) {
      case RadioState.on:
        break;
      case RadioState.off:
        throw const ConnectFailure(LinkProblem.bluetoothOff);
      case RadioState.unauthorized:
        throw const ConnectFailure(LinkProblem.bluetoothDenied);
      case RadioState.unsupported || RadioState.unknown:
        throw const ConnectFailure(LinkProblem.bluetoothUnavailable);
    }
    attempt.check();

    // The phone can only connect a device a scan has heard since the app
    // started, and hearing it now also says it is in reach.
    await _hear(id, attempt);

    // One connection is opened at a time, with the scan stopped: some
    // phones fail to connect while they scan.
    final previous = _connectWork;
    final finished = Completer<void>();
    _connectWork = finished.future;
    await previous;
    try {
      attempt.check();
      _pause();
      try {
        await _syncScan();
        final link = await radio.connect(
          id,
          service: gatt.service,
          notify: gatt.notify,
          write: gatt.write,
        );
        if (attempt.cancelled) {
          await link.close();
          throw const ConnectFailure.cancelled();
        }
        return _Connection(link, writeLimit);
      } on RadioException catch (e) {
        throw ConnectFailure(switch (e.failure) {
          RadioFailure.missingCharacteristic => LinkProblem.notAHeater,
          RadioFailure.unknownDevice => LinkProblem.notFound,
          RadioFailure.connectFailed => LinkProblem.connectFailed,
        }, e.detail);
      } finally {
        _resume();
        unawaited(_syncScan());
      }
    } finally {
      finished.complete();
    }
  }

  /// The scan stops while a connection is opened. Whoever is waiting to
  /// hear a heater is told, so the time the phone was not listening is not
  /// counted against that heater: with several heaters saved, one may be
  /// connecting while another is still being listened for.
  void _pause() {
    if (_paused++ > 0) return;
    for (final user in _users.toList()) {
      user.paused?.call();
    }
  }

  void _resume() {
    if (--_paused > 0) return;
    for (final user in _users.toList()) {
      user.resumed?.call();
    }
  }

  /// How finely the time spent listening for a heater is counted.
  static const Duration _listenStep = Duration(milliseconds: 250);

  /// Completes when the scan hears the device [id], and fails when the
  /// phone has listened for [findFor] without it or the attempt is called
  /// off.
  Future<void> _hear(String id, _Attempt attempt) {
    final done = Completer<void>();
    Timer? timer;
    late final _ScanUser user;

    void end([ConnectFailure? failure]) {
      if (done.isCompleted) return;
      timer?.cancel();
      _leave(user);
      attempt.onCancel = null;
      if (failure == null) {
        done.complete();
      } else {
        done.completeError(failure);
      }
    }

    // Only the time the phone is really listening counts towards "not
    // found", so it is counted in short steps that stop with the scan.
    var left = findFor;
    void listenFor() {
      timer?.cancel();
      final step = left < _listenStep ? left : _listenStep;
      timer = Timer(step, () {
        left -= step;
        if (left <= Duration.zero) {
          end(const ConnectFailure(LinkProblem.notFound));
        } else {
          listenFor();
        }
      });
    }

    user = _ScanUser(
      heard: (advert) {
        if (advert.id == id) end();
      },
      failed: () => end(
        const ConnectFailure(LinkProblem.connectFailed, 'the scan failed'),
      ),
      // Not listening is not "not found": the count stops with the scan
      // and goes on when it does.
      paused: () => timer?.cancel(),
      resumed: () {
        if (!done.isCompleted) listenFor();
      },
    );
    if (_paused == 0) listenFor();
    attempt.onCancel = () => end(const ConnectFailure.cancelled());
    _join(user);
    return done.future;
  }
}

/// Someone listening to the shared scan.
class _ScanUser {
  _ScanUser({
    required this.heard,
    required this.failed,
    this.paused,
    this.resumed,
  });

  final void Function(RadioAdvert advert) heard;

  /// The scan could not run. The user is told once and hears nothing more.
  final void Function() failed;

  /// The scan stopped for a connection to be opened, and started again.
  final void Function()? paused;
  final void Function()? resumed;
}

/// One connect attempt's "called off" flag.
class _Attempt {
  bool cancelled = false;
  void Function()? onCancel;

  void cancel() {
    if (cancelled) return;
    cancelled = true;
    onCancel?.call();
  }

  void check() {
    if (cancelled) throw const ConnectFailure.cancelled();
  }
}

/// What a search has heard from one device so far. A heater does not put
/// its name in every advertisement, so the parts are kept as they come.
class _Seen {
  String? name;
  final Set<String> services = {};
  int rssi = -127;

  void take(RadioAdvert advert) {
    final heard = advert.name;
    if (heard != null && heard.isNotEmpty) name = heard;
    services.addAll(advert.serviceUuids);
    if (advert.rssi > rssi) rssi = advert.rssi;
  }

  /// This device as a found heater, or null when no driver recognises it.
  FoundHeater? found(String id, List<HeaterDriver> drivers) {
    HeaterDriver? best;
    var bestScore = 0;
    for (final driver in drivers) {
      final score = driver.score(serviceUuids: services, localName: name);
      if (score > bestScore) {
        best = driver;
        bestScore = score;
      }
    }
    if (best == null || bestScore < HeaterDriver.listedFrom) return null;
    return FoundHeater(
      id: id,
      name: name ?? best.label,
      note: 'Recognised. Ready to add.',
      signal: rssi >= -65
          ? SignalStrength.strong
          : (rssi >= -80 ? SignalStrength.medium : SignalStrength.weak),
      family: best.family,
      defaultPin: best.defaultPin,
    );
  }
}

class _Connection implements HeaterConnection {
  _Connection(this._link, this._writeLimit);

  final RadioLink _link;
  final Duration _writeLimit;
  Future<void>? _closing;

  @override
  Stream<Uint8List> get notifications => _link.notifications;

  @override
  Future<void> write(Uint8List bytes, {required bool withResponse}) {
    // A packet that does not fit is never handed over: a phone may cut it
    // short and send the rest of it nowhere.
    if (bytes.length > _link.maxWriteLength) {
      return Future<void>.error(
        StateError(
          'A ${bytes.length}-byte packet does not fit this link, which '
          'carries ${_link.maxWriteLength}.',
        ),
      );
    }
    return _link.write(bytes, withResponse: withResponse).timeout(_writeLimit);
  }

  @override
  Future<void> close() => _closing ??= _link.close();
}
