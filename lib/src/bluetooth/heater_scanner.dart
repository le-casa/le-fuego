import 'dart:async';

/// How strong a found heater's signal is, as one to three bars.
enum SignalStrength {
  weak(1),
  medium(2),
  strong(3);

  const SignalStrength(this.bars);

  final int bars;
}

/// A heater a search turned up, not yet saved.
class FoundHeater {
  const FoundHeater({
    required this.id,
    required this.name,
    required this.note,
    required this.signal,
    this.simulated = false,
    this.family,
    this.defaultPin,
    this.takesDefaultPin = true,
  });

  /// What tells this heater from every other. For a real heater it is the
  /// identifier the phone gives its Bluetooth device.
  final String id;

  /// The name the heater advertises.
  final String name;

  /// The line under the name, as "Recognised. Ready to add."
  final String note;

  final SignalStrength signal;

  /// Whether this is a made-up heater from [SimulatedScanner]. The app
  /// says so wherever the heater is shown.
  final bool simulated;

  /// The protocol family the heater was recognised as, for a real heater.
  /// Null for a simulated one.
  final String? family;

  /// The PIN to try before the owner is asked for one: for a real heater
  /// the one the heater library gives for its family. Null when there is
  /// none to try, and the PIN is asked for first.
  final String? defaultPin;

  /// For a simulated heater: whether it takes [defaultPin]. A real heater
  /// answers that itself.
  final bool takesDefaultPin;

  @override
  bool operator ==(Object other) =>
      other is FoundHeater &&
      other.id == id &&
      other.name == name &&
      other.note == note &&
      other.signal == signal &&
      other.simulated == simulated &&
      other.family == family &&
      other.defaultPin == defaultPin &&
      other.takesDefaultPin == takesDefaultPin;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    note,
    signal,
    simulated,
    family,
    defaultPin,
    takesDefaultPin,
  );
}

/// The search for heaters nearby.
///
/// The real one is `RadioBluetooth`, over the app's Bluetooth plugin.
/// [SimulatedScanner] finds two made-up heaters, and [WithSimulated] adds
/// them to a real search in a debug or LEFUEGO_DEV build. [NoScanner] is
/// for a build with no radio at all.
abstract interface class HeaterScanner {
  /// Whether this build can search at all. When it cannot, the Add a
  /// heater screen says so instead of looking busy.
  bool get canSearch;

  /// Searches once. The stream gives the heaters found so far each time
  /// there is another, and closes when the search is over. Cancelling the
  /// subscription stops the search.
  Stream<List<FoundHeater>> search();
}

/// A scanner with no radio behind it: it cannot search and finds nothing,
/// so no screen shows hardware that is not there.
class NoScanner implements HeaterScanner {
  const NoScanner();

  @override
  bool get canSearch => false;

  @override
  Stream<List<FoundHeater>> search() => const Stream.empty();
}

/// A scanner that "finds" two simulated heaters, one after the other, so
/// the flow with several heaters can be tried with no hardware. Debug
/// builds and LEFUEGO_DEV builds only; each is labelled as simulated.
///
/// The two take the two ways in. The first takes the usual PIN, so a tap
/// adds it after a moment of "Connecting". The second turns the usual PIN
/// down, so the PIN screen follows and can be tried: any four digits will
/// do there.
class SimulatedScanner implements HeaterScanner {
  const SimulatedScanner({this.step = const Duration(milliseconds: 700)});

  /// The wait before each heater turns up, and before the search ends.
  final Duration step;

  /// The PIN the simulated heaters are tried with first. Made up: the
  /// real one for each family comes from the heater library.
  static const String usualPin = '0000';

  static const List<FoundHeater> heaters = [
    FoundHeater(
      id: 'sim-1',
      name: 'SIM-HEATER-1',
      note: 'Simulated heater, for testing.',
      signal: SignalStrength.strong,
      simulated: true,
      defaultPin: usualPin,
    ),
    FoundHeater(
      id: 'sim-2',
      name: 'SIM-HEATER-2',
      note: 'Simulated, with a PIN of its own.',
      signal: SignalStrength.medium,
      simulated: true,
      defaultPin: usualPin,
      takesDefaultPin: false,
    ),
  ];

  @override
  bool get canSearch => true;

  @override
  Stream<List<FoundHeater>> search() {
    late final StreamController<List<FoundHeater>> out;
    Timer? timer;
    var found = 0;
    void next() {
      if (found == heaters.length) {
        out.close();
        return;
      }
      found++;
      out.add(heaters.sublist(0, found));
      timer = Timer(step, next);
    }

    out = StreamController<List<FoundHeater>>(
      onListen: () => timer = Timer(step, next),
      onCancel: () => timer?.cancel(),
    );
    return out.stream;
  }
}

/// A real search with the simulated heaters listed after whatever it
/// finds. Debug builds and LEFUEGO_DEV builds only: the flow with several
/// heaters can then be tried with no hardware, and each simulated heater
/// is labelled as one.
class WithSimulated implements HeaterScanner {
  const WithSimulated(this.real, {this.simulated = const SimulatedScanner()});

  final HeaterScanner real;
  final SimulatedScanner simulated;

  @override
  bool get canSearch => true;

  @override
  Stream<List<FoundHeater>> search() {
    late final StreamController<List<FoundHeater>> out;
    final subscriptions = <StreamSubscription<List<FoundHeater>>>[];
    var found = const <FoundHeater>[];
    var made = const <FoundHeater>[];
    var open = 2;
    void done() {
      if (--open == 0) out.close();
    }

    out = StreamController<List<FoundHeater>>(
      onListen: () {
        subscriptions.add(
          real.search().listen((heaters) {
            found = heaters;
            out.add([...found, ...made]);
          }, onDone: done),
        );
        subscriptions.add(
          simulated.search().listen((heaters) {
            made = heaters;
            out.add([...found, ...made]);
          }, onDone: done),
        );
      },
      onCancel: () {
        for (final subscription in subscriptions) {
          unawaited(subscription.cancel());
        }
      },
    );
    return out.stream;
  }
}
