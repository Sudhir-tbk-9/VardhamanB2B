import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/open/open_invoices_list.dart';
import 'package:vardhman_b2b/common/min_width_scroll.dart';
import 'package:vardhman_b2b/common/paged_scroll.dart';

class OverdueInvoicesView extends StatelessWidget {
  const OverdueInvoicesView({super.key});

  @override
  Widget build(BuildContext context) {
    final invoicesController = Get.find<InvoicesController>();

    final overdueInvoices = invoicesController.overdueInvoices;

    final selectedOverdueInvoices = invoicesController.rxSelectedInvoiceInfos
        .where((invoice) => invoice.status == InvoiceStatus.overdue)
        .toList();

    // Header and rows scroll sideways together on a narrow window.
    return MinWidthScroll(
      minWidth: OpenInvoicesList.minWidth,
      child: Column(
        children: [
          OpenInvoicesList(
            invoicesDetails: [],
            selectAllValue: selectedOverdueInvoices.isEmpty
                ? false
                : selectedOverdueInvoices.length ==
                        invoicesController.overdueInvoices.length
                    ? true
                    : null,
            onSelectAllChanged: (triStateBool) {
              if (selectedOverdueInvoices.length ==
                  invoicesController.overdueInvoices.length) {
                invoicesController.rxSelectedInvoiceInfos.removeWhere(
                  (invoice) => invoice.status == InvoiceStatus.overdue,
                );
              } else {
                for (var invoiceInfo in invoicesController.overdueInvoices) {
                  if (!invoicesController.rxSelectedInvoiceInfos
                      .contains(invoiceInfo)) {
                    invoicesController.rxSelectedInvoiceInfos.add(invoiceInfo);
                  }
                }
              }
            },
          ),
          Expanded(
            // Rows are built a window at a time as they scroll into view.
            child: PagedScroll(
              itemCount: overdueInvoices.length,
              builder: (context, shownCount) => OpenInvoicesList(
                showHeader: false,
                invoicesDetails: overdueInvoices.take(shownCount).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
