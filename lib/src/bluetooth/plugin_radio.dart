import 'dart:async';

import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:flutter/foundation.dart';

import 'radio.dart';

/// The phone's radio through the `bluetooth_low_energy` plugin.
///
/// This file and nothing else in the app names a plugin type, so the
/// plugin can be swapped by writing another [BleRadio].
///
/// No test can run it: it needs a phone's Bluetooth. So it holds no
/// decisions, only calls, and what it does on each platform is written
/// beside the call.
class PluginRadio implements BleRadio {
  CentralManager? _manager;

  /// The devices heard so far, by id. The plugin connects by handle, and
  /// only hands one out with an advertisement.
  final Map<String, Peripheral> _heard = {};

  /// Made on first use, not when the app starts: on iOS making it is what
  /// shows the system's Bluetooth request.
  CentralManager get _central => _manager ??= CentralManager();

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<RadioState> state() async {
    final central = _central;
    var state = central.state;
    if (state == BluetoothLowEnergyState.unknown) {
      // The plugin starts at "unknown" and reports the real state once its
      // platform side is up. On iOS that can wait for the user to answer
      // the system's request.
      try {
        state = (await central.stateChanged.first.timeout(
          const Duration(seconds: 20),
        )).state;
      } on TimeoutException {
        state = central.state;
      }
    }
    return switch (state) {
      BluetoothLowEnergyState.unknown => RadioState.unknown,
      BluetoothLowEnergyState.unsupported => RadioState.unsupported,
      BluetoothLowEnergyState.unauthorized => RadioState.unauthorized,
      BluetoothLowEnergyState.poweredOff => RadioState.off,
      BluetoothLowEnergyState.poweredOn => RadioState.on,
    };
  }

  @override
  Future<bool> authorize() async {
    // Only Android has a request to show on demand. iOS showed its own
    // when the manager was made, and the plugin throws if asked.
    if (!_android) return true;
    return _central.authorize();
  }

  @override
  Future<void> openSettings() => _central.showAppSettings();

  @override
  Stream<RadioAdvert> scan() {
    late final StreamController<RadioAdvert> out;
    StreamSubscription<DiscoveredEventArgs>? heard;
    out = StreamController<RadioAdvert>(
      onListen: () async {
        final central = _central;
        heard = central.discovered.listen((event) {
          final id = event.peripheral.uuid.toString();
          _heard[id] = event.peripheral;
          final name = event.advertisement.name;
          out.add(
            RadioAdvert(
              id: id,
              name: name == null || name.isEmpty ? null : name,
              serviceUuids: [
                for (final uuid in event.advertisement.serviceUUIDs)
                  uuid.toString().toLowerCase(),
              ],
              rssi: event.rssi,
            ),
          );
        });
        try {
          await central.startDiscovery().timeout(_platformLimit);
        } on Object catch (e, stack) {
          if (!out.isClosed) out.addError(e, stack);
        }
      },
      onCancel: () async {
        await heard?.cancel();
        try {
          await _central.stopDiscovery().timeout(_platformLimit);
        } on Object catch (e) {
          debugPrint('radio: the scan did not stop cleanly: $e');
        }
      },
    );
    return out.stream;
  }

