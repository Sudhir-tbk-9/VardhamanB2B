import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/orders/order_list_filters.dart';

/// Quick ranges up to [today]: those of the order screens, and this and the
/// last calendar month.
List<(String, DateTimeRange)> quickDateRanges(DateTime today) {
  final day = DateUtils.dateOnly(today);

  return [
    for (final range in OrderDateRange.values)
      (
        range.label,
        DateTimeRange(start: DateUtils.dateOnly(range.startDate(day)), end: day)
      ),
    (
      'This Month',
      DateTimeRange(start: DateTime(day.year, day.month), end: day)
    ),
    (
      'Last Month',
      DateTimeRange(
        start: DateTime(day.year, day.month - 1),
        end: DateTime(day.year, day.month, 0),
      )
    ),
  ];
}

/// Picks a date range in a small panel under the widget [context] belongs to
/// (centred on a phone): a quick range at one click, or the first and last
/// day in a month calendar. Null when closed without picking.
///
/// In place of Flutter's showDateRangePicker, which fills the screen.
Future<DateTimeRange?> showDateRangePopover({
  required BuildContext context,
  required DateTimeRange initialRange,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final box = context.findRenderObject()! as RenderBox;

  final anchor = box.localToGlobal(Offset.zero) & box.size;

  return showGeneralDialog<DateTimeRange>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close the calendar',
    barrierColor: context.isCompact ? Colors.black38 : Colors.transparent,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160),
    transitionBuilder: (context, animation, _, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);

      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -.015), end: Offset.zero)
              .animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (context, _, __) => SafeArea(
      child: CustomSingleChildLayout(
        delegate: _PopoverLayout(anchor, isCentred: context.isCompact),
        child: _DateRangePanel(
          initialRange: initialRange,
          firstDate: DateUtils.dateOnly(firstDate),
          lastDate: DateUtils.dateOnly(lastDate),
        ),
      ),
    ),
  );
}

/// Under the anchor; above it when there is only room there; otherwise as
/// low as the window allows.
class _PopoverLayout extends SingleChildLayoutDelegate {
  const _PopoverLayout(this.anchor, {required this.isCentred});

  final Rect anchor;

  final bool isCentred;

  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(_margin, size.width - childSize.width - _margin);
    final maxY = math.max(_margin, size.height - childSize.height - _margin);

    if (isCentred) {
      return Offset(
        (size.width - childSize.width) / 2,
        (size.height - childSize.height) / 2,
      );
    }

    final below = anchor.bottom + 6;
    final above = anchor.top - 6 - childSize.height;

    return Offset(
      anchor.left.clamp(_margin, maxX),
      below <= maxY
          ? below
          : above >= _margin
              ? above
              : maxY,
    );
  }

  @override
  bool shouldRelayout(_PopoverLayout oldDelegate) =>
      oldDelegate.anchor != anchor || oldDelegate.isCentred != isCentred;
}

