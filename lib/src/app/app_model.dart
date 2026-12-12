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
import '../heater/fault_clock.dart';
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
  LiveHeater(
    this.session, {
    this.driver,
    this.now = DateTime.now,
    this.onPinNeeded,
  }) : clock = RunClock(session.state.phase, now: now),
       faults = FaultClock(
         session.state.phase,
         holdOff: session.capabilities.restartHoldOff,
         now: now,
         inSight: session.link == HeaterLink.connected,
       ) {
    _changes = session.states.listen((state) {
      clock.update(state.phase);
      faults.update(state.phase);
    });
    _links = session.linkChanges.listen(_onLink);
    _seen = session.link == HeaterLink.connected;
    final onPinNeeded = this.onPinNeeded;
    if (onPinNeeded != null) real?.pinNeeded.addListener(onPinNeeded);
  }

  /// A run cannot have ended and another begun in less than this, so a
  /// heater back within it is still on the run the clock was counting.
  static const Duration sameRunWithin = Duration(seconds: 60);

  final HeaterSession session;

  /// The driver of a real heater. Null for a demo or simulated one.
  final HeaterDriver? driver;

  final DateTime Function() now;

  /// Called when a real heater's session stops trying its PIN, and when it
  /// starts again.
  final VoidCallback? onPinNeeded;

  final RunClock clock;

  /// Notes when the heater went into a fault, for the time after it in
  /// which the heater ignores a start. It goes on through a short loss of
  /// the link, see [FaultClock].
  final FaultClock faults;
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
        faults.lost();
      case HeaterLink.lost:
        faults.lost();
        _outSince ??= now();
      case HeaterLink.connected:
        faults.linked(session.state.phase);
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
    final onPinNeeded = this.onPinNeeded;
    if (onPinNeeded != null) real?.pinNeeded.removeListener(onPinNeeded);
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
    this.now = DateTime.now,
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

  /// The clock the heaters' run time and the time since a fault are
  /// counted on.
  final DateTime Function() now;

  final SessionOpener _openSession;
  final LinkOpener _openLink;

  final List<SavedHeater> _heaters = [];
  final Map<String, LiveHeater> _live = {};

  /// The session of a found heater whose PIN is being checked, before the
  /// heater is saved. For a simulated heater there is no session, only
  /// the wait in [_trialWait].
  RealHeaterSession? _trial;
  Completer<bool>? _trialWait;
  Timer? _trialTimer;

  /// A PIN the owner typed for a saved heater, while the heater is asked.
  /// It is kept only once the heater has taken it.
  final Map<String, String> _typedPins = {};

  /// The saved heaters whose PIN screen has come up by itself since they
  /// stopped taking their PIN, so it does not come up again the moment it
  /// is left.
  final Set<String> _pinAsked = {};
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
      return LiveHeater(_openSession(heater), now: now);
    }
    final driver = HeaterDriver.of(heater.family);
    return LiveHeater(
      _realSession(heater.id, heater.name, driver),
      driver: driver,
      now: now,
      onPinNeeded: () => _onPinNeeded(heater.id),
    );
  }

  /// How long a simulated heater takes to "connect" with the usual PIN,
  /// so the Connecting screen can be seen with no hardware.
  static const Duration simulatedConnect = Duration(milliseconds: 900);

  /// How long a simulated heater is taken to ignore a start after a
  /// fault, so the countdown and the locked slider can be seen with no
  /// heater. Much shorter than a real heater's, like its other times. The
  /// demo heater has none: it is the one a reviewer uses, and it tries
  /// again at once.
  static const Duration simulatedHoldOff = Duration(seconds: 30);

  /// How many real heaters are connected at once. Phones differ in how
  /// many Bluetooth connections they hold, and count every app's and the
  /// phone's own accessories together: Android phones have long allowed
  /// seven in all, and an iPhone does not say. Four leaves room for the
  /// rest. Further heaters wait, and their cards say so.
  static const int maxLinks = 4;

  /// A real heater's session, not yet connecting. The PIN is read each
  /// time a connection signs in, so a PIN changed in Settings is the one
  /// used: one the owner is typing now, the saved one, [first] for a
  /// heater that is not saved yet, or the one the library gives for the
  /// family.
  RealHeaterSession _realSession(
    String id,
    String name,
    HeaterDriver? driver, {
    String? first,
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
      open: (transport) => driver.open(
        transport,
        // With no PIN at all the driver turns the session down before
        // anything is written, and the owner is asked.
        pin:
            _typedPins[id] ??
            heater(id)?.pin ??
            first ??
            driver.defaultPin ??
            '',
        name: name,
      ),
    );
  }

  /// The real heaters that hold a connection while the app is in the
  /// foreground: all of them, up to [maxLinks]. The heater whose screen is
  /// open comes first, then the others in the order they were saved.
  Set<String> _linked() {
    final onShow = <String>{
      for (final route in _stack)
        ?switch (route) {
          HeaterRoute(:final heaterId) => heaterId,
          SettingsRoute(:final heaterId) => heaterId,
          NameRoute(:final heaterId) => heaterId,
          PinRoute(:final heaterId) => heaterId,
          _ => null,
        },
    };
    final real = [
      for (final heater in _heaters)
        if (heater.kind == HeaterKind.real) heater.id,
    ];
    return {
      ...real.where(onShow.contains),
      ...real.where((id) => !onShow.contains(id)),
    }.take(maxLinks).toSet();
  }

  /// Whether the real heater [id] is left unconnected because [maxLinks]
  /// others already are. Opening its screen connects it.
  bool held(String id) =>
      heater(id)?.kind == HeaterKind.real && !_linked().contains(id);

  /// Connections belong to the app, not to a screen. Every saved real
  /// heater is connected, or being looked for, while the app is in the
  /// foreground, whichever screen is open: the list of all heaters shows
  /// each one live, and going between the list and a heater's own screen
  /// drops nothing. All of them are let go when the app goes to the
  /// background.
  void _syncLinks() {
    final linked = _foreground ? _linked() : const <String>{};
    for (final heater in _heaters) {
      if (heater.kind != HeaterKind.real) continue;
      if (linked.contains(heater.id)) {
        live(heater.id).real?.want(true);
      } else {
        _live[heater.id]?.real?.want(false);
      }
    }
  }

  /// A saved heater's session stopped trying its PIN, or started again.
  void _onPinNeeded(String id) {
    final needed = _live[id]?.real?.pinNeeded.value ?? false;
    final top = _stack.isEmpty ? null : _stack.last;
    final asking = top is PinRoute && top.signIn && top.heaterId == id;
    // Trying a PIN from somewhere else, as Settings does, starts over: if
    // that one is not taken either, the PIN screen comes up again.
    if (!needed && !asking) _pinAsked.remove(id);
    notifyListeners();
  }

  /// Puts the PIN screen over a heater's own screen when the heater has
  /// stopped taking its PIN: once each time that happens, so leaving the
  /// PIN screen does not bring it straight back. It is not put over any
  /// other screen; there the heater's card or its status sentence says
  /// what is wrong.
  void _presentPin() {
    if (!_foreground || _stack.isEmpty) return;
    final top = _stack.last;
    if (top is PinRoute && top.signIn) {
      _pinAsked.add(top.heaterId!);
      return;
    }
    if (top is! HeaterRoute) return;
    final id = top.heaterId;
    final real = _live[id]?.real;
    if (real == null || !real.pinNeeded.value || _pinAsked.contains(id)) {
      return;
    }
    _pinAsked.add(id);
    _stack = [..._stack, PinRoute.signIn(id, why: real.problem.value)];
  }

  /// Tells the model whether the app is on screen. In the background every
  /// real heater's connection is let go, and nothing is tried; back in the
  /// foreground the saved heaters are connected again at once. A heater
  /// that had stopped taking its PIN is not tried again by coming back:
  /// its PIN screen comes up once more.
  void setForeground(bool foreground) {
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (foreground) {
      _pinAsked.clear();
    } else {
      // A found heater that is being connected is let go too. Its screen
      // then says it was not connected, and offers another try.
      unawaited(_dropTrial());
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    _syncLinks();
    _presentPin();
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
    _typedPins.remove(id);
    _pinAsked.remove(id);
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
    if (_checksFound(_stack.last)) unawaited(_dropTrial());
    _stack = _stack.sublist(0, _stack.length - 1);
    notifyListeners();
  }

  /// Called when the navigator has taken a screen away by itself, on the
  /// system's back button or gesture.
  void removed(String key) {
    final index = _stack.indexWhere((r) => r.key == key);
    if (index < 0) return;
    if (_checksFound(_stack[index])) unawaited(_dropTrial());
    _stack = [..._stack]..removeAt(index);
    notifyListeners();
  }

  /// Whether leaving [route] calls off the check of a found heater.
  static bool _checksFound(AppRoute route) =>
      route is ConnectingRoute || (route is PinRoute && route.found != null);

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

  /// A heater in the list of found ones was tapped. One that is already
  /// saved is opened as it is. Otherwise it is connected with the PIN to
  /// try first, when there is one, and the PIN is asked for only if the
  /// heater does not take that; with none to try, the PIN is asked for
  /// straight away.
  void choose(FoundHeater found) {
    if (heater(found.id) != null) {
      _stack = _home(open: found.id);
      notifyListeners();
    } else if (found.defaultPin != null) {
      push(ConnectingRoute(found));
    } else {
      push(PinRoute.add(found));
    }
  }

  /// The Connecting screen's work: adds [found] with the PIN to try first,
  /// and goes on to the PIN screen when the heater does not take it.
  /// Completes with null once the heater is added, or with why it was not.
  Future<LinkProblem?> connectFound(FoundHeater found) async {
    final problem = await addFound(found);
    final top = _stack.isEmpty ? null : _stack.last;
    if (problem != null &&
        problem.aboutThePin &&
        top is ConnectingRoute &&
        top.found == found) {
      _stack = [
        ..._stack.sublist(0, _stack.length - 1),
        PinRoute.add(found, why: problem),
      ];
      notifyListeners();
    }
    return problem;
  }

  /// Adds [found] and opens its screen. Completes with null once it is
  /// added, or with why it was not.
  ///
  /// Without [pin] the PIN to try first is used, and tried a few times
  /// before the heater's answer counts as no. A [pin] the owner typed
  /// gets one try. A real heater is connected and signed in first, and
  /// saved only when it accepts the PIN; until then nothing about it is
  /// kept. The connection that checked the PIN is the one its screen then
  /// uses. A simulated heater takes any PIN that was typed, and the usual
  /// one or not as it was made.
  Future<LinkProblem?> addFound(FoundHeater found, {String? pin}) async {
    final family = found.family;
    if (found.simulated || family == null) {
      await _dropTrial();
      if (pin == null && found.defaultPin != null) {
        final wait = _trialWait = Completer<bool>();
        _trialTimer = Timer(simulatedConnect, () => wait.complete(true));
        // Called off meanwhile: the screen was left.
        if (!await wait.future) return LinkProblem.lost;
        _trialWait = null;
        if (!found.takesDefaultPin) return LinkProblem.pinRefused;
      }
      _saveFound(
        found,
        kind: HeaterKind.simulated,
        pin: pin ?? found.defaultPin,
      );
      return null;
    }
    final driver = HeaterDriver.of(family);
    if (driver == null) return LinkProblem.notAHeater;
    final first = pin ?? driver.defaultPin;
    // Nothing to try: the owner is asked.
    if (first == null) return LinkProblem.pinRefused;
    await _dropTrial();
    final session = _realSession(found.id, found.name, driver, first: first);
    _trial = session;
    session.tryPin(once: pin != null);
    final problem = await _firstOutcome(session, () => session.want(true));
    // Called off meanwhile: the screen was left.
    if (!identical(_trial, session)) return LinkProblem.lost;
    _trial = null;
    if (problem != null) {
      await session.close();
      return problem;
    }
    _live[found.id] = LiveHeater(
      session,
      driver: driver,
      now: now,
      onPinNeeded: () => _onPinNeeded(found.id),
    );
    _saveFound(found, kind: HeaterKind.real, pin: first, family: family);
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

  /// Runs [start] and completes at the first thing that comes of it on
  /// [session]: null when the link is up, the problem otherwise.
  Future<LinkProblem?> _firstOutcome(
    RealHeaterSession session,
    void Function() start,
  ) {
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
    start();
    return done.future;
  }

  /// Calls off the check of a found heater that is under way, and lets its
  /// connection go.
  Future<void> _dropTrial() async {
    final trial = _trial;
    _trial = null;
    _trialTimer?.cancel();
    _trialTimer = null;
    final wait = _trialWait;
    _trialWait = null;
    if (wait != null && !wait.isCompleted) wait.complete(false);
    await trial?.close();
  }

  /// Opens the saved heater [id] from the list of all heaters: its own
  /// screen, or the PIN screen when the heater has stopped taking its PIN.
  void openHeater(String id) {
    final real = _live[id]?.real;
    if (real != null && real.pinNeeded.value) {
      push(PinRoute.signIn(id, why: real.problem.value));
    } else {
      push(HeaterRoute(id));
    }
  }

  /// Checks a [pin] the owner typed with the saved heater [id], which had
  /// stopped taking the one it has. Completes with null when the heater
  /// took it, or with why not.
  ///
  /// The PIN gets one try. It is kept only when the heater takes it, and
  /// then the heater's screen is shown; otherwise the saved PIN stays as
  /// it was and the heater goes on waiting for another.
  Future<LinkProblem?> signIn(String id, String pin) async {
    final real = live(id).real;
    if (real == null) {
      _setPin(id, pin);
      back();
      return null;
    }
    // In the background, or with too many heaters connected already.
    if (!real.wanted) return LinkProblem.lost;
    _typedPins[id] = pin;
    final problem = await _firstOutcome(real, () => real.tryPin(once: true));
    if (problem != null) {
      _typedPins.remove(id);
      return problem;
    }
    _setPin(id, pin);
    _typedPins.remove(id);
    _pinAsked.remove(id);
    final top = _stack.isEmpty ? null : _stack.last;
    if (top is PinRoute && top.signIn && top.heaterId == id) {
      final under = _stack.sublist(0, _stack.length - 1);
      _stack = [
        ...under,
        if (!under.any((r) => r is HeaterRoute && r.heaterId == id))
          HeaterRoute(id),
      ];
    }
    notifyListeners();
    return null;
  }

  /// Keeps a new PIN for the saved heater [id] and goes back to Settings.
  ///
  /// For a real heater this is the PIN the app signs in with; the heater's
  /// own PIN is not changed. The heater is connected again with it right
  /// away, so a wrong one shows at once.
  void changePin(String id, String pin) {
    _setPin(id, pin);
    _live[id]?.real?.tryPin();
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
  const usual = FakeHeater.defaultCapabilities;
  return FakeHeater(
    description: HeaterDescription(family: 'fake', displayName: heater.name),
    // A simulated heater has a restart hold-off, so that state can be
    // seen: a long press on the headline puts it in a fault.
    capabilities: heater.kind == HeaterKind.demo
        ? usual
        : HeaterCapabilities(
            levelRange: usual.levelRange,
            targetTemperatureRange: usual.targetTemperatureRange,
            ventilation: usual.ventilation,
            fanLevelRange: usual.fanLevelRange,
            restartHoldOff: AppModel.simulatedHoldOff,
          ),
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
