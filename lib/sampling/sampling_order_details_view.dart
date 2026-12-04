import 'package:data_table_2/data_table_2.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/api/sampling_feedback.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/order_detail_cell.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
import 'package:vardhman_b2b/common/order_status_panel.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/vardhman_loader.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/sampling/sampling_feedback_dialog.dart';
import 'package:vardhman_b2b/sampling/sampling_controller.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_dialog.dart';
import 'package:vardhman_b2b/common/table_header.dart';

class SamplingOrderDetailsView extends StatelessWidget {
  const SamplingOrderDetailsView({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final SamplingController samplingController =
        Get.find<SamplingController>();

    final CatalogController catalogController = Get.find<CatalogController>();

    final orderReviewController = Get.find<OrderReviewController>();

    return Obx(
      () {
        final hasDispatchedLine = samplingController.rxOrderDetailLines.any(
          (element) => element.invoiceNumber > 0,
        );

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              HeaderView(
                elevation: 4,
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (samplingController.rxOrderDetailFeedbackMap.isNotEmpty)
                      PrimaryButton(
                        text: 'Submit Feedback',
                        onPressed: () async {
                          var hasFeedbacks = await samplingController
                              .fetchSelectedOrderFeedbacks();

                          if (!hasFeedbacks) {
                            Get.dialog(SamplingFeedbackDialog());
                          } else {
                            toastification.show(
                              autoCloseDuration: Duration(seconds: 10),
                              primaryColor: VardhmanColors.red,
                              title: Text(
                                'Feedbacks already submitted.',
                              ),
                            );
                          }
                        },
                      ),
                    if (samplingController.rxSelectedOrderHeaderLine.value !=
                            null &&
                        samplingController.reorderableLines.isNotEmpty)
                      ReorderButtons(
                        selectedCount:
                            samplingController.reorderSelectedLines.length,
                        // The line's own shade, as ordered before.
                        onReorderAll: () => openReorderDialog(
                          type: ReorderType.sampling,
                          header: samplingController
                              .rxSelectedOrderHeaderLine.value!,
                          lines: samplingController.reorderableLines,
                        ),
                        onReorderSelected: () => openReorderDialog(
                          type: ReorderType.sampling,
                          header: samplingController
                              .rxSelectedOrderHeaderLine.value!,
                          lines: samplingController.reorderSelectedLines,
                        ),
                      ),
                  ],
                ),
                title: DefaultTextStyle(
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: VardhmanColors.darkGrey,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(8.0),
                    child: Text('Order Details'),
                  ),
                ),
              ),
              // Order summary (ORCH5542001) and line status chips
              // (ORCH5542002) of the order clicked, as in Bulk and DTM.
              if (samplingController.rxSelectedOrderHeaderLine.value != null)
                OrderStatusPanel(
                  orderHeaderLine:
                      samplingController.rxSelectedOrderHeaderLine.value!,
                  lineStatusCounts: samplingController.lineStatusCounts,
                  selectedLineStatus: samplingController.lineStatusFilter,
                  onLineStatusSelected: (status) =>
                      samplingController.rxLineStatusFilter.value = status,
                ),
              const Divider(height: 1, thickness: 1),
              Flexible(
                child: LoadingOverlay(
                  isLoading: samplingController.isLoadingDetails,
                  child: samplingController.rxSelectedOrderHeaderLine.value ==
                          null
                      ? const Center(
                          child: Text('No Order Selected'),
                        )
                      : DataTable2(
                          empty: const Center(
                            child: Text('No lines from JDE for this order yet'),
                          ),
                          minWidth: 1600,
                          columnSpacing: 0,
                          showBottomBorder: true,
                          isHorizontalScrollBarVisible: true,
                          isVerticalScrollBarVisible: true,
                          border: TableBorder.symmetric(
                            inside: BorderSide(
                                color: VardhmanColors.darkGrey, width: 0.2),
                            outside: BorderSide(
                                color: VardhmanColors.darkGrey, width: 0.2),
                          ),
                          headingCheckboxTheme: CheckboxThemeData(
                            // Only the 18 px box, no larger tap area, so it fits.
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            fillColor: WidgetStatePropertyAll(Colors.white),
                            checkColor:
                                WidgetStatePropertyAll(VardhmanColors.red),
                          ),
                          datarowCheckboxTheme: CheckboxThemeData(
                            // Only the 18 px box, no larger tap area, so it fits.
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            fillColor: WidgetStatePropertyAll(Colors.white),
                            checkColor:
                                WidgetStatePropertyAll(VardhmanColors.red),
                          ),
                          dataTextStyle: TextStyle(
                            color: VardhmanColors.darkGrey,
                            fontSize: 13,
                          ),
                          // The Reorder tick box column: DataTable2 sizes it from
                          // horizontalMargin (margin + box + margin / 2), so that sets the
                          // room on both sides and the box stays inside its column.
                          horizontalMargin: 16,
                          // Tick lines to reorder them.
                          showCheckboxColumn: true,
                          headingRowHeight: 60,
                          dataRowHeight: 60,
                          headingRowDecoration: TableHeader.decoration,
                          headingTextStyle: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          columns: [
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: '#'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Article'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'UOM'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'Shade'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Final Shade'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Quantity'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Quantity Shipped'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Unit Price'),
                              fixedWidth: 80,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Total Price'),
                              fixedWidth: 80,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Status'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Invoice'),
                              fixedWidth: 100,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Remark'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            if (hasDispatchedLine &&
                                samplingController.rxSelectedOrderHeaderLine
                                        .value?.orderReference !=
                                    null &&
                                samplingController.rxSelectedOrderHeaderLine
                                    .value!.orderReference
                                    .trim()
                                    .isNotEmpty)
                              DataColumn2(
                                label: OrderDetailColumnLabel(
                                    labelText: 'Feedback'),
                                size: ColumnSize.S,
                                headingRowAlignment: MainAxisAlignment.center,
                              ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Ticket'),
                              fixedWidth: 60,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'Brand'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'Tex'),
                              fixedWidth: 60,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Substrate'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.end,
                            ),
                          ],
                          // Filtered by the status chips; striped by
                          // position, so stripes still alternate.
                          rows: samplingController.visibleOrderDetailLines.indexed.map(
                            ((int, OrderDetailLine) entry) {
                              final (index, orderDetailLine) = entry;

                              final itemParts =
                                  orderDetailLine.item.split(RegExp('\\s+'));

                              final String article = itemParts[0];
                              final String uom = itemParts[1];
                              final String shade = itemParts[2];

                              final catalogItem = catalogController.orderItem(
                                article: article,
                                uom: uom,
                              );

                              var isDispatchedLine = false;

                              final feedback = samplingController
                                  .rxSamplingFeedbacks
                                  .firstWhereOrNull((samplingFeedback) =>
                                      samplingFeedback.orderNumber ==
                                          orderDetailLine.orderNumber &&
                                      samplingFeedback.lineNumber ==
                                          orderDetailLine.lineNumber);

                              final textColor = feedback == null
                                  ? VardhmanColors.darkGrey
                                  : feedback.isPositive
                                      ? VardhmanColors.green
                                      : VardhmanColors.red;

                              final uomDesc =
                                  orderReviewController.getUomDescription(uom);

                              final permanentShadeLine =
                                  samplingController.getPermanentShadeLine(
                                orderDetailLine.workOrderNumber,
                              );

                              var permanentShade = '';

                              var status = orderDetailLine.status;

                              var quantityShipped = 0;

                              double unitPrice = 0, extendedPrice = 0;

                              var invoicedLines = <OrderDetailLine>[];

                              if (permanentShadeLine != null) {
                                final permanentShadeParts = permanentShadeLine
                                    .item
                                    .split(RegExp('\\s+'));

                                if (permanentShadeParts.length == 3) {
                                  permanentShade = permanentShadeParts[2];
                                }

                                invoicedLines = samplingController
                                    .getInvoicedLines(permanentShadeLine.item);

                                quantityShipped = invoicedLines.fold(
                                  quantityShipped,
                                  (previousValue, orderDetailLine) =>
                                      previousValue +
                                      orderDetailLine.quantityShipped,
                                );

                                unitPrice =
                                    invoicedLines.firstOrNull?.unitPrice ??
                                        orderDetailLine.unitPrice;

                                extendedPrice = invoicedLines.fold(
                                  extendedPrice,
                                  (previousValue, orderDetailLine) =>
                                      previousValue +
                                      orderDetailLine.extendedPrice,
                                );

                                if (invoicedLines.isNotEmpty) {
                                  status = 'Dispatched';
                                  if (shade.startsWith('SWT')) {
                                    isDispatchedLine = true;
                                  }
                                }
                              } else {
                                unitPrice = orderDetailLine.unitPrice;
                              }

                              return DataRow(
                                selected: samplingController.rxReorderLineNumbers
                                    .contains(orderDetailLine.lineNumber),
                                onSelectChanged: (isSelected) => samplingController.toggleReorderLine(
                                      orderDetailLine,
                                      isSelected ?? false,
                                    ),
                                color: WidgetStatePropertyAll(
                                  index.isEven
                                      ? Colors.white
                                      : VardhmanColors.dividerGrey
                                          .withAlpha(128),
                                ),
                                cells: [
                                  DataCell(
                                    OrderDetailCell(
                                      cellText:
                                          orderDetailLine.lineNumber.toString(),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(cellText: article),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: "$uom - $uomDesc",
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(cellText: shade),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                        cellText: permanentShade == 'SWT'
                                            ? ''
                                            : permanentShade),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: orderDetailLine.quantityOrdered
                                          .toString(),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: quantityShipped.toString(),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: unitPrice.toStringAsFixed(2),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText:
                                          extendedPrice.toStringAsFixed(2),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(cellText: status),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: invoicedLines.firstOrNull !=
                                              null
                                          ? "${invoicedLines.first.invoiceNumber} ${invoicedLines.first.invoiceType}"
                                              "${invoicedLines.first.dateInvoiced == null ? '' : ' (${DateFormat('dd/MM/yyyy').format(invoicedLines.first.dateInvoiced!)})'}"
                                          : '',
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: orderDetailLine.userComment,
                                    ),
                                  ),
                                  if (hasDispatchedLine &&
                                      samplingController
                                              .rxSelectedOrderHeaderLine
                                              .value
                                              ?.orderReference !=
                                          null &&
                                      samplingController
                                          .rxSelectedOrderHeaderLine
                                          .value!
                                          .orderReference
                                          .trim()
                                          .isNotEmpty)
                                    DataCell(
                                      Align(
                                        alignment: Alignment.center,
                                        child: !isDispatchedLine
                                            ? SizedBox()
                                            : feedback != null
                                                ? OrderDetailCell(
                                                    cellText: feedback.reason,
                                                    textColor: textColor,
                                                  )
                                                : Checkbox(
                                                    fillColor:
                                                        WidgetStatePropertyAll(
                                                      Colors.white,
                                                    ),
                                                    checkColor:
                                                        VardhmanColors.red,
                                                    side: BorderSide(
                                                      color: VardhmanColors
                                                          .darkGrey,
                                                      width: 0.5,
                                                    ),
                                                    value: samplingController
                                                        .rxOrderDetailFeedbackMap
                                                        .keys
                                                        .contains(
                                                            orderDetailLine),
                                                    onChanged: (bool? value) {
                                                      if (value == true) {
                                                        samplingController
                                                                    .rxOrderDetailFeedbackMap[
                                                                orderDetailLine] =
                                                            SamplingFeedback(
                                                          orderNumber:
                                                              orderDetailLine
                                                                  .orderNumber,
                                                          lineNumber:
                                                              orderDetailLine
                                                                  .lineNumber,
                                                          reason: '',
                                                          isPositive: false,
                                                          shouldRematch: false,
                                                        );
                                                      } else {
                                                        samplingController
                                                            .rxOrderDetailFeedbackMap
                                                            .remove(
                                                                orderDetailLine);
                                                      }
                                                    },
                                                  ),
                                      ),
                                    ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: catalogItem?.ticket ?? '',
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: catalogItem?.brandDesc ?? '',
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: catalogItem?.tex ?? '',
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText:
                                          catalogItem?.substrateDesc ?? '',
                                    ),
                                  ),
                                ],
                              );
                            },
                          ).toList(),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
