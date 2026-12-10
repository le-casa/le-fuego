import 'package:aio_cdh_dart/aio_cdh_dart.dart';

import 'heater_driver.dart';

/// The byte pipe to one connected heater: the library's [ByteTransport],
/// and the way to hang up.
abstract interface class HeaterConnection implements ByteTransport {
  /// Disconnects. After this [notifications] is closed. Calling it again
  /// does nothing.
  Future<void> close();
}

/// Thrown when a connection to a heater could not be made.
class ConnectFailure implements Exception {
  const ConnectFailure(this.problem, [this.detail = '']) : cancelled = false;

  /// The attempt was called off by whoever started it.
  const ConnectFailure.cancelled()
    : problem = LinkProblem.lost,
      detail = 'cancelled',
      cancelled = true;

  final LinkProblem problem;

  /// Whether the attempt was called off, not failed.
  final bool cancelled;

  /// What the phone's Bluetooth said, for a developer. Not shown.
  final String detail;

  @override
  String toString() => 'ConnectFailure(${problem.name}): $detail';
}

/// One try at connecting, which can be called off.
class ConnectAttempt {
  ConnectAttempt(this.connection, this._cancel);

  /// Completes with the open connection, or with a [ConnectFailure].
  /// After [cancel] it completes with a failure and nothing stays
  /// connected.
  final Future<HeaterConnection> connection;

  final void Function() _cancel;

  /// Calls the attempt off. Safe to call at any time, and again.
  void cancel() => _cancel();
}

/// Connects to a heater a search has found, or found on an earlier run.
///
/// Connecting sends nothing to the heater: it opens the Bluetooth link and
/// switches the heater's notifications on. Everything written afterwards
/// comes from the library's session.
abstract interface class HeaterConnector {
  /// Starts connecting to the heater [id] over the characteristics in
  /// [gatt]. It never asks for Bluetooth permission by itself.
  ConnectAttempt connect(String id, GattPipe gatt);
}

/// A connector with no radio behind it: every attempt fails at once.
class NoConnector implements HeaterConnector {
  const NoConnector();

  @override
  ConnectAttempt connect(String id, GattPipe gatt) => ConnectAttempt(
    Future<HeaterConnection>.error(
      const ConnectFailure(LinkProblem.bluetoothUnavailable),
    ),
    () {},
  );
}
