import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/heater/dot_matrix.dart';
import 'package:lefuego/src/heater/heater_view.dart';
import 'package:lefuego/src/heater/slide_control.dart';
import 'package:lefuego/src/heater/tape_scale.dart';

import 'support/harness.dart';
import 'support/scenes.dart';

const zones = ['zone-header', 'zone-status', 'zone-cabin', 'zone-readings'];

Rect rectOf(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

/// Where the lit dots of the painter at [key] are on screen.
Rect dotBounds(WidgetTester tester, String key) {
  final finder = find.byKey(ValueKey(key));
  final origin = tester.getTopLeft(finder);
  final painter =
      tester.widget<CustomPaint>(finder).painter! as DotMatrixPainter;
  Rect? bounds;
  for (final dot in painter.dots) {
    final rect = Rect.fromLTWH(
      origin.dx + dot.col * dotPitch,
      origin.dy + painter.topInset + dot.row * dotPitch,
      dotSize,
      dotSize,
    );
    bounds = bounds?.expandToInclude(rect) ?? rect;
  }
  return bounds!;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('these tests measure text in the app\'s real fonts', (
    tester,
  ) async {
    await pumpHeaterScreen(tester, StubSession(sampleState(RunPhase.off)));
    // Space Mono is 0.612 em wide: eleven letters at 10 px, each with
    // 0.8 px of tracking. The test font would make this 118.8.
    expect(
      tester.getSize(find.text('HEATER BODY')).width,
      closeTo(11 * (6.12 + 0.8), 0.05),
    );
    // League Spartan Bold is far narrower than the test font's squares.
    expect(tester.getSize(find.text('Off')).width, inInclusiveRange(40, 70));
  });

  for (final phone in [Phone.iPhone12Mini, Phone.pixel3, Phone.prototype]) {
    for (final brightness in Brightness.values) {
      for (final unit in TemperatureUnit.values) {
        testWidgets('nothing overflows on ${phone.name}, ${brightness.name}, '
            '${unit.symbol}, in any state', (tester) async {
          var session = StubSession(sampleState(RunPhase.off));
          await pumpHeaterScreen(
            tester,
            session,
            phone: phone,
            brightness: brightness,
            unit: unit,
          );
          final safe = Rect.fromLTRB(
            0,
            phone.top,
            phone.size.width,
            phone.size.height - phone.bottom,
          );
          final content = Rect.fromLTRB(
            20,
            safe.top,
            safe.right - 20,
            safe.bottom,
          );

          // Where everything sits when the heater is off. No other state
          // may move any of it.
          final home = {
            for (final key in [...zones, 'setpoint-cluster', 'setpoint-value'])
              key: rectOf(tester, key),
            'slider': tester.getRect(find.byType(SlideControl)),
          };
          final homeCabin = rectOf(tester, 'cabin-reading');

          for (final scene in scenes) {
            final reason = '${scene.name} on ${phone.name}';
            if (scene.heaterName == session.description.displayName) {
              session.emit(scene.state);
            } else {
              // A different heater name needs a different session.
              session = StubSession(
                scene.state,
                description: HeaterDescription(
                  family: 'stub',
                  displayName: scene.heaterName,
                ),
              );
              await pumpHeaterScreen(
                tester,
                session,
                phone: phone,
                brightness: brightness,
                unit: unit,
              );
            }
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));

            expect(tester.takeException(), isNull, reason: reason);
            expectNoTextCutOff(
              tester,
              reason,
              mayEllipsize: {scene.heaterName},
            );

            // Fixed zones, in order, inside the safe area.
            final rects = {
              for (final key in zones) key: rectOf(tester, key),
              'slider': tester.getRect(find.byType(SlideControl)),
            };
            expect(rects['zone-header']!.height, 44, reason: reason);
            expect(rects['zone-status']!.height, 109, reason: reason);
            expect(rects['zone-readings']!.height, 40, reason: reason);
            expect(rects['slider']!.height, 64, reason: reason);
            expect(rects['zone-header']!.top, safe.top, reason: reason);
            expect(rects['slider']!.bottom, safe.bottom, reason: reason);
            for (final MapEntry(:key, value: rect) in rects.entries) {
              expect(rect.left, content.left, reason: reason);
              // The cabin zone runs 12 px on into the margin, where the
              // scale is drawn and dragged.
              expect(
                rect.right,
                content.right + (key == 'zone-cabin' ? 12 : 0),
                reason: '$key: $reason',
              );
            }

            // No layout movement.
            for (final entry in home.entries) {
              final now = entry.key == 'slider'
                  ? tester.getRect(find.byType(SlideControl))
                  : rectOf(tester, entry.key);
              expect(now, entry.value, reason: '${entry.key}: $reason');
            }

            // The cabin zone holds its content with room to spare, and
            // the reading and the setpoint stay centred in it.
            final zone = rects['zone-cabin']!;
            final column = rectOf(tester, 'cabin-column');
            final cluster = rectOf(tester, 'setpoint-cluster');
            expect(column.top, greaterThanOrEqualTo(zone.top));
            expect(column.bottom, lessThanOrEqualTo(zone.bottom));
            expect(cluster.top, greaterThanOrEqualTo(zone.top));
            expect(cluster.bottom, lessThanOrEqualTo(zone.bottom));
            expect(
              column.center.dy,
              closeTo(zone.top + (zone.height - 1) / 2, 0.01),
              reason: reason,
            );
            expect(
              rectOf(tester, 'setpoint-value').center.dy,
              closeTo(rectOf(tester, 'setpoint-marker').center.dy, 0.01),
              reason: reason,
            );

            // The dots stay on the screen, clear of each other and of
            // the tape's numbers.
            final big = dotBounds(tester, 'cabin-reading');
            final small = dotBounds(tester, 'setpoint-value');
            expect(big.left, greaterThanOrEqualTo(4), reason: reason);
            expect(
              big.right + 4,
              lessThanOrEqualTo(small.left),
              reason: reason,
            );
            expect(
              small.right,
              lessThanOrEqualTo(content.right - 38),
              reason: reason,
            );

            // Only a three-digit reading may shift the cabin column, and
            // only on a screen narrower than the prototype's.
            final cabin = rectOf(tester, 'cabin-reading');
            final wide =
                (tester
                            .widget<CustomPaint>(
                              find.byKey(const ValueKey('cabin-reading')),
                            )
                            .painter!
                        as DotMatrixPainter)
                    .dots
                    .any((d) => d.col >= 23);
            if (!wide || phone.size.width >= 390) {
              expect(cabin, homeCabin, reason: reason);
            } else {
              expect(cabin.top, homeCabin.top, reason: reason);
            }
          }
        });
      }
    }
  }

  group('the tape scale', () {
    /// The painter the tape is drawn with right now.
    TapePainter painterOf(WidgetTester tester) =>
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(TapeScale),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as TapePainter;

    for (final phone in [
      Phone.iPhone12Mini,
      Phone.pixel3,
      Phone.prototype,
      Phone.large,
    ]) {
      for (final unit in TemperatureUnit.values) {
        testWidgets('no number is cut off at either end on ${phone.name}, '
            '${unit.symbol}, at any setpoint', (tester) async {
          final session = StubSession(sampleState(RunPhase.off));
          await pumpHeaterScreen(tester, session, phone: phone, unit: unit);
          final size = tester.getSize(find.byType(TapeScale));

          var shown = 0;
          for (var target = 8.0; target <= 32; target += 0.5) {
            for (final cabin in [-12.0, 12.0, target]) {
              session.emit(
                sampleState(RunPhase.off, target: target, cabin: cabin),
              );
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 500));
              final painter = painterOf(tester);
              final spec = painter.spec;
              final reason = '${phone.name}, set to $target, cabin $cabin';

              for (var v = spec.lo; v <= spec.hi; v++) {
                if (!spec.showsNumber(v)) continue;
                final box = painter.numberBox(v, size);
                final opacity = TapePainter.labelOpacity(
                  box.center.dy,
                  size.height,
                );
                if (opacity == 0) continue;
                shown++;
                // All of the number is on the tape, clear of both ends.
                expect(box.top, greaterThanOrEqualTo(4), reason: '$v: $reason');
                expect(
                  box.bottom,
                  lessThanOrEqualTo(size.height - 4),
                  reason: '$v: $reason',
                );
              }

              // The number under the marker is always at full strength.
              expect(
                TapePainter.labelOpacity(painter.markerY, size.height),
                1,
                reason: reason,
              );
            }
          }
          expect(shown, greaterThan(0));
        });
      }
    }

    testWidgets('on a Pixel 3 at 21 °C the "5" at the bottom is left out', (
      tester,
    ) async {
      // The report: the bottom number of the tape looked clipped. Its tick
      // is 8 px from the tape's end there, deep in the fade.
      final session = StubSession(sampleState(RunPhase.off, cabin: 12));
      await pumpHeaterScreen(tester, session, phone: Phone.pixel3);
      final size = tester.getSize(find.byType(TapeScale));
      final painter = painterOf(tester);
      double opacity(int v) => TapePainter.labelOpacity(
        painter.numberBox(v, size).center.dy,
        size.height,
      );
      expect(
        size.height - painter.numberBox(5, size).center.dy,
        closeTo(8, 0.01),
      );
      expect(opacity(5), 0);
      expect(opacity(10), greaterThan(0.6));
      expect(opacity(15), 1);
      expect(opacity(20), 1);
      expect(opacity(35), greaterThan(0.4));
    });

    test('a number is at full strength or fading with its tick, never a '
        'ghost at the edge', () {
      for (final height in [300.0, 408.0, 422.0, 450.0, 534.0, 700.0]) {
        for (var y = 0.0; y <= height; y += 0.5) {
          final label = TapePainter.labelOpacity(y, height);
          final tick = TapePainter.tickOpacity(y, height);
          expect(label, lessThanOrEqualTo(tick));
          final edge = y < height - y ? y : height - y;
          // Left out wherever its 12 px box, or the 16 px house, would
          // reach the end of the tape.
          if (edge < TapePainter.labelMargin) expect(label, 0);
          if (tick < 0.25) expect(label, 0);
          if (tick >= 0.35) expect(label, tick);
        }
      }
    });
  });

  testWidgets('the cabin zone takes the height that is left', (tester) async {
    Future<double> zoneHeight(Phone phone) async {
      await pumpHeaterScreen(
        tester,
        StubSession(sampleState(RunPhase.off)),
        phone: phone,
      );
      return rectOf(tester, 'zone-cabin').height;
    }

    // The prototype's 451 px, and less on the two smaller phones.
    expect(await zoneHeight(Phone.prototype), 451);
    expect(await zoneHeight(Phone.iPhone12Mini), 812 - 50 - 34 - 305);
    expect(await zoneHeight(Phone.pixel3), 786 - 24 - 48 - 305);
  });

  testWidgets('at 390 x 844 the zones sit where the prototype puts them', (
    tester,
  ) async {
    await pumpHeaterScreen(tester, StubSession(sampleState(RunPhase.off)));
    expect(rectOf(tester, 'zone-header'), const Rect.fromLTWH(20, 54, 350, 44));
    expect(
      rectOf(tester, 'zone-status'),
      const Rect.fromLTWH(20, 110, 350, 109),
    );
    // The cabin zone runs 12 px on into the right margin, for the scale.
    expect(
      rectOf(tester, 'zone-cabin'),
      const Rect.fromLTWH(20, 231, 350 + 12, 451),
    );
    expect(
      rectOf(tester, 'zone-readings'),
      const Rect.fromLTWH(20, 694, 350, 40),
    );
    expect(
      tester.getRect(find.byType(SlideControl)),
      const Rect.fromLTWH(20, 746, 350, 64),
    );
    // Inside the cabin zone: the reading 10 px in and centred, the setpoint
    // 40 px from the right and 8 px lower, the marker 227 px down.
    expect(
      rectOf(tester, 'cabin-reading'),
      const Rect.fromLTWH(30, 231 + 147 + 30, 192, 96),
    );
    expect(
      rectOf(tester, 'setpoint-cluster'),
      const Rect.fromLTWH(20 + 350 - 40 - 88, 231 + 109, 88, 240),
    );
    expect(
      rectOf(tester, 'setpoint-marker'),
      const Rect.fromLTWH(20 + 350 + 12 - 26, 231 + 227, 26, 4),
    );
    // The handles: 56 x 52, 6 px inside the track, 282 px of travel.
    expect(
      tester.getRect(find.bySemanticsLabel('Start heating')),
      const Rect.fromLTWH(20 + 6, 746 + 6, 56, 52),
    );
    expect(
      tester.getRect(find.bySemanticsLabel('Run the fan only')),
      const Rect.fromLTWH(20 + 6 + 282, 746 + 6, 56, 52),
    );
    expect(SlideControl.travelFor(350), 282);
  });
}
