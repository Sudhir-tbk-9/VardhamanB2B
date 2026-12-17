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

/// The invoice's PDF (<invoiceNo>_<docType>.pdf, from the 8081 file server):
/// on web shown in the portal (InvoicePdfDialog) with a Download button; in
/// the app saved to its documents.
/// "Invoice not found" when there is none, "Invoice server not reachable"
/// when the server gives no answer. Used by the Open and Paid lists.
class InvoicePdfButton extends StatelessWidget {
  const InvoicePdfButton({super.key, required this.invoiceInfo});

  final InvoiceInfo invoiceInfo;

  /// Width of the PDF column in the lists.
  static const columnWidth = 64.0;

  @override
  Widget build(BuildContext context) {
    // Compact: its loader, shown while fetching, fits the column.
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
    try {
      await _fetchAndShow();
    } on InvoiceServerUnreachable catch (e) {
      log('Invoice PDF server not reachable: $e');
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

  Future<void> _fetchAndShow() async {
    final fileName = '${invoiceInfo.invoiceNumber}_${invoiceInfo.docType}.pdf';

    if (kIsWeb) {
      final bytes = await Api.downloadInvoiceWeb(
        invoiceNumber: invoiceInfo.invoiceNumber,
        invoiceType: invoiceInfo.docType,
      );

      log('Invoice PDF $fileName: ${bytes != null ? 'found' : 'not found'}');

      if (bytes != null) {
        await Get.dialog(InvoicePdfDialog(bytes: bytes, fileName: fileName));

        return;
      }
    } else {
      // App: saved to the app's documents, as before (no in-app viewer).
      final file = await Api.downloadInvoice(
        invoiceNumber: invoiceInfo.invoiceNumber,
        invoiceType: invoiceInfo.docType,
      );

      log('Invoice PDF $fileName: ${file ?? 'not found'}');

      if (file != null) return;
    }

    toastification.show(
      autoCloseDuration: const Duration(seconds: 3),
      primaryColor: VardhmanColors.red,
      title: const Text('Invoice not found'),
    );
  }
}
