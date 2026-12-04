import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/api/order_header_line.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/ship_to_selector.dart';
import 'package:vardhman_b2b/common/table_header.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/orders/direct_delivery_tc.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_controller.dart';

/// Opens the Reorder dialog for [lines] of the placed order [header].
void openReorderDialog({
  required ReorderType type,
  required OrderHeaderLine header,
  required List<OrderDetailLine> lines,
  OrderDetailLine? Function(OrderDetailLine line)? permanentShadeLineOf,
}) {
  if (lines.isEmpty) {
    return;
  }

  if (Get.isRegistered<ReorderController>()) {
    Get.delete<ReorderController>();
  }

  Get.put(
    ReorderController(
      type: type,
      header: header,
      sourceLines: lines,
      permanentShadeLineOf: permanentShadeLineOf,
    ),
  );

  Get.dialog(
    const ReorderDialog(),
    barrierDismissible: false,
  ).whenComplete(() {
    if (Get.isRegistered<ReorderController>()) {
      Get.delete<ReorderController>();
    }
  });
}

/// "Reorder all" and "Reorder selected (n)" for an Order Details header.
class ReorderButtons extends StatelessWidget {
  const ReorderButtons({
    super.key,
    required this.selectedCount,
    required this.onReorderAll,
    required this.onReorderSelected,
  });

  final int selectedCount;

  /// Null when the order has no line that can be reordered.
  final VoidCallback? onReorderAll;

  final VoidCallback onReorderSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        SecondaryButton(
          wait: false,
          iconData: Icons.replay,
          text: 'Reorder all',
          tooltip: onReorderAll == null
              ? 'No line of this order can be reordered yet'
              : 'Order every line again',
          onPressed:
              onReorderAll == null ? null : () async => onReorderAll!(),
        ),
        PrimaryButton(
          iconData: Icons.playlist_add_check,
          text: 'Reorder selected ($selectedCount)',
          onPressed:
              selectedCount == 0 ? null : () async => onReorderSelected(),
        ),
      ],
    );
  }
}

/// Reorder of a placed order's lines, on the active theme's backdrop
/// (photo, gradient, pattern): every column of the line is shown, only
/// Quantity and Remarks can be edited; a new PO number; the Ship-To
/// selected now.
class ReorderDialog extends StatelessWidget {
  const ReorderDialog({super.key});

  /// Widest the dialog gets, so it stays centred on a large screen.
  static const _maxWidth = 1560.0;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ReorderController>();

    final variant = ThemeVariants.current;

    final screen = MediaQuery.sizeOf(context);

    final isCompact = context.isCompact;

    return AdaptiveDialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: variant.accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: isCompact ? screen.width : math.min(screen.width - 80, _maxWidth),
        height: isCompact ? screen.height : screen.height * 0.88,
        child: ThemeBackdrop(
          variant: variant,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          child: Obx(
            () => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Heading(controller: controller),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _Panel(child: _OrderFields(controller: controller)),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _Panel(
                      padding: EdgeInsets.zero,
                      child: controller.rxIsPreparing.value
                          ? const Center(child: CircularProgressIndicator())
                          : _ReorderLinesTable(
                              controller: controller,
                              uomDescription: Get.find<OrderReviewController>()
                                  .getUomDescription,
                            ),
                    ),
                  ),
                ),
                _Footer(controller: controller),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A white card on the theme backdrop.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.all(4),
  });

  final Widget child;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(242),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(40),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.controller});

  final ReorderController controller;

  @override
  Widget build(BuildContext context) {
    final lineCount = controller.rxLines.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(46),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withAlpha(120)),
            ),
            child: const Icon(Icons.replay, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REORDER ${controller.type.label.toUpperCase()}',
                  style: TextStyle(
                    color: Colors.white.withAlpha(190),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Order ${controller.oldOrderNumber}'
                  '${controller.rxIsPreparing.value ? '' : ' · $lineCount line${lineCount == 1 ? '' : 's'}'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  controller.type.isProductionOrder
                      ? 'Only Quantity and Remarks can be changed.'
                      : 'Only Remarks can be changed.',
                  style: TextStyle(
                    color: Colors.white.withAlpha(210),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            color: Colors.white,
            icon: const Icon(Icons.close),
            onPressed: controller.rxIsSubmitting.value ? null : Get.back,
          ),
        ],
      ),
    );
  }
}

