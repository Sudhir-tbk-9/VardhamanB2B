import 'dart:ffi' show DynamicLibrary;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vardhman_b2b/bulk/create_bulk_order_view.dart';
import 'package:vardhman_b2b/common/catalog_search_field.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:get/get.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/open.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/item_catalog_info.dart';
import 'package:vardhman_b2b/api/user_address.dart';
import 'package:vardhman_b2b/bulk/bulk_entry_controller.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/dtm/create_dtm_order_view.dart';
import 'package:vardhman_b2b/dtm/dtm_entry_controller.dart';
import 'package:vardhman_b2b/labdip/labdip_entry_controller.dart';
import 'package:vardhman_b2b/sampling/sampling_entry_controller.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/segment/segment_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

final _user = UserDetail(
  soldToNumber: '1001',
  isMobileUser: false,
  mobileNumber: '',
  canSendSMS: false,
  whatsAppNumber: '',
  canSendWhatsApp: false,
  email: '',
  name: 'Buyer',
  companyCode: '',
  companyName: '',
  role: '',
  category: '',
  discountPercent: 0,
);

class _FakeUserController extends GetxController implements UserController {
  @override
  final rxUserDetail = _user.obs;

  @override
  final rxDeliveryAddress = Rxn<UserAddress>();

  @override
  final rxDeliveryAddresses = RxList<UserAddress>();

  @override
  String lastMerchandiser = '';

  @override
  String get shipToNumber => '1001';

