import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/common/label_row.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/open/open_invoices_list.dart';
import 'package:vardhman_b2b/common/min_width_scroll.dart';
import 'package:vardhman_b2b/common/paged_scroll.dart';

class DueInvoicesView extends StatelessWidget {
  const DueInvoicesView({super.key});

  @override
  Widget build(BuildContext context) {
    final invoicesController = Get.find<InvoicesController>();

    final notDueInvoices = invoicesController.notDueInvoices;

    final discountedInvoices = invoicesController.discountedInvoices;

    final heldInvoices = invoicesController.heldInvoices;

    final selectedDueInvoices = invoicesController.dueInvoices
        .where((invoiceInfo) =>
            invoicesController.rxSelectedInvoiceInfos.contains(invoiceInfo))
        .toList();

    // Header and rows scroll sideways together on a narrow window.
    return MinWidthScroll(
      minWidth: OpenInvoicesList.minWidth,
      child: Column(
        children: [
          OpenInvoicesList(
            invoicesDetails: [],
            selectAllValue: selectedDueInvoices.isEmpty
                ? false
                : selectedDueInvoices.length ==
                        invoicesController.dueInvoices.length
                    ? true
                    : null,
            onSelectAllChanged: (triStateBool) {
              if (selectedDueInvoices.length ==
                  invoicesController.dueInvoices.length) {
                invoicesController.rxSelectedInvoiceInfos.removeWhere(
                  (invoice) =>
                      invoice.status == InvoiceStatus.notDue ||
                      invoice.status == InvoiceStatus.discounted ||
                      invoice.status == InvoiceStatus.onHold,
                );
              } else {
                for (var invoiceInfo in invoicesController.dueInvoices) {
                  if (!invoicesController.rxSelectedInvoiceInfos
                      .contains(invoiceInfo)) {
                    invoicesController.rxSelectedInvoiceInfos.add(invoiceInfo);
                  }
                }
              }
            },
          ),
          Expanded(
            // Rows are built a window at a time as they scroll into view:
            // not due first, then discounted, then held, each section shown
            // once its first row is reached.
            child: PagedScroll(
              itemCount: notDueInvoices.length +
                  discountedInvoices.length +
                  heldInvoices.length,
              builder: (context, shownCount) {
                final shownNotDue = notDueInvoices.take(shownCount).toList();

                final shownDiscounted = discountedInvoices
                    .take(shownCount - shownNotDue.length)
                    .toList();

                final shownHeld = heldInvoices
                    .take(
                      shownCount - shownNotDue.length - shownDiscounted.length,
                    )
                    .toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (shownNotDue.isNotEmpty)
                      OpenInvoicesList(
                        showHeader: false,
                        invoicesDetails: shownNotDue,
                      ),
                    if (shownDiscounted.isNotEmpty) ...[
                      LabelRow(
                        title: 'Discounted Invoices',
                        trailing:
                            '₹${invoicesController.totalDiscountedAmount.toStringAsFixed(2)}',
                        color: getInvoiceStatusColor(
                          InvoiceStatus.discounted,
                        ),
                      ),
                      OpenInvoicesList(
                        showHeader: false,
                        invoicesDetails: shownDiscounted,
                      ),
                    ],
                    if (shownHeld.isNotEmpty) ...[
                      LabelRow(
                        title: 'Other Invoices',
                        trailing:
                            '₹${invoicesController.totalHeldAmount.toStringAsFixed(2)}',
                        color: getInvoiceStatusColor(
                          InvoiceStatus.onHold,
                        ),
                      ),
                      OpenInvoicesList(
                        showHeader: false,
                        invoicesDetails: shownHeld,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
