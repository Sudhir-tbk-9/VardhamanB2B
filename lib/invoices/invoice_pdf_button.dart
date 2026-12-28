import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/invoices/invoice_pdf_dialog.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/constants.dart';

/// The invoice's PDF (<invoiceNo>_<docType>.pdf, through /invoice-pdf/):
/// on web the viewer (InvoicePdfDialog) opens at once with a skeleton and
/// fetches the PDF itself, so closing it frees the list for another invoice
/// without waiting; in the app saved to its documents.
/// "Invoice not found" when there is none, "Invoice server not reachable"
/// when the server gives no answer. Used by the Open and Paid lists.
class InvoicePdfButton extends StatelessWidget {
  const InvoicePdfButton({super.key, required this.invoiceInfo});

  final InvoiceInfo invoiceInfo;

  /// Width of the PDF column in the lists.
  static const columnWidth = 64.0;

  @override
  Widget build(BuildContext context) {
    // Compact: its loader, shown while the app fetches, fits the column.
    return CompactButtons(
      child: SecondaryButton(
        text: '',
        tooltip: 'View invoice PDF',
        iconData: FontAwesomeIcons.filePdf.data,
        onPressed: _open,
      ),
    );
  }

  Future<void> _open() async {
    if (kIsWeb) {
      // Not awaited: the button is free again at once, the viewer shows a
      // skeleton until the PDF is there (or closes with a message).
      Get.dialog(
        InvoicePdfDialog(
          fileName: _fileName,
          load: () => Api.downloadInvoiceWeb(
            invoiceNumber: invoiceInfo.invoiceNumber,
            invoiceType: invoiceInfo.docType,
          ),
        ),
      );

      return;
    }

    try {
      await _fetchAndShow();
    } on InvoiceServerUnreachable catch (e) {
      log('Invoice PDF server not reachable: $e');
      showServerUnreachable();
    }
  }

  String get _fileName =>
      '${invoiceInfo.invoiceNumber}_${invoiceInfo.docType}.pdf';

  Future<void> _fetchAndShow() async {
    // App: saved to the app's documents, as before (no in-app viewer).
    final file = await Api.downloadInvoice(
      invoiceNumber: invoiceInfo.invoiceNumber,
      invoiceType: invoiceInfo.docType,
    );

    log('Invoice PDF $_fileName: ${file ?? 'not found'}');

    if (file == null) showNotFound();
  }

  static void showNotFound() {
    toastification.show(
      autoCloseDuration: const Duration(seconds: 3),
      primaryColor: VardhmanColors.red,
      title: const Text('Invoice not found'),
    );
  }

  static void showServerUnreachable() {
    toastification.show(
      autoCloseDuration: const Duration(seconds: 5),
      primaryColor: VardhmanColors.red,
      title: const Text('Invoice server not reachable'),
      description: const Text(
        'The invoice PDF server is not responding. Please try again later.',
      ),
    );
  }
}
