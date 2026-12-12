import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';

import '../bluetooth/heater_driver.dart';
import '../bluetooth/heater_scanner.dart';
import '../debug/dev_gestures.dart';
import '../debug/sample_faults.dart';
import '../heater/heater_screen.dart';
import '../heater/heater_view.dart';
import '../screens/about_screen.dart';
import '../screens/add_heater_screen.dart';
import '../screens/connecting_screen.dart';
import '../screens/heaters_screen.dart';
import '../screens/name_screen.dart';
import '../screens/not_listed_screen.dart';
import '../screens/pin_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/welcome_screen.dart';
import '../theme/tokens.dart';
import 'app_model.dart';
import 'routes.dart';
import 'saved_heater.dart';
import 'version.dart';

/// Le'Fuego: the screens in [AppModel.stack], in the appearance the user
/// chose.
class LeFuegoApp extends StatelessWidget {
  const LeFuegoApp({super.key, required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final forced = switch (model.appearance) {
          Appearance.system => null,
          Appearance.light => Brightness.light,
          Appearance.dark => Brightness.dark,
        };
        return MaterialApp(
          title: "Le'Fuego",
          debugShowCheckedModeBanner: false,
          // The screens take their colours from LeFuegoTokens, not from
          // these themes; the themes dress Flutter's own licence page.
          themeMode: switch (model.appearance) {
            Appearance.system => ThemeMode.system,
            Appearance.light => ThemeMode.light,
            Appearance.dark => ThemeMode.dark,
          },
          theme: _theme(LeFuegoTokens.light),
          darkTheme: _theme(LeFuegoTokens.dark),
          // The screens ask MediaQuery whether to be light or dark, so a
          // choice made in Settings is put there, above all of them. The
          // app keeps its own stack of screens, so there is no `home`.
          builder: (context, _) {
            final screens = _Screens(model: model);
            if (forced == null) return screens;
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(platformBrightness: forced),
              child: screens,
            );
          },
        );
      },
    );
  }

  static ThemeData _theme(LeFuegoTokens t) => ThemeData(
    brightness: t.brightness,
    scaffoldBackgroundColor: t.base,
    fontFamily: LeFuegoText.spartanFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: t.heat,
      brightness: t.brightness,
      surface: t.base,
      onSurface: t.ink,
    ),
  );
}

/// The navigator: one page per entry of [AppModel.stack].
class _Screens extends StatefulWidget {
  const _Screens({required this.model});

  final AppModel model;

  @override
  State<_Screens> createState() => _ScreensState();
}