  @override
  String get branchPlant => '';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCatalogController extends GetxController
    implements CatalogController {
  @override
  List<ItemCatalogInfo> get orderItems => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrderReviewController extends GetxController
    implements OrderReviewController {
  @override
  String getUomDescription(String uom) => 'Cones';

  @override
  String get shipToDisplay => 'Ludhiana';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  open.overrideFor(
    OperatingSystem.windows,
    () => DynamicLibrary.open('winsqlite3.dll'),
  );

  late Database database;

  setUp(() {
    database = Get.put(Database.forTesting(NativeDatabase.memory()));
    Get.put<UserController>(_FakeUserController(), tag: 'userController');
    Get.put<CatalogController>(_FakeCatalogController());
    Get.put<OrderReviewController>(_FakeOrderReviewController());
    Get.put(SegmentController(draftOrdersLoader: () async => []));
  });

  tearDown(() async {
    await database.close();
    Get.reset();
  });

  String fields(BulkEntryController c) => {
        'article': c.rxArticle.value,
        'brand': c.rxBrand.value,
        'shade': c.rxShade.value,
        'uom': c.rxUom.value,
        'uomWithDesc': c.rxUomWithDesc.value,
        'ticket': c.rxTicket.value,
        'color': c.rxColor.value,
        'price': c.rxUnitPrice.value,
        'qty': c.rxQuantity.value,
      }.toString();

  DraftTableData importedLine({String uom = ''}) => DraftTableData(
        id: 1,
        soldTo: '1001',
        orderType: 'BK',
        orderNumber: 1,
        merchandiser: 'M',
        lineNumber: 1,
        shade: 'P91',
        buyer: 'B',
        buyerCode: '',
        firstLightSource: 'D65',
        secondLightSource: '',
        substrate: '',
        tex: '',
        ticket: '',
        brand: '',
        article: 'A8930',
        requestType: '',
        colorName: '',
        lab: '',
        remark: '',
        billingType: '',
        uom: uom,
        endUse: '',
        quantity: 5,
        colorRemark: '',
        lastUpdated: DateTime(2026),
        qtxFileName: '',
        poNumber: 'PO1',
        poFileName: '',
      );

  // The app is wrapped for toasts ("UOM not found" for this line).
  Future<void> pumpToasts(WidgetTester tester) => tester.pumpWidget(
        const ToastificationWrapper(
          child: MaterialApp(home: Scaffold(body: SizedBox())),
        ),
      );

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
  }

  testWidgets(
      'a selected line imported without a UOM keeps its shade when a UOM is '
      'picked', (tester) async {
    await pumpToasts(tester);

    final c = BulkEntryController(orderNumber: 1);

    c.selectBulkOrderLine(importedLine());
    await settle(tester);

    expect(c.rxShade.value, 'P91');
    expect(c.rxUomWithDesc.value, '');

    c.rxUomWithDesc.value = 'CN - Cones';
    await settle(tester);

    expect(c.rxUom.value, 'CN');
    expect(c.rxShade.value, 'P91');

    // A second UOM change keeps it too, until the shade is changed.
    c.rxUomWithDesc.value = 'TB - Tubes';
    await settle(tester);

    expect(c.rxShade.value, 'P91');

    // Let the toasts run out.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets(
      'once the user changes the shade, a UOM change resets it as before',
      (tester) async {
    await pumpToasts(tester);

    final c = BulkEntryController(orderNumber: 1);

    c.selectBulkOrderLine(importedLine());
    await settle(tester);

    c.rxShade.value = 'W32117';
    await settle(tester);

    c.rxUomWithDesc.value = 'CN - Cones';
    await settle(tester);

    expect(c.rxShade.value, '');

    await tester.pump(const Duration(seconds: 5));
  });

  test('Add Line keeps the article, clears shade, UOM, ticket and quantity',
      () async {
    final c = BulkEntryController(orderNumber: 1);

    c.rxMerchandiser.value = 'M';
    c.rxBuyerName.value = 'B';
    c.rxFirstLightSource.value = 'D65';
    c.rxPoNumber.value = 'PO1';

    // As the user enters a line.
    c.rxArticle.value = 'A100';
    c.rxBrand.value = 'BR';
    c.rxTex.value = '40';
    c.rxSubstrate.value = 'PES';
    c.rxUomWithDesc.value = 'CN - Cones';
    c.rxShade.value = 'S1';
    c.rxTicket.value = 'T1';
    c.rxColor.value = 'RED';
    c.rxQuantity.value = '5';

    await Future<void>.delayed(const Duration(milliseconds: 200));
    // A100's shade list, as the catalog loads it: only its shades are
    // taken.
    c.rxShades.assignAll(['S1']);
    // ignore: avoid_print
    print('before add: ${fields(c)}');

    c.addBulkOrderLine();
    // ignore: avoid_print
    print('right after add: ${fields(c)}');

    await Future<void>.delayed(const Duration(seconds: 2));
    // ignore: avoid_print
    print('2s after add: ${fields(c)} lines=${c.rxBulkOrderLines.length}');

    expect(c.rxBulkOrderLines, hasLength(1));
    expect(c.rxArticle.value, 'A100');
    expect(c.rxBrand.value, 'BR');
    expect(c.rxShade.value, '');
    expect(c.rxUom.value, '');
    expect(c.rxTicket.value, '');
    expect(c.rxColor.value, '');
    expect(c.rxQuantity.value, '');
  });

  testWidgets('Add Line on the form shows Shade and Quantity empty',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final c = Get.put(BulkEntryController(orderNumber: 1));

    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: CreateBulkOrderView())),
    );

    await tester.runAsync(() async {
      c.rxMerchandiser.value = 'M';
      c.rxBuyerName.value = 'B';
      c.rxFirstLightSource.value = 'D65';
      c.rxPoNumber.value = 'PO1';
      c.rxArticle.value = 'A100';
      c.rxBrand.value = 'BR';
      c.rxUomWithDesc.value = 'CN - Cones';
      c.rxShade.value = 'S1';
      c.rxColor.value = 'RED';
      c.rxQuantity.value = '57';
      await Future<void>.delayed(const Duration(milliseconds: 200));
      c.rxShades.assignAll(['S1']);
    });
    await tester.pump();

    expect(find.text('S1'), findsWidgets);
    expect(find.text('57'), findsOneWidget);

