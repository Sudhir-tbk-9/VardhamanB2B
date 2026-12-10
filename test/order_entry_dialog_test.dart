import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/segment/order_entry_dialog.dart';
import 'package:vardhman_b2b/segment/segment_controller.dart';
import 'package:vardhman_b2b/segment/segment_dialog.dart';

void main() {
  setUp(() {
    SegmentController.clearStored();
    html.window.localStorage.clear();
  });

  tearDown(Get.reset);

  Future<void> openOrder(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Get.put(SegmentController()).select(OrderSegment.industry);

    await tester.pumpWidget(
      const GetMaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              // Like the top bar of HomeScaffold.
              SizedBox(
                height: 50,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [SegmentHeaderButton(), SizedBox(width: 120)],
                ),
              ),
              Expanded(child: SizedBox()),
            ],
          ),
        ),
      ),
    );

    showOrderEntryDialog<void>(
      const SizedBox(width: 600, height: 2000, child: Text('Order form')),
    );

    // The glow repeats: no pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('the order opens below the header, with the segment lit up',
      (tester) async {
    await openOrder(tester, const Size(1280, 800));

    // Even a tall form starts below the 50 px top bar.
    expect(
        tester.getRect(find.text('Order form')).top, greaterThanOrEqualTo(50));

    // The segment shown twice: in the header, and lit up over it, above
    // the barrier.
    final labels = find.text('IND · Industry');

    expect(labels, findsNWidgets(2));
    expect(
      tester.getCenter(labels.last),
      offsetMoreOrLessEquals(tester.getCenter(labels.first), epsilon: 1),
    );
  });

  testWidgets('a phone-sized window keeps the order full screen',
      (tester) async {
    await openOrder(tester, const Size(500, 800));

    expect(tester.getRect(find.text('Order form')).top, 0);
    expect(find.text('IND'), findsOneWidget);
  });
}
