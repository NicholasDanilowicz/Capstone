import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:capstone_live/main.dart';

void main() {
  testWidgets('GymSightApp renders injected home widget', (WidgetTester tester) async {
    await tester.pumpWidget(
      const GymSightApp(
        home: Scaffold(
          body: Center(child: Text('Test Home View')),
        ),
      ),
    );

    expect(find.text('Test Home View'), findsOneWidget);
  });
}
