import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/main.dart';

import 'support/harness.dart';

/// The app as it starts, on the demo heater, with the developer gestures a
/// debug build or a LEFUEGO_DEV build has.
void main() {
  setUpAll(loadAppFonts);

  Future<void> pumpApp(WidgetTester tester) async {
    const phone = Phone.prototype;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = phone.size;
    tester.view.padding = FakeViewPadding(top: phone.top, bottom: phone.bottom);
    tester.view.viewPadding = FakeViewPadding(
      top: phone.top,
      bottom: phone.bottom,
    );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const LeFuegoApp());
    // Take the app down inside the test, so the demo heater is closed.
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  testWidgets('a long press on the headline steps through the sample faults', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Off'), findsOneWidget);

    await tester.longPress(find.text('Off'));
    await tester.pump();
    expect(find.text('Error 08'), findsOneWidget);

    await tester.longPress(find.text('Error 08'));
    await tester.pump();
    expect(find.text('Error 09'), findsOneWidget);
  });

  testWidgets('a long press on the cabin reading switches the units', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.textContaining('°F'), findsNothing);

    await tester.longPress(find.byKey(const ValueKey('cabin-reading')));
    await tester.pump();
    expect(find.textContaining('°F'), findsWidgets);

    await tester.longPress(find.byKey(const ValueKey('cabin-reading')));
    await tester.pump();
    expect(find.textContaining('°F'), findsNothing);
  });
}
