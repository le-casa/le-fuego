import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/widgets.dart';

import '../app/saved_heater.dart';
import '../heater/dot_matrix.dart';
import '../heater/heater_icons.dart';
import '../heater/heater_screen.dart';
import '../heater/heater_view.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';

/// One card of the list: a saved heater and its open session.
typedef HeaterEntry = ({SavedHeater heater, HeaterSession session});

/// All heaters, one card each with its state and cabin temperature. Only
/// reachable with two or more heaters saved.
class HeatersScreen extends StatelessWidget {
  const HeatersScreen({
    super.key,
    required this.entries,
    required this.unit,
    required this.onOpen,
    required this.onAdd,
  });

  final List<HeaterEntry> entries;
  final TemperatureUnit unit;
  final ValueChanged<SavedHeater> onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeader(title: 'Heaters'),
          const SizedBox(height: 12),
          SectionLabel('${entries.length} saved'),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: entries.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _HeaterCard(
                  key: ValueKey('heater-card-${entry.heater.id}'),
                  heater: entry.heater,
                  session: entry.session,
                  unit: unit,
                  onTap: () => onOpen(entry.heater),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          BigButton(
            label: 'Add a heater',
            style: BigButtonStyle.secondary,
            icon: HeaterIcon.plusSmall,
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// A heater's card: its name, its state in a few words, what it is
/// connected as, and the cabin temperature in small dots. The card takes
/// the wash of the heater's state, as the heater's own screen does.
class _HeaterCard extends StatelessWidget {
  const _HeaterCard({
    super.key,
    required this.heater,
    required this.session,
    required this.unit,
    required this.onTap,
  });

  final SavedHeater heater;
  final HeaterSession session;
  final TemperatureUnit unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    return StreamBuilder<HeaterState>(
      stream: session.states,
      initialData: session.state,
      builder: (context, snapshot) {
        final view = HeaterView(
          state: session.state,
          capabilities: session.capabilities,
          unit: unit,
        );
        final look = view.look;
        final link = switch (heater.kind) {
          HeaterKind.demo => HeaterLink.demo,
          HeaterKind.simulated => HeaterLink.simulated,
        };
        final reading = cardReadingDots(view.cabin);
        return Tappable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Curves.ease,
            height: 116,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: look == HeaterLook.off ? t.surface : look.background(t),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          heater.name,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: LeFuegoText.spartan(
                            size: 20,
                            lineHeight: 22,
                            color: t.ink,
                            bold: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        view.summary,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: LeFuegoText.spartan(
                          size: 16,
                          lineHeight: 20,
                          color: look.accent(t),
                          bold: true,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: link == HeaterLink.real ? t.ok : t.cool,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              link.label.toUpperCase(),
                              semanticsLabel: link.label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: LeFuegoText.mono(
                                size: 11,
                                lineHeight: 14,
                                color: t.muted,
                                tracking: 0.04,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Semantics(
                  container: true,
                  image: true,
                  label: view.cabinSpoken,
                  child: CustomPaint(
                    key: ValueKey('card-reading-${heater.id}'),
                    size: Size(reading.columns * dotPitch, 40),
                    painter: DotMatrixPainter(dots: reading.dots, color: t.ink),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
