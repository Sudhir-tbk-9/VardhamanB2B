import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/common/master_detail_layout.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/vardhman_loader.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/open/invoice_review_view.dart';
import 'package:vardhman_b2b/open/open_invoices_view.dart';

class OpenView extends StatefulWidget {
  const OpenView({super.key});

  @override
  State<OpenView> createState() => _OpenViewState();
}

class _OpenViewState extends State<OpenView> {
  /// Narrow window only: the review pane is shown instead of the list.
  /// Invoices are multi-select, so the review opens from a button rather than
  /// by picking a row.
  bool _showReview = false;

  /// Keeps the list (tab, scroll position, filters) when it moves between
  /// the two-pane layout and full width.
  final _listKey = GlobalKey();

  /// "Clear Overdues" on Pay: back to the list (phone), on its Overdue tab.
  late final Worker _overdueTabWorker;

  @override
  void initState() {
    super.initState();

    _overdueTabWorker = ever(
      Get.find<InvoicesController>().rxOverdueTabRequests,
      (_) {
        if (mounted) setState(() => _showReview = false);
      },
    );
  }

  @override
  void dispose() {
    _overdueTabWorker.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invoicesController = Get.find<InvoicesController>();

    return Scaffold(
      body: Obx(
        () {
          final selectedCount =
              invoicesController.rxSelectedInvoiceInfos.length;

          final list = OpenInvoicesView(key: _listKey);

          return LoadingOverlay(
            isLoading: invoicesController.isLoaderShown,
            // Paid rows open nothing: the list takes the whole screen, with
            // no review pane. The other tabs keep list + review.
            child: invoicesController.isPaidTab
                ? list
                : MasterDetailLayout(
                    master: list,
                    detail: InvoiceReviewView(),
                    showDetail: _showReview,
                    onBack: () => setState(() => _showReview = false),
                    backLabel: 'Open Invoices',
                    masterBar: Align(
                      alignment: Alignment.centerRight,
                      child: PrimaryButton(
                        text: selectedCount > 0
                            ? 'Review & Pay ($selectedCount)'
                            : invoicesController.rxLastPayment.value != null
                                ? 'Last Payment'
                                : 'Review',
                        onPressed: () async => setState(() => _showReview = true),
                      ),
                    ),
                ),
          );
        },
      ),
    );
  }
}
