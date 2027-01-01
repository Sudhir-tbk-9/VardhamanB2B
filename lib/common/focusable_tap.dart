import 'package:flutter/material.dart';
import 'package:vardhman_b2b/constants.dart';

/// Makes a tappable [child] work from the keyboard too: reached with Tab,
/// pressed with Enter or Space, a ring around it while focused. Looks as
/// before until it has focus, and takes no extra space.
class FocusableTap extends StatefulWidget {
  const FocusableTap({
    super.key,
    required this.onTap,
    required this.child,
    this.isEnabled = true,
    this.focusNode,
    this.autofocus = false,
    this.borderRadius = 24,
  });

  /// Null while busy: ignores taps and keys, but keeps the focus.
  final VoidCallback? onTap;

  /// False: cannot be focused.
  final bool isEnabled;

  final FocusNode? focusNode;

  final bool autofocus;

  final double borderRadius;

  final Widget child;

  @override
  State<FocusableTap> createState() => _FocusableTapState();
}

class _FocusableTapState extends State<FocusableTap> {
  bool _hasRing = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.isEnabled,
      child: FocusableActionDetector(
        enabled: widget.isEnabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onShowFocusHighlight: (value) => setState(() => _hasRing = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();

              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: CustomPaint(
            foregroundPainter: _hasRing
                ? _RingPainter(VardhmanColors.darkGrey, widget.borderRadius)
                : null,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A ring just outside the button, on a white one so that it shows on any
/// background.
class _RingPainter extends CustomPainter {
  const _RingPainter(this.color, this.radius);

  final Color color;

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = RRect.fromRectAndRadius(
      (Offset.zero & size).inflate(3),
      Radius.circular(radius + 3),
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = Colors.white;

    canvas.drawRRect(ring, paint);
    canvas.drawRRect(
      ring,
      paint
        ..strokeWidth = 2
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