/// Ship-To, Merchandiser, PO Number and PO document of the new order.
class _OrderFields extends StatelessWidget {
  const _OrderFields({required this.controller});

  final ReorderController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: const ShipToBar(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: NewOrderTextField(
                  isEnabled: false,
                  labelText: 'Merchandiser',
                  rxString: controller.merchandiser.obs,
                ),
              ),
              // Labdip and Sampling orders have no PO.
              if (controller.type.isProductionOrder) ...[
              Expanded(
                child: NewOrderTextField(
                  isRequired: true,
                  isEnabled: !controller.rxIsSubmitting.value,
                  hasError: controller.poNumberHasError,
                  labelText: 'PO Number',
                  rxString: controller.rxPoNumber,
                  inputFormatters: [capitalFormatter],
                ),
              ),
              Expanded(
                flex: 2,
                child: NewOrderTextField(
                  isEnabled: false,
                  labelText: 'Upload PO Document',
                  hintText: 'no file chosen',
                  rxString: controller.rxPoFileName,
                  trailingWidget: controller.rxPoFileName.isEmpty
                      ? SecondaryButton(
                          wait: false,
                          text: 'Choose File',
                          onPressed: () async {
                            final result = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['pdf', 'xlsx'],
                              withData: true,
                              readSequential: true,
                            );

                            if (result != null) {
                              final file = result.files.single;

                              controller.rxPoFileName.value = file.name;

                              controller.rxPoFileBytes.value = file.bytes;
                            }
                          },
                        )
                      : SecondaryButton(
                          wait: false,
                          iconData: Icons.clear,
                          text: '',
                          onPressed: () async {
                            controller.rxPoFileName.value = '';

                            controller.rxPoFileBytes.value = null;
                          },
                        ),
                ),
              ),
              ] else
                const Spacer(flex: 3),
            ],
          ),
        ),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final ReorderController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'New ${controller.type.label} order to the Ship-To above.',
              style: TextStyle(
                color: Colors.white.withAlpha(220),
                fontSize: 12,
              ),
            ),
          ),
          SecondaryButton(
            wait: false,
            text: 'Cancel',
            onPressed:
                controller.rxIsSubmitting.value ? null : () async => Get.back(),
          ),
          const SizedBox(width: 8),
          PrimaryButton(
            wait: true,
            iconData: Icons.send,
            text: 'Submit',
            onPressed:
                controller.rxIsPreparing.value || controller.rxLines.isEmpty
                    ? null
                    : controller.submit,
          ),
        ],
      ),
    );
  }
}

/// One column of the lines table: a fixed width, or a share ([flex]) of the
/// room left, never below [minWidth].
class _Column {
  const _Column(this.label, {this.fixed, this.flex = 1, this.minWidth = 60});

  final String label;
  final double? fixed;
  final double flex;
  final double minWidth;
}

class _ReorderLinesTable extends StatelessWidget {
  const _ReorderLinesTable({
    required this.controller,
    required this.uomDescription,
  });

  final ReorderController controller;

  final String Function(String uom) uomDescription;

