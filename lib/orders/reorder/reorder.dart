import 'dart:typed_data';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:vardhman_b2b/common/put_order_controller.dart';
import 'package:vardhman_b2b/segment/order_entry_dialog.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/buyer_info.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/api/order_header_line.dart';
import 'package:vardhman_b2b/bulk/bulk_entry_controller.dart';
import 'package:vardhman_b2b/bulk/create_bulk_order_view.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/dtm/create_dtm_order_view.dart';
import 'package:vardhman_b2b/dtm/dtm_entry_controller.dart';
import 'package:vardhman_b2b/labdip/create_labdip_order_view.dart';
import 'package:vardhman_b2b/labdip/labdip_entry_controller.dart';
import 'package:vardhman_b2b/orders/direct_delivery_tc.dart';
import 'package:vardhman_b2b/orders/order_line_payload.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_dialog.dart';
import 'package:vardhman_b2b/sampling/create_sampling_order_view.dart';
import 'package:vardhman_b2b/sampling/sampling_entry_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

enum ReorderType {
  bulk('BK', 'Bulk'),
  dtm('DT', 'DTM'),
  labdip('LD', 'Labdip'),
  // Sampling drafts are saved as LD, as its New Order screen does.
  sampling('LD', 'Sampling');

  const ReorderType(this.draftType, this.label);

  /// orderType of the draft lines the type's New Order screen lists.
  final String draftType;

  final String label;

  /// Bulk and DTM lines have a quantity, a PO and a unit price. Labdip and
  /// Sampling lines are always one, with no PO or price.
  bool get isProductionOrder => this == bulk || this == dtm;

  /// The Reorder dialog has no Remarks column for Bulk; a line keeps the
  /// old line's remark, which New Order can still change.
  bool get hasRemarks => this != bulk;
}

/// Reorder of a placed order's [lines], whole or selected. First the
/// Reorder dialog ([ReorderDialog]) lists them with every column read-only
/// except Quantity and Remarks, and asks for the new PO Number (and PO
/// file) of a Bulk / DTM order. Continue puts them on a new draft order as
/// ordinary lines and opens that order in the type's New Order screen,
/// where the user can still change any of them, add new lines with the
/// form, and submit.
///
/// DTM orders the matched final shade, or the swatch shade of a line not
/// matched yet ([permanentShadeLineOf]); Labdip and Sampling the line's own
/// shade.
Future<void> openReorder({
  required ReorderType type,
  required OrderHeaderLine header,
  required List<OrderDetailLine> lines,
  OrderDetailLine? Function(OrderDetailLine line)? permanentShadeLineOf,
}) async {
  if (lines.isEmpty) {
    return;
  }

  final buyerInfos = await Api.fetchBuyerInfos();

  final reorderLines = lines
      .map(
        (line) => _reorderLineOf(
          type: type,
          line: line,
          itemLine:
              permanentShadeLineOf == null ? line : permanentShadeLineOf(line),
          buyerInfos: buyerInfos,
        ),
      )
      .nonNulls
      .toList();

  if (reorderLines.isEmpty) {
    toastification.show(
      autoCloseDuration: const Duration(seconds: 5),
      primaryColor: VardhmanColors.red,
      title: const Text('None of these lines can be reordered.'),
    );

    return;
  }

  if (Get.isRegistered<ReorderController>()) {
    Get.delete<ReorderController>();
  }

  Get.put(
    ReorderController(
      type: type,
      header: header,
      lines: reorderLines,
    ),
  );

  await Get.dialog(
    const ReorderDialog(),
    barrierDismissible: false,
  );

  if (Get.isRegistered<ReorderController>()) {
    Get.delete<ReorderController>();
  }
}

/// A placed line to order again: everything as before except the Quantity
/// and Remark, which the user may change in the Reorder dialog.
class ReorderLine {
  ReorderLine({
    required this.article,
    required this.uom,
    required this.shade,
    required this.buyerCode,
    required this.buyer,
    required this.firstLightSource,
    required this.secondLightSource,
    required this.ticket,
    required this.brand,
    required this.tex,
    required this.substrate,
    required this.isTcLine,
    required int quantity,
    required String remark,
  })  : rxQuantity = (quantity > 0 ? '$quantity' : '').obs,
        rxRemark = remark.obs;

  final String article;
  final String uom;
  final String shade;

