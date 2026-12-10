import '../bluetooth/heater_scanner.dart';

/// One screen on the app's stack. [key] tells two screens apart, so the
/// navigator knows which one is new.
sealed class AppRoute {
  const AppRoute();

  String get key;
}

/// First run: shown only while no heater is saved.
final class WelcomeRoute extends AppRoute {
  const WelcomeRoute();

  @override
  String get key => 'welcome';
}

/// Add a heater. On first run there is nothing behind it to go back to.
final class AddRoute extends AppRoute {
  const AddRoute({this.firstRun = false});

  final bool firstRun;

  @override
  String get key => 'add';
}

/// Help for a heater the search does not show.
final class NotListedRoute extends AppRoute {
  const NotListedRoute();

  @override
  String get key => 'not-listed';
}

/// The PIN keypad: for a heater that was just found and is about to be
/// added, or for a saved heater whose PIN is being changed.
final class PinRoute extends AppRoute {
  const PinRoute.add(FoundHeater this.found) : heaterId = null;
  const PinRoute.change(String this.heaterId) : found = null;

  final FoundHeater? found;
  final String? heaterId;

  @override
  String get key => 'pin';
}

/// All heaters: only with two or more saved.
final class HeatersRoute extends AppRoute {
  const HeatersRoute();

  @override
  String get key => 'heaters';
}

/// The heater screen of one saved heater.
final class HeaterRoute extends AppRoute {
  const HeaterRoute(this.heaterId);

  final String heaterId;

  @override
  String get key => 'heater:$heaterId';
}

/// Settings, reached from one heater's screen.
final class SettingsRoute extends AppRoute {
  const SettingsRoute(this.heaterId);

  final String heaterId;

  @override
  String get key => 'settings';
}

/// The heater's name, being changed.
final class NameRoute extends AppRoute {
  const NameRoute(this.heaterId);

  final String heaterId;

  @override
  String get key => 'name';
}

/// About and open-source notices.
final class AboutRoute extends AppRoute {
  const AboutRoute();

  @override
  String get key => 'about';
}
