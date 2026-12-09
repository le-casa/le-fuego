// Draws the heater screen in each state at the two target phone sizes and
// writes the pictures to a folder, for looking at beside the prototype.
//
// It only runs when asked to:
//
//     LEFUEGO_SHOTS_DIR=/some/folder flutter test test/screenshots_test.dart
//
// The pictures come from the test renderer, not from a phone: same layout
// and fonts, but no status bar, notch or home indicator.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/heater/heater_view.dart';

import 'support/harness.dart';

const _shots = <(String, RunPhase, HeatingMode, HeaterErrorCategory?)>[
  ('off', RunPhase.off, HeatingMode.temperature, null),
  ('starting', RunPhase.selfTest, HeatingMode.temperature, null),
  ('igniting', RunPhase.igniting, HeatingMode.temperature, null),
  ('heating', RunPhase.running, HeatingMode.temperature, null),
  ('heating-level', RunPhase.running, HeatingMode.level, null),
  ('cooling', RunPhase.coolingDown, HeatingMode.temperature, null),
  ('fan', RunPhase.ventilating, HeatingMode.temperature, null),
  (
    'fault',
    RunPhase.fault,
    HeatingMode.temperature,
    HeaterErrorCategory.flameOut,
  ),
  (
    'fault-longest',
    RunPhase.fault,
    HeatingMode.temperature,
    HeaterErrorCategory.sensor,
  ),
];

void main() {
  final dir = Platform.environment['LEFUEGO_SHOTS_DIR'];

  setUpAll(loadAppFonts);

  for (final phone in [Phone.iPhone12Mini, Phone.pixel3]) {
    for (final brightness in Brightness.values) {
      for (final unit in TemperatureUnit.values) {
        testWidgets(
          '${phone.name}, ${brightness.name}, ${unit.symbol}',
          skip: dir == null,
          (tester) async {
            const boundary = ValueKey('shot');
            final session = StubSession(sampleState(RunPhase.off));
            await pumpHeaterScreen(
              tester,
              session,
              phone: phone,
              brightness: brightness,
              unit: unit,
              boundaryKey: boundary,
            );
            for (final (name, phase, mode, category) in _shots) {
              // Fahrenheit only needs the states where a temperature shows.
              if (unit == TemperatureUnit.fahrenheit &&
                  !{'off', 'heating'}.contains(name)) {
                continue;
              }
              session.emit(
                sampleState(
                  phase,
                  heatingMode: mode,
                  cabin: unit == TemperatureUnit.fahrenheit && name == 'heating'
                      ? 38
                      : 18,
                  error: category == null
                      ? null
                      : HeaterError(
                          category: category,
                          rawCode: category.index + 1,
                          displayCode:
                              'E${(category.index + 1).toString().padLeft(2, '0')}',
                        ),
                ),
              );
              await tester.pump();
              await tester.pump(const Duration(seconds: 1));

              final render = tester.renderObject<RenderRepaintBoundary>(
                find.byKey(boundary),
              );
              await tester.runAsync(() async {
                final image = await render.toImage(pixelRatio: 3);
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                image.dispose();
                final slug = phone.name.toLowerCase().replaceAll(' ', '-');
                final file = File(
                  '$dir/render-$slug-${brightness.name}-'
                  '${unit == TemperatureUnit.fahrenheit ? 'f-' : ''}$name.png',
                );
                file.parent.createSync(recursive: true);
                file.writeAsBytesSync(bytes!.buffer.asUint8List());
              });
            }
          },
        );
      }
    }
  }
}
