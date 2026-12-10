import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/common/clear_drafts.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/segment/open_draft_order.dart';
import 'package:vardhman_b2b/segment/segment_controller.dart';

/// Shows the segment dialog right after a login: when the user has not
/// picked a segment yet, or with the one picked before the logout already
/// picked ([SegmentController.isLoginConfirmationPending]), to Continue in
/// it or change it. Not after a page refresh or a payment return. It cannot
/// be closed without Continue.
Future<void> showSegmentDialogIfNeeded() async {
  if (!Get.isRegistered<SegmentController>()) {
    return;
  }

  final segmentController = Get.find<SegmentController>();

  if (segmentController.hasSegment &&
      !segmentController.isLoginConfirmationPending) {
    return;
  }

  await showSegmentDialog();
}

/// Shows the segment dialog. Opened from the header button, with a segment
/// already in use, it can be closed without changing it. After a login it
/// cannot: a segment is confirmed with Continue first.
Future<void> showSegmentDialog() async {
  if (!Get.isRegistered<SegmentController>()) {
    return;
  }

  final segmentController = Get.find<SegmentController>();

  if (segmentController.isDialogOpen) {
    return;
  }

  final canCancel = segmentController.hasSegment &&
      !segmentController.isLoginConfirmationPending;

  final previous = segmentController.segment;

  segmentController.isDialogOpen = true;

  logSegment(canCancel
      ? 'Showing the segment dialog to change '
          '${segmentController.segment!.title}'
      : segmentController.isLoginConfirmationPending
          ? 'Showing the segment dialog after login, '
              '${segmentController.segment!.title} picked'
          : 'Showing the segment selection dialog');

  try {
    // Orders in progress lock the segment: when changing it, to the current
    // one; after a login, to the one the drafts were made in (drafts stay
    // in the browser past a logout, the session's segment does not).
    final draftOrders = await segmentController.draftOrders();

    final lockedSegment = draftOrders.isEmpty
        ? null
        : segmentController.segment ?? segmentController.draftSegment;

    if (draftOrders.isNotEmpty && lockedSegment == null) {
      logSegment('Orders in progress but their segment is not known '
          '(saved before it was kept): any segment can be picked');
    } else if (!canCancel && lockedSegment != null) {
      logSegment('Login locked to ${lockedSegment.title}, the segment of '
          'the orders in progress');
    }

    await Get.dialog(
      SegmentDialog(
        canCancel: canCancel,
        draftOrders: lockedSegment == null ? const [] : draftOrders,
        lockedSegment: lockedSegment,
      ),
      barrierDismissible: canCancel,
      barrierColor: Colors.black.withAlpha(150),
    );
  } finally {
    segmentController.isDialogOpen = false;

    // Continued (or a draft opened from the lock warning): not asked again
    // until the next login.
    segmentController.isLoginConfirmationPending = false;
  }

  if (canCancel && segmentController.segment == previous) {
    logSegment('Dialog closed; segment unchanged (${previous!.title})');
  }
}

/// Top bar button showing the current segment; opens [showSegmentDialog]
/// to change it. The code only on a phone-sized window.
class SegmentHeaderButton extends StatelessWidget {
  const SegmentHeaderButton({super.key});

  /// On the button, so an order dialog can find where it is on screen and
  /// show the segment lit up above its backdrop.
  static final anchorKey = GlobalKey(debugLabel: 'SegmentHeaderButton');

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<SegmentController>()) {
      return const SizedBox.shrink();
    }

    final segmentController = Get.find<SegmentController>();

    final isCompact = context.isCompact;

    return Obx(() {
      final segment = segmentController.segment;

      return Tooltip(
        message: segment == null
            ? 'Choose segment'
            : 'Segment: ${segment.title} (${segment.categories.join(', ')})'
                '\nClick to change',
        child: Material(
          key: anchorKey,
          color: Colors.white.withAlpha(30),
          shape: StadiumBorder(
            side: BorderSide(color: Colors.white.withAlpha(90)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: showSegmentDialog,
            hoverColor: Colors.white.withAlpha(30),
            child: SegmentChipLabel(segment: segment, isCompact: isCompact),
          ),
        ),
      );
    });
  }
}

