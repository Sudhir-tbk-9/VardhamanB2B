import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/rupee_text.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/open/invoice_review_dialog.dart';
import 'package:vardhman_b2b/open/open_invoices_list.dart';
import 'package:vardhman_b2b/open/overdue_prompt_dialog.dart';
import 'package:vardhman_b2b/open/payment_knock_off_view.dart';
// Payment log button hidden (see leading below).
// import 'package:vardhman_b2b/open/payment_log_dialog.dart';
import 'package:vardhman_b2b/common/min_width_scroll.dart';

class InvoiceReviewView extends StatelessWidget {
  const InvoiceReviewView({super.key});

  @override
  Widget build(BuildContext context) {
    final invoicesController = Get.find<InvoicesController>();

    return Obx(
      () => Scaffold(
        backgroundColor: VardhmanColors.dividerGrey,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.start,
            children: <Widget>[
              HeaderView(
                // Payment log button hidden for now (nothing shown until an
                // invoice is picked); PaymentLogDialog is kept.
                leading: invoicesController.rxSelectedInvoiceInfos.isEmpty
                    ? null
                    // ? SecondaryButton(
                    //     iconData: Icons.receipt_long_outlined,
                    //     text: 'Payment log',
                    //     onPressed: () async {
                    //       Get.dialog(const PaymentLogDialog());
                    //     },
                    //   )
                    : SecondaryButton(
                        iconData: Icons.close,
                        text: 'Clear',
                        onPressed: () async {
                          invoicesController.rxSelectedInvoiceInfos.clear();
                        },
                        wait: false,
                      ),
                title: RupeeText(
                  label: 'Total',
                  amount: invoicesController.selectedTotalAmount,
                  discountAmount: invoicesController.selectedDiscountedAmount ==
                          invoicesController.selectedTotalAmount
                      ? 0
                      : invoicesController.selectedDiscountedAmount,
                ),
                trailing: PrimaryButton(
                  text: 'Pay',
                  // Not on saved invoices: their amounts may be out of date.
                  onPressed: invoicesController.rxIsShowingSaved.value ||
                          invoicesController.rxSelectedInvoiceInfos.isEmpty ||
                          invoicesController.selectedDiscountedAmount.isNegative
                      ? null
                      : () async {
                          final hasSelectedAllNotDue =
                              invoicesController.notDueInvoices.every(
                            (invoiceInfo) => invoicesController
                                .rxSelectedInvoiceInfos
                                .contains(invoiceInfo),
                          );

                          final hasSelectedAllOverdue =
                              invoicesController.overdueInvoices.every(
                            (invoiceInfo) => invoicesController
                                .rxSelectedInvoiceInfos
                                .contains(invoiceInfo),
                          );

                          // Due invoices with overdue ones left out: paying
                          // the overdue first is recommended, no longer
                          // required. The user picks.
                          if (!hasSelectedAllOverdue &&
                              invoicesController.rxSelectedInvoiceInfos.any(
                                  (invoiceInfo) =>
                                      invoiceInfo.status ==
                                          InvoiceStatus.notDue ||
                                      invoiceInfo.status ==
                                          InvoiceStatus.discounted)) {
                            final leftOut = invoicesController.overdueInvoices
                                .where(
                                  (invoiceInfo) => !invoicesController
                                      .rxSelectedInvoiceInfos
                                      .contains(invoiceInfo),
                                )
                                .toList();

                            final choice = await Get.dialog<OverdueChoice>(
                              OverduePromptDialog(
                                overdueCount: leftOut.length,
                                overdueAmount: leftOut.fold<double>(
                                  0,
                                  (sum, invoiceInfo) =>
                                      sum + invoiceInfo.openAmount,
                                ),
                              ),
                            );

                            if (choice == OverdueChoice.clearOverdue) {
                              invoicesController.showOverdueTab();
                            }

                            if (choice != OverdueChoice.payDueOnly) {
                              return;
                            }
                          }

                          if (!hasSelectedAllNotDue &&
                              invoicesController.rxSelectedInvoiceInfos.any(
                                (invoiceInfo) =>
                                    invoiceInfo.status ==
                                    InvoiceStatus.discounted,
                              )) {
                            toastification.show(
                              autoCloseDuration: Duration(seconds: 3),
                              primaryColor: VardhmanColors.red,
                              title: Text(
                                'Please select all not due invoices to proceed.',
                              ),
                            );

                            return;
                          }

                          Get.dialog(
                            const InvoiceReviewDialog(),
                          );
                        },
                ),
              ),
              const SelectByPoField(),
              Expanded(
                child: invoicesController.rxSelectedInvoiceInfos.isEmpty
                    ? const PaymentKnockOffView()
                    : MinWidthScroll(
                        minWidth: OpenInvoicesList.minWidth,
                        child: Column(
                          children: [
                            const OpenInvoicesList(
                              invoicesDetails: [],
                            ),
                            Expanded(
                              child: SingleChildScrollView(
                                child: OpenInvoicesList(
                                  showHeader: false,
                                  canSelect: false,
                                  invoicesDetails:
                                      invoicesController.rxSelectedInvoiceInfos,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