    await tester.tap(find.text('Add Line'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // ignore: avoid_print
    print('after Add Line: ${fields(c)} lines=${c.rxBulkOrderLines.length}');

    expect(c.rxBulkOrderLines, hasLength(1));
    expect(find.text('A100'), findsWidgets);
    // Shade and Quantity fields: only the saved line in the table may show
    // them now.
    expect(
      find.descendant(
        of: find.byType(CatalogSearchField),
        matching: find.text('S1'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(NewOrderTextField),
        matching: find.text('57'),
      ),
      findsNothing,
    );
  });

  testWidgets('a new line shows in the lines table (its own Obx)',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final c = Get.put(BulkEntryController(orderNumber: 1));

    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: CreateBulkOrderView())),
    );
    await tester.pump();

    expect(find.text('No Order Lines'), findsOneWidget);

    // A line saved (as Add Line or the Excel upload do), with the form's
    // own inputs untouched.
    await tester.runAsync(() async {
      await database.managers.draftTable.create(
        (o) => o(
          article: 'A100',
          billingType: '',
          brand: 'BR',
          buyer: 'B',
          buyerCode: '',
          colorName: '',
          remark: '',
          endUse: '',
          firstLightSource: 'D65',
          lab: '',
          lineNumber: 1,
          orderNumber: 1,
          orderType: 'BK',
          quantity: 5,
          requestType: '',
          secondLightSource: '',
          shade: 'S1',
          soldTo: '1001',
          substrate: '',
          tex: '',
          ticket: '',
          uom: 'CN',
          colorRemark: '',
          lastUpdated: DateTime.now(),
          merchandiser: 'M',
          qtxFileName: '',
          poNumber: 'PO1',
          poFileName: '',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(c.rxBulkOrderLines, hasLength(1));
    expect(find.text('No Order Lines'), findsNothing);
    expect(find.text('S1'), findsOneWidget);
  });

  test('DTM Add Line keeps the article, clears the line fields', () async {
    final c = DtmEntryController(orderNumber: 2);

    c.rxMerchandiser.value = 'M';
    c.rxBuyerName.value = 'B';
    c.rxFirstLightSource.value = 'D65';
    c.rxPoNumber.value = 'PO1';
    c.rxArticle.value = 'A100';
    c.rxBrand.value = 'BR';
    c.rxUomWithDesc.value = 'CN - Cones';
    c.rxShade.value = 'SWT001';
    c.rxColor.value = 'RED';
    c.rxQuantity.value = '5';
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // A100's shade list, as the catalog loads it.
    c.rxShades.assignAll(['SWT001']);

    await c.addDtmOrderLine();
    await Future<void>.delayed(const Duration(seconds: 1));

    expect(c.rxDtmOrderLines, hasLength(1));
    expect(c.rxArticle.value, 'A100');
    expect(c.rxBrand.value, 'BR');
    expect(c.rxShade.value, '');
    expect(c.rxUom.value, '');
    expect(c.rxTicket.value, '');
    expect(c.rxColor.value, '');
    expect(c.rxQuantity.value, '');
  });

  test('DTM EDD: 18 days from today, user can change it, Clear Inputs keeps it',
      () async {
    final c = DtmEntryController(orderNumber: 5);
    final today = DateTime.now();
    final in18Days = DateTime(today.year, today.month, today.day + 18);

    expect(c.rxRequestedDate.value, in18Days);
    expect(c.canClearInputs, isFalse);

    final picked = DateTime(today.year, today.month, today.day + 30);
    c.rxRequestedDate.value = picked;
    expect(c.rxRequestedDate.value, picked);
    // Clear Inputs leaves the EDD, so a changed EDD alone is nothing to clear.
    expect(c.canClearInputs, isFalse);

    // As the Clear Inputs button: the EDD stays.
    c.clearAllInputs(skipHashCodes: [c.rxRequestedDate.hashCode]);
    expect(c.rxRequestedDate.value, picked);

    // Anywhere else (e.g. a line is picked) it goes back to the default.
    c.clearAllInputs();
    expect(c.rxRequestedDate.value, in18Days);

    // Lets the controller's draft line query finish before tearDown.
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });

  for (final kind in ['Labdip', 'Sampling']) {
    test('$kind Add Line keeps the article, clears Shade, UOM, Color, L/A/B',
        () async {
      final dynamic c = kind == 'Labdip'
          ? LabdipEntryController(orderNumber: 3)
          : SamplingEntryController(orderNumber: 4);

      c.rxMerchandiser.value = 'M';
      c.rxBuyerName.value = 'B';
      c.rxFirstLightSource.value = 'D65';
      c.rxArticle.value = 'A100';
      c.rxBrand.value = 'BR';
      c.rxUomWithDesc.value = 'CN - Cones';
      c.rxShade.value = 'SWT001';
      c.rxColor.value = 'RED';
      c.rxL.value = '50';
      c.rxA.value = '10';
      c.rxB.value = '-5';
      await Future<void>.delayed(const Duration(milliseconds: 200));
      // A100's shade list, as the catalog loads it.
      (c.rxShades as RxList<String>).assignAll(['SWT001']);

      await c.addLapdipOrderLine();
      await Future<void>.delayed(const Duration(seconds: 1));

      final lines = kind == 'Labdip'
          ? c.rxLabdipOrderLines as List
          : c.rxSamplingOrderLines as List;

      expect(lines, hasLength(1));
      expect(c.rxArticle.value, 'A100');
      expect(c.rxBrand.value, 'BR');
      expect(c.rxShade.value, '');
      expect(c.rxUom.value, '');
      expect(c.rxTicket.value, '');
      expect(c.rxColor.value, '');
      expect(c.rxL.value, '');
      expect(c.rxA.value, '');
      expect(c.rxB.value, '');
    });

    testWidgets('$kind Add Line refuses a typed shade JDE does not have',
        (tester) async {
      await pumpToasts(tester);

      final dynamic c = kind == 'Labdip'
          ? LabdipEntryController(orderNumber: 13)
          : SamplingEntryController(orderNumber: 14);

      c.rxMerchandiser.value = 'M';
      c.rxBuyerName.value = 'B';
      c.rxFirstLightSource.value = 'D65';
      c.rxArticle.value = 'A100';
      c.rxUomWithDesc.value = 'CN - Cones';
      c.rxColor.value = 'RED';
      await settle(tester);
      // A100's shade list: the typed shade is not in it, and JDE (not
      // reachable in tests) does not confirm it.
      (c.rxShades as RxList<String>).assignAll(['SWT001']);
      c.rxShade.value = 'NIFEJWODI';
      await settle(tester);

      await tester.runAsync(() async {
        await c.addLapdipOrderLine();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();

      final lines = kind == 'Labdip'
          ? c.rxLabdipOrderLines as List
          : c.rxSamplingOrderLines as List;

      expect(lines, isEmpty);

      // Let the toasts run out.
      await tester.pump(const Duration(seconds: 5));
    });
  }

  for (final size in [const Size(1920, 1080), const Size(1536, 730)]) {
    testWidgets('DTM Remark is a 2 line text area at $size', (tester) async {
      await _pumpDtmForm(tester, size);

      final remark = find.ancestor(
        of: find.textContaining('A long remark'),
        matching: find.byType(FieldBox),
      );

      expect(remark, findsOneWidget);
      // A 2 line text area: taller than a one line field (36).
      expect(tester.getSize(remark).height, allOf(greaterThan(40), lessThan(78)));

      // An "R" article: the TC box shows, under the Remark field, and the
      // Remark field keeps the full width of its column.
      final tcBox = find.text('Tick if TC Required');

      expect(tcBox, findsOneWidget);
      expect(
        tester.getTopLeft(tcBox).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(remark).dy),
      );
      expect(
        tester.getTopLeft(tcBox).dx,
        lessThan(tester.getTopRight(remark).dx),
      );

      // ignore: avoid_print
      print('Remark box at $size: ${tester.getSize(remark)}, TC box at '
          '${tester.getTopLeft(tcBox)}');

      // Lets the form's timers run out before the test ends.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}

/// The DTM form with a 3 line Remark text area: no overflow at [size].
Future<void> _pumpDtmForm(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final c = Get.put(DtmEntryController(orderNumber: 6));

  await tester.pumpWidget(
    const GetMaterialApp(home: Scaffold(body: CreateDtmOrderView())),
  );

  await tester.runAsync(() async {
    c.rxArticle.value = 'RS826';
    c.rxRemark.value = 'A long remark that should wrap over more than one '
        'line of the Remark text area on the DTM form';
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
}
