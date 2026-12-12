import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/heater/slide_control.dart';

import 'support/bluetooth.dart';
import 'support/harness.dart';

Finder semantics(String label) => find.bySemanticsLabel(label);

/// A stand-in session with a real heater's capabilities, which records
/// what it is sent and does not act on it: the heater stays as it was,
/// like one that ignores a command.
StubSession realStub(HeaterState state) => StubSession(
  state,
  capabilities: HcalorySession.heaterCapabilities,
  description: const HeaterDescription(
    family: 'hcalory',
    displayName: 'Heater0000',
  ),
);

/// One command for one finished slide, and never a second by itself.
///
/// A snoop log of 2026-12-11 has the on button written three times within
/// two seconds from the fault screen. These tests go down the path from
/// the slider to the session and show that one slide gives one command:
/// nothing on the way sends twice, not a rebuild, not the handle springing
/// back, not a status frame arriving, not time passing.
void main() {
  setUpAll(loadAppFonts);

  /// The middle of the flame handle, wherever it is now.
  Offset flame(WidgetTester tester) =>
      tester.getCenter(find.byKey(const ValueKey('heat-handle')));

  double travel(WidgetTester tester) =>
      SlideControl.travelFor(tester.getSize(find.byType(SlideControl)).width);

  testWidgets('one slide in a fault sends one start, however long the fault '
      'then stays', (tester) async {
    final session = realStub(hcaloryReading(statusHex(faultE08)));
    await pumpHeaterScreen(tester, session);
    await slide(tester, 'Try heating again', 1);
    expect(session.sent, [const StartHeating()]);

    // The heater says nothing new: the handle has sprung back and the
    // screen still shows the fault. Status frames keep arriving, each one
    // a rebuild, for half a minute.
    for (var second = 0; second < 30; second++) {
      session.emit(hcaloryReading(statusHex(faultE08)));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Error 08'), findsOneWidget);
    expect(session.sent, [const StartHeating()]);
  });

  testWidgets('each further slide is one more start: three slides, three '
      'commands', (tester) async {
    // What the snoop log shows, as far as the code can tell: the person
    // slid three times.
    final session = realStub(hcaloryReading(statusHex(faultE08)));
    await pumpHeaterScreen(tester, session);
    for (var i = 1; i <= 3; i++) {
      await slide(tester, 'Try heating again', 1);
      expect(session.sent, hasLength(i));
    }
    expect(session.sent, everyElement(const StartHeating()));
  });

  testWidgets('a rebuild in the middle of a slide and after it sends nothing '
      'more', (tester) async {
    final session = realStub(hcaloryReading(statusHex(faultE08)));
    await pumpHeaterScreen(tester, session);
    final gesture = await tester.startGesture(flame(tester));
    await tester.pump();
    await gesture.moveBy(Offset(travel(tester) / 2, 0));
    // A status frame arrives under the finger.
    session.emit(hcaloryReading(statusHex(faultE08)));
    await tester.pump();
    expect(session.sent, isEmpty);
    await gesture.moveBy(Offset(travel(tester) / 2, 0));
    await tester.pump();
    expect(session.sent, isEmpty, reason: 'nothing before the finger lifts');
    await gesture.up();
    session.emit(hcaloryReading(statusHex(faultE08)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(session.sent, [const StartHeating()]);
  });

  testWidgets('a touch on the handle while it springs back is not a second '
      'slide', (tester) async {
    // After a slide the heater has not answered yet, so the handle starts
    // back to its own end. For a moment it is still past the line. A finger
    // that bounces on the glass, or comes down on it again, lets go of it
    // there without having slid it.
    final session = realStub(hcaloryReading(statusHex(faultE08)));
    await pumpHeaterScreen(tester, session);
    final gesture = await tester.startGesture(flame(tester));
    await tester.pump();
    await gesture.moveBy(Offset(travel(tester), 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(session.sent, [const StartHeating()]);

    // 20 ms later the handle has hardly moved.
    await tester.pump(const Duration(milliseconds: 20));
    final again = await tester.startGesture(flame(tester));
    await tester.pump();
    await again.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(session.sent, [const StartHeating()]);
  });

  testWidgets('the same for a stop: a touch on the handle springing back to '
      'the far end is not a second stop', (tester) async {
    final session = realStub(hcaloryReading(statusHex(heating25C)));
    await pumpHeaterScreen(tester, session);
    final gesture = await tester.startGesture(flame(tester));
    await tester.pump();
    await gesture.moveBy(Offset(-travel(tester), 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(session.sent, [const StopHeater()]);

    await tester.pump(const Duration(milliseconds: 20));
    final again = await tester.startGesture(flame(tester));
    await tester.pump();
    await again.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(session.sent, [const StopHeater()]);
  });

  testWidgets('nor a second fan start', (tester) async {
    final session = realStub(hcaloryReading(statusHex(offAfterManualStop)));
    await pumpHeaterScreen(tester, session);
    Offset fan() => tester.getCenter(find.byKey(const ValueKey('fan-handle')));
    final gesture = await tester.startGesture(fan());
    await tester.pump();
    await gesture.moveBy(Offset(-travel(tester), 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(session.sent, [const StartVentilation()]);

    await tester.pump(const Duration(milliseconds: 20));
    final again = await tester.startGesture(fan());
    await tester.pump();
    await again.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(session.sent, [const StartVentilation()]);
  });

  testWidgets('a slide that starts where the last one let go still counts '
      'once it is slid home and across again', (tester) async {
    // The rule above must not eat a real second slide.
    final session = realStub(hcaloryReading(statusHex(faultE08)));
    await pumpHeaterScreen(tester, session);
    await slide(tester, 'Try heating again', 1);
    await slide(tester, 'Try heating again', 0.8);
    expect(session.sent, [const StartHeating(), const StartHeating()]);
  });
}
