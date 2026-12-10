import 'dart:async';
import 'dart:convert';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bluetooth/bluetooth_access.dart';
import '../bluetooth/heater_connector.dart';
import '../bluetooth/heater_driver.dart';
import '../bluetooth/heater_scanner.dart';
import '../bluetooth/real_heater_session.dart';
import '../heater/heater_view.dart';
import '../heater/run_clock.dart';
import 'routes.dart';
import 'saved_heater.dart';

/// Light, dark, or whatever the phone is set to.
enum Appearance { system, light, dark }

/// Opens the session for a saved demo or simulated heater.
typedef SessionOpener = HeaterSession Function(SavedHeater heater);

/// Opens a web page outside the app, and says whether it could.
typedef LinkOpener = Future<bool> Function(Uri url);

/// A saved heater's open session and the clock that counts its run time.
/// Both live as long as the heater is saved and the app runs, so a visit
/// to another screen loses neither.
class LiveHeater {
  LiveHeater(this.session, {this.driver, this.now = DateTime.now})
    : clock = RunClock(session.state.phase, now: now) {
    _changes = session.states.listen((state) => clock.update(state.phase));
    _links = session.linkChanges.listen(_onLink);
    _seen = session.link == HeaterLink.connected;
  }

  /// A run cannot have ended and another begun in less than this, so a
  /// heater back within it is still on the run the clock was counting.
  static const Duration sameRunWithin = Duration(seconds: 60);

  final HeaterSession session;

  /// The driver of a real heater. Null for a demo or simulated one.
  final HeaterDriver? driver;

  final DateTime Function() now;
  final RunClock clock;
  late final StreamSubscription<HeaterState> _changes;
  late final StreamSubscription<HeaterLink> _links;

  /// When the link went away. A real heater starts out of sight.
  DateTime? _outSince;
  bool _seen = false;

  /// The session as a real heater's, or null for a demo or simulated one.
  RealHeaterSession? get real {
    final session = this.session;
    return session is RealHeaterSession ? session : null;
  }

  /// The unit the heater itself counts its target in, when its driver
  /// says.
  TemperatureUnit? get heaterUnit {
    final inner = real?.inner;
    if (inner == null) return null;
    return switch (driver?.countsInFahrenheit(inner)) {
      null => null,
      false => TemperatureUnit.celsius,
      true => TemperatureUnit.fahrenheit,
    };
  }

  /// The run clock only knows what the app saw. After the heater has been
  /// out of sight for a while, or when it is first seen, a run that is
  /// under way has a start nobody saw.
  void _onLink(HeaterLink link) {
    switch (link) {
      case HeaterLink.connecting:
        break;
      case HeaterLink.lost:
        _outSince ??= now();
      case HeaterLink.connected:
        final out = _outSince;
        _outSince = null;
        final briefly = out != null && now().difference(out) < sameRunWithin;
        if (!_seen || (out != null && !briefly)) {
          clock.reseed(session.state.phase);
        } else {
          clock.update(session.state.phase);
        }
        _seen = true;
    }
  }

  Future<void> close() async {
    // All are started at once, so the session's timers stop right away.
    final cancelled = _changes.cancel();
    final unlinked = _links.cancel();
    final closed = session.close();
    await cancelled;
    await unlinked;
    await closed;
  }
}

/// Everything the app remembers and where in it the user is: the saved
/// heaters, the two display settings, and the stack of screens.
///
/// The heaters and the settings are kept in the phone's preferences and
/// read back when the app starts.
class AppModel extends ChangeNotifier {
  AppModel({
    required this.preferences,
    this.scanner = const NoScanner(),
    this.bluetooth = const NoBluetoothAccess(),
    this.connector = const NoConnector(),
    SessionOpener? openSession,
    LinkOpener? openLink,
  }) : _openSession = openSession ?? _simulatedSession,
       _openLink = openLink ?? _launch {
    _read();
    _stack = _home();
    _syncLinks();
  }

  /// Reads the saved heaters and settings from the phone.
  static Future<AppModel> load({
    HeaterScanner scanner = const NoScanner(),
    BluetoothAccess bluetooth = const NoBluetoothAccess(),
    HeaterConnector connector = const NoConnector(),
  }) async => AppModel(
    preferences: await SharedPreferences.getInstance(),
    scanner: scanner,
    bluetooth: bluetooth,
    connector: connector,
  );

  static const String demoId = 'demo';
  static const String demoName = 'Demo heater';

