import 'dart:math';

import 'package:flutter/material.dart';

/// A vertical scroll that builds only as many rows as fill the window, then
/// adds a page more each time the bottom comes near, with a spinner below
/// the rows while some are still to come. For long tables (DataTable builds
/// every row it is given) that would otherwise stall the screen when opened.
///
/// [builder] gets how many of the [itemCount] rows to build, always the
/// first ones in order.
class PagedScroll extends StatefulWidget {
  const PagedScroll({
    super.key,
    required this.itemCount,
    required this.builder,
    this.rowHeight = 40,
  });

  final int itemCount;

  final Widget Function(BuildContext context, int shownCount) builder;

  /// Height of one row, to work out how many fill the window.
  final double rowHeight;

  @override
  State<PagedScroll> createState() => _PagedScrollState();
}

class _PagedScrollState extends State<PagedScroll> {
  final _scrollController = ScrollController();

  /// Rows built so far; set from the window height on the first build.
  int? _shownCount;

  int _pageSize = 20;

  bool _isLoadingMore = false;

  @override
  void dispose() {
    _scrollController.dispose();

    super.dispose();
  }

  bool get _hasMore => (_shownCount ?? 0) < widget.itemCount;

  /// Adds a page when fewer than a few rows are left below the window, after
  /// the spinner has been drawn, so the scroll itself never waits for it.
  void _maybeLoadMore() {
    if (!mounted ||
        _isLoadingMore ||
        !_hasMore ||
        !_scrollController.hasClients ||
        _scrollController.position.extentAfter > widget.rowHeight * 5) {
      return;
    }

    _isLoadingMore = true;

    Future<void>.delayed(const Duration(milliseconds: 16), () {
      _isLoadingMore = false;

      if (mounted) {
        setState(() => _shownCount = _shownCount! + _pageSize);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // A window's worth of rows, and some more to scroll into.
        _pageSize = max(
          20,
          (constraints.maxHeight / widget.rowHeight).ceil() + 10,
        );

        _shownCount ??= _pageSize;

        final shownCount = min(_shownCount!, widget.itemCount);

        // A taller window, or a page that did not fill it: load on.
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth == 0 &&
                notification.metrics.axis == Axis.vertical) {
              _maybeLoadMore();
            }

            return false;
          },
          child: Scrollbar(
            controller: _scrollController,
            child: SingleChildScrollView(
              controller: _scrollController,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  widget.builder(context, shownCount),
                  if (shownCount < widget.itemCount)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
