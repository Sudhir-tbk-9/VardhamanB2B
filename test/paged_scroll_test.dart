import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vardhman_b2b/common/paged_scroll.dart';

void main() {
  Widget list(int itemCount) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: PagedScroll(
              itemCount: itemCount,
              builder: (context, shownCount) => Column(
                children: [
                  for (var i = 0; i < shownCount; i++)
                    SizedBox(height: 40, child: Text('row $i')),
                ],
              ),
            ),
          ),
        ),
      );

  testWidgets('Builds a window of rows, with a spinner below', (tester) async {
    await tester.pumpWidget(list(500));
    await tester.pump(const Duration(milliseconds: 50));

    // 400 / 40 + 10 = 20 rows: the window and some to scroll into.
    expect(find.text('row 19', skipOffstage: false), findsOneWidget);
    expect(find.text('row 20', skipOffstage: false), findsNothing);
    expect(
      find.byType(CircularProgressIndicator, skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('Scrolling to the bottom loads the next page', (tester) async {
    await tester.pumpWidget(list(500));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('row 20', skipOffstage: false), findsOneWidget);
    expect(find.text('row 499', skipOffstage: false), findsNothing);
  });

  testWidgets('A short list is built whole, without a spinner', (tester) async {
    await tester.pumpWidget(list(5));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('row 4'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