/// The inside of [SegmentHeaderButton]: the segment's icon, code and title.
class SegmentChipLabel extends StatelessWidget {
  final OrderSegment? segment;

  final bool isCompact;

  const SegmentChipLabel({
    super.key,
    required this.segment,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final segment = this.segment;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 5, 8, 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            segment?.icon ?? Icons.category_outlined,
            size: 16,
            color: Colors.white,
          ),
          const SizedBox(width: 6),
          Text(
            segment == null
                ? 'Segment'
                : isCompact
                    ? segment.code
                    : '${segment.code} · ${segment.title}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.swap_horiz,
            size: 16,
            color: Colors.white.withAlpha(200),
          ),
        ],
      ),
    );
  }
}

/// Segment selection after login: one card per [OrderSegment], on the
/// current theme's backdrop over the thread photo.
class SegmentDialog extends StatefulWidget {
  /// Whether it can be closed without picking: a segment is already set.
  final bool canCancel;

  /// Orders with lines not yet submitted. Any, and only the current
  /// segment can be picked: the dialog says why.
  final List<DraftOrder> draftOrders;

  /// The only segment that can be picked while there are [draftOrders]:
  /// the one they were made in. Defaults to the current segment.
  final OrderSegment? lockedSegment;

  const SegmentDialog({
    super.key,
    this.canCancel = false,
    this.draftOrders = const [],
    this.lockedSegment,
  });

  @override
  State<SegmentDialog> createState() => _SegmentDialogState();
}

class _SegmentDialogState extends State<SegmentDialog> {
  final _segmentController = Get.find<SegmentController>();

  /// The drafts locking the segment; emptied by Clear all drafts.
  late List<DraftOrder> _draftOrders = widget.draftOrders;

  /// Segment the drafts lock the dialog to, or null.
  OrderSegment? get _lockedSegment => _draftOrders.isEmpty
      ? null
      : widget.lockedSegment ?? _segmentController.segment;

  /// Clear all drafts in the lock warning: asks first, deletes every draft
  /// of the customer, and unlocks the segment in place.
  Future<void> _clearAllDrafts() async {
    if (!await confirmClearDrafts(
      title: 'Clear all drafts?',
      message: 'All ${_draftOrders.length} draft order(s) (Bulk, DTM, '
          'Labdip and Sampling) will be deleted, and any segment can then '
          'be picked.',
    )) {
      return;
    }

    await _segmentController.clearAllDrafts();

    logSegment('All drafts cleared from the segment dialog: segment '
        'unlocked');

    if (mounted) {
      setState(() => _draftOrders = const []);
    }
  }

  /// Starts on the current segment when changing it, or on the locked one.
  late OrderSegment? _picked = _segmentController.segment ?? _lockedSegment;

  bool get _isLocked => _lockedSegment != null;

  bool _canPick(OrderSegment segment) =>
      !_isLocked || segment == _lockedSegment;

  /// Opens a draft from the lock warning. After a login no segment is set
  /// yet: the drafts' one is set first, so the order screen is not left
  /// without one.
  Future<void> _openDraft(DraftOrder draftOrder) async {
    final lockedSegment = _lockedSegment;

    if (lockedSegment != null && _segmentController.segment == null) {
      _segmentController.select(lockedSegment);
    }

    await (_segmentController.draftOrderOpener ?? openDraftOrder)(draftOrder);
  }

  void _pick(OrderSegment segment) {
    if (!_canPick(segment)) {
      logSegment('Pick of ${segment.title} blocked: orders in progress '
          '(${_draftOrders.join(', ')})');

      return;
    }

    if (_picked == segment) {
      return;
    }

    setState(() => _picked = segment);

    logSegment('Card picked: ${segment.title} (${segment.code}); '
        'waiting for Continue');
  }