class _DateRangePanel extends StatefulWidget {
  const _DateRangePanel({
    required this.initialRange,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTimeRange initialRange;

  final DateTime firstDate;

  final DateTime lastDate;

  @override
  State<_DateRangePanel> createState() => _DateRangePanelState();
}

class _DateRangePanelState extends State<_DateRangePanel> {
  static const _cell = 38.0;

  late DateTime _start = DateUtils.dateOnly(widget.initialRange.start);

  /// Null once a first day is picked, until the last one is.
  late DateTime? _end = DateUtils.dateOnly(widget.initialRange.end);

  /// The day under the mouse, to show the range it would give.
  DateTime? _hovered;

  /// The month shown, its first day.
  late DateTime _month = DateTime(_end!.year, _end!.month);

  /// The months of a year are shown in place of the days.
  bool _isPickingMonth = false;

  bool _isAllowed(DateTime day) =>
      !day.isBefore(widget.firstDate) && !day.isAfter(widget.lastDate);

  bool _hasMonth(DateTime month) =>
      !DateTime(month.year, month.month + 1, 0).isBefore(widget.firstDate) &&
      !month.isAfter(widget.lastDate);

  bool _hasYear(int year) =>
      year >= widget.firstDate.year && year <= widget.lastDate.year;

  void _pick(DateTime day) {
    setState(() {
      // A first day, or one before it: starts over from there.
      if (_end != null || day.isBefore(_start)) {
        _start = day;
        _end = null;
      } else {
        _end = day;
      }
    });
  }

  void _apply(DateTimeRange range) => Navigator.of(context).pop(range);

  @override
  Widget build(BuildContext context) {
    final isCompact = context.isCompact;

    final calendar = SizedBox(
      width: _cell * 7,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _calendarHeader(),
          // One height for every month, and for the months of a year.
          SizedBox(
            height: 26 + _cell * 6,
            child: _isPickingMonth ? _months() : _days(),
          ),
        ],
      ),
    );

    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: Colors.black54,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (isCompact) ...[
                SizedBox(
                  width: _cell * 7 + 24,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _quickRanges(isChip: true),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: calendar,
                ),
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Container(
                        width: 148,
                        color: VardhmanColors.dividerGrey.withValues(alpha: .4),
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 2,
                          children: _quickRanges(isChip: false),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                        child: calendar,
                      ),
                    ],
                  ),
                ),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _quickRanges({required bool isChip}) {
    return [
      for (final (label, range) in quickDateRanges(widget.lastDate))
        Builder(
          builder: (context) {
            final isSelected = range.start == _start && range.end == _end;

            return Semantics(
              button: true,
              selected: isSelected,
              child: Material(
                color: isSelected
                    ? VardhmanColors.red
                    : isChip
                        ? VardhmanColors.dividerGrey.withValues(alpha: .6)
                        : Colors.transparent,
                borderRadius: BorderRadius.circular(isChip ? 18 : 10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _apply(range),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: isChip ? 9 : 10,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color:
                            isSelected ? Colors.white : VardhmanColors.darkGrey,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ];
  }

  Widget _calendarHeader() {
    final previous = _isPickingMonth
        ? DateTime(_month.year - 1, _month.month)
        : DateTime(_month.year, _month.month - 1);

    final next = _isPickingMonth
        ? DateTime(_month.year + 1, _month.month)
        : DateTime(_month.year, _month.month + 1);

    bool isShown(DateTime month) =>
        _isPickingMonth ? _hasYear(month.year) : _hasMonth(month);

    Widget arrow(IconData icon, String tooltip, DateTime month) => IconButton(
          tooltip: tooltip,
          onPressed:
              isShown(month) ? () => setState(() => _month = month) : null,
          icon: Icon(icon),
        );

    final unit = _isPickingMonth ? 'year' : 'month';

    return Row(
      children: <Widget>[
        arrow(Icons.chevron_left, 'Previous $unit', previous),
        Expanded(
          child: TextButton(
            onPressed: () => setState(() => _isPickingMonth = !_isPickingMonth),
            style: TextButton.styleFrom(
              foregroundColor: VardhmanColors.darkGrey,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                  child: Text(
                    _isPickingMonth
                        ? '${_month.year}'
                        : DateFormat('MMMM yyyy').format(_month),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  _isPickingMonth ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
        arrow(Icons.chevron_right, 'Next $unit', next),
      ],
    );
  }

  Widget _months() {
    return GridView.count(
      crossAxisCount: 3,
      childAspectRatio: 1.6,
      physics: const NeverScrollableScrollPhysics(),
      children: <Widget>[
        for (var month = 1; month <= 12; month++)
          TextButton(
            onPressed: _hasMonth(DateTime(_month.year, month))
                ? () => setState(() {
                      _month = DateTime(_month.year, month);
                      _isPickingMonth = false;
                    })
                : null,
            style: TextButton.styleFrom(
              foregroundColor: month == _month.month
                  ? VardhmanColors.red
                  : VardhmanColors.darkGrey,
            ),
            child: Text(DateFormat('MMM').format(DateTime(2000, month))),
          ),
      ],
    );
  }

  Widget _days() {
    final localizations = MaterialLocalizations.of(context);

    final offset =
        DateUtils.firstDayOffset(_month.year, _month.month, localizations);

    final count = DateUtils.getDaysInMonth(_month.year, _month.month);

    return Column(
      children: <Widget>[
        SizedBox(
          height: 26,
          child: Row(
            children: <Widget>[
              for (var i = 0; i < 7; i++)
                SizedBox(
                  width: _cell,
                  child: Text(
                    localizations.narrowWeekdays[
                        (localizations.firstDayOfWeekIndex + i) % 7],
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // The arrow keys move between the days; on the web they scroll.
        Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowLeft):
                DirectionalFocusIntent(TraversalDirection.left),
            SingleActivator(LogicalKeyboardKey.arrowRight):
                DirectionalFocusIntent(TraversalDirection.right),
            SingleActivator(LogicalKeyboardKey.arrowUp):
                DirectionalFocusIntent(TraversalDirection.up),
            SingleActivator(LogicalKeyboardKey.arrowDown):
                DirectionalFocusIntent(TraversalDirection.down),
          },
          child: MouseRegion(
            onExit: (_) => setState(() => _hovered = null),
            child: Column(
              children: <Widget>[
                for (var week = 0; week * 7 < offset + count; week++)
                  Row(
                    children: <Widget>[
                      for (var i = week * 7; i < week * 7 + 7; i++)
                        i < offset || i >= offset + count
                            ? const SizedBox.square(dimension: _cell)
                            : _day(
                                DateTime(
                                  _month.year,
                                  _month.month,
                                  i - offset + 1,
                                ),
                              ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _day(DateTime day) {
    final primary = VardhmanColors.red;

    final isAllowed = _isAllowed(day);

    // While the last day is open, the range up to the mouse.
    final hovered = _hovered;
    final end =
        _end ?? (hovered != null && hovered.isAfter(_start) ? hovered : _start);

    final isStart = day == _start;
    final isEnd = day == end;
    final isBetween = day.isAfter(_start) && day.isBefore(end);
    final isPicked = isStart || (isEnd && _end != null);

    const round = Radius.circular(_cell / 2);

    return SizedBox.square(
      // Its own cell: another month's day there would fade into it.
      key: ValueKey(day),
      dimension: _cell,
      child: DecoratedBox(
        // The band that joins the days of the range.
        decoration: BoxDecoration(
          color: _start != end && (isStart || isEnd || isBetween)
              ? primary.withValues(alpha: .13)
              : null,
          borderRadius: BorderRadius.horizontal(
            left: isStart || day.weekday == _firstWeekday ? round : Radius.zero,
            right: isEnd || day.weekday == _lastWeekday ? round : Radius.zero,
          ),
        ),
        child: Semantics(
          button: isAllowed,
          enabled: isAllowed,
          selected: isPicked || isBetween,
          label: DateFormat('d MMMM yyyy').format(day),
          excludeSemantics: true,
          onTap: isAllowed ? () => _pick(day) : null,
          child: Material(
            color: isPicked ? primary : Colors.transparent,
            shape: CircleBorder(
              side: DateUtils.isSameDay(day, DateTime.now())
                  ? BorderSide(color: primary, width: 1.3)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: isAllowed ? () => _pick(day) : null,
              onHover: (isOver) {
                if (isOver) setState(() => _hovered = day);
              },
              focusColor: primary.withValues(alpha: .3),
              child: Center(
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isPicked ? FontWeight.w700 : FontWeight.w500,
                    color: isPicked
                        ? Colors.white
                        : isAllowed
                            ? VardhmanColors.darkGrey
                            : const Color(0xFFB6BBC2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [DateTime.weekday] (Monday 1 to Sunday 7) of the first column.
  int get _firstWeekday {
    final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;

    return index == 0 ? 7 : index;
  }

  int get _lastWeekday => _firstWeekday == 1 ? 7 : _firstWeekday - 1;

  Widget _footer() {
    final format = DateFormat('dd MMM yyyy');

    final end = _end;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 12, 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x1A000000))),
      ),
      child: Row(
        spacing: 8,
        children: <Widget>[
          // No width of its own: the panel is as wide as the calendar.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${format.format(_start)} - '
                  '${end == null ? '...' : format.format(end)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  end == null
                      ? 'Pick the last day'
                      : _dayCount(end.difference(_start)),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          PrimaryButton(
            text: 'Apply',
            onPressed: end == null
                ? null
                : () async => _apply(DateTimeRange(start: _start, end: end)),
          ),
        ],
      ),
    );
  }

  static String _dayCount(Duration difference) {
    // Rounded: a day is an hour shorter or longer where clocks change.
    final days = (difference.inHours / 24).round() + 1;

    return days == 1 ? '1 day' : '$days days';
  }
}
