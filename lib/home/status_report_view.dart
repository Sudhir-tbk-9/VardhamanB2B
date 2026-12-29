import 'package:data_table_2/data_table_2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/order_inquiry_line.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/table_header.dart';
import 'package:vardhman_b2b/common/vardhman_loader.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/home/status_report_export.dart';
import 'package:vardhman_b2b/user/user_controller.dart';

/// Order type, From and To date (the last 30 days by default, at most
/// [_maxRangeDays] apart), Search: the order lines from
/// ORCH_55_ORDER_INQUIRY_REPORT_B2B in a table. Colours come from the
/// active theme ([VardhmanColors], [TableHeader]), so a theme switch
/// repaints it.
class StatusReportView extends StatefulWidget {
  const StatusReportView({super.key});

  @override
  State<StatusReportView> createState() => _StatusReportViewState();
}

class _StatusReportViewState extends State<StatusReportView> {
  /// Widest date range a search may cover.
  static const _maxRangeDays = 90;

  /// Earliest date the calendars offer.
  static final _firstDate = DateTime(2015);

  static final _shownDate = DateFormat('dd MMM yyyy');

  final UserController _userController = Get.find(tag: 'userController');

  StatusReportOrderType? _orderType;

  /// Not sent yet: their logic is to come.
  OrderPendency? _orderPendency;

  SkuPendency? _skuPendency;

  /// Customer No and Business Unit sent with the search: the logged-in
  /// customer's (the one picked, for staff) and its branch plant. Only the
  /// IT role may change them.
  final _customerCode = TextEditingController();

  final _businessUnit = TextEditingController();

  /// Set once the IT user typed in Customer No: from then on the login's
  /// value no longer replaces what they typed. Business Unit is always the
  /// login's: no one may change it.
  bool _isCustomerCodeEdited = false;

  final _workers = <Worker>[];

  bool get _canEditCustomer =>
      _userController.rxUserDetail.value.role.trim().toUpperCase() == 'IT';

  @override
  void initState() {
    super.initState();

    _fillFromLogin();

    // The branch plant comes with the addresses, which may load after this
    // page; staff may also pick another customer.
    _workers.addAll(<Worker>[
      ever(_userController.rxCustomerDetail, (_) => _fillFromLogin()),
      ever(_userController.rxDeliveryAddresses, (_) => _fillFromLogin()),
    ]);
  }