  List<_Column> get _columns => [
        const _Column('#', fixed: 40),
        const _Column('Article', flex: 1.1, minWidth: 80),
        _Column(
          controller.type == ReorderType.dtm ? 'Final Shade' : 'Shade',
          flex: 1.1,
          minWidth: 80,
        ),
        const _Column('UOM', flex: 1.8, minWidth: 130),
        const _Column('Color/Style No.', flex: 1.3, minWidth: 100),
        const _Column('Buyer', flex: 1.5, minWidth: 110),
        const _Column('Light Source 1', flex: 1, minWidth: 80),
        const _Column('Light Source 2', flex: 1, minWidth: 80),
        const _Column('Ticket', flex: 0.8, minWidth: 64),
        const _Column('Brand', flex: 1.3, minWidth: 100),
        const _Column('Tex', flex: 0.7, minWidth: 56),
        const _Column('Substrate', flex: 1.5, minWidth: 110),
        if (controller.type.isProductionOrder)
          const _Column('Unit Price', flex: 0.9, minWidth: 76),
        _Column(
          controller.type.isProductionOrder ? 'Quantity *' : 'Quantity',
          flex: 1,
          minWidth: 86,
        ),
        const _Column('Remarks', flex: 2.4, minWidth: 190),
        const _Column('', fixed: 44),
      ];

