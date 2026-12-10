/// What the phone said when the app asked to use Bluetooth.
enum BluetoothAnswer {
  /// Allowed and switched on: the app can search and connect.
  allowed,

  /// The user, or the phone's settings, said no.
  denied,

  /// Allowed, but Bluetooth is switched off.
  off,

  /// The phone has no Bluetooth the app can use, or it did not answer.
  unavailable,
}

/// The phone's permission to use Bluetooth.
///
/// The real one is `RadioBluetooth`, over the app's Bluetooth plugin.
/// [NoBluetoothAccess] is for a build or a test with no radio.
abstract interface class BluetoothAccess {
  /// Asks for permission if the phone has not been asked before, and says
  /// where the app stands. Safe to call again: once the user has answered,
  /// it only reports the answer.
  Future<BluetoothAnswer> request();

  /// Opens the phone's own settings page for this app, where a refused
  /// permission can be given after all.
  Future<void> openSettings();
}

/// Bluetooth access with no radio behind it: nothing is asked of the phone
/// and the answer is yes.
class NoBluetoothAccess implements BluetoothAccess {
  const NoBluetoothAccess();

  @override
  Future<BluetoothAnswer> request() async => BluetoothAnswer.allowed;

  @override
  Future<void> openSettings() async {}
}
