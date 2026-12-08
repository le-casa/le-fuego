import 'package:flutter_test/flutter_test.dart';

import 'package:lefuego/main.dart';

void main() {
  testWidgets('shows the app name', (WidgetTester tester) async {
    await tester.pumpWidget(const LeFuegoApp());

    expect(find.text("Le'Fuego"), findsOneWidget);
  });
}