class _ScreensState extends State<_Screens> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  int _nextFault = 0;

  AppModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Real heaters are connected only while the app is in front. Going to
  /// the background lets every connection go; coming back opens them
  /// again. A passing interruption (the app switcher, a system sheet) is
  /// not the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        model.setForeground(true);
      case AppLifecycleState.paused || AppLifecycleState.detached:
        model.setForeground(false);
      case AppLifecycleState.inactive || AppLifecycleState.hidden:
        break;
    }
  }

  /// Android's back button: one screen back, or out of the app from the
  /// first one.
  @override
  Future<bool> didPopRoute() async =>
      await _navigator.currentState?.maybePop() ?? false;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: _navigator,
      pages: [
        for (final route in model.stack)
          MaterialPage<void>(
            key: ValueKey(route.key),
            name: route.key,
            child: _screen(route),
          ),
      ],
      onDidRemovePage: (page) {
        final key = page.key;
        if (key is ValueKey<String>) model.removed(key.value);
      },
    );
  }

  Widget _screen(AppRoute route) {
    switch (route) {
      case WelcomeRoute():
        return WelcomeScreen(
          onAllowBluetooth: () => unawaited(model.allowBluetooth()),
          onDemo: model.openDemo,
        );
      case AddRoute(:final firstRun):
        return AddHeaterScreen(
          scanner: model.scanner,
          bluetooth: model.bluetooth,
          onBack: firstRun ? null : model.back,
          onChoose: model.choose,
          onDemo: model.openDemo,
          onNotListed: () => model.push(const NotListedRoute()),
        );
      case NotListedRoute():
        return NotListedScreen(
          onBack: model.back,
          onDemo: model.openDemo,
          onTellUs: () => unawaited(model.openLink(tellUsUrl)),
        );
      case ConnectingRoute(:final found):
        return ConnectingScreen(
          title: found.name,
          body: found.simulated
              ? 'Signing in to the simulated heater with the usual PIN, '
                    '${found.defaultPin}.'
              : 'Signing in with the usual PIN, ${found.defaultPin}. Stay '
                    'within a few metres.',
          onBack: model.back,
          onConnect: () async {
            final problem = await model.connectFound(found);
            // A PIN that was not taken leads on to the PIN screen, which
            // says so; this screen has nothing to add.
            if (problem == null || problem.aboutThePin) return null;
            return _linkNotice(problem, again: 'Try again.');
          },
        );
      case PinRoute(:final found?, :final why):
        return PinScreen(
          title: found.name,
          monoTitle: true,
          body: found.simulated
              ? 'This heater is simulated, so any four digits will do. A '
                    'real heater uses the PIN set on its own controller.'
              : "Type the 4-digit PIN set on the heater's own controller.",
          initial: _usualPinNotice(found, why),
          action: 'Add this heater',
          onBack: model.back,
          backLabel: 'Back to the search',
          onDone: (pin) async {
            final problem = await model.addFound(found, pin: pin);
            return problem == null ? null : _linkNotice(problem);
          },
        );
      case PinRoute(:final heaterId, signIn: true, :final why):
        final heater = model.heater(heaterId!);
        if (heater == null) return const SizedBox();
        return PinScreen(
          title: heater.name,
          body:
              "Type the PIN set on the heater's own controller. The app "
              "signs in with it; the heater's own PIN stays as it is.",
          initial: switch (why) {
            LinkProblem.pinRefused => const PinNotice(
              'PIN refused',
              'The heater did not accept the PIN saved for it. Type the '
                  "PIN set on the heater's own controller.",
            ),
            LinkProblem.noAnswer => const PinNotice(
              'Not let in',
              'The heater connected but did not let the app in. The saved '
                  'PIN may be wrong, or the heater too far away. Type its '
                  'PIN.',
            ),
            _ => null,
          },
          action: 'Sign in',
          onBack: model.back,
          backLabel:
              model.stack.length > 1 &&
                  model.stack[model.stack.length - 2] is HeatersRoute
              ? 'Back to all heaters'
              : 'Back to the heater',
          onDone: (pin) async {
            final problem = await model.signIn(heater.id, pin);
            return problem == null ? null : _linkNotice(problem);
          },
        );
      case PinRoute(:final heaterId):
        final heater = model.heater(heaterId!);
        if (heater == null) return const SizedBox();
        return PinScreen(
          title: heater.name,
          body: switch (heater.kind) {
            HeaterKind.demo =>
              'The demo heater checks no PIN, so any four digits will do. A '
                  'real heater uses the PIN set on its own controller.',
            HeaterKind.simulated =>
              'This heater is simulated, so any four digits will do. A '
                  'real heater uses the PIN set on its own controller.',
            HeaterKind.real =>
              "Type the PIN set on the heater's own controller. The app "
                  "signs in with it; the heater's own PIN stays as it is.",
          },
          action: 'Save PIN',
          onBack: model.back,
          backLabel: 'Back to settings',
          onDone: (pin) {
            model.changePin(heater.id, pin);
            return null;
          },
        );
      case HeatersRoute():
        return HeatersScreen(
          entries: [
            for (final heater in model.heaters)
              (
                heater: heater,
                session: model.live(heater.id).session,
                source: _source(heater),
                problem: model.live(heater.id).real?.problem,
                pinNeeded: model.live(heater.id).real?.pinNeeded,
                held: model.held(heater.id),
              ),
          ],
          unit: model.unit,
          onOpen: (heater) => model.openHeater(heater.id),
          onAdd: () => model.push(const AddRoute()),
        );
      case HeaterRoute(:final heaterId):
        final heater = model.heater(heaterId);
        if (heater == null) return const SizedBox();
        final live = model.live(heaterId);
        return HeaterScreen(
          session: live.session,
          clock: live.clock,
          faults: live.faults,
          unit: model.unit,
          name: heater.name,
          source: _source(heater),
          problem: live.real?.problem,
          pinNeeded: live.real?.pinNeeded,
          heaterUnit: () => live.heaterUnit,
          errorMeanings:
              live.driver?.errorMeanings ?? ErrorMeanings.established,
          several: model.several,
          onLead: model.leadFromHeater,
          onSettings: () => model.push(SettingsRoute(heaterId)),
          // Debug builds and LEFUEGO_DEV builds only. In a plain release
          // build both are null and the code behind them is dropped.
          onDebugFault: devGesturesEnabled
              ? () => _debugInjectFault(live.session)
              : null,
          onDebugToggleUnit: devGesturesEnabled ? _debugToggleUnit : null,
        );
      case SettingsRoute(:final heaterId):
        final heater = model.heater(heaterId);
        if (heater == null) return const SizedBox();
        return SettingsScreen(
          heater: heater,
          session: model.live(heaterId).session,
          source: _source(heater),
          unit: model.unit,
          appearance: model.appearance,
          onBack: model.back,
          onName: () => model.push(NameRoute(heaterId)),
          onPin: () => model.push(PinRoute.change(heaterId)),
          onUnit: model.setUnit,
          onAppearance: model.setAppearance,
          onAbout: () => model.push(const AboutRoute()),
          onForget: () => model.forget(heaterId),
        );
      case NameRoute(:final heaterId):
        final heater = model.heater(heaterId);
        if (heater == null) return const SizedBox();
        return NameScreen(
          name: heater.name,
          onBack: model.back,
          onSave: (name) {
            model.rename(heaterId, name);
            model.back();
          },
        );
      case AboutRoute():
        return Builder(
          builder: (context) => AboutScreen(
            onBack: model.back,
            onSource: () => unawaited(model.openLink(appSourceUrl)),
            onLicences: () => showLicenceTexts(context),
          ),
        );
    }
  }

  static HeaterSource _source(SavedHeater heater) => switch (heater.kind) {
    HeaterKind.real => HeaterSource.real,
    HeaterKind.demo => HeaterSource.demo,
    HeaterKind.simulated => HeaterSource.simulated,
  };

  /// What the PIN screen says first when the usual PIN was tried on
  /// [found] and not taken, or null when no PIN was tried.
  static PinNotice? _usualPinNotice(FoundHeater found, LinkProblem? why) {
    if (why == null) return null;
    final usual = found.defaultPin;
    if (found.simulated) {
      return PinNotice(
        'PIN needed',
        'This simulated heater turns the usual PIN, $usual, down, so the '
            'PIN screen can be tried. Any four digits will do.',
      );
    }
    return switch (why) {
      LinkProblem.noAnswer => PinNotice(
        'PIN needed',
        'The heater connected but did not let the app in with the usual '
            'PIN, $usual. Type the PIN set on its own controller.',
      ),
      _ => PinNotice(
        'PIN needed',
        'The heater did not take the usual PIN, $usual. Type the PIN set '
            'on its own controller.',
      ),
    };
  }

  /// What a screen says when a heater could not be connected or signed in
  /// to. [again] is the last sentence: how to have another go from where
  /// the owner is.
  static PinNotice _linkNotice(
    LinkProblem problem, {
    String again = 'Type the PIN again.',
  }) => switch (problem) {
    LinkProblem.pinRefused => const PinNotice(
      'PIN refused',
      "The heater did not accept that PIN. Check the PIN on the heater's "
          'own controller and type it again.',
    ),
    LinkProblem.noAnswer => const PinNotice(
      'Not let in',
      'The heater connected but gave no reading. The PIN may be wrong, or '
          'the heater too far away. Type the PIN again.',
    ),
    LinkProblem.notFound => PinNotice(
      'No answer',
      "The heater did not answer. Switch its controller on, close the "
          "maker's own app and stay close. $again",
    ),
    LinkProblem.connectFailed || LinkProblem.lost => PinNotice(
      'Not connected',
      'The connection could not be made or did not hold. Stay within a '
          'few metres. $again',
    ),
    LinkProblem.notAHeater => const PinNotice(
      'Not recognised',
      'This device does not have the heater service this version knows. '
          'It was not added.',
    ),
    LinkProblem.bluetoothOff => PinNotice(
      'Bluetooth is off',
      'Switch Bluetooth on in the phone. $again',
    ),
    LinkProblem.bluetoothDenied => PinNotice(
      'Not allowed',
      "Le'Fuego is not allowed to use Bluetooth. Allow it in the phone's "
          'settings. $again',
    ),
    LinkProblem.bluetoothUnavailable => PinNotice(
      'No Bluetooth',
      "This phone's Bluetooth did not answer. $again",
    ),
  };

  void _debugInjectFault(HeaterSession session) {
    if (session is! FakeHeater) return;
    session.injectFault(
      debugSampleFaults[_nextFault++ % debugSampleFaults.length],
    );
  }

  void _debugToggleUnit() {
    model.setUnit(
      model.unit == TemperatureUnit.celsius
          ? TemperatureUnit.fahrenheit
          : TemperatureUnit.celsius,
    );
  }
}
