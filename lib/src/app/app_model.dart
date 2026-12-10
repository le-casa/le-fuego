import 'dart:async';
import 'dart:convert';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bluetooth/bluetooth_access.dart';
import '../bluetooth/heater_scanner.dart';
import '../heater/heater_view.dart';
import '../heater/run_clock.dart';
import 'routes.dart';
import 'saved_heater.dart';

/// Light, dark, or whatever the phone is set to.
enum Appearance { system, light, dark }

/// Opens the session for a saved heater.
typedef SessionOpener = HeaterSession Function(SavedHeater heater);

/// Opens a web page outside the app, and says whether it could.
typedef LinkOpener = Future<bool> Function(Uri url);

/// A saved heater's open session and the clock that counts its run time.
/// Both live as long as the heater is saved and the app runs, so a visit
/// to another screen loses neither.
class LiveHeater {
  LiveHeater(this.session) : clock = RunClock(session.state.phase) {
    _changes = session.states.listen((state) => clock.update(state.phase));
  }

  final HeaterSession session;
  final RunClock clock;
  late final StreamSubscription<HeaterState> _changes;

  Future<void> close() async {
    // Both are started at once, so the session's timers stop right away.
    final cancelled = _changes.cancel();
    final closed = session.close();
    await cancelled;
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
    HeaterScanner? scanner,
    this.bluetooth = const NoBluetoothAccess(),
    SessionOpener? openSession,
    LinkOpener? openLink,
  }) : scanner = scanner ?? defaultScanner(),
       _openSession = openSession ?? _simulatedSession,
       _openLink = openLink ?? _launch {
    _read();
    _stack = _home();
  }

  /// Reads the saved heaters and settings from the phone.
  static Future<AppModel> load() async =>
      AppModel(preferences: await SharedPreferences.getInstance());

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

  final SessionOpener _openSession;
  final LinkOpener _openLink;

  final List<SavedHeater> _heaters = [];
  final Map<String, LiveHeater> _live = {};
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

  /// The open session of the saved heater [id], opened on first use.
  LiveHeater live(String id) =>
      _live[id] ??= LiveHeater(_openSession(heater(id)!));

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
    _stack = _stack.sublist(0, _stack.length - 1);
    notifyListeners();
  }

  /// Called when the navigator has taken a screen away by itself, on the
  /// system's back button or gesture.
  void removed(String key) {
    final index = _stack.indexWhere((r) => r.key == key);
    if (index < 0) return;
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
  /// straight in if it has none.
  void choose(FoundHeater found) {
    if (found.needsPin) {
      push(PinRoute.add(found));
    } else {
      addFound(found);
    }
  }

  /// Saves [found] and opens its screen. Only [SimulatedScanner] finds
  /// anything yet, so every found heater is a simulated one.
  void addFound(FoundHeater found, {String? pin}) {
    if (heater(found.id) == null) {
      _heaters.add(
        SavedHeater(
          id: found.id,
          name: found.name,
          kind: HeaterKind.simulated,
          pin: pin,
        ),
      );
    } else if (pin != null) {
      _setPin(found.id, pin);
    }
    _saveHeaters();
    _stack = _home(open: found.id);
    notifyListeners();
  }

  /// Keeps a new PIN for the saved heater [id] and goes back to Settings.
  void changePin(String id, String pin) {
    _setPin(id, pin);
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
    for (final live in _live.values) {
      unawaited(live.close());
    }
    _live.clear();
    super.dispose();
  }
}

/// Every heater is simulated until there is Bluetooth: the library's
/// `FakeHeater`, which goes through starting, heating and cooling down in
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
