import 'package:get/get.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/api/order_header_line.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/orders/order_list_filters.dart';
import 'package:vardhman_b2b/orders/orders_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

class BulkController extends GetxController with OrderListFilters {
  @override
  final OrdersController ordersController = Get.find<OrdersController>();

  final rejectionReasons = [
    'Late Delivery',
    'Tonel Difference',
    'Brighter',
    'Lighter',
    'Darker',
    'Wrong Dispatch',
    'Metamerism',
    'Duller',
    'Order Cancel by Buyer',
  ];

  @override
  final rxEarliestOrderDate = oldestDateTime.obs;

  @override
  final rxOrderFromDate = oldestDateTime.obs;

  @override
  final rxOrderToDate = DateTime.now().obs;

  @override
  final rxOrderNumberInput = ''.obs;

  @override
  final RxString rxPoNumberInput = ''.obs;

  @override
  final rxMerchandiserInput = ''.obs;

  @override
  final rxShadeInput = ''.obs;

  @override
  final rxBuyerInput = ''.obs;

  /// Orders having a line matching the shade / buyer inputs, or null when
  /// neither is entered.
  @override
  final rxLineSearchMatches = Rxn<Set<int>>();

  @override
  void onInit() {
    super.onInit();

    initOrderListFilters();
  }

  @override
  bool isListOrder(OrderHeaderLine orderHeaderLine) =>
      // JDE can create a portal Bulk order as SO instead of SW (e.g. 26111668).
      const {'SW', 'SO'}.contains(orderHeaderLine.orderType) &&
      !orderHeaderLine.isDTM;

  final rxDraftOrders = <DraftTableData>[].obs;

  @override
  final rxSelectedOrderHeaderLine = Rxn<OrderHeaderLine>();

  final rxOrderDetailLines = <OrderDetailLine>[].obs;

  final rxSelectedOrderDetailLinesReasonMap = <OrderDetailLine, String>{}.obs;

  /// Line numbers ticked in Order Details for Reorder.
  final rxReorderLineNumbers = <double>{}.obs;

  void toggleReorderLine(OrderDetailLine line, bool isSelected) {
    if (isSelected) {
      rxReorderLineNumbers.add(line.lineNumber);
    } else {
      rxReorderLineNumbers.remove(line.lineNumber);
    }
  }

  /// The order's lines ticked for Reorder, in table order.
  List<OrderDetailLine> get reorderSelectedLines => primaryOrderDetailLines
      .where((line) => rxReorderLineNumbers.contains(line.lineNumber))
      .toList();

  final Database _database = Get.find<Database>();

  final UserController _userController =
      Get.find<UserController>(tag: 'userController');

  BulkController() {
    _database.managers.draftTable
        .filter(
          (f) => f.orderType.equals('BK'),
        )
        .filter(
          (f) =>
              f.soldTo.equals(_userController.rxUserDetail.value.soldToNumber),
        )
        .orderBy(
          (o) => o.lastUpdated.desc(),
        )
        .watch()
        .listen(
      (draftTableDatas) {
        // Remove duplicate orders, keeping the latest draft of each; assigned
        // in one go so the list view rebuilds once, not once per row.
        final seenOrderNumbers = <int>{};

        rxDraftOrders.assignAll(
          draftTableDatas.where(
            (draftTableData) =>
                seenOrderNumbers.add(draftTableData.orderNumber),
          ),
        );
      },
    );

    ordersController.rxOrderHeaderLines.listenAndPump(
      (orderHeaderLines) {
        assignListOrders(orderHeaderLines);

        rxEarliestOrderDate.value =
            bulkOrders.lastOrNull?.orderDate ?? oldestDateTime;

        rxOrderFromDate.value =
            bulkOrders.lastOrNull?.orderDate ?? oldestDateTime;

        // A quick range such as Last 30 Days outlasts a reload.
        reapplyDateRange();
      },
    );
  }

  Future<void> refreshOrders() async {
    await ordersController.refreshOrders();
  }

  void selectOrderDetailLine(OrderDetailLine orderDetailLine) {
    if (rxSelectedOrderDetailLinesReasonMap.containsKey(orderDetailLine)) {
      rxSelectedOrderDetailLinesReasonMap.remove(orderDetailLine);
    } else {
      rxSelectedOrderDetailLinesReasonMap[orderDetailLine] = '';
    }
  }

  Future<void> selectOrder(OrderHeaderLine orderHeaderLine) async {
    rxSelectedOrderHeaderLine.value = orderHeaderLine;

    // Each order opens showing all its lines.
    rxLineStatusFilter.value = null;

    refreshSelectedOrderDetails();
  }

  final _rxDetailsLoadCount = 0.obs;

  /// True while the selected order's lines are being fetched from JDE.
  bool get isLoadingDetails => _rxDetailsLoadCount.value > 0;