  @override
  Future<RadioLink> connect(
    String id, {
    required String service,
    required String notify,
    required String write,
  }) async {
    final peripheral = _heard[id];
    if (peripheral == null) {
      throw const RadioException(RadioFailure.unknownDevice);
    }
    final central = _central;
    try {
      // Android gives up on a connection by itself after 30 s, and a
      // connect cut short before that leaves a client behind in the
      // plugin, so wait just past it. iOS never gives up, so it is cut.
      await central
          .connect(peripheral)
          .timeout(Duration(seconds: _android ? 32 : 15));
    } on Object catch (e) {
      await _drop(central, peripheral);
      throw RadioException(RadioFailure.connectFailed, '$e');
    }
    _PluginLink? link;
    try {
      if (_android) {
        // Android stays at 20 bytes a packet unless asked; iOS asks by
        // itself. Without this a longer packet would be cut short, so a
        // failure here fails the connection.
        await central
            .requestMTU(peripheral, mtu: 512)
            .timeout(const Duration(seconds: 5));
      }
      final services = await central
          .discoverGATT(peripheral)
          .timeout(const Duration(seconds: 15));
      final notifyFrom = _find(services, service, notify);
      final writeTo = _find(services, service, write);
      if (notifyFrom == null || writeTo == null) {
        throw RadioException(
          RadioFailure.missingCharacteristic,
          'no $notify or $write in $service',
        );
      }
      final maxWrite = await central
          .getMaximumWriteLength(
            peripheral,
            type: GATTCharacteristicWriteType.withoutResponse,
          )
          .timeout(const Duration(seconds: 5));
      // Listening starts before notifications are switched on, so none is
      // missed.
      link = _PluginLink(central, peripheral, notifyFrom, writeTo, maxWrite);
      await central
          .setCharacteristicNotifyState(peripheral, notifyFrom, state: true)
          .timeout(const Duration(seconds: 10));
      return link;
    } on RadioException {
      await link?._end();
      await _drop(central, peripheral);
      rethrow;
    } on Object catch (e) {
      await link?._end();
      await _drop(central, peripheral);
      throw RadioException(RadioFailure.connectFailed, '$e');
    }
  }

  static GATTCharacteristic? _find(
    List<GATTService> services,
    String service,
    String characteristic,
  ) {
    final serviceId = UUID.fromString(service);
    final characteristicId = UUID.fromString(characteristic);
    for (final s in services) {
      if (s.uuid != serviceId) continue;
      for (final c in s.characteristics) {
        if (c.uuid == characteristicId) return c;
      }
    }
    return null;
  }

  /// A start or stop of the scan that never returns would hold up every
  /// later one.
  static const Duration _platformLimit = Duration(seconds: 10);
}

/// Disconnects without waiting for ever: iOS answers a disconnect only
/// when the link really goes down.
Future<void> _drop(CentralManager central, Peripheral peripheral) async {
  try {
    await central.disconnect(peripheral).timeout(const Duration(seconds: 5));
  } on Object catch (e) {
    debugPrint('radio: disconnect: $e');
  }
}

class _PluginLink implements RadioLink {
  _PluginLink(
    this._central,
    this._peripheral,
    GATTCharacteristic notifyFrom,
    this._writeTo,
    this.maxWriteLength,
  ) {
    _notified = _central.characteristicNotified.listen((event) {
      if (event.peripheral == _peripheral &&
          event.characteristic.uuid == notifyFrom.uuid &&
          !_out.isClosed) {
        _out.add(event.value);
      }
    });
    _states = _central.connectionStateChanged.listen((event) {
      if (event.peripheral == _peripheral &&
          event.state == ConnectionState.disconnected) {
        unawaited(_end());
      }
    });
  }

  final CentralManager _central;
  final Peripheral _peripheral;
  final GATTCharacteristic _writeTo;
  final StreamController<Uint8List> _out = StreamController<Uint8List>();
  late final StreamSubscription<GATTCharacteristicNotifiedEventArgs> _notified;
  late final StreamSubscription<PeripheralConnectionStateChangedEventArgs>
  _states;
  Future<void>? _closing;

  @override
  final int maxWriteLength;

  @override
  Stream<Uint8List> get notifications => _out.stream;

  @override
  Future<void> write(Uint8List bytes, {required bool withResponse}) =>
      _central.writeCharacteristic(
        _peripheral,
        _writeTo,
        value: bytes,
        type: withResponse
            ? GATTCharacteristicWriteType.withResponse
            : GATTCharacteristicWriteType.withoutResponse,
      );

  /// Stops listening and closes [notifications], which is how the session
  /// on top learns that the connection is gone.
  Future<void> _end() async {
    await _notified.cancel();
    await _states.cancel();
    if (!_out.isClosed) unawaited(_out.close());
  }

  @override
  Future<void> close() => _closing ??= () async {
    await _end();
    await _drop(_central, _peripheral);
  }();
}