  void _confirm() {
    final segment = _picked;

    if (segment == null) {
      return;
    }

    if (segment != _segmentController.segment) {
      _segmentController.select(segment);
    }

    Get.back();
  }

  @override
  Widget build(BuildContext context) {
    final variant = ThemeVariants.current;

    final isCompact = context.isCompact;

    return PopScope(
      canPop: widget.canCancel,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          logSegment('Close blocked: a segment must be picked first');
        }
      },
      child: Dialog(
        insetPadding: isCompact
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        shape: isCompact
            ? const RoundedRectangleBorder()
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        backgroundColor: variant.accent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: _Backdrop(
            variant: variant,
            child: Stack(
              children: [
                _content(variant: variant, isCompact: isCompact),
                if (widget.canCancel)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton(
                      tooltip: 'Close',
                      icon: Icon(
                        Icons.close,
                        color: Colors.white.withAlpha(220),
                      ),
                      onPressed: Get.back,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content({
    required AppThemeVariant variant,
    required bool isCompact,
  }) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 32,
        isCompact ? 24 : 28,
        isCompact ? 16 : 32,
        isCompact ? 16 : 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(variant: variant),
          if (_isLocked) ...[
            const SizedBox(height: 20),
            _LockedAlert(
              variant: variant,
              segment: _lockedSegment!,
              draftOrders: _draftOrders,
              onOpen: _openDraft,
              onClearAll: _clearAllDrafts,
            ),
          ],
          const SizedBox(height: 24),
          _SegmentGrid(
            variant: variant,
            picked: _picked,
            canPick: _canPick,
            onPick: _pick,
          ),
          const SizedBox(height: 24),
          _Footer(
            variant: variant,
            picked: _picked,
            isLocked: _isLocked,
            onConfirm: _confirm,
          ),
        ],
      ),
    );
  }
}

/// The theme's photo under its accent gradient and pattern, with a
/// glow of the primary colour in the top corner.
class _Backdrop extends StatelessWidget {
  final AppThemeVariant variant;

  final Widget child;

