/// The phone's permission to use Bluetooth.
///
/// The app has no Bluetooth plugin yet, so the only one there is,
/// [NoBluetoothAccess], asks nothing and says yes. The real one will show
/// the system's request here.
abstract interface class BluetoothAccess {
  /// Asks for permission if the phone has not been asked before, and says
  /// whether the app may use Bluetooth. Safe to call again: once the user
  /// has answered, it only reports the answer.
  Future<bool> request();
}

/// The stand-in until there is a Bluetooth plugin: nothing is asked of the
/// phone and the answer is yes.
class NoBluetoothAccess implements BluetoothAccess {
  const NoBluetoothAccess();

  @override
  Future<bool> request() async => true;
}