  /// Empty for an "other" buyer, as New Order saves it.
  final String buyerCode;
  final String buyer;
  final String firstLightSource;
  final String secondLightSource;
  final String ticket;
  final String brand;
  final String tex;
  final String substrate;

  /// The old line was a "Direct delivery - TC required" line.
  final bool isTcLine;

  final RxString rxQuantity;

  /// The user's remark, without "TC Required".
  final RxString rxRemark;

  /// Unit price for the current Ship-To; null while loading or when JDE
  /// has none.
  final rxUnitPrice = Rxn<double>();
  final rxPriceLoading = false.obs;

  int get quantity => int.tryParse(rxQuantity.value.trim()) ?? 0;

  String get itemNumber =>
      getItemNumber(article: article, uom: uom, shade: shade);
}

/// State of the Reorder dialog: the lines, the new PO Number and PO file
/// (Bulk / DTM), unit prices for the Ship-To selected now.
class ReorderController extends GetxController {
  ReorderController({
    required this.type,
    required this.header,
    required List<ReorderLine> lines,
  }) {
    rxLines.assignAll(lines);
  }

  final ReorderType type;

  final OrderHeaderLine header;

  final _userController = Get.find<UserController>(tag: 'userController');

  final rxLines = <ReorderLine>[].obs;

  final rxPoNumber = ''.obs;
  final rxPoFileName = ''.obs;
  final rxPoFileBytes = Rxn<Uint8List>();

  /// True while the draft is saved and New Order opened.
  final rxIsContinuing = false.obs;

  /// Shown in red once Continue was pressed with a field missing.
  final rxShowErrors = false.obs;

  Worker? _shipToWorker;

  /// Merchandiser of the old order. JDE gives it back as
  /// "<merchandiser>|<B2B order>-<PO>".
  String get merchandiser => header.merchandiser.split('|').first.trim();

  String get oldOrderNumber => header.orderNumberString;

  bool get poNumberHasError =>
      type.isProductionOrder &&
      rxShowErrors.value &&
      rxPoNumber.value.trim().isEmpty;

  bool quantityHasError(ReorderLine line) =>
      type.isProductionOrder && rxShowErrors.value && line.quantity < 1;

  bool get isPriceLoading => rxLines.any((line) => line.rxPriceLoading.value);

  @override
  void onInit() {
    super.onInit();

    // Prices follow the Ship-To, as on New Order. Labdip and Sampling have
    // no price.
    if (type.isProductionOrder) {
      _refreshPrices();

      _shipToWorker = ever(
        _userController.rxDeliveryAddress,
        (_) => _refreshPrices(),
      );
    }
  }

  @override
  void onClose() {
    _shipToWorker?.dispose();

    super.onClose();
  }

  void removeLine(ReorderLine line) {
    if (rxLines.length > 1) {
      rxLines.remove(line);
    }
  }

  /// Unit price of each line's item for the Ship-To selected now, as New
  /// Order fetches it when a line is added.
  Future<void> _refreshPrices() async {
    final shipTo = _userController.shipToNumber;

    final lines = rxLines.toList();

    for (final line in lines) {
      line.rxPriceLoading.value = true;
    }

    final itemNumbers = {for (final line in lines) line.itemNumber};

    final prices = Map.fromIterables(
      itemNumbers,
      await Future.wait(
        itemNumbers.map(
          (itemNumber) => Api.fetchUnitPrice(
            soldToNumber: _userController.rxUserDetail.value.soldToNumber,
            shipToNumber: shipTo,
            itemNumber: itemNumber,
            businessUnit: _userController.branchPlant,
            effectiveDate: DateTime.now(),
            logLabel: '[REORDER] Unit price',
          ),
        ),
      ),
    );

    // Ship-To changed meanwhile: the newer call fills the prices.
    if (shipTo != _userController.shipToNumber) {
      return;
    }

    for (final line in lines) {
      final price = prices[line.itemNumber];

      line.rxUnitPrice.value = price != null && price > 0 ? price : null;

      line.rxPriceLoading.value = false;
    }
  }

