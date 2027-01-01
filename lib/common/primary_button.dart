import 'package:flutter/material.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/focusable_tap.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/constants.dart';

class PrimaryButton extends StatefulWidget {
  final Future<void> Function()? onPressed;
  final String text;
  final IconData? iconData;
  /// Pause 500 ms before running [onPressed]. Off by default: the spinner
  /// already shows while the action runs, and the pause made every tap lag.
  final bool wait;

  /// Shows the spinner and ignores taps, for an action this button runs that
  /// was started elsewhere (e.g. Enter in a field).
  final bool isBusy;

  /// Fill in place of the theme's primary gradient, e.g. to tell two
  /// buttons side by side apart. Null: the theme's primary.
  final Color? fillColor;

  /// 48 px high with its content centred, for a phone's full-width button.
  final bool isLarge;

  final FocusNode? focusNode;

  final bool autofocus;

  const PrimaryButton({
    super.key,
    this.iconData,
    required this.text,
    required this.onPressed,
    this.wait = false,
    this.isBusy = false,
    this.fillColor,
    this.isLarge = false,
    this.focusNode,
    this.autofocus = false,
  });

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final isSpinning = isProcessing || widget.isBusy;

    final fillColor = widget.fillColor;

    final Color color = widget.onPressed == null
        ? Colors.grey
        : fillColor ??
            (isSpinning ? ThemeVariants.current.primary : VardhmanColors.red);

    // While spinning: white, the thread loader and the text in the theme's
    // colour (a dark fill hid the loader).
    final isWhite = isSpinning && widget.onPressed != null;

    return FocusableTap(
      isEnabled: widget.onPressed != null,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onTap: isSpinning
          ? null
          : () async {
              if (widget.onPressed != null) {
                setState(() {
                  isProcessing = true;
                });

                if (widget.wait) {
                  await Future.delayed(
                    const Duration(
                      milliseconds: 500,
                    ),
                  );
                }

                try {
                  await widget.onPressed!();
                } finally {
                  if (mounted) {
                    setState(() {
                      isProcessing = false;
                    });
                  }
                }
              }
            },
      child: Container(
        height: widget.isLarge ? 48 : null,
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: color,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(24),
          color: isWhite ? Colors.white : color,
          // Enabled buttons are filled with the theme's primary gradient.
          gradient: widget.onPressed != null && !isSpinning
              ? fillColor == null
                  ? ThemeVariants.current.primaryFill()
                  : LinearGradient(
                      colors: [
                        fillColor,
                        Color.lerp(fillColor, Colors.black, .18)!,
                      ],
                    )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: widget.isLarge
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            isSpinning
                ? const SmallThreadLoader(height: 16)
                : widget.iconData == null
                    ? const SizedBox(width: 0.0, height: 0.0)
                    : Icon(
                        widget.iconData,
                        color: Colors.white,
                        size: 16,
                      ),
            if ((widget.iconData != null || isSpinning) &&
                widget.text.isNotEmpty)
              const SizedBox(width: 8),
            if (widget.text.isNotEmpty)
              Text(
                widget.text,
                style: TextStyle(
                  fontSize: 13,
                  color: isWhite ? color : Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