  const _Backdrop({required this.variant, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        image: DecorationImage(
          // The asset is several megapixels; decode a small copy.
          image: ResizeImage(
            AssetImage(
              variant.backgroundImage ?? 'assets/home_background.jpg',
            ),
            width: 1000,
          ),
          fit: BoxFit.cover,
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              for (final color in variant.accentGradient) color.withAlpha(170),
            ],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-1, -1),
              radius: 1.3,
              colors: [
                variant.primary.withAlpha(110),
                variant.primary.withAlpha(0),
              ],
            ),
          ),
          child: CustomPaint(
            painter: variant.pattern == ThemePattern.none
                ? null
                : ThemePatternPainter(
                    variant.pattern,
                    color: variant.patternColor,
                  ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final AppThemeVariant variant;

  const _Heading({required this.variant});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // The logo has a white background: a white disc in a gradient ring.
        Container(
          width: 60,
          height: 60,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: variant.primaryFill(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: variant.primary.withAlpha(120),
                blurRadius: 24,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Container(
            padding: const EdgeInsets.all(11),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: Image.asset('assets/vytl_icon_white.png'),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Choose your segment',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// IND, SPE and All Segments side by side. One card per row on a narrow
/// window.
class _SegmentGrid extends StatelessWidget {
  final AppThemeVariant variant;

  final OrderSegment? picked;

  final bool Function(OrderSegment segment) canPick;

  final ValueChanged<OrderSegment> onPick;

  const _SegmentGrid({
    required this.variant,
    required this.picked,
    required this.canPick,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    Widget card(OrderSegment segment) => _SegmentCard(
          segment: segment,
          variant: variant,
          isPicked: picked == segment,
          isEnabled: canPick(segment),
          onTap: () => onPick(segment),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 14.0;

        if (constraints.maxWidth < 560) {
          return Column(
            children: [
              for (final segment in OrderSegment.values) ...[
                card(segment),
                if (segment != OrderSegment.values.last)
                  const SizedBox(height: 10),
              ],
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final segment in OrderSegment.values) ...[
                Expanded(child: card(segment)),
                if (segment != OrderSegment.values.last)
                  const SizedBox(width: gap),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Frosted glass card; picked, it turns white with a gradient ring and a
/// check badge.
class _SegmentCard extends StatefulWidget {
  final OrderSegment segment;

  final AppThemeVariant variant;

  final bool isPicked;

  /// False while orders in progress lock the segment: dimmed, no hover.
  final bool isEnabled;

  final VoidCallback onTap;

  const _SegmentCard({
    required this.segment,
    required this.variant,
    required this.isPicked,
    required this.isEnabled,
    required this.onTap,
  });

  @override
  State<_SegmentCard> createState() => _SegmentCardState();
}

class _SegmentCardState extends State<_SegmentCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final segment = widget.segment;

    final variant = widget.variant;

    final isPicked = widget.isPicked;

    final isEnabled = widget.isEnabled;

    final isHovered = _isHovered && isEnabled;

    final textColor = isPicked ? variant.accent : Colors.white;

    return Semantics(
      button: true,
      selected: isPicked,
      enabled: isEnabled,
      label: '${segment.title} segment',
      child: MouseRegion(
        cursor:
            isEnabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: isEnabled ? 1 : 0.4,
            child: AnimatedScale(
              scale: isHovered && !isPicked ? 1.025 : 1,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                // Room for the gradient ring.
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: isPicked
                      ? variant.primaryFill(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: isPicked
                      ? null
                      : Colors.white.withAlpha(isHovered ? 90 : 55),
                  boxShadow: [
                    if (isPicked || isHovered)
                      BoxShadow(
                        color: (isPicked ? variant.primary : Colors.black)
                            .withAlpha(isPicked ? 110 : 60),
                        blurRadius: isPicked ? 22 : 14,
                        offset: const Offset(0, 6),
                      ),
                  ],
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: isPicked
                        ? Colors.white
                        : Color.alphaBlend(
                            Colors.white.withAlpha(isHovered ? 38 : 22),
                            variant.accent.withAlpha(150),
                          ),
                  ),
                  child: Row(
                    children: [
                      _CodeBadge(
                        text: segment.code,
                        variant: variant,
                        isPicked: isPicked,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          segment.title,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: isPicked
                            ? Container(
                                key: const ValueKey('picked'),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: variant.primaryFill(),
                                ),
                                child: const Icon(
                                  Icons.check,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              )
                            : Container(
                                key: const ValueKey('not picked'),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withAlpha(140),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The segment code (IND, SPE, ALL) in a rounded box: the card's logo.
class _CodeBadge extends StatelessWidget {
  final String text;

  final AppThemeVariant variant;

  final bool isPicked;

  const _CodeBadge({
    required this.text,
    required this.variant,
    required this.isPicked,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: 36,
      constraints: const BoxConstraints(minWidth: 48),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: isPicked
            ? variant.primary.withAlpha(28)
            : Colors.white.withAlpha(30),
        border: Border.all(
          color: isPicked
              ? variant.primary.withAlpha(90)
              : Colors.white.withAlpha(60),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: isPicked ? variant.primary : Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// Why the segment cannot be changed now, where the unsubmitted drafts are,
/// and a link to each one to submit or delete it.
class _LockedAlert extends StatelessWidget {
  final AppThemeVariant variant;

  final OrderSegment segment;

  final List<DraftOrder> draftOrders;

  /// Opens a draft in its order screen (closing the segment dialog).
  final DraftOrderOpener onOpen;

  /// Clear all drafts: deletes every draft (after asking), unlocking the
  /// segment.
  final Future<void> Function() onClearAll;

  const _LockedAlert({
    required this.variant,
    required this.segment,
    required this.draftOrders,
    required this.onOpen,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final isOne = draftOrders.length == 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Color.alphaBlend(
          variant.warning.withAlpha(40),
          Colors.black.withAlpha(110),
        ),
        border: Border.all(color: variant.warning.withAlpha(170)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: variant.warning,
            ),
            child:
                const Icon(Icons.lock_outline, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: variant.warning,
                  ),
                  child: const Text(
                    'WARNING',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isOne
                      ? "An order can't mix segments. Submit or delete this "
                          'draft to switch.'
                      : "An order can't mix segments. Submit or delete these "
                          'drafts to switch.',
                  style: TextStyle(
                    color: Colors.white.withAlpha(215),
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                for (final draftOrder in draftOrders) ...[
                  _DraftOrderLink(
                    draftOrder: draftOrder,
                    onTap: () => onOpen(draftOrder),
                  ),
                  if (draftOrder != draftOrders.last) const SizedBox(height: 6),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withAlpha(150)),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Clear all drafts'),
                    onPressed: onClearAll,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One draft in the lock warning: its type and number, where it is listed
/// and how many lines it has; clicking it opens the draft.
class _DraftOrderLink extends StatefulWidget {
  final DraftOrder draftOrder;

  final VoidCallback onTap;

  const _DraftOrderLink({required this.draftOrder, required this.onTap});

  @override
  State<_DraftOrderLink> createState() => _DraftOrderLinkState();
}

class _DraftOrderLinkState extends State<_DraftOrderLink> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final draftOrder = widget.draftOrder;

    return Semantics(
      button: true,
      label: 'Open ${draftOrder.typeName} draft #${draftOrder.orderNumber}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: Colors.white.withAlpha(_isHovered ? 50 : 26),
              border: Border.all(
                color: Colors.white.withAlpha(_isHovered ? 130 : 70),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${draftOrder.typeName} draft #${draftOrder.orderNumber}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Open draft',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    decoration: _isHovered
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: Colors.white,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward, size: 16, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Continue (OK while the segment is locked), with a hint only before a pick
/// or while locked.
class _Footer extends StatelessWidget {
  final AppThemeVariant variant;

  final OrderSegment? picked;

  final bool isLocked;

  final VoidCallback onConfirm;

  const _Footer({
    required this.variant,
    required this.picked,
    required this.isLocked,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final picked = this.picked;

    // No line about which articles a picked segment offers.
    final hint = picked == null
        ? 'Pick a segment to continue'
        : isLocked
            ? 'Submit or delete the drafts above to switch segment'
            : null;

    final button = _ContinueButton(
      variant: variant,
      text: isLocked ? 'OK' : 'Continue',
      onPressed: picked == null ? null : onConfirm,
    );

    if (hint == null) {
      return LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 480
            ? button
            : Align(alignment: Alignment.centerRight, child: button),
      );
    }

    final hintText = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          picked == null
              ? Icons.touch_app_outlined
              : isLocked
                  ? Icons.lock_outline
                  : Icons.info_outline,
          size: 16,
          color: Colors.white.withAlpha(200),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            hint,
            style: TextStyle(
              color: Colors.white.withAlpha(220),
              fontSize: 12.5,
            ),
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: hintText),
              const SizedBox(height: 12),
              button,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: hintText),
            const SizedBox(width: 16),
            button,
          ],
        );
      },
    );
  }
}

class _ContinueButton extends StatelessWidget {
  final AppThemeVariant variant;

  final String text;

  final VoidCallback? onPressed;

  const _ContinueButton({
    required this.variant,
    required this.text,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: isEnabled ? 1 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: variant.primaryFill(),
          boxShadow: [
            if (isEnabled)
              BoxShadow(
                color: variant.primary.withAlpha(110),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  if (text == 'Continue') ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward,
                        size: 18, color: Colors.white),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