  /// Checks the PO Number and quantities, then saves the lines on a new
  /// draft order and opens it in the type's New Order screen.
  Future<void> continueToNewOrder() async {
    rxShowErrors.value = true;

    if (poNumberHasError || rxLines.any(quantityHasError)) {
      toastification.show(
        autoCloseDuration: const Duration(seconds: 4),
        primaryColor: VardhmanColors.red,
        title: Text(
          poNumberHasError
              ? 'Enter the PO Number'
              : 'Enter a quantity on every line',
        ),
      );

      return;
    }

    rxIsContinuing.value = true;

    try {
      final draftOrderNumber = await Api.fetchDraftOrderNumber();

      if (draftOrderNumber == null) {
        toastification.show(
          autoCloseDuration: const Duration(seconds: 3),
          primaryColor: VardhmanColors.red,
          title: const Text('Failed to fetch new order number!'),
        );

        return;
      }

      final lines = rxLines.toList();

      await _saveDraftLines(
        type: type,
        orderNumber: draftOrderNumber,
        merchandiser: merchandiser,
        reorderLines: lines,
        poNumber: type.isProductionOrder ? rxPoNumber.value.trim() : '',
        poFileName: type.isProductionOrder ? rxPoFileName.value : '',
        poFileBytes: type.isProductionOrder ? rxPoFileBytes.value : null,
      );

      debugPrint('[REORDER] $oldOrderNumber: ${lines.length} line(s) on '
          'draft $draftOrderNumber (${type.label})');

      // Closes the Reorder dialog; New Order opens in its place.
      Get.back();

      _openNewOrder(
        type: type,
        orderNumber: draftOrderNumber,
        merchandiser: merchandiser,
      );

      toastification.show(
        autoCloseDuration: const Duration(seconds: 8),
        primaryColor: VardhmanColors.green,
        title: Text(
          '${lines.length} line${lines.length == 1 ? '' : 's'} '
          'from order $oldOrderNumber added',
        ),
        description: const Text(
          'Select a line to change it. Add more lines with the form.',
        ),
      );
    } finally {
      rxIsContinuing.value = false;
    }
  }
}

ReorderLine? _reorderLineOf({
  required ReorderType type,
  required OrderDetailLine line,
  required OrderDetailLine? itemLine,
  required List<BuyerInfo> buyerInfos,
}) {
  final itemParts = itemLine?.item.trim().split(RegExp(r'\s+')) ?? [];

  if (itemParts.length != 3) {
    debugPrint('[REORDER] Line ${line.lineNumber} skipped: item '
        '"${itemLine?.item}" is not Article UOM Shade');

    return null;
  }

  final [article, uom, shade] = itemParts;

  final buyerCode = line.buyerCode.trim();

  final isOtherBuyer = buyerCode.isEmpty || buyerCode == 'OTH';

  final buyerInfo = isOtherBuyer
      ? null
      : buyerInfos.firstWhereOrNull(
          (buyerInfo) => buyerInfo.code.trim() == buyerCode,
        );

  final secondLightSource = buyerInfo?.secondLightSource ?? '';

  final catalogItem = Get.find<CatalogController>().orderItem(
    article: article,
    uom: uom,
  );

  return ReorderLine(
    article: article,
    uom: uom,
    shade: shade,
    buyerCode: isOtherBuyer ? '' : buyerCode,
    buyer: buyerInfo?.name ?? 'OTHER',
    firstLightSource: line.lightSource1.trim(),
    secondLightSource: secondLightSource,
    ticket: catalogItem?.ticket ?? '',
    brand: catalogItem?.brandDesc ?? '',
    tex: catalogItem?.tex ?? '',
    substrate: catalogItem?.substrateDesc ?? '',
    // "Direct delivery - TC required" is a Bulk / DTM choice.
    isTcLine: type.isProductionOrder &&
        line.userComment.contains(DirectDeliveryTc.tcRequiredRemark),
    // Labdip and Sampling: always one, as JDE takes them.
    quantity: type.isProductionOrder ? line.quantityOrdered : 1,
    remark: _userRemarkOf(line.userComment, secondLightSource),
  );
}

/// The remark the user typed on the old line: JDE's Description2 without
/// "TC Required", and without the parts the app adds to ColorRemark itself
/// (second light source; QTX/XML on Labdip / Sampling), which New Order
/// adds again.
String _userRemarkOf(String userComment, String secondLightSource) {
  final dropParts = {secondLightSource.trim(), 'QTX/XML'}
    ..removeWhere((part) => part.isEmpty);

  final remark = DirectDeliveryTc.withoutTcRemark(userComment.trim())
      .split('|')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty && !dropParts.contains(part))
      .join(' | ');

  return remark.length > remarkMaxLength
      ? remark.substring(0, remarkMaxLength).trimRight()
      : remark;
}

