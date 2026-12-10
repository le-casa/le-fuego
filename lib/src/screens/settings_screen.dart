import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/widgets.dart';

import '../app/app_model.dart';
import '../app/saved_heater.dart';
import '../heater/heater_view.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';

/// Settings, reached from one heater's screen: that heater's name and PIN,
/// how temperatures and the app are shown, the heater's heating settings,
/// and the way to About.
///
/// The heater library can switch a heater between thermostat and level
/// control and nothing else yet, so the rest of the heating section and
/// service mode are drawn as the prototype has them but in the locked
/// colours, do nothing, and a line under the section says so.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.heater,
    required this.session,
    required this.unit,
    required this.appearance,
    required this.onBack,
    required this.onName,
    required this.onPin,
    required this.onUnit,
    required this.onAppearance,
    required this.onAbout,
    required this.onForget,
  });

  final SavedHeater heater;
  final HeaterSession session;
  final TemperatureUnit unit;
  final Appearance appearance;
  final VoidCallback onBack;
  final VoidCallback onName;
  final VoidCallback onPin;
  final ValueChanged<TemperatureUnit> onUnit;
  final ValueChanged<Appearance> onAppearance;
  final VoidCallback onAbout;

  /// Called once the user has confirmed.
  final VoidCallback onForget;

  Future<void> _send(HeaterCommand command) async {
    try {
      await session.send(command);
    } on CommandRejectedException catch (e) {
      debugPrint('$e');
    }
  }

  Future<void> _confirmForget(BuildContext context) async {
    final yes = await showForgetDialog(context, heater.name);
    if (yes) onForget();
  }

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final bothModes = session.capabilities.heatingModes.length == 2;
    return ScreenFrame(
      padBottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader(
            title: 'Settings',
            onBack: onBack,
            backLabel: 'Back to the heater',
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(bottom: bottom > 12 ? bottom : 12),
              children: [
                const SectionLabel('This heater'),
                const SizedBox(height: 8),
                CardGroup(
                  children: [
                    CardRow(
                      label: 'Name',
                      value: heater.name,
                      chevron: true,
                      onTap: onName,
                    ),
                    CardRow(
                      label: 'PIN',
                      value: 'Change',
                      chevron: true,
                      onTap: onPin,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const SectionLabel('Display'),
                const SizedBox(height: 8),
                CardGroup(
                  children: [
                    CardRow(
                      label: 'Temperature',
                      trailing: Segmented<TemperatureUnit>(
                        choices: const [
                          (TemperatureUnit.celsius, '°C'),
                          (TemperatureUnit.fahrenheit, '°F'),
                        ],
                        value: unit,
                        onChanged: onUnit,
                      ),
                    ),
                    CardRow(
                      label: 'Appearance',
                      trailing: Segmented<Appearance>(
                        choices: const [
                          (Appearance.system, 'System'),
                          (Appearance.light, 'Light'),
                          (Appearance.dark, 'Dark'),
                        ],
                        value: appearance,
                        onChanged: onAppearance,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const SectionLabel('Heating'),
                const SizedBox(height: 8),
                CardGroup(
                  children: [
                    CardRow(
                      label: 'Control',
                      trailing: StreamBuilder<HeaterState>(
                        stream: session.states,
                        initialData: session.state,
                        builder: (context, _) => Segmented<HeatingMode>(
                          choices: const [
                            (HeatingMode.temperature, 'Thermostat'),
                            (HeatingMode.level, 'Level'),
                          ],
                          value: session.state.heatingMode,
                          onChanged: bothModes
                              ? (mode) => unawaited(_send(SetHeatingMode(mode)))
                              : null,
                        ),
                      ),
                    ),
                    const CardRow(
                      label: 'High plateau mode',
                      trailing: ToggleSwitch(
                        label: 'High plateau mode',
                        value: false,
                        onChanged: null,
                      ),
                    ),
                    const CardRow(
                      label: 'Auto start and stop',
                      trailing: ToggleSwitch(
                        label: 'Auto start and stop',
                        value: false,
                        onChanged: null,
                      ),
                    ),
                    const CardRow(
                      label: 'Temperature offset',
                      value: '--',
                      chevron: true,
                      available: false,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Plateau mode, auto start and stop, and the offset are not '
                  'in this version yet.',
                  key: const ValueKey('heating-note'),
                  style: LeFuegoText.spartan(
                    size: 15,
                    lineHeight: 20,
                    color: t.muted,
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Service'),
                const SizedBox(height: 8),
                CardGroup(
                  children: [
                    const CardRow(
                      label: 'Service mode',
                      value: 'Locked',
                      chevron: true,
                      available: false,
                    ),
                    CardRow(
                      label: 'About and open-source notices',
                      chevron: true,
                      onTap: onAbout,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Tappable(
                  onTap: () => unawaited(_confirmForget(context)),
                  child: SizedBox(
                    height: 56,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          'Forget this heater',
                          style: LeFuegoText.spartan(
                            size: 17,
                            lineHeight: 22,
                            color: t.fault,
                            bold: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks before a heater is forgotten, and says whether the answer was yes.
Future<bool> showForgetDialog(BuildContext context, String name) async {
  final answer = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: 'Cancel',
      barrierColor: const Color(0x99000000),
      transitionDuration: const Duration(milliseconds: 150),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (context, _, _) => _ForgetDialog(name: name),
      transitionsBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
  return answer ?? false;
}

class _ForgetDialog extends StatelessWidget {
  const _ForgetDialog({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return MediaQuery.withNoTextScaling(
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Semantics(
              container: true,
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: t.base,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Forget this heater?',
                        style: LeFuegoText.spartan(
                          size: 22,
                          lineHeight: 26,
                          color: t.ink,
                          bold: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$name is removed from this phone. Nothing on the '
                      'heater itself changes, and you can add it again.',
                      style: LeFuegoText.spartan(
                        size: 17,
                        lineHeight: 21,
                        color: t.muted,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: BigButton(
                            label: 'Cancel',
                            style: BigButtonStyle.secondary,
                            height: 56,
                            onPressed: () => Navigator.of(context).pop(false),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: BigButton(
                            label: 'Forget',
                            style: BigButtonStyle.danger,
                            height: 56,
                            onPressed: () => Navigator.of(context).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
