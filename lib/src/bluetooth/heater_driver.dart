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

  /// The PIN was sent and the heater neither accepted nor refused it: it
  /// said nothing, or the connection went away, before its first reading.
  /// A wrong PIN may look like this, and so may a heater at the edge of
  /// reach: what a heater does with a wrong PIN has not been seen. It is
  /// counted as a PIN that was not taken, which is the careful reading.
  noAnswer,

  /// The link was up and then went away, or went away after the heater had
  /// accepted the PIN.
  lost;

  /// Whether this is a PIN the heater did not take, as far as the library
  /// can tell: an outright refusal, or no answer to the PIN at all. These
  /// are the tries that are counted and limited; see `RealHeaterSession`.
  bool get aboutThePin =>
      this == LinkProblem.pinRefused || this == LinkProblem.noAnswer;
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
    required this.defaultPin,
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

  /// The PIN to try before asking the owner for one, as the library gives
  /// it for this family. Null when the library knows none: then the PIN is
  /// asked for first.
  final String? defaultPin;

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
    defaultPin: HcalorySession.defaultPin,
    capabilities: HcalorySession.heaterCapabilities,
    // The library's meanings for E01 to E10 are the maker's own table,
    // from its manual, and E08 has been seen on a heater: its controller
    // showed E08 while the heater sent code 8, a flame-out. E11, a carbon
    // monoxide alarm, is from another project's source alone; taking it
    // at its word is the careful reading.
    errorMeanings: ErrorMeanings.established,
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
    // What the library can tell about a PIN that was not taken: an answer
    // other than "accepted" is a refusal (known from a source, never
    // captured); "accepted" seen means whatever went wrong after it was not
    // the PIN; and a link that ends before either, with no reading, could
    // be a wrong PIN the heater ignored or a heater out of reach. That last
    // case counts as a PIN that was not taken.
    whyLost: () => switch (session.linkLoss) {
      HcaloryLinkLoss.pinRefused => LinkProblem.pinRefused,
      HcaloryLinkLoss.pinNotSent => LinkProblem.noAnswer,
      HcaloryLinkLoss.noStatus || HcaloryLinkLoss.transportClosed =>
        _hcalorySignedIn(session) ? LinkProblem.lost : LinkProblem.noAnswer,
      HcaloryLinkLoss.statusStopped || null => LinkProblem.lost,
    },
  );
}

/// Whether the heater let the session in: it said the PIN was accepted, or
/// it sent a reading, which it does not do before the PIN.
bool _hcalorySignedIn(HcalorySession session) =>
    session.pinAccepted || session.status != null;

bool? _hcaloryCountsInFahrenheit(HeaterSession session) {
  if (session is! HcalorySession) return null;
  return switch (session.status?.temperatureUnit) {
    null => null,
    HcaloryTemperatureUnit.celsius => false,
    HcaloryTemperatureUnit.fahrenheit => true,
  };
}
