import 'package:flutter/material.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';

/// "Reorder all" and "Reorder selected (n)" for an Order Details header.
class ReorderButtons extends StatelessWidget {
  const ReorderButtons({
    super.key,
    required this.selectedCount,
    required this.onReorderAll,
    required this.onReorderSelected,
  });

  final int selectedCount;

  /// Null when the order has no line that can be reordered.
  final VoidCallback? onReorderAll;

  final VoidCallback onReorderSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        SecondaryButton(
          wait: false,
          iconData: Icons.replay,
          text: 'Reorder all',
          tooltip: onReorderAll == null
              ? 'No line of this order can be reordered yet'
              : 'Order every line again',
          onPressed:
              onReorderAll == null ? null : () async => onReorderAll!(),
        ),
        PrimaryButton(
          iconData: Icons.playlist_add_check,
          text: 'Reorder selected ($selectedCount)',
          onPressed:
              selectedCount == 0 ? null : () async => onReorderSelected(),
        ),
      ],
    );
  }
}
