import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import 'package:vardhman_b2b/common/put_order_controller.dart';

class _OrderController extends GetxController {}

void main() {
  tearDown(Get.reset);

  /// Closes a dialog, then puts the controller right away, as Place Order
  /// in Stock Check does; returns whether it is still there once the
  /// dialog is gone.
  Future<bool> putAfterClosingDialog(
    WidgetTester tester,
    void Function() put,
  ) async {
    // Like the app: GetMaterialApp.router with go_router on Get.key, so no
    // GetObserver moves GetX's current route back when the dialog closes.
    final router = GoRouter(
      navigatorKey: Get.key,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: SizedBox()),
        ),
      ],
    );

    await tester.pumpWidget(
      GetMaterialApp.router(
        routerDelegate: router.routerDelegate,
        routeInformationParser: router.routeInformationParser,
        routeInformationProvider: router.routeInformationProvider,
      ),
    );

    Get.dialog(const AlertDialog(content: Text('Stock Check')));
    await tester.pumpAndSettle();

    Get.back();
    put();

    await tester.pumpAndSettle();

    expect(find.text('Stock Check'), findsNothing);

    return Get.isRegistered<_OrderController>();
  }

  testWidgets('a plain Get.put goes with the dialog closing (the bug)',
      (tester) async {
    expect(
      await putAfterClosingDialog(tester, () {
        Get.put(_OrderController());
      }),
      isFalse,
    );
  });

  testWidgets('putOrderController keeps it for the order screen',
      (tester) async {
    expect(
      await putAfterClosingDialog(
        tester,
        () {
          putOrderController(_OrderController());
        },
      ),
      isTrue,
    );
  });
}