  static const String _heatersKey = 'heaters';
  static const String _unitKey = 'unit';
  static const String _appearanceKey = 'appearance';

  /// Where the heaters and the settings are kept between runs.
  final SharedPreferences preferences;

  /// The search for heaters nearby.
  final HeaterScanner scanner;

  /// The phone's permission to use Bluetooth.
  final BluetoothAccess bluetooth;

  /// Connects to a real heater.
  final HeaterConnector connector;

  final SessionOpener _openSession;
  final LinkOpener _openLink;

  final List<SavedHeater> _heaters = [];
  final Map<String, LiveHeater> _live = {};

  /// The session of a found heater whose PIN is being checked, before the
  /// heater is saved.
  RealHeaterSession? _trial;
  bool _foreground = true;
  TemperatureUnit _unit = TemperatureUnit.celsius;
  Appearance _appearance = Appearance.system;
  List<AppRoute> _stack = const [];

  // Saved state ----------------------------------------------------------

  List<SavedHeater> get heaters => List.unmodifiable(_heaters);
  TemperatureUnit get unit => _unit;
  Appearance get appearance => _appearance;

  /// Whether the header of a heater's screen leads back to the list of all
  /// heaters. With one heater there is no list, and it leads to Add a
  /// heater instead.
  bool get several => _heaters.length >= 2;

  SavedHeater? heater(String id) {
    for (final heater in _heaters) {
      if (heater.id == id) return heater;
    }
    return null;
  }

  /// The open session of the saved heater [id], opened on first use. A
  /// real heater's session connects only while the heater is wanted, see
  /// [_syncLinks].
  LiveHeater live(String id) => _live[id] ??= _open(heater(id)!);

  LiveHeater _open(SavedHeater heater) {
    if (heater.kind != HeaterKind.real) {
      return LiveHeater(_openSession(heater));
    }
    final driver = HeaterDriver.of(heater.family);
    return LiveHeater(
      _realSession(
        heater.id,
        heater.name,
        driver,
        pin: () => this.heater(heater.id)?.pin ?? factoryPin,
      ),
      driver: driver,
    );
  }

  /// The PIN a heater has until its owner changes it.
  static const String factoryPin = '0000';

  /// A real heater's session, not yet connecting. [pin] is read each time
  /// a connection signs in, so a PIN changed in Settings is the one used.
  RealHeaterSession _realSession(
    String id,
    String name,
    HeaterDriver? driver, {
    required String Function() pin,
  }) {
    if (driver == null) {
      // Saved by a version that knew a family this one does not.
      return RealHeaterSession(
        description: HeaterDescription(family: 'unknown', displayName: name),
        capabilities: const HeaterCapabilities(),
        connect: () => ConnectAttempt(
          Future<HeaterConnection>.error(
            const ConnectFailure(LinkProblem.notAHeater),
          ),
          () {},
        ),
        open: (_) => throw StateError('No driver for this heater.'),
      );
    }
    return RealHeaterSession(
      description: HeaterDescription(family: driver.family, displayName: name),
      capabilities: driver.capabilities,
      connect: () => connector.connect(id, driver.gatt),
      open: (transport) => driver.open(transport, pin: pin(), name: name),
    );
  }

  /// A real heater is connected while its own screen is open, or a screen
  /// opened from it, and the app is in the foreground. Everywhere else its
  /// connection is let go: in the list of all heaters, and whenever the
  /// app is in the background.
  void _syncLinks() {
    final open = {
      for (final route in _stack)
        if (route is HeaterRoute) route.heaterId,
    };
    for (final heater in _heaters) {
      if (heater.kind != HeaterKind.real) continue;
      if (_foreground && open.contains(heater.id)) {
        live(heater.id).real?.want(true);
      } else {
        _live[heater.id]?.real?.want(false);
      }
    }
  }

  /// Tells the model whether the app is on screen. In the background every
  /// real heater's connection is let go; back in the foreground the heater
  /// on show is connected again at once.
  void setForeground(bool foreground) {
    if (foreground == _foreground) return;
    _foreground = foreground;
    _syncLinks();
  }

  @override
  void notifyListeners() {
    _syncLinks();
    super.notifyListeners();
  }

  void setUnit(TemperatureUnit unit) {
    if (unit == _unit) return;
    _unit = unit;
    unawaited(preferences.setString(_unitKey, unit.name));
    notifyListeners();
  }

