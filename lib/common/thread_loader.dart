import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';

/// Loader: a thread running behind a needle. The portal's one loader: the
/// start-up screen, the blurred overlay of the order screens (via
/// LoadingOverlay), dialogs, lists and button spinners. web/index.html
/// draws the same thread while the app itself is still loading.
class ThreadLoader extends StatefulWidget {
  const ThreadLoader({
    super.key,
    this.message,
    this.width = 140,
    this.threadColor,
    this.needleColor = const Color(0xFF424242),
  });

  final String? message;

  final double width;

  /// The active theme's primary colour unless given.
  final Color? threadColor;

  final Color needleColor;

  /// Height the thread is drawn in, whatever the [width].
  static const height = 28.0;

  @override
  State<ThreadLoader> createState() => _ThreadLoaderState();
}

class _ThreadLoaderState extends State<ThreadLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;

    // Theme.of: rebuilt with the new colour when the theme is switched.
    Theme.of(context);

    final threadColor = widget.threadColor ?? ThemeVariants.current.primary;

    return Semantics(
      label: message ?? 'Loading',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Repaints every frame, so keep it away from the rest of the page.
            RepaintBoundary(
              child: CustomPaint(
                size: Size(widget.width, ThreadLoader.height),
                painter: _ThreadPainter(
                  _controller,
                  threadColor: threadColor,
                  needleColor: widget.needleColor,
                ),
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: widget.needleColor),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// [ThreadLoader] shrunk to fit a [height] (a button's icon, a list row):
/// the thread keeps its shape, scaled down as a whole.
class SmallThreadLoader extends StatelessWidget {
  const SmallThreadLoader({
    super.key,
    this.height = 16,
    this.threadColor,
    this.needleColor = const Color(0xFF424242),
  });

  final double height;

  /// The active theme's primary colour unless given.
  final Color? threadColor;

  final Color needleColor;

  /// Width of the loader drawn, before it is scaled to [height].
  static const _drawnWidth = 80.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: height * _drawnWidth / ThreadLoader.height,
      child: FittedBox(
        child: ThreadLoader(
          width: _drawnWidth,
          threadColor: threadColor,
          needleColor: needleColor,
        ),
      ),
    );
  }
}

class _ThreadPainter extends CustomPainter {
  _ThreadPainter(
    this.progress, {
    required this.threadColor,
    required this.needleColor,
  }) : super(repaint: progress);

  final Animation<double> progress;

  final Color threadColor;

  final Color needleColor;

  static const _needleLength = 34.0;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;

    final threadEnd = size.width - _needleLength;

    final phase = progress.value * 2 * math.pi;

    // The wave flattens towards the needle so that the thread meets its eye.
    final path = Path();

    for (double x = 0; x <= threadEnd; x += 2) {
      final slack = 1 - x / threadEnd;

      final y = midY + math.sin(x / 11 + phase) * 9 * slack;

      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    path.lineTo(threadEnd + 3, midY);

    canvas.drawPath(
      path,
      Paint()
        ..color = threadColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final needle = Paint()..color = needleColor;

    canvas.drawPath(
      Path()
        ..moveTo(threadEnd + 8, midY - 2)
        ..lineTo(size.width, midY)
        ..lineTo(threadEnd + 8, midY + 2)
        ..close(),
      needle,
    );

    // The eye.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(threadEnd + 5, midY),
        width: 12,
        height: 6,
      ),
      needle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(_ThreadPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.threadColor != threadColor ||
      oldDelegate.needleColor != needleColor;
}
