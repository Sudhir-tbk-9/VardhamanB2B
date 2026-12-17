import 'package:date_field/date_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/header_view.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/rupee_text.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/invoices/saved_invoices_banner.dart';
import 'package:vardhman_b2b/open/advance_payment_dialog.dart';
import 'package:vardhman_b2b/open/due_invoices_view.dart';
import 'package:vardhman_b2b/open/overdue_invoices_view.dart';
import 'package:vardhman_b2b/open/processing_invoices_view.dart';
import 'package:vardhman_b2b/paid/paid_invoices_view.dart';
import 'package:vardhman_b2b/common/adaptive_row.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';

class OpenInvoicesView extends StatelessWidget {
  const OpenInvoicesView({super.key});

  @override
  Widget build(BuildContext context) {
    final invoicesController = Get.find<InvoicesController>();

    return Scaffold(
      backgroundColor: VardhmanColors.dividerGrey,
      body: DefaultTextStyle(
        style: const TextStyle(
          color: Colors.white,
        ),
        child: Obx(
          () => Column(
            children: <Widget>[
              HeaderView(
                leading: SecondaryButton(
                  iconData: Icons.refresh,
                  tooltip: 'Refresh invoices',
                  text: '',
                  onPressed: invoicesController.refreshInvoices,
                ),
                // Wrap, not Row: on a narrow window the two totals move to
                // separate lines instead of overflowing.
                title: invoicesController.isPaidTab
                    ? const Text(
                        'Paid Invoices',
                        textAlign: TextAlign.center,
                      )
                    : Wrap(
                        alignment: WrapAlignment.spaceAround,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 16,
                        runSpacing: 4,
                        children: <Widget>[
                          RupeeText(
                            label: 'Net Overdue',
                            amount: invoicesController.totalOverdueAmount / 100000,
                            suffixLabel: ' Lac',
                          ),
                          RupeeText(
                            label: 'Total Due',
                            amount: invoicesController.totalOpenAmount / 100000,
                            suffixLabel: ' Lac',
                          ),
                        ],
                      ),
                trailing: invoicesController.isPaidTab
                    ? Text(
                        '${invoicesController.paidInvoices.length} invoice${invoicesController.paidInvoices.length > 1 ? 's' : ''} found',
                        textAlign: TextAlign.center,
                      )
                    : Text(
                        '${invoicesController.rxSelectedInvoiceInfos.length} inv${invoicesController.rxSelectedInvoiceInfos.length > 1 ? 's' : ''} selected',
                        textAlign: TextAlign.center,
                      ),
              ),
              if (invoicesController.rxIsShowingSaved.value)
                const SavedInvoicesBanner(),
              // Always shown: Paid is reachable with no open invoices too.
              Material(
                elevation: 4,
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  // Segmented: every tab is its own outlined box, the
                  // selected one filled with the theme's gradient.
                  child: TabBar(
                    controller: invoicesController.tabController,
                    // Scrollable on a phone, so 'Payment Processing' keeps
                    // its full label.
                    isScrollable: context.isCompact,
                    tabAlignment: context.isCompact ? TabAlignment.start : null,
                    indicatorSize: TabBarIndicatorSize.label,
                    indicator: BoxDecoration(
                      gradient: ThemeVariants.current.primaryFill(),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    dividerColor: Colors.transparent,
                    labelColor: Colors.white,
                    unselectedLabelColor: VardhmanColors.darkGrey,
                    labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    splashBorderRadius: BorderRadius.circular(8),
                    tabs: const [
                      _SegmentTab('Overdue'),
                      _SegmentTab('Due'),
                      _SegmentTab('Payment Processing'),
                      _SegmentTab('Paid'),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      horizontal: BorderSide(
                        color: VardhmanColors.dividerGrey,
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: TabBarView(
                    controller: invoicesController.tabController,
                    children: [
                      // No open invoices: the first three tabs offer an
                      // advance payment.
                      if (invoicesController.openInvoices.isEmpty)
                        for (var i = 0; i < 3; i++) const _NoOpenInvoices()
                      else ...[
                        invoicesController.overdueInvoices.isNotEmpty
                            ? OverdueInvoicesView()
                            : Center(
                                child: Text(
                                  'No overdue invoices',
                                  style: TextStyle(
                                    color: VardhmanColors.darkGrey,
                                  ),
                                ),
                              ),
                        invoicesController.dueInvoices.isNotEmpty
                            ? DueInvoicesView()
                            : Center(
                                child: Text(
                                  'No due invoices',
                                  style: TextStyle(
                                    color: VardhmanColors.darkGrey,
                                  ),
                                ),
                              ),
                        invoicesController.processingInvoices.isNotEmpty
                            ? ProcessingInvoicesView()
                            : Center(
                                child: Text(
                                  'No invoices in processing',
                                  style: TextStyle(
                                    color: VardhmanColors.darkGrey,
                                  ),
                                ),
                              ),
                      ],
                      const PaidInvoicesBody(),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.only(
                  top: 16,
                  right: 8,
                  left: 8,
                  bottom: 8,
                ),
                decoration: const BoxDecoration(
                  color: Colors.white,
                ),
                // Filters wrap onto more lines on a narrow pane instead of
                // squeezing each field.
                child: AdaptiveRow(
                  narrowLayout: NarrowLayout.wrap,
                  breakpoint: 560,
                  children: <Widget>[
                    Flexible(
                      child: TextField(
                        controller: invoicesController
                            .invoiceNumberTextEditingController,
                        onChanged: (String invoiceNumber) {
                          invoicesController.rxInvoiceNumberInput.value =
                              invoiceNumber;
                        },
                        keyboardType: TextInputType.text,
                        decoration: InputDecoration(
                          isDense: true,
                          label: Text('Invoice No.'),
                          labelStyle: TextStyle(
                            color: VardhmanColors.darkGrey,
                            fontSize: 14,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(
                      width: 8,
                    ),
                    Flexible(
                      child: TextField(
                        controller:
                            invoicesController.poNumberTextEditingController,
                        onChanged: (String poNumber) {
                          invoicesController.rxPoNumberInput.value = poNumber;
                        },
                        keyboardType: TextInputType.text,
                        decoration: InputDecoration(
                          isDense: true,
                          label: Text('PO No.'),
                          labelStyle: TextStyle(
                            color: VardhmanColors.darkGrey,
                            fontSize: 14,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(
                      width: 8,
                    ),
                    Flexible(
                      child: DateTimeField(
                        mode: DateTimeFieldPickerMode.date,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Invoices From',
                          border: const OutlineInputBorder(),
                          suffixIcon: Container(),
                          prefixText: DateFormat('d MMM yyyy').format(
                            invoicesController.rxInvoiceFromDate.value,
                          ),
                          prefixStyle: TextStyle(
                            color: invoicesController.rxInvoiceFromDate.value
                                    .isAtSameMomentAs(oldestDateTime)
                                ? Colors.white
                                : VardhmanColors.darkGrey,
                          ),
                        ),
                        dateFormat: DateFormat('d MMM yyyy'),
                        firstDate:
                            invoicesController.rxEarliestInvoiceDate.value,
                        lastDate: invoicesController.rxInvoiceToDate.value,
                        value: invoicesController.rxInvoiceFromDate.value,
                        onChanged: (DateTime? date) {
                          if (date != null) {
                            invoicesController.rxInvoiceFromDate.value = date;
                          }
                        },
                      ),
                    ),
                    const SizedBox(
                      width: 8,
                    ),
                    Flexible(
                      child: DateTimeField(
                        mode: DateTimeFieldPickerMode.date,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Invoices Till',
                          border: const OutlineInputBorder(),
                          suffixIcon: Container(),
                          prefixText: DateFormat('d MMM yyyy').format(
                            invoicesController.rxInvoiceToDate.value,
                          ),
                          prefixStyle: TextStyle(
                            color: VardhmanColors.darkGrey,
                          ),
                        ),
                        dateFormat: DateFormat('d MMM yyyy'),
                        firstDate: invoicesController.rxInvoiceFromDate.value,
                        lastDate: DateTime.now(),
                        value: invoicesController.rxInvoiceToDate.value,
                        initialPickerDateTime:
                            invoicesController.rxInvoiceToDate.value,
                        onChanged: (DateTime? date) {
                          if (date != null) {
                            invoicesController.rxInvoiceToDate.value = date;
                          }
                        },
                      ),
                    ),
                    // Open invoices only: Paid has no due age.
                    if (!invoicesController.isPaidTab) ...[
                      const SizedBox(
                        width: 8,
                      ),
                      Flexible(
                        child: TextField(
                          controller: invoicesController
                              .invoicesOlderThanTextEditingController,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (String numberOfDays) {
                            final int? days = int.tryParse(numberOfDays);

                            if (days != null) {
                              invoicesController.rxInvoiceToDate.value =
                                  DateTime.now().subtract(Duration(days: days));
                            } else {
                              invoicesController.rxInvoiceToDate.value =
                                  DateTime.now();
                            }
                          },
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            isDense: true,
                            label: Text('Invoices Older Than (days)'),
                            labelStyle: TextStyle(
                              color: VardhmanColors.darkGrey,
                              fontSize: 14,
                            ),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(
                      width: 8,
                    ),
                    SecondaryButton(
                      text: '',
                      onPressed: invoicesController.hasFilters
                          ? null
                          : () async {
                              invoicesController.clearOpenFilters();
                            },
                      iconData: Icons.restart_alt,
                      tooltip: 'Reset filters',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "No Open Invoices" with Make Advance Payment.
class _NoOpenInvoices extends StatelessWidget {
  const _NoOpenInvoices();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'No Open Invoices',
          style: TextStyle(color: VardhmanColors.darkGrey),
        ),
        const SizedBox(
          height: 16,
        ),
        PrimaryButton(
          text: 'Make Advance Payment',
          onPressed: () async {
            Get.dialog(const AdvancePaymentDialog());
          },
        ),
      ],
    );
  }
}

/// One of Open's tabs as an outlined box, so each tab's edges show without
/// hovering. The selected tab's gradient ([TabBar.indicator]) fills it from
/// behind.
class _SegmentTab extends StatelessWidget {
  const _SegmentTab(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final primary = ThemeVariants.current.primary;

    return Tab(
      height: 40,
      child: Container(
        // Fills its share of the bar; on a phone the tabs scroll, so each is
        // as wide as its label.
        width: context.isCompact ? null : double.infinity,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          // Light tint, see-through so the selected gradient shows.
          color: primary.withAlpha(16),
          border: Border.all(color: primary.withAlpha(70)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label, maxLines: 1),
      ),
    );
  }
}