  void setAppearance(Appearance appearance) {
    if (appearance == _appearance) return;
    _appearance = appearance;
    unawaited(preferences.setString(_appearanceKey, appearance.name));
    notifyListeners();
  }

  void rename(String id, String name) {
    final trimmed = name.trim();
    final index = _heaters.indexWhere((h) => h.id == id);
    if (index < 0 || trimmed.isEmpty || _heaters[index].name == trimmed) return;
    _heaters[index] = _heaters[index].copyWith(name: trimmed);
    _saveHeaters();
    notifyListeners();
  }

  void _setPin(String id, String pin) {
    final index = _heaters.indexWhere((h) => h.id == id);
    if (index < 0) return;
    _heaters[index] = _heaters[index].copyWith(pin: pin);
    _saveHeaters();
  }

  /// Forgets the heater [id] and goes to whatever is left: the list, the
  /// one remaining heater, or first run.
  void forget(String id) {
    _heaters.removeWhere((h) => h.id == id);
    final live = _live.remove(id);
    if (live != null) unawaited(live.close());
    _saveHeaters();
    _stack = _home();
    notifyListeners();
  }

  // Navigation -----------------------------------------------------------

  /// The screens that are open, the one on show last.
  List<AppRoute> get stack => List.unmodifiable(_stack);

  bool get canGoBack => _stack.length > 1;

  void push(AppRoute route) {
    _stack = [..._stack, route];
    notifyListeners();
  }

  void back() {
    if (!canGoBack) return;
    if (_stack.last is PinRoute) unawaited(_dropTrial());
    _stack = _stack.sublist(0, _stack.length - 1);
    notifyListeners();
  }

  /// Called when the navigator has taken a screen away by itself, on the
  /// system's back button or gesture.
  void removed(String key) {
    final index = _stack.indexWhere((r) => r.key == key);
    if (index < 0) return;
    if (_stack[index] is PinRoute) unawaited(_dropTrial());
    _stack = [..._stack]..removeAt(index);
    notifyListeners();
  }

  /// First run's one button: asks for Bluetooth, then goes straight to
  /// Add a heater, whatever the answer. That screen says so if the answer
  /// was no.
  Future<void> allowBluetooth() async {
    await bluetooth.request();
    _stack = const [AddRoute(firstRun: true)];
    notifyListeners();
  }

  /// Opens the demo heater, saving it first if it is not saved yet. It
  /// needs no hardware and no PIN.
  void openDemo() {
    if (heater(demoId) == null) {
      _heaters.add(
        const SavedHeater(id: demoId, name: demoName, kind: HeaterKind.demo),
      );
      _saveHeaters();
    }
    _stack = _home(open: demoId);
    notifyListeners();
  }

  /// A heater in the list of found ones was tapped: on to its PIN, or
  /// straight in if it has none. A real heater that is already saved is
  /// opened as it is.
  void choose(FoundHeater found) {
    if (!found.simulated && heater(found.id) != null) {
      _stack = _home(open: found.id);
      notifyListeners();
    } else if (found.needsPin) {
      push(PinRoute.add(found));
    } else {
      unawaited(addFound(found));
    }
  }

  /// Adds [found] and opens its screen. Completes with null once it is
  /// added, or with why it was not.
  ///
  /// A simulated heater is saved at once. A real heater is connected and
  /// signed in with [pin] first, and saved only when the heater accepts
  /// the PIN; until then nothing about it is kept. The connection that
  /// checked the PIN is the one its screen then uses.
  Future<LinkProblem?> addFound(FoundHeater found, {String? pin}) async {
    final family = found.family;
    if (found.simulated || family == null) {
      _saveFound(found, kind: HeaterKind.simulated, pin: pin);
      return null;
    }
    final driver = HeaterDriver.of(family);
    if (driver == null) return LinkProblem.notAHeater;
    await _dropTrial();
    final typed = pin ?? factoryPin;
    final session = _realSession(
      found.id,
      found.name,
      driver,
      pin: () => heater(found.id)?.pin ?? typed,
    );
    _trial = session;
    final problem = await _firstOutcome(session);
    // Called off meanwhile: the PIN screen was left.
    if (!identical(_trial, session)) return LinkProblem.lost;
    _trial = null;
    if (problem != null) {
      await session.close();
      return problem;
    }
    _live[found.id] = LiveHeater(session, driver: driver);
    _saveFound(found, kind: HeaterKind.real, pin: typed, family: family);
    return null;
  }

