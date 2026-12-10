import 'dart:typed_data';

/// Where the phone's Bluetooth stands.
enum RadioState {
  /// Not known yet, or the phone did not say.
  unknown,

  /// The phone has no Bluetooth Low Energy.
  unsupported,

  /// The app is not allowed to use Bluetooth.
  unauthorized,

  /// Bluetooth is switched off.
  off,

  /// Switched on and allowed.
  on,
}

/// One advertisement a scan heard.
class RadioAdvert {
  const RadioAdvert({
    required this.id,
    required this.name,
    required this.serviceUuids,
    required this.rssi,
  });

  /// The identifier the phone gives the device. The same device keeps it
  /// from one scan to the next on the same phone.
  final String id;

  /// The advertised name, when this advertisement carried one.
  final String? name;

  /// The advertised service UUIDs, in full lower-case form.
  final List<String> serviceUuids;

  /// Signal strength in dBm.
  final int rssi;
}

/// What went wrong inside [BleRadio.connect].
enum RadioFailure {
  /// The device has not been heard by a scan since the app started, so the
  /// phone has no handle to connect it by.
  unknownDevice,

  /// The connection could not be made, or broke while it was being set up.
  connectFailed,

  /// The device has no such service or characteristic.
  missingCharacteristic,
}

/// Thrown by [BleRadio.connect].
class RadioException implements Exception {
  const RadioException(this.failure, [this.detail = '']);

  final RadioFailure failure;
  final String detail;

  @override
  String toString() => 'RadioException(${failure.name}): $detail';
}

/// An open connection to one device, with notifications switched on.
abstract interface class RadioLink {
  /// What the notify characteristic sends, one event per notification. It
  /// closes when the connection is gone.
  Stream<Uint8List> get notifications;

  /// The most bytes one write without response can carry on this link.
  int get maxWriteLength;

  Future<void> write(Uint8List bytes, {required bool withResponse});

  /// Disconnects. Safe to call again.
  Future<void> close();
}

/// The phone's Bluetooth radio, in plain Dart types.
///
/// This is the seam the Bluetooth plugin sits behind. `PluginRadio` is the
/// only implementation that touches the plugin, and it is kept as thin as
/// it can be, because it is the one part no test can run. Everything with a
/// decision in it lives in `RadioBluetooth`, on top of this interface, and
/// is tested with a fake radio.
abstract interface class BleRadio {
  /// Where Bluetooth stands now. The first call may wake the radio up,
  /// which on iOS is what shows the system's permission request.
  Future<RadioState> state();

  /// Shows the system's permission request where the system has one to
  /// show on demand (Android), and says whether it was granted. Where it
  /// has none (iOS asks by itself, once) it answers true and [state] tells.
  Future<bool> authorize();

  /// Opens the phone's settings page for this app.
  Future<void> openSettings();

  /// Scans while it is listened to, and stops when the subscription is
  /// cancelled. Only one scan at a time.
  Stream<RadioAdvert> scan();

  /// Connects to the device [id], finds the characteristics [notify] and
  /// [write] in [service], and switches notifications on. Nothing is
  /// written to the device's characteristics. Throws a [RadioException].
  Future<RadioLink> connect(
    String id, {
    required String service,
    required String notify,
    required String write,
  });
}
