import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/adaptive_dialog.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/segment/segment_controller.dart';
import 'package:vardhman_b2b/segment/segment_dialog.dart';

/// Height of the top bar in HomeScaffold.
const _headerHeight = 50.0;

/// Opens an order screen (new order, draft, reorder, stock order) in an
/// [OrderEntryDialog].
Future<T?> showOrderEntryDialog<T>(Widget view) =>
    Get.dialog<T>(OrderEntryDialog(child: view));

/// The dialog of an order screen. It starts below the top bar, so the
/// header stays in view, and the segment the order is made in is lit up
/// above the dark backdrop, where its button is in the header.
class OrderEntryDialog extends StatelessWidget {
  final Widget child;

  const OrderEntryDialog({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AdaptiveDialog(
          insetPadding:
              const EdgeInsets.fromLTRB(40, _headerHeight + 16, 40, 24),
          clipBehavior: Clip.hardEdge,
          child: child,
        ),
        // A phone-sized window shows the order full screen, over the header.
        if (!context.isCompact) const _LitSegment(),
      ],
    );
  }
}

/// A copy of the header's segment button, drawn where it is on screen and
/// above the barrier, with a slow glow. It cannot be clicked: the segment is
/// changed from the header once the order is closed.
class _LitSegment extends StatefulWidget {
  const _LitSegment();

  @override
  State<_LitSegment> createState() => _LitSegmentState();
}

class _LitSegmentState extends State<_LitSegment>
    with SingleTickerProviderStateMixin {
  late final _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  /// Where the header button is, in this dialog's coordinates. Null when
  /// it is not on screen.
  Rect? _rect;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // On open, and again whenever the window is resized: read after the
    // header has been laid out for the new size.
    MediaQuery.sizeOf(context);

    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  void _locate() {
    if (!mounted) {
      return;
    }

    final anchor = SegmentHeaderButton.anchorKey.currentContext
        ?.findRenderObject() as RenderBox?;

    final self = context.findRenderObject() as RenderBox?;

    Rect? rect;

    if (anchor != null &&
        anchor.attached &&
        anchor.hasSize &&
        self != null &&
        self.hasSize) {
      rect =
          self.globalToLocal(anchor.localToGlobal(Offset.zero)) & anchor.size;
    }

    if (rect != _rect) {
      setState(() => _rect = rect);
    }
  }

  @override
  void dispose() {
    _glow.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;

    if (rect == null || !Get.isRegistered<SegmentController>()) {
      return const SizedBox.shrink();
    }

    final segment = Get.find<SegmentController>().segment;

    final variant = ThemeVariants.current;

    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _glow,
              builder: (context, child) {
                final t = Curves.easeInOut.transform(_glow.value);

                return DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: Colors.white.withAlpha(170 + (85 * t).round()),
                        width: 1.5,
                      ),
                    ),
                    gradient: LinearGradient(
                      colors: variant.accentGradient,
                    ),
                    shadows: [
                      BoxShadow(
                        color: Colors.white.withAlpha(60 + (100 * t).round()),
                        blurRadius: 8 + 10 * t,
                        spreadRadius: 1 + 2 * t,
                      ),
                      BoxShadow(
                        color: variant.primary.withAlpha(
                          120 + (100 * t).round(),
                        ),
                        blurRadius: 16 + 14 * t,
                        spreadRadius: 2 * t,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: Material(
                type: MaterialType.transparency,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SegmentChipLabel(
                      segment: segment,
                      isCompact: context.isCompact,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
