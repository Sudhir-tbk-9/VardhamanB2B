import 'package:intl/intl.dart';

/// Order types of the Status Report (ORCH_55_ORDER_INQUIRY_REPORT_B2B):
/// label shown in the dropdown, and the code sent as `order_type`.
enum StatusReportOrderType {
  sampling('SAMPLING', 'SA'),
  dtm('DTM', 'DT'),
  labdip('LABDIP', 'LD'),
  bulk('BULK', 'SW');

  const StatusReportOrderType(this.label, this.code);

  final String label;

  final String code;
}

/// Status Report Range dropdown: To is today, From this many days before.
enum ReportDateRange {
  last7('Last 7 days', 7),
  last30('Last 30 days', 30),
  last60('Last 60 days', 60),
  last90('Last 90 days', 90);

  const ReportDateRange(this.label, this.days);

  final String label;

  final int days;
}

/// Status Report filter, Order Pendency, on the loaded lines (not sent to
/// JDE): Incomplete, every line of the orders with any incomplete line
/// ([OrderInquiryLine.isComplete]); Complete, every line of the orders whose
/// lines are all complete.
enum OrderPendency {
  all('All Orders', 'All'),
  incomplete('Incomplete Order Pendency', 'Incomplete'),
  complete('Complete Order Pendency', 'Complete');

  const OrderPendency(this.label, this.shortLabel);

  final String label;

  /// In the field, whose label already says "Order Pendency".
  final String shortLabel;
}

/// Status Report filter, SKU Pendency, on the loaded lines (not sent to
/// JDE): the incomplete lines, or the complete ones
/// ([OrderInquiryLine.isComplete]).
enum SkuPendency {
  all('All SKUs', 'All'),
  incomplete('Incomplete SKU Pendency', 'Incomplete'),
  complete('Complete SKU Pendency', 'Complete');

  const SkuPendency(this.label, this.shortLabel);

  final String label;

  /// In the field, whose label already says "SKU Pendency".
  final String shortLabel;
}

/// One line of the Status Report. JDE sends empty text ("") in place of a
/// number or a date it has none for, so every field is read leniently:
/// numbers are null and dates null when missing.
class OrderInquiryLine {
  const OrderInquiryLine({
    required this.orderNumber,
    required this.orderType,
    required this.poNumber,
    required this.customerNumber,
    required this.customerName,
    required this.itemNumber,
    required this.orderDate,
    required this.requestDate,
    required this.lineType,
    required this.unitPrice,
    required this.orderedQuantity,
    required this.orderValue,
    required this.dispatchQuantity,
    required this.dispatchValue,
    required this.creditQuantity,
    required this.creditValue,
    required this.balanceQuantity,
    required this.balanceValue,
    required this.invoiceNumber,
    required this.invoiceType,
    required this.invoiceDate,
    required this.relatedOrderNumber,
    required this.relatedOrderType,
    required this.orderCompany,
    required this.status,
    required this.statusDescription,
  });

  final String orderNumber;
  final String orderType;
  final String poNumber;
  final String customerNumber;
  final String customerName;
  final String itemNumber;
  final DateTime? orderDate;
  final DateTime? requestDate;
  final String lineType;
  final num? unitPrice;
  final num? orderedQuantity;
  final num? orderValue;
  final num? dispatchQuantity;
  final num? dispatchValue;
  final num? creditQuantity;
  final num? creditValue;
  final num? balanceQuantity;
  final num? balanceValue;

  /// Empty when JDE sends 0 (not invoiced yet).
  final String invoiceNumber;
  final String invoiceType;
  final DateTime? invoiceDate;
  final String relatedOrderNumber;
  final String relatedOrderType;
  final String orderCompany;
  final String status;
  final String statusDescription;

  /// Complete: invoiced, with no balance quantity left. Incomplete: a
  /// balance quantity left, or not invoiced yet (its status then Order
  /// Received By Branch / Plant, Dispatched By Plant or In Progress).
  bool get isComplete {
    final balance = balanceQuantity;

    final hasBalance = balance != null && balance != 0;

    return invoiceNumber.trim().isNotEmpty && !hasBalance;
  }

  /// [status] in words, as on the order screens
  /// (OrderDetailLine.status): by order type, the related work order's
  /// type and its status. A status of another order shows as it came.
  String get statusText {
    final code = status.trim();

    final related = relatedOrderType.trim();

    final type = orderType.trim();

    final isLabdip = type == 'LD' && related == 'W6';

    final isDtm = (type == 'SW' || type == 'DT') && related == 'W4';

    final isSampling = type == 'SA' && related == 'W8';

    if (!isLabdip && !isDtm && !isSampling) return code;

    switch (code) {
      case '10':
        return 'Order Received By Branch';
      case '15':
      case '20':
        return 'Order Received By Plant';
      case '41' when isLabdip:
        return 'Dispatched By Plant';
      default:
        return 'In Progress';
    }
  }

  /// Dates in the request and in the reply: MM/dd/yyyy.
  static final jdeDate = DateFormat('MM/dd/yyyy');

  factory OrderInquiryLine.fromJson(Map<String, dynamic> json) {
    String text(String key) => (json[key] ?? '').toString().trim();

    num? number(String key) {
      final value = json[key];

      return value is num ? value : num.tryParse(text(key));
    }

    DateTime? date(String key) {
      final value = text(key);

      if (value.isEmpty) return null;

      try {
        return jdeDate.parseStrict(value);
      } catch (_) {
        return null;
      }
    }

    final invoiceNumber = text('invoice_number');

    return OrderInquiryLine(
      orderNumber: text('order_number'),
      orderType: text('order_type'),
      poNumber: text('po_number'),
      customerNumber: text('customer_number'),
      customerName: text('customer_name'),
      itemNumber: text('item_number'),
      orderDate: date('order_date'),
      requestDate: date('request_date'),
      lineType: text('line_type'),
      unitPrice: number('unit_price'),
      orderedQuantity: number('ordered_quantity'),
      orderValue: number('order_value'),
      dispatchQuantity: number('total_dispatch_order'),
      dispatchValue: number('total_dispatch_value'),
      creditQuantity: number('credit_order'),
      creditValue: number('credit_value'),
      balanceQuantity: number('balance_order'),
      balanceValue: number('balance_value'),
      invoiceNumber: invoiceNumber == '0' ? '' : invoiceNumber,
      invoiceType: text('invoice_type'),
      invoiceDate: date('invoice_date'),
      relatedOrderNumber: text('related_order_number'),
      relatedOrderType: text('related_order_type'),
      orderCompany: text('order_company'),
      status: text('status'),
      statusDescription: text('status_desc'),
    );
  }
}
