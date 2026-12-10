import 'package:aio_cdh_dart/aio_cdh_dart.dart';

/// The service and the two characteristics a heater is talked to through.
/// Bluetooth UUIDs in their full, lower-case form.
class GattPipe {
  const GattPipe({
    required this.service,
    required this.notify,
    required this.write,
  });

  final String service;

  /// The characteristic the heater's notifications come from.
  final String notify;

  /// The characteristic commands are written to.
  final String write;
}

/// Why a session with a real heater is not up.
enum LinkProblem {
  /// Bluetooth is switched off on the phone.
  bluetoothOff,

  /// The app is not allowed to use Bluetooth.
  bluetoothDenied,

  /// The phone has no Bluetooth the app can use, or it did not answer.
  bluetoothUnavailable,

  /// The heater was not heard nearby.
  notFound,

  /// The heater was heard but the connection could not be made.
  connectFailed,

  /// The device connected but does not have the heater's service.
  notAHeater,

  /// The heater answered the PIN with a refusal.
  pinRefused,

  /// The heater took the connection and then said nothing, or dropped it,
  /// before its first reading. A wrong PIN may look like this too: what a
  /// heater does with one has not been seen.
  noAnswer,

  /// The link was up and then went away.
  lost,
}

/// A session a driver opened over a connection, and how to ask it why its
/// link went away.
typedef OpenedSession = ({
  HeaterSession session,
  LinkProblem Function() whyLost,
});

/// How sure the wording of a fault can be.
enum ErrorMeanings {
  /// The driver's fault categories are what the heater means.
  established,

  /// The heater reports a code, but what each code means is not
  /// established: the category is a lead, not a fact.
  unconfirmed,
}

/// Everything the app needs to know about one protocol family. All of it
/// comes from the heater library; nothing here knows a frame.
class HeaterDriver {
  const HeaterDriver({
    required this.family,
    required this.label,
    required this.gatt,
    required this.capabilities,
    required this.errorMeanings,
    required this.score,
    required this.open,
    required this.countsInFahrenheit,
  });

  /// The family's name, as the library's sessions give it and as a saved
  /// heater keeps it.
  final String family;

  /// What a heater of this family is called until it has a name of its
  /// own: in the list of found heaters when an advertisement carried no
  /// name.
  final String label;

  final GattPipe gatt;

  /// What a heater of this family can be asked to do.
  final HeaterCapabilities capabilities;

  final ErrorMeanings errorMeanings;

  /// How much an advertisement looks like this family, 0 to 100.
  final int Function({
    required Iterable<String> serviceUuids,
    required String? localName,
  })
  score;

  /// Opens the library's session over a connected [transport].
  final OpenedSession Function(
    ByteTransport transport, {
    required String pin,
    required String name,
  })
  open;

  /// Whether the heater behind [session] counts its target in whole
  /// degrees Fahrenheit (true) or Celsius (false), or null when the
  /// session does not say. The library takes and gives Celsius either
  /// way; this only tells the app how big the heater's own step is.
  final bool? Function(HeaterSession session) countsInFahrenheit;

  /// An advertisement is listed once it scores this much: the heater's own
  /// service was advertised. A matching name alone scores less, and is not
  /// enough to offer a connection on.
  static const int listedFrom = 50;

  /// The driver for [family], or null when this version has none.
  static HeaterDriver? of(String? family) {
    for (final driver in all) {
      if (driver.family == family) return driver;
    }
    return null;
  }

  /// Every driver this version has.
  static const List<HeaterDriver> all = [hcalory];

  /// Hcalory's own Bluetooth module. See the library's
  /// `docs/protocols/hcalory.md` for what the driver rests on.
  static const HeaterDriver hcalory = HeaterDriver(
    family: 'hcalory',
    label: 'Hcalory heater',
    gatt: GattPipe(
      service: HcaloryGatt.service,
      notify: HcaloryGatt.notify,
      write: HcaloryGatt.write,
    ),
    capabilities: HcalorySession.heaterCapabilities,
    // The library's notes: the codes E01 to E11 are known, what each one
    // means is not, and no fault has been captured on a heater.
    errorMeanings: ErrorMeanings.unconfirmed,
    score: _scoreHcalory,
    open: _openHcalory,
    countsInFahrenheit: _hcaloryCountsInFahrenheit,
  );
}

int _scoreHcalory({
  required Iterable<String> serviceUuids,
  required String? localName,
}) =>
    scoreHcaloryAdvertisement(serviceUuids: serviceUuids, localName: localName);

OpenedSession _openHcalory(
  ByteTransport transport, {
  required String pin,
  required String name,
}) {
  final session = HcalorySession(
    transport,
    pin: pin,
    description: HeaterDescription(family: 'hcalory', displayName: name),
  );
  return (
    session: session,
    whyLost: () => switch (session.linkLoss) {
      HcaloryLinkLoss.pinRefused => LinkProblem.pinRefused,
      HcaloryLinkLoss.pinNotSent ||
      HcaloryLinkLoss.noStatus => LinkProblem.noAnswer,
      // A link that closes before the first reading never came up.
      HcaloryLinkLoss.transportClosed =>
        session.status == null ? LinkProblem.noAnswer : LinkProblem.lost,
      HcaloryLinkLoss.statusStopped || null => LinkProblem.lost,
    },
  );
}

bool? _hcaloryCountsInFahrenheit(HeaterSession session) {
  if (session is! HcalorySession) return null;
  return switch (session.status?.temperatureUnit) {
    null => null,
    HcaloryTemperatureUnit.celsius => false,
    HcaloryTemperatureUnit.fahrenheit => true,
  };
}
