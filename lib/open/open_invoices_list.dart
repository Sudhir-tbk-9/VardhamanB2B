import 'dart:developer';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/common/rupee_text.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';

class OpenInvoicesList extends StatelessWidget {
  /// Narrowest the table gets before scrolling sideways (MinWidthScroll):
  /// its columns are shares of the width.
  static const minWidth = 600.0;

  const OpenInvoicesList({
    super.key,
    required this.invoicesDetails,
    this.showHeader = true,
    this.canSelect = true,
    this.selectAllValue,
    this.onSelectAllChanged,
  });

  final bool showHeader, canSelect;

  final bool? selectAllValue;

  final void Function(bool?)? onSelectAllChanged;

  final List<InvoiceInfo> invoicesDetails;

  @override
  Widget build(BuildContext context) {
    final invoicesController = Get.find<InvoicesController>();

    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = constraints.maxWidth - 50;

        // Saved invoices on screen: shown, but not selectable until the
        // latest are loaded (amounts may have changed).
        final canTick = canSelect && !invoicesController.rxIsShowingSaved.value;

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
            DataColumn(
              label: SizedBox(
                width: 50,
                child: !showHeader || onSelectAllChanged == null
                    ? null
                    : Checkbox(
                        tristate: true,
                        value: selectAllValue,
                        onChanged: canTick ? onSelectAllChanged : null,
                        checkColor: VardhmanColors.darkGrey,
                        fillColor: WidgetStatePropertyAll(
                          Colors.white,
                        ),
                        side: WidgetStateBorderSide.resolveWith(
                          (states) => BorderSide(
                            color: VardhmanColors.darkGrey,
                            width: 1,
                          ),
                        ),
                      ),
              ),
            ),
            DataColumn(
              label: SizedBox(
                width: tableWidth * .2,
                child: const Text(
                  'Invoice No.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: SizedBox(
                width: tableWidth * .2,
                child: const Text(
                  'PO No.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .15,
                child: const Text(
                  'Created',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                padding: const EdgeInsets.only(right: 4),
                width: tableWidth * .15,
                child: const Text(
                  'Due Date',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            DataColumn(
              label: Container(
                width: tableWidth * .3,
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
              final isSelected = canSelect &&
                  invoicesController.rxSelectedInvoiceInfos
                      .contains(invoiceInfo);

              // A tap on the row or on its checkbox.
              void onSelected(bool? value) {
                if (invoiceInfo.docType == 'RU') {
                  toastification.show(
                    autoCloseDuration: Duration(seconds: 3),
                    primaryColor: VardhmanColors.red,
                    title: Text(
                      'Unapplied reciept cannot be selected for payments',
                    ),
                  );
                } else if (value ?? false) {
                  invoicesController.addInvoiceToSelected(invoiceInfo);
                } else {
                  invoicesController.removeInvoiceFromSelected(invoiceInfo);
                }
              }

              return DataRow(
                color: WidgetStatePropertyAll(
                  isSelected ? VardhmanColors.lightBlue : Colors.white,
                ),
                onSelectChanged: canTick ? onSelected : null,
                selected: isSelected,
                cells: [
                  DataCell(
                    SizedBox(
                      width: 50,
                      // Shown on every selectable row, ticked when selected,
                      // as the header's select-all checkbox.
                      child: !canSelect
                          ? null
                          : Center(
                              child: Checkbox(
                                value: isSelected,
                                onChanged: canTick ? onSelected : null,
                                checkColor: VardhmanColors.darkGrey,
                                fillColor: const WidgetStatePropertyAll(
                                  Colors.white,
                                ),
                                side: WidgetStateBorderSide.resolveWith(
                                  (states) => BorderSide(
                                    color: VardhmanColors.darkGrey,
                                    width: 1,
                                  ),
                                ),
                              ),
                            ),
                      /*child: SecondaryButton(
                        text: '',
                        iconData: FontAwesomeIcons.filePdf.data,
                        onPressed: () async {
                          if (kIsWeb) {
                            final fileBytes = await Api.downloadInvoiceWeb(
                              invoiceNumber: invoiceInfo.invoiceNumber,
                              invoiceType: invoiceInfo.docType,
                            );

                            if (fileBytes != null) {
                              FileSaver.instance.saveFile(
                                name:
                                    '${invoiceInfo.invoiceNumber}_${invoiceInfo.docType}.pdf',
                                bytes: Uint8List.fromList(fileBytes),
                              );
                            } else {
                              toastification.show(
                                autoCloseDuration: Duration(seconds: 3),
                                primaryColor: VardhmanColors.red,
                                title: Text(
                                  'Invoice not found',
                                ),
                              );
                            }
                          } else {
                            final file = await Api.downloadInvoice(
                              invoiceNumber: invoiceInfo.invoiceNumber,
                              invoiceType: invoiceInfo.docType,
                            );

                            if (file != null) {
                              log('Invoice downloaded: $file');
                            } else {
                              toastification.show(
                                autoCloseDuration: Duration(seconds: 3),
                                primaryColor: VardhmanColors.red,
                                title: Text(
                                  'Invoice not found',
                                ),
                              );
                            }
                          }
                        },
                      ),*/
                    ),
                  ),
                  DataCell(
                    SizedBox(
                      width: tableWidth * .2,
                      child: Text(
                        "${invoiceInfo.invoiceNumber} ${invoiceInfo.docType}",
                        textAlign: TextAlign.center,
                        softWrap: false,
                      ),
                    ),
                  ),
                  DataCell(
                    SizedBox(
                      width: tableWidth * .2,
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
                      padding: const EdgeInsets.only(right: 4),
                      width: tableWidth * .15,
                      // color: Colors.deepOrange,
                      child: Text(
                        DateFormat('d MMM yy').format(invoiceInfo.date),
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
                      width: tableWidth * .15,
                      child: invoiceInfo.status == InvoiceStatus.creditNote
                          ? null
                          : Text(
                              DateFormat('d MMM yy')
                                  .format(invoiceInfo.discountDueDate),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color:
                                    invoiceInfo.status == InvoiceStatus.overdue
                                        ? VardhmanColors.red
                                        : VardhmanColors.darkGrey,
                              ),
                            ),
                    ),
                  ),
                  DataCell(
                    Container(
                      width: tableWidth * .3,
                      padding: const EdgeInsets.only(right: 4),
                      child: Align(
                        alignment: Alignment.center,
                        child: RupeeText(
                          iconSize: 0,
                          fontSize: 13,
                          amount: invoiceInfo.openAmount,
                          discountAmount:
                              invoiceInfo.status == InvoiceStatus.discounted
                                  ? invoiceInfo.discountAmount
                                  : 0,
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
