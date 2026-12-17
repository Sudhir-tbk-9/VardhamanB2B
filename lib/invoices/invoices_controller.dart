import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

class InvoicesController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final _userController = Get.find<UserController>(tag: 'userController');

  final _rxInvoiceInfos = RxList<InvoiceInfo>();

  final rxEarliestInvoiceDate = oldestDateTime.obs;

  final rxInvoiceFromDate = oldestDateTime.obs;

  final rxInvoiceToDate = DateTime.now().obs;

  final rxEarliestReceiptDate = oldestDateTime.obs;

  final rxReceiptFromDate = oldestDateTime.obs;

  final rxReceiptToDate = DateTime.now().obs;

  final rxInvoiceNumberInput = ''.obs;

  /// Customer PO per sales order, keyed by `orderNumber|orderType`, from
  /// ORCH5542001_GetOrderStatus.CustomerPO.
  final rxPoNumbers = <String, String>{}.obs;

  final rxSelectedInvoiceInfos = <InvoiceInfo>[].obs;

  final invoiceNumberTextEditingController = TextEditingController();

  final invoicesOlderThanTextEditingController = TextEditingController();

  final rxAdvancePaymentAmount = 0.0.obs;

  final advancePaymentInputController = TextEditingController(
    text: '0',
  );

  /// Open's tabs: Overdue, Due, Payment Processing, Paid.
  late final TabController tabController = TabController(
    length: 4,
    vsync: this,
  )..addListener(() {
      // Only once a tab change has finished: Open's layout follows this, and
      // changing it mid-slide cut the slide short on a tab in between.
      if (!tabController.indexIsChanging) {
        rxTabIndex.value = tabController.index;
      }
    });

  static const paidTabIndex = 3;

  /// [tabController]'s index once a change has finished, for widgets that
  /// rebuild on it.
  final rxTabIndex = 0.obs;

  /// Paid rows open nothing, so Open shows them without the review pane.
  bool get isPaidTab => rxTabIndex.value == paidTabIndex;

  /// Counts [showOverdueTab] calls, so Open can leave the review pane (on a
  /// phone) each time.
  final rxOverdueTabRequests = 0.obs;

  /// Opens the Overdue tab, e.g. from "Clear Overdues" on Pay.
  void showOverdueTab() {
    tabController.animateTo(0);

    rxOverdueTabRequests.value++;
  }

  DateTime? previousFromDate;

  InvoicesController() {
    // A payment is from one tab only: moving to another tab (e.g. Due to
    // Overdue) drops the lines picked on the previous one.
    ever(rxTabIndex, (_) => rxSelectedInvoiceInfos.clear());

    init();
  }

  /// Whether [invoiceInfo] is listed on Open's tab [tabIndex].
  static bool isOnTab(InvoiceInfo invoiceInfo, int tabIndex) =>
      switch (tabIndex) {
        0 => invoiceInfo.status == InvoiceStatus.overdue,
        1 => invoiceInfo.status == InvoiceStatus.notDue ||
            invoiceInfo.status == InvoiceStatus.discounted ||
            invoiceInfo.status == InvoiceStatus.onHold,
        2 => invoiceInfo.status == InvoiceStatus.processing,
        _ => false,
      };

  Future<void> init() async {
    _userController.rxCustomerDetail.listenAndPump(
      (_) async {
        // The invoices saved at the last fetch show at once; JDE takes
        // seconds.
        _showSavedInvoices();

        clearOpenFilters();

        clearPaidFilters();

        final earliestInvoiceDate = rxEarliestInvoiceDate.value;

        final earliestReceiptDate = rxEarliestReceiptDate.value;

        await refreshInvoices();

        // From dates left at the earliest saved invoice move to the earliest
        // fetched one; anything the user picked meanwhile stays.
        if (rxInvoiceFromDate.value == earliestInvoiceDate) {
          rxInvoiceFromDate.value = rxEarliestInvoiceDate.value;
        }

        if (rxReceiptFromDate.value == earliestReceiptDate) {
          rxReceiptFromDate.value = rxEarliestReceiptDate.value;
        }
      },
    );
  }

  final _rxLoadCount = 0.obs;

  /// True while invoices are being fetched from JDE.
  bool get isLoading => _rxLoadCount.value > 0;

  /// True while the invoices shown are the ones saved on this device at the
  /// last fetch, until JDE answers. Invoices cannot be selected or paid
  /// meanwhile: their amounts may have changed.
  final rxIsShowingSaved = false.obs;

  /// The full-screen loader: only while fetching with nothing to show yet.
  bool get isLoaderShown => isLoading && !rxIsShowingSaved.value;

  Future<void> refreshInvoices() async {
    _rxLoadCount.value++;

    try {
      await _loadInvoices();
    } finally {
      _rxLoadCount.value--;

      rxIsShowingSaved.value = false;
    }

    _loadLastPayment();
  }

  Future<void> _loadInvoices() async {
    final customerSoldToNumber =
        _userController.rxCustomerDetail.value.soldToNumber;

    // The three JDE reads (invoices, their receipts, payments in processing)
    // go out together, so the Open and Paid loader waits for the slowest
    // one rather than all three in turn. Never throws (errors give []).
    final invoicesInProcessingFuture =
        Api.fetchInvoicesInProcessing(customerSoldToNumber);

    final invoiceInfos = await Api.fetchInvoices(
      customerNumber: customerSoldToNumber,
      company: _userController.rxCustomerDetail.value.companyCode,
    );

    if (invoiceInfos.isNotEmpty) {
      final invoicesInProcessing = await invoicesInProcessingFuture;

      final processedInvoiceInfos = invoiceInfos.map(
        (invoiceInfo) {
          InvoiceInfo processedInvoiceInfo =
              getInvoiceInfoWithStatusAndDiscount(invoiceInfo);

          if (invoiceInfo.isOpen &&
              invoicesInProcessing.contains(invoiceInfo.invoiceNumber)) {
            processedInvoiceInfo = processedInvoiceInfo.copyWith(
              status: InvoiceStatus.processing,
            );
          }

          return processedInvoiceInfo;
        },
      ).toList();

      _showInvoices(processedInvoiceInfos);

      _saveInvoices();

      _refreshPoNumbers(
        soldToNumber: customerSoldToNumber,
        fromDate: _rxInvoiceInfos.first.date,
      );
    } else {
      _rxInvoiceInfos.clear();

      rxPoNumbers.clear();

      rxEarliestInvoiceDate.value = oldestDateTime;

      rxEarliestReceiptDate.value = oldestDateTime;
    }
  }

  /// Puts [invoiceInfos] on screen, oldest first, in one update.
  void _showInvoices(List<InvoiceInfo> invoiceInfos) {
    invoiceInfos.sort(
      (a, b) => a.date.compareTo(b.date) == 0
          ? a.invoiceNumber.compareTo(b.invoiceNumber)
          : a.date.compareTo(b.date),
    );

    _rxInvoiceInfos.assignAll(invoiceInfos);

    rxEarliestInvoiceDate.value =
        openInvoices.isEmpty ? oldestDateTime : openInvoices.first.date;

    rxEarliestReceiptDate.value =
        paidInvoices.isEmpty ? oldestDateTime : paidInvoices.last.receiptDate;
  }

  /// Paid invoices kept on the device: the most recent ones, enough for the
  /// first screens of Paid. Browser storage holds a few MB in all.
  static const _savedPaidInvoiceCount = 500;

  String get _savedInvoicesKey =>
      'savedInvoices_${_userController.rxCustomerDetail.value.soldToNumber}';

  String get _savedPoNumbersKey =>
      'savedInvoicePoNumbers_${_userController.rxCustomerDetail.value.soldToNumber}';

  /// Keeps the invoices just fetched, to show at the next login while JDE is
  /// asked again: every open one and the latest paid ones.
  Future<void> _saveInvoices() async {
    try {
      await _sharedPrefs.setString(
        _savedInvoicesKey,
        jsonEncode([
          ...openInvoices,
          ...paidInvoices.take(_savedPaidInvoiceCount),
        ]),
      );
    } catch (e) {
      // Storage full or unavailable: the next login waits for JDE.
      log('Saving invoices failed: $e');
    }
  }

  /// Shows the invoices saved at the last fetch, if any, until JDE answers.
  void _showSavedInvoices() {
    final json = _sharedPrefs.getString(_savedInvoicesKey);

    if (json == null) {
      return;
    }

    try {
      final invoiceInfos = (jsonDecode(json) as List).map(
        (invoiceJson) {
          final invoiceInfo =
              InvoiceInfo.fromJson(invoiceJson as Map<String, dynamic>);

          // Overdue and discount depend on today: worked out again.
          return invoiceInfo.status == InvoiceStatus.processing
              ? invoiceInfo
              : getInvoiceInfoWithStatusAndDiscount(invoiceInfo);
        },
      ).toList();

      final poNumbersJson = _sharedPrefs.getString(_savedPoNumbersKey);

      rxPoNumbers.assignAll(
        poNumbersJson == null
            ? const {}
            : Map<String, String>.from(jsonDecode(poNumbersJson) as Map),
      );

      _showInvoices(invoiceInfos);

      rxIsShowingSaved.value = true;

      _loadLastPayment();
    } catch (e) {
      // Saved by an older version of the app: the next fetch replaces it.
      log('Reading saved invoices failed: $e');

      _sharedPrefs.remove(_savedInvoicesKey);
    }
  }

  Future<void> _refreshPoNumbers({
    required String soldToNumber,
    required DateTime fromDate,
  }) async {
    final orderHeaderLines = await Api.fetchOrders(
      soldToNumber: soldToNumber,
      fromDate: fromDate.subtract(const Duration(days: 180)),
    );

    // Not reached: keep the PO numbers already shown.
    if (orderHeaderLines == null) {
      return;
    }

    rxPoNumbers.assignAll({
      for (final orderHeaderLine in orderHeaderLines)
        if (orderHeaderLine.poNumber.trim().isNotEmpty)
          '${orderHeaderLine.orderNumber}|${orderHeaderLine.orderType}':
              orderHeaderLine.poNumber.trim(),
    });

    _savePoNumbers();
  }

  /// Keeps the PO numbers of the saved invoices only (rxPoNumbers holds
  /// every order since well before the first invoice).
  Future<void> _savePoNumbers() async {
    try {
      await _sharedPrefs.setString(
        _savedPoNumbersKey,
        jsonEncode({
          for (final invoiceInfo in [
            ...openInvoices,
            ...paidInvoices.take(_savedPaidInvoiceCount),
          ])
            if (poNumberOf(invoiceInfo).isNotEmpty)
              '${invoiceInfo.salesOrderNumber}|${invoiceInfo.salesOrderType}':
                  poNumberOf(invoiceInfo),
        }),
      );
    } catch (e) {
      log('Saving invoice PO numbers failed: $e');
    }
  }

  String poNumberOf(InvoiceInfo invoiceInfo) =>
      rxPoNumbers[
          '${invoiceInfo.salesOrderNumber}|${invoiceInfo.salesOrderType}'] ??
      '';

  final rxPoNumberInput = ''.obs;

  final poNumberTextEditingController = TextEditingController();

  bool _matchesSearch(InvoiceInfo invoiceInfo) {
    final invoiceInput = rxInvoiceNumberInput.value.trim();

    final poInput = rxPoNumberInput.value.trim().toLowerCase();

    return invoiceInfo.invoiceNumber.toString().contains(invoiceInput) &&
        poNumberOf(invoiceInfo).toLowerCase().contains(poInput);
  }

  /// Open invoices that can be paid now (not credit notes, on hold or
  /// already in payment processing).
  bool _isPayable(InvoiceInfo invoiceInfo) =>
      invoiceInfo.status == InvoiceStatus.overdue ||
      invoiceInfo.status == InvoiceStatus.notDue ||
      invoiceInfo.status == InvoiceStatus.discounted;

  /// Selects every payable open invoice whose sales order carries
  /// [poNumber] (CustomerPO from ORCH5542001). Returns how many were added.
  int selectInvoicesByPoNumber(String poNumber) {
    final po = poNumber.trim().toLowerCase();

    // Saved invoices on screen: amounts may be out of date until JDE answers.
    if (po.isEmpty || rxIsShowingSaved.value) {
      return 0;
    }

    final matches = openInvoices
        .where(
          (invoiceInfo) =>
              _isPayable(invoiceInfo) &&
              // Only the tab shown: lines of different tabs are not paid
              // together.
              isOnTab(invoiceInfo, rxTabIndex.value) &&
              poNumberOf(invoiceInfo).toLowerCase() == po &&
              !rxSelectedInvoiceInfos.contains(invoiceInfo),
        )
        .toList();

    matches.forEach(addInvoiceToSelected);

    return matches.length;
  }

  final _sharedPrefs = Get.find<SharedPreferences>();

  String get _lastPaymentKey =>
      'lastInvoicePayment_${_userController.rxCustomerDetail.value.soldToNumber}';

  /// Last invoice payment started from this browser: receipt number and,
  /// per invoice, the amount paid and the JDE open amount at that time.
  final rxLastPayment = Rxn<Map<String, dynamic>>();

  void _loadLastPayment() {
    final json = _sharedPrefs.getString(_lastPaymentKey);

    rxLastPayment.value =
        json == null ? null : jsonDecode(json) as Map<String, dynamic>;
  }

  Future<void> recordPayment({
    required int batchNumber,
    required String receiptNumber,
    required List<InvoiceInfo> invoiceInfos,
  }) async {
    final payment = {
      'batchNumber': batchNumber,
      'receiptNumber': receiptNumber,
      'date': DateTime.now().toIso8601String(),
      'invoices': invoiceInfos
          .map(
            (invoiceInfo) => {
              'invoiceNumber': invoiceInfo.invoiceNumber,
              'docType': invoiceInfo.docType,
              'company': invoiceInfo.company,
              'poNumber': poNumberOf(invoiceInfo),
              'openAmount': invoiceInfo.openAmount,
              'paymentAmount': invoiceInfo.status == InvoiceStatus.discounted
                  ? invoiceInfo.discountAmount
                  : invoiceInfo.openAmount,
            },
          )
          .toList(),
    };

    await _sharedPrefs.setString(_lastPaymentKey, jsonEncode(payment));

    rxLastPayment.value = payment;
  }

  /// With [receiptNumber], only when the saved last payment is that receipt.
  /// Read from storage rather than [rxLastPayment], which is only loaded
  /// once the invoices have been fetched.
  Future<void> dismissLastPayment({String? receiptNumber}) async {
    if (receiptNumber != null) {
      final json = _sharedPrefs.getString(_lastPaymentKey);

      if (json == null ||
          (jsonDecode(json) as Map<String, dynamic>)['receiptNumber'] !=
              receiptNumber) {
        return;
      }
    }

    await _sharedPrefs.remove(_lastPaymentKey);

    rxLastPayment.value = null;
  }

  /// Knock-off of one invoice of the last payment, read from JDE: the
  /// invoice's current open amount and status (ORCH5503B11A_GetInvoices,
  /// F550313Z processing) and the receipt applied to it (F03B14 CKNU/DMTJ).
  KnockOff knockOffOf(Map<String, dynamic> paidInvoice) {
    final invoiceInfo = _rxInvoiceInfos.firstWhereOrNull(
      (invoiceInfo) =>
          invoiceInfo.invoiceNumber == paidInvoice['invoiceNumber'] &&
          invoiceInfo.docType == paidInvoice['docType'] &&
          invoiceInfo.company == paidInvoice['company'],
    );

    final openAmountAtPayment = (paidInvoice['openAmount'] as num).toDouble();

    if (invoiceInfo == null) {
      return KnockOff(
        status: 'Not returned by JDE',
        knockedOffAmount: 0,
        openAmount: null,
        receiptNumber: '',
        receiptDate: null,
      );
    }

    final openAmount =
        invoiceInfo.status == InvoiceStatus.paid ? 0.0 : invoiceInfo.openAmount;

    final hasReceipt = invoiceInfo.receiptNumber.trim().isNotEmpty;

    return KnockOff(
      status: invoiceInfo.status == InvoiceStatus.paid
          ? 'Knocked off'
          : invoiceInfo.status == InvoiceStatus.processing
              ? 'Processing in JDE'
              : openAmount < openAmountAtPayment
                  ? 'Partly knocked off'
                  : 'Not knocked off yet',
      knockedOffAmount:
          (openAmountAtPayment - openAmount).clamp(0, double.infinity),
      openAmount: openAmount,
      receiptNumber: hasReceipt ? invoiceInfo.receiptNumber : '',
      receiptDate: hasReceipt ? invoiceInfo.receiptDate : null,
    );
  }

  List<InvoiceInfo> get creditNotes => filteredOpenInvoices
      .where(
        (invoiceInfo) => invoiceInfo.status == InvoiceStatus.creditNote,
      )
      .toList();

  List<InvoiceInfo> get overdueInvoices => filteredOpenInvoices
      .where(
        (invoiceInfo) => invoiceInfo.status == InvoiceStatus.overdue,
      )
      .toList();

  List<InvoiceInfo> get notDueInvoices => filteredOpenInvoices
      .where(
        (invoiceInfo) => invoiceInfo.status == InvoiceStatus.notDue,
      )
      .toList();

  List<InvoiceInfo> get dueInvoices => [
        ...notDueInvoices,
        ...discountedInvoices,
        ...heldInvoices,
      ];

  List<InvoiceInfo> get discountedInvoices => filteredOpenInvoices
      .where(
        (invoiceInfo) => invoiceInfo.status == InvoiceStatus.discounted,
      )
      .toList();

  List<InvoiceInfo> get processingInvoices => filteredOpenInvoices
      .where(
        (invoiceInfo) => invoiceInfo.status == InvoiceStatus.processing,
      )
      .toList();

  List<InvoiceInfo> get heldInvoices => filteredOpenInvoices
      .where(
        (invoiceInfo) => invoiceInfo.status == InvoiceStatus.onHold,
      )
      .toList();

  void addInvoiceToSelected(InvoiceInfo invoiceInfo) {
    if (!rxIsShowingSaved.value &&
        !rxSelectedInvoiceInfos.contains(invoiceInfo)) {
      rxSelectedInvoiceInfos.add(invoiceInfo);

      rxSelectedInvoiceInfos.sort(
        (a, b) => a.discountDueDate.compareTo(b.discountDueDate) == 0
            ? a.invoiceNumber.compareTo(b.invoiceNumber)
            : a.discountDueDate.compareTo(b.discountDueDate),
      );
    }
  }

  void removeInvoiceFromSelected(InvoiceInfo invoiceInfo) {
    rxSelectedInvoiceInfos.remove(invoiceInfo);
  }

  double getTotalAmount(InvoiceStatus invoiceStatus) {
    return _rxInvoiceInfos
        .fold(
          0.0,
          (previousValue, invoiceInfo) =>
              previousValue +
              (invoiceInfo.status == invoiceStatus
                  ? invoiceInfo.openAmount
                  : 0),
        )
        .toPrecision(2);
  }

  double get totalOverdueAmount => getTotalAmount(InvoiceStatus.overdue);

  double get totalNotDueAmount => getTotalAmount(InvoiceStatus.notDue);

  double get totalCreditNoteAmount => getTotalAmount(InvoiceStatus.creditNote);

  double get totalDiscountedAmount => getTotalAmount(InvoiceStatus.discounted);

  double get totalProcessingAmount => getTotalAmount(InvoiceStatus.processing);

  double get totalHeldAmount => getTotalAmount(InvoiceStatus.onHold);

  List<InvoiceInfo> get openInvoices => _rxInvoiceInfos
      .where((invoiceInfo) => invoiceInfo.status != InvoiceStatus.paid)
      .toList();

  double get totalOpenAmount => openInvoices
      .where(
        (invoiceInfo) =>
            invoiceInfo.status != InvoiceStatus.processing &&
            invoiceInfo.status != InvoiceStatus.creditNote,
      )
      .fold(
        0.0,
        (previousValue, invoiceInfo) =>
            previousValue +
            (invoiceInfo.status == InvoiceStatus.discounted
                ? invoiceInfo.discountAmount
                : invoiceInfo.openAmount),
      )
      .toPrecision(2);

  double get selectedTotalAmount => rxSelectedInvoiceInfos
      .fold(
        0.0,
        (previousValue, element) => previousValue + element.openAmount,
      )
      .toPrecision(2);

  double get selectedDiscountedAmount => rxSelectedInvoiceInfos.fold(
        0.0,
        (previousValue, invoiceInfo) {
          if (invoiceInfo.status == InvoiceStatus.discounted) {
            return previousValue + invoiceInfo.discountAmount;
          } else {
            return previousValue + invoiceInfo.openAmount;
          }
        },
      ).toPrecision(2);

  bool get hasFilters =>
      areDatesEqual(
        rxInvoiceFromDate.value,
        rxEarliestInvoiceDate.value,
      ) &&
      areDatesEqual(rxInvoiceToDate.value, DateTime.now()) &&
      rxInvoiceNumberInput.value.isEmpty &&
      rxPoNumberInput.value.isEmpty;

  void clearOpenFilters() {
    rxInvoiceFromDate.value = rxEarliestInvoiceDate.value;

    rxInvoiceToDate.value = DateTime.now();

    rxInvoiceNumberInput.value = '';

    invoiceNumberTextEditingController.clear();

    rxPoNumberInput.value = '';

    poNumberTextEditingController.clear();
    invoicesOlderThanTextEditingController.clear();
  }

  void clearPaidFilters() {
    rxReceiptFromDate.value = rxEarliestReceiptDate.value;

    rxReceiptToDate.value = DateTime.now();

    rxInvoiceNumberInput.value = '';

    invoiceNumberTextEditingController.clear();

    rxPoNumberInput.value = '';

    poNumberTextEditingController.clear();
  }

  List<InvoiceInfo> get paidInvoices => _rxInvoiceInfos
      .where((invoiceInfo) => invoiceInfo.status == InvoiceStatus.paid)
      .toList()
    ..sort(
      (a, b) => b.receiptDate.compareTo(a.receiptDate) == 0
          ? a.invoiceNumber.compareTo(b.invoiceNumber)
          : b.receiptDate.compareTo(a.receiptDate),
    );

  List<InvoiceInfo> get filteredPaidInvoices {
    List<InvoiceInfo> filteredInvoices = paidInvoices
        .where(
          (invoiceInfo) =>
              _matchesSearch(invoiceInfo) &&
              invoiceInfo.receiptDate.isAfter(
                rxReceiptFromDate.value.subtract(
                  const Duration(days: 1),
                ),
              ) &&
              invoiceInfo.receiptDate.isBefore(
                rxReceiptToDate.value.add(
                  const Duration(days: 1),
                ),
              ),
        )
        .toList();

    return filteredInvoices;
  }

  List<InvoiceInfo> get filteredOpenInvoices => openInvoices
      .where(
        (invoiceInfo) =>
            _matchesSearch(invoiceInfo) &&
            invoiceInfo.date.isAfter(
              rxInvoiceFromDate.value.subtract(
                const Duration(days: 1),
              ),
            ) &&
            invoiceInfo.date.isBefore(
              rxInvoiceToDate.value.add(
                const Duration(days: 1),
              ),
            ),
      )
      .toList();

  int get daysBetweenNowAndToDate =>
      DateTime.now().difference(rxInvoiceToDate.value).inDays;
}

class KnockOff {
  final String status;

  final double knockedOffAmount;

  /// Current JDE open amount, or null when JDE no longer returns the invoice.
  final double? openAmount;

  final String receiptNumber;

  final DateTime? receiptDate;

  KnockOff({
    required this.status,
    required this.knockedOffAmount,
    required this.openAmount,
    required this.receiptNumber,
    required this.receiptDate,
  });
}