  Future<void> refreshSelectedOrderDetails() async {
    rxOrderDetailLines.clear();

    rxSelectedOrderDetailLinesReasonMap.clear();

    rxReorderLineNumbers.clear();

    final selectedOrderHeaderLine = rxSelectedOrderHeaderLine.value;

    if (selectedOrderHeaderLine != null) {
      _rxDetailsLoadCount.value++;

      final List<OrderDetailLine> orderDetailLines;

      try {
        orderDetailLines = await Api.fetchOrderDetails(
          orderNumber: selectedOrderHeaderLine.orderNumber,
          orderType: selectedOrderHeaderLine.orderType,
          orderCompany: selectedOrderHeaderLine.orderCompany,
        );
      } finally {
        _rxDetailsLoadCount.value--;
      }

      // Deselected, or another order picked, while these loaded.
      if (isSameOrder(
          rxSelectedOrderHeaderLine.value, selectedOrderHeaderLine)) {
        rxOrderDetailLines.assignAll(orderDetailLines);
      }
    }
  }

  /// The order's own lines, which JDE gives a work order. Lines are
  /// matched on the B2B order number with spaces trimmed, as JDE can pad text.
  /// Until JDE has made the work orders, e.g. just after the order is
  /// placed, its lines are shown without one rather than none.
  List<OrderDetailLine> get primaryOrderDetailLines {
    final orderReference =
        rxSelectedOrderHeaderLine.value?.orderReference.trim() ?? '';

    final orderLines = rxOrderDetailLines
        .where(
          (orderDetailLine) =>
              orderDetailLine.orderLineReference.trim() == orderReference,
        )
        .toList();

    final workOrderLines = orderLines
        .where(
          (orderDetailLine) =>
              orderDetailLine.workOrderNumber > 0 &&
              orderDetailLine.workOrderType.trim().isNotEmpty,
        )
        .toList();

    return workOrderLines.isNotEmpty ? workOrderLines : orderLines;
  }

  List<OrderHeaderLine> get bulkOrders => rxOrders;

  List<OrderHeaderLine> get filteredBulkOrders => rxFilteredOrders;

  List<OrderDetailLine> getInvoicedLines(String itemNumber) {
    return rxOrderDetailLines
        .where(
          (detailLine) =>
              detailLine.item == itemNumber && detailLine.invoiceNumber > 0,
        )
        .toList();
  }

  /// Line status as shown in Order Details: Dispatched once invoiced,
  /// otherwise the ORCH5542002 status.
  String displayStatusOf(OrderDetailLine orderDetailLine) =>
      getInvoicedLines(orderDetailLine.item).isNotEmpty
          ? 'Dispatched'
          : orderDetailLine.status;

  Map<String, int> get lineStatusCounts {
    final counts = <String, int>{};

    for (final orderDetailLine in primaryOrderDetailLines) {
      final status = displayStatusOf(orderDetailLine);

      counts[status] = (counts[status] ?? 0) + 1;
    }

    return counts;
  }

  /// Line status the Order Details table is filtered to (a status chip);
  /// null for All. Back to All whenever another order is opened.
  final rxLineStatusFilter = RxnString();

  /// The status filter in effect: null (All) also when the picked status
  /// no longer has lines, e.g. after the order was refreshed.
  String? get lineStatusFilter {
    final status = rxLineStatusFilter.value;

    return status != null && lineStatusCounts.containsKey(status)
        ? status
        : null;
  }

  /// The lines shown in the Order Details table: [primaryOrderDetailLines]
  /// with the status chip filter applied, on the lines already loaded.
  List<OrderDetailLine> get visibleOrderDetailLines {
    final status = lineStatusFilter;

    final lines = primaryOrderDetailLines;

    return status == null
        ? lines
        : lines.where((line) => displayStatusOf(line) == status).toList();
  }

  @override
  bool get hasDefaultValues =>
      areDatesEqual(
        rxOrderFromDate.value,
        rxEarliestOrderDate.value,
      ) &&
      areDatesEqual(rxOrderToDate.value, DateTime.now()) &&
      rxOrderNumberInput.value.isEmpty &&
      rxPoNumberInput.value.isEmpty &&
      rxMerchandiserInput.value.isEmpty &&
      rxShadeInput.value.isEmpty &&
      rxBuyerInput.value.isEmpty;

  @override
  Future<void> setDefaultValues() async {
    rxOrderFromDate.value = rxEarliestOrderDate.value;

    rxDateRange.value = null;

    rxOrderToDate.value = DateTime.now();

    rxOrderNumberInput.value = '';

    rxPoNumberInput.value = '';

    rxMerchandiserInput.value = '';

    rxShadeInput.value = '';

    rxBuyerInput.value = '';
  }
}