  /// Width of each column for a table [width] wide.
  static List<double> _widthsFor(List<_Column> columns, double width) {
    final fixed = columns.fold<double>(
      0,
      (sum, column) => sum + (column.fixed ?? 0),
    );

    final flexTotal = columns
        .where((column) => column.fixed == null)
        .fold<double>(0, (sum, column) => sum + column.flex);

    final perFlex = math.max(0.0, width - fixed) / flexTotal;

    return [
      for (final column in columns)
        column.fixed ?? math.max(column.minWidth, column.flex * perFlex),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final columns = _columns;

    // Every column fits the dialog; a narrow window scrolls sideways.
    final minWidth = columns.fold<double>(
      0,
      (sum, column) => sum + (column.fixed ?? column.minWidth),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = math.max(constraints.maxWidth - 16, minWidth);

        final widths = _widthsFor(columns, tableWidth);

        return Scrollbar(
          thumbVisibility: tableWidth > constraints.maxWidth - 16,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth + 16,
              child: Column(
                children: [
                  Container(
                    decoration: TableHeader.decoration,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    height: 46,
                    child: Row(
                      children: [
                        for (final (index, column) in columns.indexed)
                          SizedBox(
                            width: widths[index],
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Text(
                                column.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: controller.rxLines.length,
                      itemBuilder: (context, index) => _ReorderLineRow(
                        key: ObjectKey(controller.rxLines[index]),
                        index: index,
                        line: controller.rxLines[index],
                        controller: controller,
                        widths: widths,
                        uomDescription: uomDescription,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReorderLineRow extends StatelessWidget {
  const _ReorderLineRow({
    super.key,
    required this.index,
    required this.line,
    required this.controller,
    required this.widths,
    required this.uomDescription,
  });

  final int index;
  final ReorderLine line;
  final ReorderController controller;
  final List<double> widths;
  final String Function(String uom) uomDescription;

  Widget _cell(int column, Widget child) => SizedBox(
        width: widths[column],
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: child,
        ),
      );

  /// A read-only value, shown as a disabled box.
  Widget _locked(int column, String text) => _cell(
        column,
        _CellTextField(rxString: text.obs, isEnabled: false),
      );

  @override
  Widget build(BuildContext context) {
    return Obx(
      () {
        final isSubmitting = controller.rxIsSubmitting.value;

        final isProductionOrder = controller.type.isProductionOrder;

        // Labdip / Sampling have no Unit Price column.
        final remarksColumn = isProductionOrder ? 14 : 13;

        final unitPrice = line.rxPriceLoading.value
            ? '…'
            : line.rxUnitPrice.value?.toStringAsFixed(2) ?? '-';

        return Container(
          color: index.isEven
              ? Colors.white
              : VardhmanColors.dividerGrey.withAlpha(110),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              _cell(
                0,
                Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: VardhmanColors.darkGrey,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _locked(1, line.article),
              _locked(2, line.shade),
              _locked(3, '${line.uom} - ${uomDescription(line.uom)}'),
              // Kept as on the old line; blank stays blank.
              _locked(4, line.colorName),
              _locked(5, line.buyer),
              _locked(6, line.firstLightSource),
              _locked(7, line.secondLightSource),
              _locked(8, line.ticket),
              _locked(9, line.brand),
              _locked(10, line.tex),
              _locked(11, line.substrate),
              if (isProductionOrder) ...[
                _locked(12, unitPrice),
                _cell(
                  13,
                  _CellTextField(
                    rxString: line.rxQuantity,
                    hasError: controller.quantityHasError(line),
                    isEnabled: !isSubmitting,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(7),
                    ],
                  ),
                ),
              ] else
                // Labdip / Sampling: JDE takes one of each line.
                _locked(12, line.rxQuantity.value),
              _cell(
                remarksColumn,
                Row(
                  children: [
                    // A TC line keeps "TC Required" in front of the remark.
                    if (line.isTcLine)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          '${DirectDeliveryTc.tcRequiredRemark},',
                          style: TextStyle(
                            color: VardhmanColors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Expanded(
                      child: _CellTextField(
                        rxString: line.rxRemark,
                        isEnabled: !isSubmitting,
                        maxLength: line.isTcLine
                            ? remarkMaxLength -
                                '${DirectDeliveryTc.tcRequiredRemark}, '.length
                            : remarkMaxLength,
                      ),
                    ),
                  ],
                ),
              ),
              _cell(
                remarksColumn + 1,
                IconButton(
                  tooltip: controller.rxLines.length > 1
                      ? 'Remove line'
                      : 'At least one line is needed',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  color: VardhmanColors.red,
                  onPressed: controller.rxLines.length > 1 && !isSubmitting
                      ? () => controller.removeLine(line)
                      : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A text box for a table cell, kept in step with [rxString]: no label row,
/// theme border when it has the cursor, red border for [hasError], grey
/// fill when not [isEnabled].
class _CellTextField extends StatefulWidget {
  const _CellTextField({
    required this.rxString,
    this.isEnabled = true,
    this.hasError = false,
    this.maxLength,
    this.inputFormatters = const [],
  });

  final RxString rxString;
  final bool isEnabled;
  final bool hasError;
  final int? maxLength;
  final List<TextInputFormatter> inputFormatters;

  @override
  State<_CellTextField> createState() => _CellTextFieldState();
}

class _CellTextFieldState extends State<_CellTextField> {
  late final _textController = TextEditingController(
    text: widget.rxString.value,
  );

  @override
  void dispose() {
    _textController.dispose();

    super.dispose();
  }

  OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    // A value set in code (e.g. a read-only cell's text) is shown.
    if (_textController.text != widget.rxString.value) {
      _textController.text = widget.rxString.value;
    }

    final variant = ThemeVariants.current;

    final text = _textController.text;

    return Tooltip(
      // Read-only values can be longer than their column.
      message: widget.isEnabled || text.isEmpty ? '' : text,
      child: SizedBox(
        height: 36,
        child: TextField(
          controller: _textController,
          enabled: widget.isEnabled,
          inputFormatters: [
            ...widget.inputFormatters,
            if (widget.maxLength != null)
              LengthLimitingTextInputFormatter(widget.maxLength),
          ],
          onChanged: (value) => widget.rxString.value = value,
          style: TextStyle(
            color: widget.isEnabled
                ? VardhmanColors.darkGrey
                : VardhmanColors.darkGrey.withAlpha(200),
            fontSize: 13,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: widget.isEnabled
                ? Colors.white
                : VardhmanColors.dividerGrey.withAlpha(150),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            border: _border(VardhmanColors.darkGrey.withAlpha(90)),
            disabledBorder: _border(VardhmanColors.darkGrey.withAlpha(40)),
            enabledBorder: widget.hasError
                ? _border(variant.error, width: 1.5)
                : _border(variant.primary.withAlpha(140)),
            focusedBorder: _border(
              widget.hasError ? variant.error : variant.primary,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}
