import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/api_activity.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';

/// Blurs [child] and shows only the animated [ThreadLoader] over it while
/// [isLoading]: no panel and no text. The spinner fades in and out so short
/// loads do not flash.
///
/// The blur is on [child] itself ([ImageFiltered]), not a backdrop blur over
/// the screen: the child's picture is kept in its own layer, so each spinner
/// frame does not repaint the table under it, which made the loader stutter.
/// [ImageFiltered.enabled] keeps the same widget tree loading or not, so the
/// child keeps its state (scroll position, fields).
class LoadingOverlay extends StatelessWidget {
  final bool isLoading;

  final Widget child;

  const LoadingOverlay({
    super.key,
    required this.isLoading,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: ImageFiltered(
            enabled: isLoading,
            imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
            child: RepaintBoundary(child: child),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !isLoading,
            child: AnimatedOpacity(
              opacity: isLoading ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: isLoading
                  ? ColoredBox(
                      // A light veil so the blurred screen reads as paused.
                      color: Colors.white.withAlpha(60),
                      child: const Center(child: ThreadLoader()),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

/// Slim indeterminate bar along the top of the app, shown while any JDE
/// request is in flight. The animation only runs while requests are pending;
/// an always-repeating controller kept the app rendering frames even when
/// the bar was invisible.
class ApiActivityBar extends StatefulWidget {
  const ApiActivityBar({super.key});

  @override
  State<ApiActivityBar> createState() => _ApiActivityBarState();
}

class _ApiActivityBarState extends State<ApiActivityBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  late final Worker _pendingWorker;

  bool _isVisible = false;

  void _onPendingChanged(int pending) {
    final isBusy = pending > 0;

    if (isBusy && !_controller.isAnimating) {
      _controller.repeat();
    }

    if (isBusy != _isVisible) {
      setState(() => _isVisible = isBusy);
    }
  }

  @override
  void initState() {
    super.initState();

    _pendingWorker = ever(ApiActivity.rxPending, _onPendingChanged);

    _onPendingChanged(ApiActivity.rxPending.value);
  }

  @override
  void dispose() {
    _pendingWorker.dispose();

    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Theme.of: rebuilt in the new colours when the theme is switched.
    Theme.of(context);

    return RepaintBoundary(
      child: AnimatedOpacity(
        opacity: _isVisible ? 1 : 0,
        duration: const Duration(milliseconds: 300),
        // Stop the ticker once fully faded out.
        onEnd: () {
          if (!_isVisible) {
            _controller.stop();
          }
        },
        child: SizedBox(
          height: 3,
          width: double.infinity,
          child: CustomPaint(
            painter: _ActivityBarPainter(
              progress: _controller,
              colors: ThemeVariants.current.primaryGradient,
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityBarPainter extends CustomPainter {
  final Animation<double> progress;

  /// The active theme's primary gradient: the track is its first colour,
  /// faint, and the moving segment runs through it.
  final List<Color> colors;

  _ActivityBarPainter({required this.progress, required this.colors})
      : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = colors.first.withAlpha(30),
    );

    final eased = Curves.easeInOutCubic.transform(progress.value);

    final segment = size.width * 0.35;

    final left = -segment + (size.width + segment) * eased;

    final rect = Rect.fromLTWH(left, 0, segment, size.height);

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height)),
      Paint()
        ..shader = LinearGradient(
          colors: [colors.first.withAlpha(0), ...colors],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ActivityBarPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      !listEquals(oldDelegate.colors, colors);
}
