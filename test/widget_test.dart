import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/main.dart';
import 'package:workout_tracker/theme.dart';

void main() {
  testWidgets('app shell builds', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: appTheme,
      home: const Shell(),
    ));

    expect(find.byType(Shell), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Workout'), findsOneWidget);
  });
}