/// Saves the lines as New Order would have: same remark, TC and
/// ColorRemark handling, line numbers 1, 2, 3…, with the Quantity and
/// Remark from the Reorder dialog and its PO Number / PO file on every
/// Bulk / DTM line (New Order attaches the file once, from the first line
/// that has it).
Future<void> _saveDraftLines({
  required ReorderType type,
  required int orderNumber,
  required String merchandiser,
  required List<ReorderLine> reorderLines,
  required String poNumber,
  required String poFileName,
  required Uint8List? poFileBytes,
}) async {
  final database = Get.find<Database>();

  final soldTo = Get.find<UserController>(tag: 'userController')
      .rxUserDetail
      .value
      .soldToNumber;

  final now = DateTime.now();

  final requestedDate = DateTime(now.year, now.month, now.day + 15);

  for (final (index, line) in reorderLines.indexed) {
    final userRemark = line.rxRemark.value.trim();

    // "TC Required, <remark>" for a TC line, as New Order saves it.
    final remark =
        line.isTcLine ? DirectDeliveryTc.withTcRemark(userRemark) : userRemark;

    final unitPrice = line.rxUnitPrice.value;

    await database.managers.draftTable.create(
      (o) => o(
        soldTo: soldTo,
        orderType: type.draftType,
        orderNumber: orderNumber,
        merchandiser: merchandiser,
        lineNumber: index + 1,
        shade: line.shade,
        buyer: line.buyer,
        buyerCode: line.buyerCode,
        firstLightSource: line.firstLightSource,
        secondLightSource: line.secondLightSource,
        substrate: line.substrate,
        tex: line.tex,
        ticket: line.ticket,
        brand: line.brand,
        article: line.article,
        requestType: '',
        // Color/Style No. is not given back by JDE (ORCH5542002).
        colorName: '',
        // L, A, B as New Order saves them; none here.
        lab: ',,',
        remark: remark,
        // Labdip / Sampling: Branch, New Order's default.
        billingType:
            type.isProductionOrder ? (line.isTcLine ? 'Plant' : '') : 'Branch',
        uom: line.uom,
        endUse: '',
        // Labdip and Sampling: always one, as JDE takes them.
        quantity: type.isProductionOrder ? line.quantity : 1,
        colorRemark: orderLineColorRemark(
          secondLightSource: line.secondLightSource,
          remark: remark,
        ),
        lastUpdated: now,
        qtxFileName: '',
        requestedDate:
            drift.Value(type.isProductionOrder ? requestedDate : null),
        poNumber: poNumber,
        poFileName: poFileName,
        poFileBytes: drift.Value(poFileBytes),
        unitPrice: drift.Value(
          type.isProductionOrder && unitPrice != null && unitPrice > 0
              ? unitPrice
              : null,
        ),
      ),
      mode: drift.InsertMode.insertOrReplace,
    );
  }
}

/// Opens the draft [orderNumber] in the type's New Order screen, as a
/// draft row in the orders list does, with the old order's merchandiser
/// for the lines added there.
void _openNewOrder({
  required ReorderType type,
  required int orderNumber,
  required String merchandiser,
}) {
  final Widget view;

  switch (type) {
    case ReorderType.bulk:
      if (Get.isRegistered<BulkEntryController>()) {
        Get.delete<BulkEntryController>();
      }

      putOrderController(BulkEntryController(orderNumber: orderNumber))
          .rxMerchandiser
          .value = merchandiser;

      view = const CreateBulkOrderView();

    case ReorderType.dtm:
      if (Get.isRegistered<DtmEntryController>()) {
        Get.delete<DtmEntryController>();
      }

      putOrderController(DtmEntryController(orderNumber: orderNumber))
          .rxMerchandiser
          .value = merchandiser;

      view = const CreateDtmOrderView();

    case ReorderType.labdip:
      if (Get.isRegistered<LabdipEntryController>()) {
        Get.delete<LabdipEntryController>();
      }

      putOrderController(LabdipEntryController(orderNumber: orderNumber))
          .rxMerchandiser
          .value = merchandiser;

      view = const CreateLabdipOrderView();

    case ReorderType.sampling:
      if (Get.isRegistered<SamplingEntryController>()) {
        Get.delete<SamplingEntryController>();
      }

      putOrderController(SamplingEntryController(orderNumber: orderNumber))
          .rxMerchandiser
          .value = merchandiser;

      view = const CreateSamplingOrderView();
  }

  showOrderEntryDialog(view);
}