  void _saveFound(
    FoundHeater found, {
    required HeaterKind kind,
    String? pin,
    String? family,
  }) {
    if (heater(found.id) == null) {
      _heaters.add(
        SavedHeater(
          id: found.id,
          name: found.name,
          kind: kind,
          pin: pin,
          family: family,
        ),
      );
    } else if (pin != null) {
      _setPin(found.id, pin);
    }
    _saveHeaters();
    _stack = _home(open: found.id);
    notifyListeners();
  }

  /// Connects [session] and completes at the first thing that comes of
  /// it: null when the link is up, the problem otherwise.
  Future<LinkProblem?> _firstOutcome(RealHeaterSession session) {
    final done = Completer<LinkProblem?>();
    late final StreamSubscription<HeaterLink> links;
    links = session.linkChanges.listen(
      (link) {
        if (link == HeaterLink.connecting || done.isCompleted) return;
        done.complete(
          link == HeaterLink.connected
              ? null
              : (session.problem.value ?? LinkProblem.lost),
        );
        unawaited(links.cancel());
      },
      onDone: () {
        if (!done.isCompleted) done.complete(LinkProblem.lost);
      },
    );
    session.want(true);
    return done.future;
  }

  /// Calls off a PIN check that is under way, and lets its connection go.
  Future<void> _dropTrial() async {
    final trial = _trial;
    _trial = null;
    await trial?.close();
  }

  /// Keeps a new PIN for the saved heater [id] and goes back to Settings.
  ///
  /// For a real heater this is the PIN the app signs in with; the heater's
  /// own PIN is not changed. The heater is connected again with it right
  /// away, so a wrong one shows at once.
  void changePin(String id, String pin) {
    _setPin(id, pin);
    _live[id]?.real?.reconnect();
    back();
  }

  /// The left button of a heater's header: back to all heaters when there
  /// are several, Add a heater otherwise.
  void leadFromHeater() {
    if (several) {
      _stack = const [HeatersRoute()];
      notifyListeners();
    } else {
      push(const AddRoute());
    }
  }

  Future<bool> openLink(Uri url) => _openLink(url);

  /// Where the app stands with nothing else open: first run with no
  /// heater, the heater itself with one, the list with more. [open] is the
  /// heater to show on top of the list.
  List<AppRoute> _home({String? open}) {
    if (_heaters.isEmpty) return const [WelcomeRoute()];
    if (_heaters.length == 1) return [HeaterRoute(_heaters.single.id)];
    return [const HeatersRoute(), if (open != null) HeaterRoute(open)];
  }

  // Storage --------------------------------------------------------------

  void _read() {
    try {
      final stored = preferences.get(_heatersKey);
      final list = stored is String ? jsonDecode(stored) : null;
      if (list is List) {
        for (final entry in list) {
          final heater = SavedHeater.fromJson(entry);
          if (heater != null && this.heater(heater.id) == null) {
            _heaters.add(heater);
          }
        }
      }
    } on FormatException {
      // Unreadable storage is treated as none: the app starts at first run.
    }
    final unit = preferences.get(_unitKey);
    _unit = TemperatureUnit.values.firstWhere(
      (u) => u.name == unit,
      orElse: () => TemperatureUnit.celsius,
    );
    final appearance = preferences.get(_appearanceKey);
    _appearance = Appearance.values.firstWhere(
      (a) => a.name == appearance,
      orElse: () => Appearance.system,
    );
  }

  void _saveHeaters() {
    unawaited(
      preferences.setString(
        _heatersKey,
        jsonEncode([for (final heater in _heaters) heater.toJson()]),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_dropTrial());
    for (final live in _live.values) {
      unawaited(live.close());
    }
    _live.clear();
    super.dispose();
  }
}

/// The demo heater and the simulated ones are the library's `FakeHeater`,
/// which goes through starting, heating and cooling down in
/// a few seconds each. Simulated heaters start at different cabin
/// temperatures so they can be told apart in the list.
HeaterSession _simulatedSession(SavedHeater heater) {
  final spread = heater.id.codeUnits.fold(0, (sum, unit) => sum + unit) % 9;
  return FakeHeater(
    description: HeaterDescription(family: 'fake', displayName: heater.name),
    ambientTemperature: heater.kind == HeaterKind.demo ? 12 : 7.0 + spread,
  );
}

Future<bool> _launch(Uri url) async {
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  } on Exception {
    return false;
  }
}
