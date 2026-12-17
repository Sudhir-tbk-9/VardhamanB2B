import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/constants.dart';

/// What the user chose in [OverduePromptDialog].
enum OverdueChoice {
  /// Go to the Overdue tab and pay those first.
  clearOverdue,

  /// Pay the selected due invoices now; the overdue ones stay open.
  payDueOnly,
}

/// Shown on Pay when due invoices are selected while overdue ones are left
/// out. Paying them first is recommended but no longer required.
/// Pops an [OverdueChoice], or null when closed.
class OverduePromptDialog extends StatelessWidget {
  const OverduePromptDialog({
    super.key,
    required this.overdueCount,
    required this.overdueAmount,
  });

  /// Overdue invoices not in this payment.
  final int overdueCount;

  final double overdueAmount;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeVariants.current;

    final amount = NumberFormat('#,##,##0.00', 'en_IN').format(overdueAmount);

    final plural = overdueCount > 1 ? 's' : '';

    return AdaptiveDialog(
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Header in the active theme, as the Pay popup.
            ThemeBackdrop(
              variant: theme,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
                child: Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: theme.primaryFill(),
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Overdue invoices pending',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(
                    color: VardhmanColors.darkGrey,
                    fontSize: 14,
                    height: 1.5,
                  ),
                  children: <InlineSpan>[
                    const TextSpan(text: 'You have '),
                    TextSpan(
                      text: '$overdueCount overdue invoice$plural '
                          '(₹ $amount)',
                      style: TextStyle(
                        color: VardhmanColors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const TextSpan(
                      text: ' not included in this payment.\n'
                          'We recommend clearing overdue invoices first. '
                          'You can still go ahead and pay only the selected '
                          'due invoices.',
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  SecondaryButton(
                    iconData: Icons.skip_next_rounded,
                    text: 'Skip & Pay Due Invoices',
                    wait: false,
                    onPressed: () async =>
                        Get.back(result: OverdueChoice.payDueOnly),
                  ),
                  PrimaryButton(
                    iconData: Icons.arrow_forward_rounded,
                    text: 'Clear Overdues',
                    onPressed: () async =>
                        Get.back(result: OverdueChoice.clearOverdue),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
