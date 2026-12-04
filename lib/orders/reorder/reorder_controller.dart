import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/buyer_info.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/api/order_header_line.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/common/order_quantity_log.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/orders/direct_delivery_tc.dart';
import 'package:vardhman_b2b/orders/order_line_payload.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

enum ReorderType {
  bulk('BK', 'Bulk', 'B2BB'),
  dtm('DT', 'DTM', 'B2BD'),
  labdip('LD', 'Labdip', 'B2BL'),
  sampling('SA', 'Sampling', 'B2BS');

  const ReorderType(this.code, this.label, this.prefix);

  /// Draft / DocumentType code.
  final String code;

  final String label;

  /// Prefix of the new order's B2B number.
  final String prefix;

  /// Bulk and DTM: a PO number (and file), a quantity the user may change
  /// and a unit price. Labdip and Sampling have none of these: JDE takes
  /// one of each line, and only the remark may change.
  bool get isProductionOrder => this == bulk || this == dtm;
}

/// A placed order line to order again: everything as before except the
/// Quantity and Remark, which the user may change.
class ReorderLine {
  ReorderLine({
    required this.article,
    required this.uom,
    required this.shade,
    required this.colorName,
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

  /// Color/Style No. of the old line; blank when it had none (kept blank).
  final String colorName;

  /// Empty for an "other" buyer, as the submit payload expects.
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
  final RxString rxRemark;

  /// Unit price for the current Ship-To; null while loading or when JDE
  /// has none.
  final rxUnitPrice = Rxn<double>();
  final rxPriceLoading = false.obs;

  int get quantity => int.tryParse(rxQuantity.value.trim()) ?? 0;

  String get itemNumber =>
      getItemNumber(article: article, uom: uom, shade: shade);
}

/// Reorder of a placed Bulk, DTM, Labdip or Sampling order, whole or
/// selected lines: the lines go again as a new order to the Ship-To selected
/// now. Bulk / DTM: Quantity and Remark editable, a new PO number. Labdip /
/// Sampling: only the Remark; one of each line, no PO.
class ReorderController extends GetxController {
  ReorderController({
    required this.type,
    required this.header,
    required List<OrderDetailLine> sourceLines,
    this.permanentShadeLineOf,
  }) : _sourceLines = sourceLines;

  final ReorderType type;

  final OrderHeaderLine header;

  final List<OrderDetailLine> _sourceLines;

  /// DTM: the line JDE made with the matched final shade, which is ordered
  /// instead of the swatch.
  final OrderDetailLine? Function(OrderDetailLine line)? permanentShadeLineOf;

  final _userController = Get.find<UserController>(tag: 'userController');

  final _catalogController = Get.find<CatalogController>();

  final _orderReviewController = Get.find<OrderReviewController>();

  final rxLines = <ReorderLine>[].obs;

  /// True until the buyers are loaded and the lines built.
  final rxIsPreparing = true.obs;

  final rxPoNumber = ''.obs;
  final rxPoFileName = ''.obs;
  final rxPoFileBytes = Rxn<Uint8List>();

  final rxIsSubmitting = false.obs;

  /// Shown in red once Submit was pressed without a PO number.
  final rxShowErrors = false.obs;

  /// Order number taken from JDE for this reorder, reused on a retry so a
  /// failed submit does not take a new one.
  int? _submitOrderNumber;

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
      rxShowErrors.value && line.quantity < 1;

  @override
  void onInit() {
    super.onInit();

    _prepareLines();

    // Prices follow the Ship-To, as on New Order. Labdip and Sampling have
    // no price.
    if (type.isProductionOrder) {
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

  Future<void> _prepareLines() async {
    final buyerInfos = await Api.fetchBuyerInfos();

    rxLines.assignAll(
      _sourceLines
          .map((line) => _reorderLineOf(line, buyerInfos))
          .whereType<ReorderLine>(),
    );

    rxIsPreparing.value = false;

    if (type.isProductionOrder) {
      _refreshPrices();
    }
  }

  ReorderLine? _reorderLineOf(
    OrderDetailLine line,
    List<BuyerInfo> buyerInfos,
  ) {
    // DTM orders the matched final shade, not the swatch.
    final itemLine =
        permanentShadeLineOf == null ? line : permanentShadeLineOf!(line);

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

    final colorName = reorderColorNameOf(line);

    final catalogItem = _catalogController.orderItem(
      article: article,
      uom: uom,
    );

    // "Direct delivery - TC required" is a Bulk / DTM choice.
    final isTcLine = type.isProductionOrder &&
        line.userComment.contains(DirectDeliveryTc.tcRequiredRemark);

    return ReorderLine(
      article: article,
      uom: uom,
      shade: shade,
      colorName: colorName,
      buyerCode: isOtherBuyer ? '' : buyerCode,
      buyer: buyerInfo?.name ?? 'OTHER',
      firstLightSource: line.lightSource1.trim(),
      secondLightSource: secondLightSource,
      ticket: catalogItem?.ticket ?? '',
      brand: catalogItem?.brandDesc ?? '',
      tex: catalogItem?.tex ?? '',
      substrate: catalogItem?.substrateDesc ?? '',
      isTcLine: isTcLine,
      // Labdip and Sampling: always one, as JDE takes them.
      quantity: type.isProductionOrder ? line.quantityOrdered : 1,
      remark: _userRemarkOf(
        line.userComment,
        // Labdip / Sampling also mark a line that had a QTX file.
        dropParts: {secondLightSource, colorName, 'QTX/XML'},
      ),
    );
  }

  /// The remark the user typed on the old line: JDE's Description2 without
  /// "TC Required" and without the parts the app adds to ColorRemark
  /// itself (second light source, Color/Style No.), which are sent again.
  static String _userRemarkOf(
    String userComment, {
    required Set<String> dropParts,
  }) {
    final parts = DirectDeliveryTc.withoutTcRemark(userComment.trim())
        .split('|')
        .map((part) => part.trim())
        .where(
          (part) =>
              part.isNotEmpty &&
              !dropParts.any((drop) => drop.trim().isNotEmpty && drop == part),
        );

    final remark = parts.join(' | ');

    return remark.length > remarkMaxLength
        ? remark.substring(0, remarkMaxLength).trimRight()
        : remark;
  }

  Future<void> _refreshPrices() async {
    final shipToNumber = _userController.shipToNumber;

    await Future.wait(
      rxLines.map(
        (line) async {
          line.rxPriceLoading.value = true;

          try {
            final unitPrice = await Api.fetchUnitPrice(
              soldToNumber: _userController.rxUserDetail.value.soldToNumber,
              shipToNumber: shipToNumber,
              itemNumber: line.itemNumber,
              businessUnit: _userController.branchPlant,
              effectiveDate: DateTime.now(),
              logLabel: '[REORDER] Unit price',
            );

            // The Ship-To changed again meanwhile: that call fills it.
            if (shipToNumber == _userController.shipToNumber) {
              line.rxUnitPrice.value = unitPrice;
            }
          } finally {
            line.rxPriceLoading.value = false;
          }
        },
      ),
    );
  }

  void removeLine(ReorderLine line) {
    if (rxLines.length > 1) {
      rxLines.remove(line);
    }
  }

  /// The line's remark as sent: "TC Required, <remark>" for a TC line.
  String _lineRemark(ReorderLine line) => line.isTcLine
      ? DirectDeliveryTc.withTcRemark(line.rxRemark.value)
      : line.rxRemark.value.trim();

  List<DraftTableData> _draftLinesFor(int orderNumber) {
    final now = DateTime.now();

    final requestedDate = DateTime(now.year, now.month, now.day + 15);

    return [
      for (final (index, line) in rxLines.indexed)
        DraftTableData(
          id: 0,
          soldTo: _userController.rxUserDetail.value.soldToNumber,
          orderType: type.code,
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
          colorName: line.colorName,
          lab: '',
          remark: _lineRemark(line),
          // Labdip / Sampling: Branch, New Order's default (JDE does not
          // give the old line's back).
          billingType: type.isProductionOrder
              ? (line.isTcLine ? 'Plant' : '')
              : 'Branch',
          uom: line.uom,
          endUse: '',
          quantity: line.quantity,
          colorRemark: orderLineColorRemark(
            secondLightSource: line.secondLightSource,
            // DTM, Labdip and Sampling carry the Color/Style No. in
            // ColorRemark, Bulk in RelatedOrder (from colorName).
            colorName: type == ReorderType.bulk ? '' : line.colorName,
            remark: _lineRemark(line),
          ),
          lastUpdated: now,
          qtxFileName: '',
          requestedDate: requestedDate,
          poNumber: type.isProductionOrder ? rxPoNumber.value.trim() : '',
          poFileName: type.isProductionOrder ? rxPoFileName.value : '',
          poFileBytes: type.isProductionOrder ? rxPoFileBytes.value : null,
          unitPrice: line.rxUnitPrice.value,
        ),
    ];
  }

  Future<void> submit() async {
    if (rxIsSubmitting.value) {
      return;
    }

    rxIsSubmitting.value = true;

    try {
      await _submit();
    } finally {
      rxIsSubmitting.value = false;
    }
  }

  Future<void> _submit() async {
    rxShowErrors.value = true;

    if (type.isProductionOrder) {
      if (rxPoNumber.value.trim().isEmpty) {
        toastification.show(
          autoCloseDuration: Duration(seconds: 3),
          primaryColor: VardhmanColors.red,
          title: Text('Enter the PO Number for the new order.'),
        );

        return;
      }

      // Lines with a quantity of 0 are named; nothing is sent.
      if (!checkOrderLineQuantities(
        orderType: type.label,
        lines: _draftLinesFor(0),
      )) {
        return;
      }
    }

    final orderNumber = _submitOrderNumber ??= await switch (type) {
      ReorderType.bulk => Api.fetchBulkOrderNumber(),
      ReorderType.dtm => Api.fetchDtmOrderNumber(),
      ReorderType.labdip => Api.fetchLabdipOrderNumber(),
      ReorderType.sampling => Api.fetchSamplingOrderNumber(),
    };

    if (orderNumber == null) {
      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: Text('Could not get an order number from JDE. Please retry.'),
      );

      return;
    }

    final b2bOrderNumber = '${type.prefix}$orderNumber';

    debugPrint('[REORDER] $oldOrderNumber: ${rxLines.length} line(s) as '
        '$b2bOrderNumber');

    final poFileBytes = rxPoFileBytes.value;

    if (type.isProductionOrder &&
        rxPoFileName.value.isNotEmpty &&
        poFileBytes != null) {
      await uploadPoDocument(
        orderNumber: orderNumber,
        b2bOrderNumber: b2bOrderNumber,
        fileBytes: poFileBytes,
        fileName: rxPoFileName.value,
        soldToNumber: _userController.rxUserDetail.value.soldToNumber,
        userName: _userController.rxUserDetail.value.name,
      );
    }

    final lines = _draftLinesFor(orderNumber);

    final isSubmitted = await switch (type) {
      ReorderType.bulk => _orderReviewController.submitBulkOrder(
          b2bOrderNumber: b2bOrderNumber,
          merchandiserName: merchandiser,
          bulkEntryLines: lines,
        ),
      ReorderType.dtm => _orderReviewController.submitDtmOrder(
          b2bOrderNumber: b2bOrderNumber,
          merchandiserName: merchandiser,
          dtmEntryLines: lines,
        ),
      ReorderType.labdip => _orderReviewController.submitLabdipOrder(
          b2bOrderNumber: b2bOrderNumber,
          merchandiserName: merchandiser,
          labdipOrderLines: lines,
        ),
      ReorderType.sampling => _orderReviewController.submitSamplingOrder(
          b2bOrderNumber: b2bOrderNumber,
          merchandiserName: merchandiser,
          samplingOrderLines: lines,
        ),
    };

    if (isSubmitted) {
      _submitOrderNumber = null;

      Get.back();
    }
  }
}

/// Color/Style No. of a placed line, kept on reorder. ORCH5542002 does not
/// return it yet (Bulk sends it in RelatedOrder, DTM in ColorRemark), so it
/// is blank until JDE adds that output; blank lines stay blank by design.
String reorderColorNameOf(OrderDetailLine line) => '';
