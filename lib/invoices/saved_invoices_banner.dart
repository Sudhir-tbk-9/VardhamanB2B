import 'package:flutter/material.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/constants.dart';

/// Under the Open and Paid headers while the invoices shown are the ones
/// saved at the last fetch (InvoicesController.rxIsShowingSaved): a small
/// thread loader before the note, instead of the full-screen loader.
class SavedInvoicesBanner extends StatelessWidget {
  const SavedInvoicesBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const SmallThreadLoader(height: 14),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Showing saved invoices, updating… Selection and payment '
                'open once the latest are loaded.',
                textAlign: TextAlign.center,
                style: TextStyle(color: VardhmanColors.darkGrey, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
