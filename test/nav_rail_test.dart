import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vardhman_b2b/home/nav_rail.dart';

void main() {
  Future<void> pumpRail(WidgetTester tester, double height) async {
    tester.view.physicalSize = Size(800, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        // The test font's glyphs are about twice as wide as the browser's
        // Roboto, wrapping every label: halved so the labels take the room
        // they do in the app. What is checked is the layout, not the font.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(0.5),
          ),
          child: child!,
        ),
        home: const Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [NavRail(selectedIndex: 0)],
          ),
        ),
      ),
    );
  }

  for (final height in [1000.0, 760.0, 500.0]) {
    testWidgets('every entry in view, no scroller, at ${height.toInt()} px',
        (tester) async {
      await pumpRail(tester, height);

      expect(find.byType(Scrollable), findsNothing);

      for (final label in [
        'Sampling',
        'Labdip',
        'DTM',
        'Bulk',
        'Open',
        'Paid',
        'Stock Check',
      ]) {
        expect(
          tester.getRect(find.text(label)).bottom,
          lessThanOrEqualTo(height),
          reason: label,
        );
      }
    });
  }

  testWidgets('Stock Check is a rail entry like the others', (tester) async {
    await pumpRail(tester, 1000);

    expect(find.byType(NavigationRail), findsNWidgets(3));
    expect(find.text('STOCK'), findsOneWidget);
  });

  testWidgets('Stock Check label sits on one line', (tester) async {
    await pumpRail(tester, 1000);

    // One line: as tall as the one-word labels.
    expect(
      tester.getSize(find.text('Stock Check')).height,
      tester.getSize(find.text('Paid')).height,
    );
  });
}
