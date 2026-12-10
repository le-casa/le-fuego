import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import '../ui/kit.dart';

/// First run, shown only while no heater is saved: the app's name, why
/// Bluetooth is asked for, and the one button that asks.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.onAllowBluetooth,
    required this.onDemo,
  });

  final VoidCallback onAllowBluetooth;
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return ScreenFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          // The prototype sets the name to fill its 350 px; on a narrower
          // phone it shrinks to fit.
          SizedBox(
            height: 86,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Semantics(
                header: true,
                child: Text(
                  "Le'Fuego",
                  key: const ValueKey('welcome-name'),
                  maxLines: 1,
                  softWrap: false,
                  style: LeFuegoText.pixel(size: 85.71, color: t.ink),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "Le'Fuego controls your diesel heater over Bluetooth. Allow "
            'Bluetooth on the next step so it can find your heater.',
            style: LeFuegoText.spartan(
              size: 17,
              lineHeight: 21,
              color: t.muted,
            ),
          ),
          const Spacer(flex: 2),
          BigButton(label: 'Allow Bluetooth', onPressed: onAllowBluetooth),
          const SizedBox(height: 12),
          LinkButton(label: 'Try a demo heater instead', onPressed: onDemo),
        ],
      ),
    );
  }
}
