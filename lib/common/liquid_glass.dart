import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// A pane of glass over a picture or gradient: what is behind it blurred,
/// tinted with [colors], a rim that catches the light, and a soft glow that
/// follows the mouse when [onTap] is given.
///
/// Put the panes of one screen in a [BackdropGroup]: they then share one
/// blur. With high contrast on, the pane is opaque.
class LiquidGlass extends StatefulWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    required this.colors,
    this.radius = 20,
    this.onTap,
  });

  final Widget child;

  /// Tint from the top left to the bottom right, translucent.
  final List<Color> colors;

  final double radius;

  final VoidCallback? onTap;

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass> {
  final _pointer = ValueNotifier<Offset?>(null);

  bool _isFocused = false;

  @override
  void dispose() {
    _pointer.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOpaque = MediaQuery.highContrastOf(context);

    final borderRadius = BorderRadius.circular(widget.radius);

    Widget content = Material(
      type: MaterialType.transparency,
      child: widget.onTap == null
          ? widget.child
          : InkWell(
              onTap: widget.onTap,
              onFocusChange: (value) => setState(() => _isFocused = value),
              borderRadius: borderRadius,
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              splashColor: Colors.white24,
              highlightColor: Colors.white10,
              child: widget.child,
            ),
    );

    content = CustomPaint(
      painter: _GlowPainter(_pointer),
      foregroundPainter: _RimPainter(widget.radius, isFocused: _isFocused),
      child: content,
    );

    content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            for (final color in widget.colors)
              isOpaque ? color.withValues(alpha: 1) : color,
          ],
        ),
      ),
      child: content,
    );

    if (widget.onTap != null) {
      content = MouseRegion(
        onHover: (event) => _pointer.value = event.localPosition,
        onExit: (_) => _pointer.value = null,
        child: content,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: const [
          // Outside only: it would show through the glass.
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 18,
            offset: Offset(0, 6),
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: isOpaque
            ? content
            : BackdropFilter.grouped(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: content,
              ),
      ),
    );
  }
}

/// A soft light under the mouse.
class _GlowPainter extends CustomPainter {
  _GlowPainter(this.pointer) : super(repaint: pointer);

  final ValueNotifier<Offset?> pointer;

  @override
  void paint(Canvas canvas, Size size) {
    final center = pointer.value;

    if (center == null) return;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x26FFFFFF), Color(0x00FFFFFF)],
        ).createShader(Rect.fromCircle(center: center, radius: 130)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) =>
      oldDelegate.pointer != pointer;
}

/// The edge of the glass: bright where the light comes from and where it
/// leaves, faint between; a full white ring while focused.
class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius, {required this.isFocused});

  final double radius;

  final bool isFocused;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final width = isFocused ? 3.0 : 1.4;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;

    if (isFocused) {
      paint.color = Colors.white;
    } else {
      paint.shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: [0, .35, .7, 1],
        colors: [
          Color(0xCCFFFFFF),
          Color(0x33FFFFFF),
          Color(0x1FFFFFFF),
          Color(0x80FFFFFF),
        ],
      ).createShader(rect);
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(width / 2),
        Radius.circular(radius - width / 2),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RimPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.isFocused != isFocused;
}
