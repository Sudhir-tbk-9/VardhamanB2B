import 'package:data_table_2/data_table_2.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/order_detail_cell.dart';
import 'package:vardhman_b2b/common/order_detail_column_label.dart';
import 'package:vardhman_b2b/common/order_status_panel.dart';
import 'package:vardhman_b2b/common/vardhman_loader.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/dtm/dtm_controller.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_controller.dart';
import 'package:vardhman_b2b/orders/reorder/reorder_dialog.dart';
import 'package:vardhman_b2b/common/table_header.dart';

class DtmOrderDetailsView extends StatelessWidget {
  const DtmOrderDetailsView({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final DtmController dtmController = Get.find<DtmController>();

    final CatalogController catalogController = Get.find<CatalogController>();

    final OrderReviewController orderReviewController =
        Get.find<OrderReviewController>();

    return Obx(
      () {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              HeaderView(
                elevation: 4,
                trailing: dtmController.rxSelectedOrderHeaderLine.value ==
                            null ||
                        dtmController.primaryOrderDetailLines.isEmpty
                    ? null
                    : ReorderButtons(
                        selectedCount:
                            dtmController.reorderSelectedLines.length,
                        // Only lines JDE has matched to a final shade.
                        onReorderAll: dtmController.reorderableLines.isEmpty
                            ? null
                            : () => openReorderDialog(
                                  type: ReorderType.dtm,
                                  header: dtmController
                                      .rxSelectedOrderHeaderLine.value!,
                                  lines: dtmController.reorderableLines,
                                  permanentShadeLineOf: (line) =>
                                      dtmController.getPermanentShadeLine(
                                          line.workOrderNumber),
                                ),
                        onReorderSelected: () => openReorderDialog(
                          type: ReorderType.dtm,
                          header:
                              dtmController.rxSelectedOrderHeaderLine.value!,
                          lines: dtmController.reorderSelectedLines,
                          permanentShadeLineOf: (line) => dtmController
                              .getPermanentShadeLine(line.workOrderNumber),
                        ),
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
              // (ORCH5542002) of the order clicked, as in Bulk.
              if (dtmController.rxSelectedOrderHeaderLine.value != null)
                OrderStatusPanel(
                  orderHeaderLine:
                      dtmController.rxSelectedOrderHeaderLine.value!,
                  lineStatusCounts: dtmController.lineStatusCounts,
                  selectedLineStatus: dtmController.lineStatusFilter,
                  onLineStatusSelected: (status) =>
                      dtmController.rxLineStatusFilter.value = status,
                ),
              const Divider(height: 1, thickness: 1),
              Flexible(
                child: LoadingOverlay(
                  isLoading: dtmController.isLoadingDetails,
                  child: dtmController.rxSelectedOrderHeaderLine.value == null
                      ? const Center(
                          child: Text('No Order Selected'),
                        )
                      : DataTable2(
                          empty: const Center(
                            child: Text('No lines from JDE for this order yet'),
                          ),
                          minWidth: 1600,
                          isHorizontalScrollBarVisible: true,
                          isVerticalScrollBarVisible: true,
                          columnSpacing: 0,
                          showBottomBorder: true,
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
                          // Tick matched lines to reorder them.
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
                            // Status, Quantity, Quantity Shipped, Unit Price,
                            // Total Price, Invoice: in Bulk's order.
                            DataColumn2(
                              label:
                                  OrderDetailColumnLabel(labelText: 'Status'),
                              size: ColumnSize.S,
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
                          rows: dtmController.visibleOrderDetailLines.indexed.map(
                            ((int, OrderDetailLine) entry) {
                              final (index, orderDetail) = entry;

                              final itemParts =
                                  orderDetail.item.split(RegExp('\\s+'));

                              final String article = itemParts[0];
                              final String uom = itemParts[1];
                              final String shade = itemParts[2];

                              final catalogItem = catalogController.orderItem(
                                article: article,
                                uom: uom,
                              );

                              // Final shade, status, shipments, prices and
                              // invoices from the order's ORCH5542002 lines.
                              final lineValues =
                                  dtmController.lineValuesOf(orderDetail);

                              final uomDesc =
                                  orderReviewController.getUomDescription(uom);

                              return DataRow(
                                selected: dtmController.rxReorderLineNumbers
                                    .contains(orderDetail.lineNumber),
                                // A line without a final shade yet cannot be
                                // reordered: its tick box stays disabled.
                                onSelectChanged:
                                    lineValues.finalShade.isEmpty
                                        ? null
                                        : (isSelected) =>
                                            dtmController.toggleReorderLine(
                                              orderDetail,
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
                                          orderDetail.lineNumber.toString(),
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
                                      cellText: lineValues.finalShade,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: lineValues.status,
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: orderDetail.quantityOrdered
                                          .toString(),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: lineValues.quantityShipped
                                          .toString(),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: lineValues.unitPrice
                                          .toStringAsFixed(2),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: lineValues.totalPrice
                                          .toStringAsFixed(2),
                                    ),
                                  ),
                                  // Every invoice of the line, as in Bulk.
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: lineValues.invoicedLines
                                          .map((invoicedLine) {
                                        return '${invoicedLine.invoiceNumber} ${invoicedLine.invoiceType}'
                                            '${invoicedLine.dateInvoiced == null ? '' : ' (${DateFormat('dd/MM/yyyy').format(invoicedLine.dateInvoiced!)})'}';
                                      }).join(', '),
                                    ),
                                  ),
                                  DataCell(
                                    OrderDetailCell(
                                      cellText: orderDetail.userComment,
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