  @override
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }

    _customerCode.dispose();
    _businessUnit.dispose();

    for (final controller in _resultFilters) {
      controller.dispose();
    }

    super.dispose();
  }

  void _fillFromLogin() {
    final customerCode = _userController.rxCustomerDetail.value.soldToNumber;

    final businessUnit = _userController.branchPlant.trim();

    setState(() {
      if (!_isCustomerCodeEdited && _customerCode.text != customerCode) {
        _customerCode.text = customerCode;
      }

      if (_businessUnit.text != businessUnit) {
        _businessUnit.text = businessUnit;
      }
    });
  }

  /// The range picked in the Range dropdown; null once a date is picked
  /// by hand (shown as Custom).
  ReportDateRange? _range = ReportDateRange.last30;

  late DateTime _toDate = _today;

  late DateTime _fromDate = _today.subtract(Duration(days: _range!.days));

  /// Filters on the lines already loaded (no new search): Article, PO
  /// Number, Customer Name and Order Number, each "contains", any case.
  final _articleFilter = TextEditingController();

  final _poFilter = TextEditingController();

  final _shadeFilter = TextEditingController();

  final _customerNameFilter = TextEditingController();

  final _orderNumberFilter = TextEditingController();

  List<TextEditingController> get _resultFilters => <TextEditingController>[
        _articleFilter,
        _poFilter,
        _shadeFilter,
        _customerNameFilter,
        _orderNumberFilter,
      ];

  bool _isExporting = false;

  /// Says which date was moved to keep the range within 2 months.
  String? _rangeNote;

  bool _isLoading = false;

  /// Null until the first search.
  List<OrderInquiryLine>? _lines;

  String? _error;

  /// What the table shows: type and dates of the last search.
  String? _shownFor;

  /// Order type, dates and customer of the lines shown, for the export.
  String? _shownType, _shownCustomer;

  DateTime? _shownFrom, _shownTo;

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  /// Range dropdown: To is today, From [range] days before it.
  void _selectRange(ReportDateRange? range) {
    if (range == null) return;

    setState(() {
      _range = range;
      _toDate = _today;
      _fromDate = _today.subtract(Duration(days: range.days));
      _rangeNote = null;
    });
  }

  Future<void> _pickFrom() async {
    final picked = await showDatePicker(
      context: context,
      helpText: 'FROM DATE',
      initialDate: _fromDate,
      firstDate: _firstDate,
      lastDate: _today,
    );

    if (picked == null || !mounted) return;

    setState(() {
      _range = null;
      _fromDate = picked;
      _rangeNote = null;

      final latestTo = picked.add(const Duration(days: _maxRangeDays));

      if (_toDate.isBefore(picked)) {
        _toDate = picked;
        _rangeNote = 'To date moved to ${_shownDate.format(_toDate)}: it '
            'cannot be before the From date.';
      } else if (_toDate.isAfter(latestTo)) {
        _toDate = latestTo.isAfter(_today) ? _today : latestTo;
        _rangeNote = 'To date moved to ${_shownDate.format(_toDate)} to keep '
            'the range within $_maxRangeDays days.';
      }
    });
  }

  Future<void> _pickTo() async {
    final picked = await showDatePicker(
      context: context,
      helpText: 'TO DATE',
      initialDate: _toDate,
      firstDate: _firstDate,
      lastDate: _today,
    );

    if (picked == null || !mounted) return;

    setState(() {
      _range = null;
      _toDate = picked;
      _rangeNote = null;

      final earliestFrom = picked.subtract(const Duration(days: _maxRangeDays));

      if (_fromDate.isAfter(picked)) {
        _fromDate = picked;
        _rangeNote = 'From date moved to ${_shownDate.format(_fromDate)}: it '
            'cannot be after the To date.';
      } else if (_fromDate.isBefore(earliestFrom)) {
        _fromDate = earliestFrom;
        _rangeNote = 'From date moved to ${_shownDate.format(_fromDate)} to '
            'keep the range within $_maxRangeDays days.';
      }
    });
  }

  /// The loaded lines that pass the Article, PO Number, Customer Name and
  /// Order Number filters. Article: the first part of the item number
  /// (e.g. A8528 of "A8528  MC   M151639").
  List<OrderInquiryLine> get _filteredLines {
    final lines = _lines ?? const <OrderInquiryLine>[];

    String query(TextEditingController controller) =>
        controller.text.trim().toLowerCase();

    final article = query(_articleFilter);
    final shade = query(_shadeFilter);
    final po = query(_poFilter);
    final customerName = query(_customerNameFilter);
    final orderNumber = query(_orderNumberFilter);

    if ([article, shade, po, customerName, orderNumber]
        .every((q) => q.isEmpty)) {
      return lines;
    }

    bool has(String value, String query) =>
        query.isEmpty || value.toLowerCase().contains(query);

    return lines.where((line) {
      // Item number: article, then ticket / finish, then shade, e.g.
      // "A8528  MC   M151639".
      final parts = line.itemNumber.trim().split(RegExp(r'\s+'));

      return has(parts.first, article) &&
          has(parts.length > 1 ? parts.last : '', shade) &&
          has(line.poNumber, po) &&
          has(line.customerName, customerName) &&
          has(line.orderNumber, orderNumber);
    }).toList();
  }

  bool get _hasResultFilter =>
      _resultFilters.any((controller) => controller.text.trim().isNotEmpty);

  void _resetResultFilters() {
    setState(() {
      for (final controller in _resultFilters) {
        controller.clear();
      }
    });
  }

  /// File name and headings of an export: what was searched for.
  String get _exportFileName {
    final file = DateFormat('ddMMMyyyy');

    return 'Status_Report_${_shownType ?? ''}_'
        '${file.format(_shownFrom ?? _fromDate)}_'
        '${file.format(_shownTo ?? _toDate)}';
  }

  /// Lines under the title of an export.
  List<String> get _exportDetails {
    final filters = <String>[
      for (final (label, controller) in <(String, TextEditingController)>[
        ('Article', _articleFilter),
        ('Shade', _shadeFilter),
        ('PO Number', _poFilter),
        ('Customer Name', _customerNameFilter),
        ('Order Number', _orderNumberFilter),
      ])
        if (controller.text.trim().isNotEmpty)
          '$label "${controller.text.trim()}"',
    ];

    return <String>[
      'Order type: ${_shownType ?? ''}    Period: '
          '${_shownDate.format(_shownFrom ?? _fromDate)} to '
          '${_shownDate.format(_shownTo ?? _toDate)}',
      'Customer No: ${_shownCustomer ?? ''}    Business Unit: '
          '${_businessUnit.text.trim()}',
      if (filters.isNotEmpty) 'Filtered by: ${filters.join(', ')}',
      'Exported on ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
    ];
  }

  /// Columns shown with 2 decimals, and columns summed in the Total row.
  static const _moneyColumns = <String>{
    'Unit Price',
    'Order Value',
    'Dispatch Value',
    'Credit Value',
    'Balance Value',
  };

  static const _totalColumns = <String>{
    'Ordered Qty',
    'Dispatch Qty',
    'Credit Qty',
    'Balance Qty',
    'Order Value',
    'Dispatch Value',
    'Credit Value',
    'Balance Value',
  };

  List<ExportColumn> get _exportColumns => <ExportColumn>[
        for (final column in _columns)
          ExportColumn(
            column.label,
            column.width,
            isNumber: column.isNumber,
            isMoney: _moneyColumns.contains(column.label),
            isTotal: _totalColumns.contains(column.label),
          ),
      ];

  /// The lines as shown, number columns as numbers (2,595.40 -> 2595.4).
  List<List<Object?>> _exportRows(List<OrderInquiryLine> lines) =>
      <List<Object?>>[
        for (final (index, line) in lines.indexed)
          <Object?>[
            for (final column in _columns)
              switch (column.value(index, line)) {
                final text when column.isNumber && text.isNotEmpty =>
                  num.tryParse(text.replaceAll(',', '')) ?? text,
                final text => text,
              },
          ],
      ];

  Future<void> _export({required bool isPdf}) async {
    final lines = _filteredLines;

    if (lines.isEmpty || _isExporting) return;

    setState(() => _isExporting = true);

    try {
      final export = isPdf ? exportReportPdf : exportReportExcel;

      await export(
        fileName: _exportFileName,
        title: 'Status Report',
        details: _exportDetails,
        columns: _exportColumns,
        rows: _exportRows(lines),
        themeColor: VardhmanColors.red,
      );
    } catch (e) {
      debugPrint('[STATUS REPORT] export error - $e');

      toastification.show(
        autoCloseDuration: const Duration(seconds: 4),
        primaryColor: VardhmanColors.error,
        title: Text(
          'The ${isPdf ? 'PDF' : 'Excel'} file could not be made. '
          'Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _search() async {
    final orderType = _orderType;

    if (orderType == null || _customerCode.text.trim().isEmpty) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final result = await Api.fetchOrderInquiryReport(
      orderType: orderType.code,
      fromDate: _fromDate,
      toDate: _toDate,
      // Prefilled from the login (see _fillFromLogin); IT may change them.
      customerCode: _customerCode.text.trim(),
      businessUnit: _businessUnit.text.trim(),
    );

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _error = result.error;
      _lines = result.lines ?? _lines;
      if (result.lines != null) {
        _shownFor = '${orderType.label} · ${_shownDate.format(_fromDate)} '
            'to ${_shownDate.format(_toDate)}';
        _shownType = orderType.label;
        _shownFrom = _fromDate;
        _shownTo = _toDate;
        _shownCustomer = _customerCode.text.trim();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Read on every build: a theme switch rebuilds the page.
    final variant = ThemeVariants.current;

    final isCompact = context.isCompact;

    // The theme's backdrop (photo, gradient, pattern) around a white card.
    return ThemeBackdrop(
      variant: variant,
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      child: Padding(
        padding: EdgeInsets.all(isCompact ? 8 : 16),
        child: Material(
          color: Colors.white,
          elevation: 6,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(isCompact ? 10 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _filterBar(),
              Expanded(
                child: LoadingOverlay(
                  isLoading: _isLoading,
                  child: _results(),
                ),
              ),
              if (_lines != null && _lines!.isNotEmpty)
                _footer(_filteredLines, of: _lines!.length),
            ],
          ),
        ),
      ),
    );
  }

  /// Search filters in groups (Customer, Order, Period, Pendency), each a
  /// tinted card with a caption, and Search at the end.
  Widget _filterBar() {
    final canSearch =
        _orderType != null && _customerCode.text.trim().isNotEmpty;

    final variant = ThemeVariants.current;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      // A light wash of the theme's colours behind the white group cards.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            variant.primary.withAlpha(26),
            variant.surface.withAlpha(120),
            variant.primaryGradient.last.withAlpha(18),
          ],
        ),
        border: Border(
          bottom: BorderSide(color: variant.primary.withAlpha(45)),
        ),
      ),
      // The groups spread over the whole row; Search at its very end.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 16,
        children: <Widget>[
          Expanded(
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: <Widget>[
                _group('Customer', Icons.storefront_outlined, <Widget>[
                  _labelled(
                    'Customer No',
                    width: 120,
                    isRequired: true,
                    child: _textBox(
                      _customerCode,
                      isEditable: _canEditCustomer,
                      digitsOnly: true,
                      onEdited: () => _isCustomerCodeEdited = true,
                    ),
                  ),
                  _labelled(
                    'Business Unit',
                    width: 120,
                    child: _textBox(_businessUnit, isEditable: false),
                  ),
                ]),
                _group('Order', Icons.category_outlined, <Widget>[
                  _labelled(
                    'Order Type',
                    width: 140,
                    isRequired: true,
                    child: _dropdown<StatusReportOrderType>(
                      width: 140,
                      value: _orderType,
                      values: StatusReportOrderType.values,
                      labelOf: (type) => type.label,
                      onChanged: (type) => setState(() => _orderType = type),
                    ),
                  ),
                ]),
                _group(
                    'Period',
                    Icons.date_range_outlined,
                    note: _rangeNote ??
                        'The date range can be at most $_maxRangeDays days.',
                    isNoteWarning: _rangeNote != null,
                    <Widget>[
                      _labelled(
                        'From Date',
                        width: 140,
                        child: _DateBox(
                          text: _shownDate.format(_fromDate),
                          onTap: _isLoading ? null : _pickFrom,
                        ),
                      ),
                      _labelled(
                        'To Date',
                        width: 140,
                        child: _DateBox(
                          text: _shownDate.format(_toDate),
                          onTap: _isLoading ? null : _pickTo,
                        ),
                      ),
                      _labelled(
                        'Range',
                        width: 140,
                        child: _dropdown<ReportDateRange>(
                          width: 140,
                          value: _range,
                          values: ReportDateRange.values,
                          labelOf: (range) => range.label,
                          onChanged: _selectRange,
                          hint: 'Custom',
                        ),
                      ),
                    ]),
                _group('Pendency', Icons.pending_actions_outlined, <Widget>[
                  _labelled(
                    'Order Pendency',
                    width: 220,
                    child: _dropdown<OrderPendency>(
                      width: 220,
                      value: _orderPendency,
                      values: OrderPendency.values,
                      labelOf: (pendency) => pendency.label,
                      onChanged: (pendency) =>
                          setState(() => _orderPendency = pendency),
                    ),
                  ),
                  _labelled(
                    'SKU Pendency',
                    width: 210,
                    child: _dropdown<SkuPendency>(
                      width: 210,
                      value: _skuPendency,
                      values: SkuPendency.values,
                      labelOf: (pendency) => pendency.label,
                      onChanged: (pendency) =>
                          setState(() => _skuPendency = pendency),
                    ),
                  ),
                ]),
              ],
            ),
          ),
          // Level with the fields' boxes, under the groups' padding.
          Padding(
            padding: const EdgeInsets.only(bottom: 13),
            child: SizedBox(
              height: _fieldHeight,
              child: PrimaryButton(
                text: 'Search',
                iconData: Icons.search,
                isBusy: _isLoading,
                onPressed: canSearch ? _search : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A white card of filters on the theme's wash: a strip of the theme's
  /// gradient on its left, a round gradient badge with [icon] and the
  /// caption, e.g. PERIOD, and an optional [note] beside it
  /// ([isNoteWarning]: in the warning colour).
  Widget _group(
    String title,
    IconData icon,
    List<Widget> fields, {
    String? note,
    bool isNoteWarning = false,
  }) {
    final variant = ThemeVariants.current;

    final noteColor = isNoteWarning
        ? VardhmanColors.orange
        : VardhmanColors.darkGrey.withAlpha(170);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: variant.primary.withAlpha(35)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: variant.primary.withAlpha(28),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 4,
              decoration: BoxDecoration(
                gradient: variant.primaryFill(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 7,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: variant.primaryFill(),
                        ),
                        child: Icon(icon, size: 12, color: Colors.white),
                      ),
                      Text(
                        title.toUpperCase(),
                        style: TextStyle(
                          color: variant.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                      ),
                      if (note != null) ...[
                        Icon(Icons.info_outline, size: 12, color: noteColor),
                        // Kept within the group's width; all of it on hover.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Tooltip(
                            message: note,
                            child: Text(
                              note,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: noteColor,
                                fontSize: 11,
                                fontWeight: isNoteWarning
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 10,
                    children: fields,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Height of every box in the filter bar and the results toolbar.
  static const double _fieldHeight = 38;

  Widget _labelled(
    String label, {
    required Widget child,
    required double width,
    bool isRequired = false,
  }) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Text.rich(
              TextSpan(
                text: label,
                children: <InlineSpan>[
                  if (isRequired)
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: VardhmanColors.error),
                    ),
                ],
              ),
              style: TextStyle(
                color: VardhmanColors.darkGrey,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }

  /// A dropdown in the filter bar's box style; [hint] until one is picked.
  /// Its list opens under the box, so the label above stays in view.
  Widget _dropdown<T>({
    required double width,
    required T? value,
    required List<T> values,
    required String Function(T value) labelOf,
    required ValueChanged<T?> onChanged,
    String hint = 'Select',
  }) {
    final isEnabled = !_isLoading;

    return PopupMenuButton<T>(
      enabled: isEnabled,
      tooltip: '',
      initialValue: value,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      constraints: BoxConstraints(minWidth: width, maxWidth: width + 60),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: onChanged,
      itemBuilder: (context) => <PopupMenuEntry<T>>[
        for (final item in values)
          PopupMenuItem<T>(
            value: item,
            height: 38,
            child: Row(
              spacing: 8,
              children: <Widget>[
                Expanded(
                  child: Text(
                    labelOf(item),
                    style: TextStyle(
                      color: item == value
                          ? VardhmanColors.red
                          : VardhmanColors.darkGrey,
                      fontSize: 13,
                      fontWeight:
                          item == value ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (item == value)
                  Icon(Icons.check, size: 16, color: VardhmanColors.red),
              ],
            ),
          ),
      ],
      child: Container(
        height: _fieldHeight,
        padding: const EdgeInsets.only(left: 10, right: 6),
        decoration: _boxDecoration(isEnabled: isEnabled),
        child: Row(
          spacing: 4,
          children: <Widget>[
            Expanded(
              child: Text(
                value == null ? hint : labelOf(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: value == null
                      ? VardhmanColors.darkGrey.withAlpha(150)
                      : VardhmanColors.darkGrey,
                  fontSize: 13,
                  fontWeight: value == null ? FontWeight.w400 : FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down,
              size: 20,
              color: VardhmanColors.red,
            ),
          ],
        ),
      ),
    );
  }

  /// Customer No / Business Unit: greyed with a lock unless [isEditable].
  Widget _textBox(
    TextEditingController controller, {
    required bool isEditable,
    VoidCallback? onEdited,
    bool digitsOnly = false,
  }) {
    final isEnabled = isEditable && !_isLoading;

    return Container(
      height: _fieldHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: _boxDecoration(isEnabled: isEnabled),
      child: Row(
        spacing: 6,
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              enabled: isEnabled,
              inputFormatters: <TextInputFormatter>[
                if (digitsOnly) FilteringTextInputFormatter.digitsOnly,
              ],
              onChanged: (_) => setState(() => onEdited?.call()),
              style: TextStyle(
                color: VardhmanColors.darkGrey,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (!isEditable)
            Icon(
              Icons.lock_outline,
              size: 14,
              color: VardhmanColors.darkGrey.withAlpha(140),
            ),
        ],
      ),
    );
  }

  Widget _results() {
    final lines = _lines;

    if (_error != null && lines == null) {
      return _Message(
        icon: Icons.cloud_off,
        color: VardhmanColors.error,
        text: _error!,
        action: _orderType == null ? null : _search,
      );
    }

    if (lines == null) {
      return _Message(
        icon: Icons.manage_search,
        color: VardhmanColors.red,
        text: 'Select an order type and dates, then press Search.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // A failed search over earlier results: they stay, with the reason.
        if (_error != null)
          Container(
            color: VardhmanColors.error.withAlpha(25),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              '$_error Showing the last results.',
              style: TextStyle(color: VardhmanColors.error, fontSize: 12),
            ),
          ),
        if (lines.isNotEmpty) _resultsToolbar(),
        Expanded(
          child: lines.isEmpty
              ? _Message(
                  icon: Icons.inbox_outlined,
                  color: VardhmanColors.darkGrey,
                  text: 'No order lines for $_shownFor.',
                )
              : _filteredLines.isEmpty
                  ? _Message(
                      icon: Icons.filter_alt_off_outlined,
                      color: VardhmanColors.darkGrey,
                      text: 'No lines match the filters.',
                      action: () async => _resetResultFilters(),
                      actionLabel: 'Reset filters',
                    )
                  : _table(_filteredLines),
        ),
      ],
    );
  }

  /// Over the table: Article, PO Number, Customer Name and Order Number
  /// filters on the loaded lines, Reset, and the exports of what is shown.
  Widget _resultsToolbar() {
    final variant = ThemeVariants.current;

    final canExport = _filteredLines.isNotEmpty && !_isExporting;

    final shown = _filteredLines.length;

    final all = _lines?.length ?? 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: variant.primary.withAlpha(10),
        border: Border(
          bottom: BorderSide(color: variant.primary.withAlpha(35)),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: <Widget>[
                  Icon(Icons.tune, size: 16, color: variant.primary),
                  Text(
                    'REFINE',
                    style: TextStyle(
                      color: variant.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
              _filterBox(_articleFilter, 'Article', Icons.style_outlined),
              _filterBox(_shadeFilter, 'Shade', Icons.palette_outlined),
              _filterBox(_poFilter, 'PO Number', Icons.receipt_long_outlined),
              _filterBox(
                _customerNameFilter,
                'Customer Name',
                Icons.person_outline,
              ),
              _filterBox(_orderNumberFilter, 'Order Number', Icons.tag),
              _PillButton(
                icon: Icons.restart_alt,
                text: 'Reset',
                onPressed: _hasResultFilter ? _resetResultFilters : null,
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              // Lines shown, of those loaded.
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: variant.primary.withAlpha(28),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  shown == all ? '$all lines' : '$shown of $all lines',
                  style: TextStyle(
                    color: variant.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _PillButton(
                icon: Icons.picture_as_pdf_outlined,
                text: 'Export PDF',
                isFilled: true,
                onPressed: canExport ? () => _export(isPdf: true) : null,
              ),
              _PillButton(
                icon: Icons.grid_on_outlined,
                text: 'Export Excel',
                isFilled: true,
                onPressed: canExport ? () => _export(isPdf: false) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filterBox(
    TextEditingController controller,
    String hint,
    IconData icon,
  ) {
    return Container(
      width: 160,
      height: _fieldHeight,
      padding: const EdgeInsets.only(left: 8, right: 4),
      decoration: _boxDecoration(),
      child: Row(
        spacing: 6,
        children: <Widget>[
          Icon(icon, size: 16, color: VardhmanColors.red),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: VardhmanColors.darkGrey, fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: hint,
                hintStyle: TextStyle(
                  color: VardhmanColors.darkGrey.withAlpha(140),
                  fontSize: 13,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            InkWell(
              onTap: () => setState(controller.clear),
              borderRadius: BorderRadius.circular(10),
              child: Icon(
                Icons.close,
                size: 16,
                color: VardhmanColors.darkGrey,
              ),
            ),
        ],
      ),
    );
  }

  Widget _table(List<OrderInquiryLine> lines) {
    return DataTable2(
      isHorizontalScrollBarVisible: true,
      isVerticalScrollBarVisible: true,
      showCheckboxColumn: false,
      fixedLeftColumns: 2,
      minWidth: _columns.fold<double>(0, (sum, column) => sum + column.width),
      columnSpacing: 0,
      horizontalMargin: 0,
      showBottomBorder: true,
      headingRowHeight: 48,
      dataRowHeight: 44,
      border: TableBorder.symmetric(
        inside: BorderSide(color: VardhmanColors.darkGrey, width: 0.2),
        outside: BorderSide(color: VardhmanColors.darkGrey, width: 0.2),
      ),
      headingRowDecoration: TableHeader.decoration,
      headingTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      dataTextStyle: TextStyle(color: VardhmanColors.darkGrey, fontSize: 12.5),
      columns: <DataColumn2>[
        for (final column in _columns)
          DataColumn2(
            label: OrderDetailColumnLabel(labelText: column.label),
            // One column without a fixed width takes the room left over:
            // DataTable2 asserts the fixed widths stay below the table's.
            fixedWidth: column.isFlexible ? null : column.width,
            size: ColumnSize.L,
            numeric: column.isNumber,
          ),
      ],
      rows: <DataRow>[
        for (final (index, line) in lines.indexed)
          DataRow(
            color: WidgetStatePropertyAll(
              index.isEven
                  ? Colors.white
                  : VardhmanColors.dividerGrey.withAlpha(90),
            ),
            cells: <DataCell>[
              for (final column in _columns)
                DataCell(
                  _Cell(
                    text: column.value(index, line),
                    isNumber: column.isNumber,
                    color: column.colorOf?.call(line),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _footer(List<OrderInquiryLine> lines, {required int of}) {
    num total(num? Function(OrderInquiryLine line) of) =>
        lines.fold<num>(0, (sum, line) => sum + (of(line) ?? 0));

    final style = TextStyle(
      color: VardhmanColors.darkGrey,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: VardhmanColors.dividerGrey.withAlpha(128),
        border: Border(
          top: BorderSide(color: VardhmanColors.darkGrey.withAlpha(40)),
        ),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 4,
        children: <Widget>[
          Text(_shownFor ?? '', style: style),
          Text(
            lines.length == of
                ? '$of lines'
                : '${lines.length} of $of lines (filtered)',
            style: style,
          ),
          Text('Order value: ₹${_money.format(total((l) => l.orderValue))}',
              style: style),
          Text('Balance value: ₹${_money.format(total((l) => l.balanceValue))}',
              style: style),
        ],
      ),
    );
  }

  static final _money = NumberFormat('#,##,##0.00', 'en_IN');

  static final _quantity = NumberFormat('#,##0.##', 'en_IN');

  static String _date(DateTime? date) =>
      date == null ? '' : _shownDate.format(date);

  static String _number(num? value, NumberFormat format) =>
      value == null ? '' : format.format(value);

  static final _columns = <_Column>[
    _Column('#', 50, (index, _) => '${index + 1}', isNumber: true),
    _Column('Order No', 110, (_, l) => l.orderNumber),
    _Column('Order Type', 80, (_, l) => l.orderType),
    _Column('PO No', 140, (_, l) => l.poNumber),
    _Column('Customer No', 110, (_, l) => l.customerNumber),
    _Column('Customer Name', 230, (_, l) => l.customerName, isFlexible: true),
    _Column('Item', 200, (_, l) => l.itemNumber),
    _Column('Order Date', 110, (_, l) => _date(l.orderDate)),
    _Column('Request Date', 110, (_, l) => _date(l.requestDate)),
    _Column('Line Type', 80, (_, l) => l.lineType),
    _Column('Unit Price', 110, (_, l) => _number(l.unitPrice, _money),
        isNumber: true),
    // Quantities together, then values together, each in the order
    // ordered, dispatched, credited, balance.
    _Column('Ordered Qty', 100, (_, l) => _number(l.orderedQuantity, _quantity),
        isNumber: true),
    _Column(
        'Dispatch Qty', 100, (_, l) => _number(l.dispatchQuantity, _quantity),
        isNumber: true),
    _Column('Credit Qty', 100, (_, l) => _number(l.creditQuantity, _quantity),
        isNumber: true),
    _Column(
      'Balance Qty',
      100,
      (_, l) => _number(l.balanceQuantity, _quantity),
      isNumber: true,
      colorOf: (l) =>
          (l.balanceQuantity ?? 0) < 0 ? VardhmanColors.error : null,
    ),
    _Column('Order Value', 120, (_, l) => _number(l.orderValue, _money),
        isNumber: true),
    _Column('Dispatch Value', 120, (_, l) => _number(l.dispatchValue, _money),
        isNumber: true),
    _Column('Credit Value', 120, (_, l) => _number(l.creditValue, _money),
        isNumber: true),
    _Column('Balance Value', 120, (_, l) => _number(l.balanceValue, _money),
        isNumber: true),
    _Column('Invoice No', 110, (_, l) => l.invoiceNumber),
    _Column('Invoice Type', 90, (_, l) => l.invoiceType),
    _Column('Invoice Date', 110, (_, l) => _date(l.invoiceDate)),
    _Column('Related Order', 120, (_, l) => l.relatedOrderNumber),
    _Column('Related Type', 90, (_, l) => l.relatedOrderType),
    _Column('Company', 90, (_, l) => l.orderCompany),
    _Column('Status', 80, (_, l) => l.status),
    _Column('Status Description', 200, (_, l) => l.statusDescription),
  ];
}

/// The boxes of the filter bar and results toolbar: white, a thin border,
/// greyed when locked.
BoxDecoration _boxDecoration({bool isEnabled = true}) {
  final variant = ThemeVariants.current;

  return BoxDecoration(
    borderRadius: BorderRadius.circular(10),
    border: Border.all(
      color: isEnabled
          ? variant.primary.withAlpha(70)
          : VardhmanColors.darkGrey.withAlpha(40),
    ),
    color: isEnabled ? Colors.white : variant.surface.withAlpha(170),
  );
}

/// A rounded button of the results toolbar in the theme's colour: outlined,
/// or [isFilled] with the theme's gradient. Greyed when [onPressed] is
/// null.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.text,
    required this.onPressed,
    this.isFilled = false,
  });

  final IconData icon;

  final String text;

  final VoidCallback? onPressed;

  final bool isFilled;

  @override
  Widget build(BuildContext context) {
    final variant = ThemeVariants.current;

    final isEnabled = onPressed != null;

    final foreground = !isEnabled
        ? VardhmanColors.darkGrey.withAlpha(110)
        : isFilled
            ? Colors.white
            : variant.primary;

    return Container(
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: isFilled && isEnabled ? variant.primaryFill() : null,
        color: isFilled && isEnabled
            ? null
            : isEnabled
                ? Colors.white
                : variant.surface.withAlpha(140),
        border: isFilled && isEnabled
            ? null
            : Border.all(
                color: isEnabled
                    ? variant.primary.withAlpha(120)
                    : VardhmanColors.darkGrey.withAlpha(40),
              ),
        boxShadow: isFilled && isEnabled
            ? <BoxShadow>[
                BoxShadow(
                  color: variant.primary.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: <Widget>[
                Icon(icon, size: 16, color: foreground),
                Text(
                  text,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One column of the report table: heading, width, and the text of a line.
class _Column {
  const _Column(
    this.label,
    this.width,
    this.value, {
    this.isNumber = false,
    this.isFlexible = false,
    this.colorOf,
  });

  final String label;

  final double width;

  final String Function(int index, OrderInquiryLine line) value;

  final bool isNumber;

  /// Widens to fill the table; [width] is then its share of minWidth.
  final bool isFlexible;

  final Color? Function(OrderInquiryLine line)? colorOf;
}

class _Cell extends StatelessWidget {
  const _Cell({required this.text, required this.isNumber, this.color});

  final String text;

  final bool isNumber;

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: isNumber ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: color == null ? null : TextStyle(color: color),
      ),
    );
  }
}

/// A date shown as a field; tapping it opens the calendar.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.text, required this.onTap});

  final String text;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: _StatusReportViewState._fieldHeight,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: _boxDecoration(isEnabled: onTap != null),
          child: Row(
            spacing: 8,
            children: <Widget>[
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: VardhmanColors.darkGrey,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.calendar_month, size: 17, color: VardhmanColors.red),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered icon and text in the table's place: before the first search,
/// no lines, or an error (with Retry).
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.color,
    required this.text,
    this.action,
    this.actionLabel = 'Retry',
  });

  final IconData icon;

  final Color color;

  final String text;

  final Future<void> Function()? action;

  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withAlpha(25),
              ),
              child: Icon(icon, size: 36, color: color),
            ),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: VardhmanColors.darkGrey, fontSize: 14),
            ),
            if (action != null)
              SecondaryButton(
                wait: false,
                iconData: Icons.refresh,
                text: actionLabel,
                onPressed: action!,
              ),
          ],
        ),
      ),
    );
  }
}
