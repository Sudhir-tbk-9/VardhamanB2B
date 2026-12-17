import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/common/rupee_text.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/invoices/invoice_pdf_button.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';

class PaidInvoicesList extends StatelessWidget {
  /// Narrowest the table gets before scrolling sideways (MinWidthScroll):
  /// its columns are shares of the width.
  static const minWidth = 720.0;

  const PaidInvoicesList({
    super.key,
    required this.invoicesDetails,
    this.showHeader = true,
  });

  final bool showHeader;

  final List<InvoiceInfo> invoicesDetails;

  @override
  Widget build(BuildContext context) {
    final InvoicesController invoicesController = Get.find();

    return LayoutBuilder(
      builder: (context, constraints) {
        // The PDF column is fixed; the rest share what is left.
        final tableWidth =
            constraints.maxWidth - InvoicePdfButton.columnWidth;

        return DataTable(
          showCheckboxColumn: false,
          headingRowHeight: showHeader ? 40 : 0,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 40,
          columnSpacing: 0,
          horizontalMargin: 0,
          dataTextStyle: TextStyle(
            fontSize: 13,
            color: VardhmanColors.darkGrey,
          ),
          border: TableBorder.all(
            color: VardhmanColors.dividerGrey,
            width: 0.5,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
          ),
          columns: [
            const DataColumn(
              label: SizedBox(
                width: InvoicePdfButton.columnWidth,
                child: Text('PDF', textAlign: TextAlign.center),
              ),
            ),
            DataColumn(
              label: SizedBox(
                width: tableWidth * .14,
                child: const Text(
                  'Invoice No.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .14,
                child: const Text(
                  'Invoice Date',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .14,
                child: const Text(
                  'Receipt No.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .14,
                child: const Text(
                  'Receipt Date',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .14,
                child: const Text(
                  'Sales Order No.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .14,
                child: const Text(
                  'PO No.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                width: tableWidth * .14,
                padding: const EdgeInsets.only(right: 4),
                child: const Text(
                  'Amount',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
          rows: invoicesDetails.map(
            (invoiceInfo) {
              return DataRow(
                color: const WidgetStatePropertyAll(Colors.white),
                cells: [
                  DataCell(
                    SizedBox(
                      width: InvoicePdfButton.columnWidth,
                      child: Center(
                        child: InvoicePdfButton(invoiceInfo: invoiceInfo),
                      ),
                    ),
                  ),
                  DataCell(
                    SizedBox(
                      width: tableWidth * .14,
                      child: Text(
                        "${invoiceInfo.invoiceNumber} ${invoiceInfo.docType}",
                        textAlign: TextAlign.center,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.only(right: 4),
                      width: tableWidth * .14,
                      // color: Colors.deepOrange,
                      child: Text(
                        DateFormat('d MMM yyyy').format(invoiceInfo.date),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: VardhmanColors.darkGrey,
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.only(right: 4),
                      width: tableWidth * .14,
                      // color: Colors.amber,
                      child: Text(
                        invoiceInfo.receiptNumber,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.only(right: 4),
                      width: tableWidth * .14,
                      // color: Colors.deepOrange,
                      child: Text(
                        DateFormat('d MMM yyyy')
                            .format(invoiceInfo.receiptDate),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: VardhmanColors.darkGrey,
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      width: tableWidth * .14,
                      padding: const EdgeInsets.only(right: 4),
                      child: Align(
                        alignment: Alignment.center,
                        child: Text(
                          '${invoiceInfo.salesOrderNumber} ${invoiceInfo.salesOrderType}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      width: tableWidth * .14,
                      padding: const EdgeInsets.only(right: 4),
                      child: Obx(
                        () => Text(
                          invoicesController.poNumberOf(invoiceInfo),
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      width: tableWidth * .14,
                      padding: const EdgeInsets.only(right: 4),
                      child: Align(
                        alignment: Alignment.center,
                        child: RupeeText(
                          iconSize: 0,
                          fontSize: 13,
                          amount: invoiceInfo.grossAmount,
                          discountAmount: 0,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ).toList(),
        );
      },
    );
  }
}
