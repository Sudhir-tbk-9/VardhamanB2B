import 'package:data_table_2/data_table_2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/order_inquiry_line.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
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
  OrderPendency _orderPendency = OrderPendency.all;

  SkuPendency _skuPendency = SkuPendency.all;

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

  /// The loaded lines that pass the Order and SKU Pendency filters, then
  /// the Article, Shade, PO Number, Customer Name and Order Number filters.
  /// Article: the first part of the item number (e.g. A8528 of
  /// "A8528  MC   M151639").
  List<OrderInquiryLine> get _filteredLines {
    var lines = _lines ?? const <OrderInquiryLine>[];

    // Order Pendency: whole orders. Incomplete: every line of an order with
    // any incomplete line; Complete: every line of an order with none.
    if (_orderPendency != OrderPendency.all) {
      final incompleteOrders = <String>{
        for (final line in lines)
          if (!line.isComplete) line.orderNumber.trim(),
      };

      final wantIncomplete = _orderPendency == OrderPendency.incomplete;

      lines = lines
          .where(
            (line) =>
                incompleteOrders.contains(line.orderNumber.trim()) ==
                wantIncomplete,
          )
          .toList();
    }

    // SKU Pendency: line by line.
    if (_skuPendency != SkuPendency.all) {
      final wantComplete = _skuPendency == SkuPendency.complete;

      lines = lines.where((line) => line.isComplete == wantComplete).toList();
    }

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
      _orderPendency != OrderPendency.all ||
      _skuPendency != SkuPendency.all ||
      _resultFilters.any((controller) => controller.text.trim().isNotEmpty);

  void _resetResultFilters() {
    setState(() {
      _orderPendency = OrderPendency.all;
      _skuPendency = SkuPendency.all;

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
      if (_orderPendency != OrderPendency.all ||
          _skuPendency != SkuPendency.all)
        <String>[
          if (_orderPendency != OrderPendency.all) _orderPendency.label,
          if (_skuPendency != SkuPendency.all) _skuPendency.label,
        ].join('    '),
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
    // In HomeScaffold's white rounded card, like every page.
    return Column(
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
    );
  }

  /// Space a group card takes besides its fields: the gradient strip and
  /// the padding either side.
  static const double _groupChrome = 4 + 9 + 9;

  /// Gap between the fields of a group, and between the groups.
  static const double _fieldGap = 8, _groupGap = 10;

  /// About the Search button's width.
  static const double _searchWidth = 122;

  /// Search filters in groups (Customer, Order, Period, Pendency), each a
  /// white card on a wash of the theme's colours, and Search at the end. On
  /// one line when there is room, the fields sharing the width; otherwise
  /// wrapped at fixed widths.
  Widget _filterBar() {
    final variant = ThemeVariants.current;

    final canSearch =
        _orderType != null && _customerCode.text.trim().isNotEmpty;

    final groups = <_FilterGroup>[
      _FilterGroup('Customer', Icons.storefront_outlined, <_FilterField>[
        _FilterField(
          'Customer No',
          width: 95,
          isRequired: true,
          isEnabled: _canEditCustomer && !_isLoading,
          child: _textBox(
            _customerCode,
            isEditable: _canEditCustomer,
            digitsOnly: true,
            onEdited: () => _isCustomerCodeEdited = true,
          ),
        ),
        _FilterField(
          'Business Unit',
          width: 90,
          isEnabled: false,
          child: _textBox(_businessUnit, isEditable: false),
        ),
      ]),
      _FilterGroup('Order', Icons.category_outlined, <_FilterField>[
        _FilterField(
          'Order Type',
          width: 110,
          isRequired: true,
          isEnabled: !_isLoading,
          child: _dropdown<StatusReportOrderType>(
            value: _orderType,
            values: StatusReportOrderType.values,
            labelOf: (type) => type.label,
            onChanged: (type) => setState(() => _orderType = type),
          ),
        ),
      ]),
      _FilterGroup(
        'Period',
        Icons.date_range_outlined,
        note: _rangeNote ?? 'At most $_maxRangeDays days',
        isNoteWarning: _rangeNote != null,
        <_FilterField>[
          _FilterField(
            'From Date',
            width: 120,
            isEnabled: !_isLoading,
            child: _DateBox(
              text: _shownDate.format(_fromDate),
              onTap: _isLoading ? null : _pickFrom,
            ),
          ),
          _FilterField(
            'To Date',
            width: 120,
            isEnabled: !_isLoading,
            child: _DateBox(
              text: _shownDate.format(_toDate),
              onTap: _isLoading ? null : _pickTo,
            ),
          ),
          _FilterField(
            'Range',
            width: 120,
            isEnabled: !_isLoading,
            child: _dropdown<ReportDateRange>(
              value: _range,
              values: ReportDateRange.values,
              labelOf: (range) => range.label,
              onChanged: _selectRange,
              hint: 'Custom',
            ),
          ),
        ],
      ),
      _FilterGroup('Pendency', Icons.pending_actions_outlined, <_FilterField>[
        _FilterField(
          'Order Pendency',
          width: 110,
          isEnabled: !_isLoading,
          child: _dropdown<OrderPendency>(
            value: _orderPendency,
            values: OrderPendency.values,
            labelOf: (pendency) => pendency.label,
            // The field's label says which pendency.
            shownLabelOf: (pendency) => pendency.shortLabel,
            onChanged: (pendency) => setState(
              () => _orderPendency = pendency ?? OrderPendency.all,
            ),
          ),
        ),
        _FilterField(
          'SKU Pendency',
          width: 110,
          isEnabled: !_isLoading,
          child: _dropdown<SkuPendency>(
            value: _skuPendency,
            values: SkuPendency.values,
            labelOf: (pendency) => pendency.label,
            shownLabelOf: (pendency) => pendency.shortLabel,
            onChanged: (pendency) =>
                setState(() => _skuPendency = pendency ?? SkuPendency.all),
          ),
        ),
      ]),
    ];

    final search = _SearchButton(
      isBusy: _isLoading,
      onPressed: canSearch ? _search : null,
    );

    return Container(
      padding: const EdgeInsets.all(14),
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          // One line: each group as wide as its fields' share, Search at
          // the very end, centred on the groups' height.
          // The fields' widths are the narrowest that show their text whole:
          // one line only once they all fit.
          final oneLineWidth = groups.fold<double>(
            _searchWidth + 2,
            (sum, group) => sum + group.minWidth + _groupGap,
          );

          if (constraints.maxWidth >= oneLineWidth) {
            return Row(
              spacing: _groupGap,
              children: <Widget>[
                for (final group in groups)
                  Expanded(
                    flex: group.minWidth.round(),
                    child: _group(group, isOneLine: true),
                  ),
                const SizedBox(width: 2),
                search,
              ],
            );
          }

          return Wrap(
            spacing: _groupGap,
            runSpacing: _groupGap,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final group in groups) _group(group, isOneLine: false),
              search,
            ],
          );
        },
      ),
    );
  }

  /// A white card of filters on the theme's wash: a strip of the theme's
  /// gradient on its left, a round gradient badge with the group's icon and
  /// its caption, e.g. PERIOD, and its note beside it. [isOneLine]: the
  /// fields share the card's width; otherwise each has its own width.
  Widget _group(_FilterGroup group, {required bool isOneLine}) {
    final variant = ThemeVariants.current;

    final note = group.note;

    final noteColor = group.isNoteWarning
        ? VardhmanColors.orange
        : VardhmanColors.darkGrey.withAlpha(170);

    final fields = <Widget>[
      for (final field in group.fields)
        isOneLine
            ? Expanded(flex: field.width.round(), child: _labelled(field))
            : SizedBox(width: field.width + 24, child: _labelled(field)),
    ];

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
      // The strip is laid over the card's left edge, so the card takes the
      // fields' real height (IntrinsicHeight under-measured the outlined
      // fields, whose labels sit in their borders).
      child: Stack(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4 + 9, 9, 9, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 7,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: variant.primaryFill(),
                      ),
                      child: Icon(
                        group.icon,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      group.title.toUpperCase(),
                      style: TextStyle(
                        color: variant.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    if (note != null) ...[
                      Icon(Icons.info_outline, size: 12, color: noteColor),
                      // Cut to the card's width; all of it on hover.
                      Flexible(
                        child: Tooltip(
                          message: note,
                          child: Text(
                            note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: noteColor,
                              fontSize: 11,
                              fontWeight: group.isNoteWarning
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
                  mainAxisSize: isOneLine ? MainAxisSize.max : MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: _fieldGap,
                  children: fields,
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: variant.primaryFill(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Height of every box in the filter bar and the results toolbar.
  static const double _fieldHeight = 44;

  /// The theme's outline for the filter boxes, as on the order screens.
  static OutlineInputBorder _outline(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  /// [field]'s box, its label in the top border (as in the order screens'
  /// filters); greyed when it can't be changed.
  Widget _labelled(_FilterField field) {
    final variant = ThemeVariants.current;

    return InputDecorator(
      isEmpty: false,
      decoration: InputDecoration(
        isDense: true,
        enabled: field.isEnabled,
        filled: !field.isEnabled,
        fillColor: variant.surface.withAlpha(170),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        label: Text.rich(
          TextSpan(
            text: field.label,
            children: <InlineSpan>[
              if (field.isRequired)
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: VardhmanColors.error),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        labelStyle: TextStyle(
          color: VardhmanColors.darkGrey,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: TextStyle(
          color: field.isEnabled
              ? variant.primary
              : VardhmanColors.darkGrey.withAlpha(170),
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        contentPadding: EdgeInsets.zero,
        border: _outline(variant.primary.withAlpha(90)),
        enabledBorder: _outline(variant.primary.withAlpha(90)),
        disabledBorder: _outline(VardhmanColors.darkGrey.withAlpha(60)),
        focusedBorder: _outline(variant.primary, width: 1.5),
      ),
      child: SizedBox(height: _fieldHeight, child: field.child),
    );
  }

  /// A dropdown in the filter bar's box style; [hint] until one is picked.
  /// Its list opens under the box, so the label above stays in view.
  Widget _dropdown<T>({
    required T? value,
    required List<T> values,
    required String Function(T value) labelOf,
    required ValueChanged<T?> onChanged,
    String hint = 'Select',
    String Function(T value)? shownLabelOf,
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
      constraints: const BoxConstraints(minWidth: 170, maxWidth: 280),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: onChanged,
      itemBuilder: (context) => <PopupMenuEntry<T>>[
        for (final item in values)
          PopupMenuItem<T>(
            value: item,
            height: 40,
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
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 6),
        child: Row(
          spacing: 4,
          children: <Widget>[
            Expanded(
              child: Text(
                value == null ? hint : (shownLabelOf ?? labelOf)(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: value == null
                      ? VardhmanColors.darkGrey.withAlpha(150)
                      : VardhmanColors.darkGrey,
                  fontSize: 14,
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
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
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                color: VardhmanColors.darkGrey,
                fontSize: 14,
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
  /// Narrowest toolbar on which the REFINE boxes share one line; below it
  /// the line scrolls sideways with the boxes at [_refineBoxWidth].
  static const double _refineOneLineWidth = 900;

  static const double _refineBoxWidth = 160;

  /// Over the table, on one line: the Article, Shade, PO Number, Customer
  /// Name and Order Number filters on the loaded lines, Reset and Export
  /// (PDF or Excel, picked from its menu). The count of lines shown is in
  /// the footer.
  Widget _resultsToolbar() {
    final variant = ThemeVariants.current;

    final canExport = _filteredLines.isNotEmpty && !_isExporting;

    final boxes = <(TextEditingController, String, IconData)>[
      (_articleFilter, 'Article', Icons.style_outlined),
      (_shadeFilter, 'Shade', Icons.palette_outlined),
      (_poFilter, 'PO Number', Icons.receipt_long_outlined),
      (_customerNameFilter, 'Customer Name', Icons.person_outline),
      (_orderNumberFilter, 'Order Number', Icons.tag),
    ];

    final lead = Tooltip(
      message: 'Refine the lines shown',
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: variant.primaryFill(),
        ),
        child: const Icon(Icons.tune, size: 16, color: Colors.white),
      ),
    );

    final trailing = <Widget>[
      _PillButton(
        icon: Icons.restart_alt,
        text: 'Reset',
        onPressed: _hasResultFilter ? _resetResultFilters : null,
      ),
      _exportMenu(canExport: canExport),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: variant.primary.withAlpha(10),
        border: Border(
          bottom: BorderSide(color: variant.primary.withAlpha(35)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= _refineOneLineWidth) {
            return Row(
              spacing: 10,
              children: <Widget>[
                lead,
                for (final (controller, hint, icon) in boxes)
                  Expanded(child: _filterBox(controller, hint, icon)),
                ...trailing,
              ],
            );
          }

          // Too narrow to share: still one line, scrolled sideways.
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 10,
              children: <Widget>[
                lead,
                for (final (controller, hint, icon) in boxes)
                  _filterBox(controller, hint, icon, width: _refineBoxWidth),
                ...trailing,
              ],
            ),
          );
        },
      ),
    );
  }

  /// Export: one button; its menu, under it, offers PDF or Excel of the
  /// lines shown.
  Widget _exportMenu({required bool canExport}) {
    final variant = ThemeVariants.current;

    PopupMenuItem<bool> item(bool isPdf) => PopupMenuItem<bool>(
          value: isPdf,
          height: 42,
          child: Row(
            spacing: 10,
            children: <Widget>[
              Icon(
                isPdf ? Icons.picture_as_pdf_outlined : Icons.grid_on_outlined,
                size: 18,
                color: variant.primary,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    isPdf ? 'PDF' : 'Excel',
                    style: TextStyle(
                      color: VardhmanColors.darkGrey,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    isPdf ? 'To print or share' : 'To sort, filter and sum',
                    style: TextStyle(
                      color: VardhmanColors.darkGrey.withAlpha(150),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

    return PopupMenuButton<bool>(
      enabled: canExport,
      tooltip: '',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (isPdf) => _export(isPdf: isPdf),
      itemBuilder: (context) => <PopupMenuEntry<bool>>[item(true), item(false)],
      // Drawn as a button; the menu takes the taps.
      child: IgnorePointer(
        child: _PillButton(
          icon: _isExporting ? Icons.hourglass_top : Icons.download_rounded,
          text: _isExporting ? 'Exporting…' : 'Export',
          isFilled: true,
          trailingIcon: Icons.keyboard_arrow_down,
          onPressed: canExport ? () {} : null,
        ),
      ),
    );
  }

  /// A REFINE box, outlined with its label in the top border once typed
  /// in (as in the order screens' filters); [width] null: as wide as its
  /// parent lets it.
  Widget _filterBox(
    TextEditingController controller,
    String label,
    IconData icon, {
    double? width,
  }) {
    final variant = ThemeVariants.current;

    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        onChanged: (_) => setState(() {}),
        style: TextStyle(color: VardhmanColors.darkGrey, fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          labelText: label,
          labelStyle: TextStyle(
            color: VardhmanColors.darkGrey.withAlpha(170),
            fontSize: 14,
          ),
          floatingLabelStyle: TextStyle(
            color: variant.primary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 14,
          ),
          prefixIcon: Icon(icon, size: 18, color: variant.primary),
          prefixIconConstraints: const BoxConstraints(minWidth: 36),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: Icon(
                    Icons.close,
                    size: 16,
                    color: VardhmanColors.darkGrey,
                  ),
                  onPressed: () => setState(controller.clear),
                ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 32,
            minHeight: 32,
          ),
          border: _outline(variant.primary.withAlpha(90)),
          enabledBorder: _outline(variant.primary.withAlpha(90)),
          focusedBorder: _outline(variant.primary, width: 1.5),
        ),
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
    _Column('Status', 190, (_, l) => l.statusText),
  ];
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
    this.trailingIcon,
  });

  final IconData icon;

  /// After the text, e.g. the arrow of a button that opens a menu.
  final IconData? trailingIcon;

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
      height: 40,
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
                  maxLines: 1,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (trailingIcon != null)
                  Icon(trailingIcon, size: 18, color: foreground),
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            spacing: 8,
            children: <Widget>[
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: VardhmanColors.darkGrey,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.calendar_month, size: 16, color: VardhmanColors.red),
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

/// A field of the search filters: label, its box, and its width when the
/// filters wrap (its share of the line when they fit on one).
class _FilterField {
  const _FilterField(
    this.label, {
    required this.width,
    required this.child,
    this.isRequired = false,
    this.isEnabled = true,
  });

  final String label;

  /// False: greyed, e.g. Business Unit, or while searching.
  final bool isEnabled;

  final double width;

  final Widget child;

  final bool isRequired;
}

/// A card of [_FilterField]s with a caption and an optional note.
class _FilterGroup {
  const _FilterGroup(
    this.title,
    this.icon,
    this.fields, {
    this.note,
    this.isNoteWarning = false,
  });

  final String title;

  final IconData icon;

  final List<_FilterField> fields;

  final String? note;

  final bool isNoteWarning;

  /// Narrowest the card gets on one line: its fields at their widths, the
  /// gaps between them, and the card's strip and padding.
  double get minWidth =>
      fields.fold<double>(0, (sum, field) => sum + field.width) +
      _StatusReportViewState._fieldGap * (fields.length - 1) +
      _StatusReportViewState._groupChrome;
}

/// Search, at the end of the filters: larger than the other buttons, in the
/// theme's gradient; a spinner while searching; greyed until it can run.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.isBusy, required this.onPressed});

  final bool isBusy;

  final Future<void> Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    final variant = ThemeVariants.current;

    final isEnabled = onPressed != null && !isBusy;

    return Container(
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: onPressed != null ? variant.primaryFill() : null,
        color: onPressed != null ? null : VardhmanColors.darkGrey.withAlpha(60),
        boxShadow: onPressed != null
            ? <BoxShadow>[
                BoxShadow(
                  color: variant.primary.withAlpha(80),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isEnabled ? onPressed : null,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: <Widget>[
                if (isBusy)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(Icons.search, size: 20, color: Colors.white),
                const Text(
                  'Search',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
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
