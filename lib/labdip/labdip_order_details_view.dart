import 'package:data_table_2/data_table_2.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/labdip_feedback.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/order_detail_cell.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
import 'package:vardhman_b2b/common/order_status_panel.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/vardhman_loader.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/labdip/feedback_dialog.dart';
import 'package:vardhman_b2b/labdip/labdip_controller.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_dialog.dart';
import 'package:vardhman_b2b/common/table_header.dart';

class LabdipOrderDetailsView extends StatelessWidget {
  const LabdipOrderDetailsView({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final LabdipController labdipController = Get.find<LabdipController>();

    final CatalogController catalogController = Get.find<CatalogController>();

    final orderReviewController = Get.find<OrderReviewController>();

    return Obx(
      () {
        final hasDispatchedLine = labdipController.rxOrderDetailLines.any(
          (element) => element.status == 'Dispatched By Plant',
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
                    if (labdipController.rxOrderDetailFeedbackMap.isNotEmpty)
                      PrimaryButton(
                        text: 'Submit Feedback',
                        onPressed: () async {
                          Get.dialog(FeedbackDialog());
                        },
                      ),
                    if (labdipController.rxSelectedOrderHeaderLine.value !=
                            null &&
                        labdipController.reorderableLines.isNotEmpty)
                      ReorderButtons(
                        selectedCount:
                            labdipController.reorderSelectedLines.length,
                        onReorderAll: () => openReorderDialog(
                          type: ReorderType.labdip,
                          header:
                              labdipController.rxSelectedOrderHeaderLine.value!,
                          lines: labdipController.reorderableLines,
                        ),
                        onReorderSelected: () => openReorderDialog(
                          type: ReorderType.labdip,
                          header:
                              labdipController.rxSelectedOrderHeaderLine.value!,
                          lines: labdipController.reorderSelectedLines,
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
              if (labdipController.rxSelectedOrderHeaderLine.value != null)
                OrderStatusPanel(
                  orderHeaderLine:
                      labdipController.rxSelectedOrderHeaderLine.value!,
                  lineStatusCounts: labdipController.lineStatusCounts,
                  selectedLineStatus: labdipController.lineStatusFilter,
                  onLineStatusSelected: (status) =>
                      labdipController.rxLineStatusFilter.value = status,
                ),
              const Divider(height: 1, thickness: 1),
              Flexible(
                child: LoadingOverlay(
                  isLoading: labdipController.isLoadingDetails,
                  child: labdipController.rxSelectedOrderHeaderLine.value ==
                          null
                      ? const Center(
                          child: Text('No Order Selected'),
                        )
                      : DataTable2(
                          empty: const Center(
                            child: Text('No lines from JDE for this order yet'),
                          ),
                          minWidth: 1200,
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
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Article'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'UOM'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'Shade'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Final Shade'),
                              fixedWidth: 70,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Status'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Remark'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            if (hasDispatchedLine &&
                                labdipController.rxSelectedOrderHeaderLine.value
                                        ?.orderReference !=
                                    null &&
                                labdipController.rxSelectedOrderHeaderLine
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
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'Brand'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(labelText: 'Tex'),
                              fixedWidth: 60,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                            DataColumn2(
                              label: OrderDetailColumnLabel(
                                  labelText: 'Substrate'),
                              size: ColumnSize.S,
                              headingRowAlignment: MainAxisAlignment.center,
                            ),
                          ],
                          // Filtered by the status chips; striped by
                          // position, so stripes still alternate.
                          rows: labdipController.visibleOrderDetailLines.indexed
                              .map(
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

                              final labdipTableRows =
                                  labdipController.getLabdipTableRows(
                                      orderDetailLine.workOrderNumber);

                              final isDispatchedLine = orderDetailLine.status ==
                                  'Dispatched By Plant';

                              final feedback = labdipController
                                  .rxLabdipFeedbacks
                                  .firstWhereOrNull((labdipFeedback) =>
                                      labdipFeedback.orderNumber ==
                                          orderDetailLine.orderNumber &&
                                      labdipFeedback.lineNumber ==
                                          orderDetailLine.lineNumber);

                              final textColor = feedback == null
                                  ? VardhmanColors.darkGrey
                                  : feedback.isPositive
                                      ? VardhmanColors.green
                                      : VardhmanColors.red;

                              final uomDesc =
                                  orderReviewController.getUomDescription(uom);

                              return DataRow(
                                selected: labdipController.rxReorderLineNumbers
                                    .contains(orderDetailLine.lineNumber),
                                onSelectChanged: (isSelected) => labdipController.toggleReorderLine(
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
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: article,
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: "$uom - $uomDesc",
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: shade,
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText:
                                          labdipTableRows.map((labdipTableRow) {
                                        return '${labdipTableRow.permanentShade} ${labdipTableRow.reference}';
                                      }).join(', '),
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: orderDetailLine.status,
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: orderDetailLine.userComment,
                                      textColor: textColor,
                                    ),
                                  ),
                                  if (hasDispatchedLine &&
                                      labdipController.rxSelectedOrderHeaderLine
                                              .value?.orderReference !=
                                          null &&
                                      labdipController.rxSelectedOrderHeaderLine
                                          .value!.orderReference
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
                                                    value: labdipController
                                                        .rxOrderDetailFeedbackMap
                                                        .keys
                                                        .contains(
                                                            orderDetailLine),
                                                    onChanged: (bool? value) {
                                                      if (value == true) {
                                                        labdipController
                                                                    .rxOrderDetailFeedbackMap[
                                                                orderDetailLine] =
                                                            LabdipFeedback(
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
                                                        labdipController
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
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: catalogItem?.brandDesc ?? '',
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: catalogItem?.tex ?? '',
                                      textColor: textColor,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText:
                                          catalogItem?.substrateDesc ?? '',
                                      textColor: textColor,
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
