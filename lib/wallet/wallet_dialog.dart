import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/date_range_popover.dart';
import 'package:vardhman_b2b/common/liquid_glass.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/orders/order_list_filters.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';
import 'package:vardhman_b2b/wallet/wallet_refund_flow.dart';
import 'package:vardhman_b2b/wallet/wallet_topup.dart';

/// What the Wallet screen reads from the bank, apart from the screen so that
/// it can be tested without it.
class WalletApi {
  const WalletApi();

  Future<({double? balance, String? error})> balance() =>
      Pay2CorpService.balanceOrError();

  Future<({String? code, String? error})> activation() =>
      Pay2CorpService.activationStatus();

  Future<({List<Map<String, Object?>>? rows, String? error})> statement({
    required String apiReqFor,
    required DateTime from,
    required DateTime to,
  }) =>
      Pay2CorpService.statement(apiReqFor: apiReqFor, from: from, to: to);
}

/// The Pay2Corp wallet (side menu > Wallet): balance with refresh, Top Up,
/// Transfer to Bank, and the Statement and Top Up details for a date range
/// (last 30 days at first). Glass panes over the active theme's picture and
/// gradient; the statement on a nearly white one, to stay easy to read.
class WalletDialog extends StatefulWidget {
  const WalletDialog({super.key, this.api = const WalletApi()});

  final WalletApi api;

  @override
  State<WalletDialog> createState() => _WalletDialogState();
}

class _WalletDialogState extends State<WalletDialog> {
  double? _balance;

  bool _balanceLoading = true;

  bool _balanceFailed = false;

  /// Why the balance could not be read.
  String? _balanceError;

  /// Activation status of the PID: code and the bank's error, if any.
  ({String? code, String? error})? _activation;

  @override
  void initState() {
    super.initState();

    _refreshBalance();
  }

  Future<void> _refreshBalance() async {
    setState(() {
      _balanceLoading = true;
      _balanceFailed = false;
    });

    final (balance, activation) = await (
      widget.api.balance(),
      widget.api.activation(),
    ).wait;

    if (!mounted) return;

    setState(() {
      _balance = balance.balance;
      _balanceError = balance.error;
      _activation = activation;
      _balanceLoading = false;
      _balanceFailed = balance.balance == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    final isCompact = context.isCompact;

    final gap = isCompact ? 12.0 : 16.0;

    return WalletDialogFrame(
      icon: Icons.account_balance_wallet,
      title: 'Wallet',
      subtitle: 'PID ${Pay2CorpConfig.pidUserCode}',
      maxWidth: 1040,
      isGlass: true,
      child: SizedBox(
        // All the height there is, up to a comfortable table.
        height: isCompact ? double.infinity : math.min(size.height, 760),
        // One blur shared by every pane.
        child: BackdropGroup(
          child: DefaultTabController(
            length: 2,
            child: Padding(
              padding: EdgeInsets.fromLTRB(gap, 4, gap, gap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: <Widget>[
                  _top(gap),
                  const _GlassTabs(['Statement', 'Top Up details']),
                  Expanded(
                    child: LiquidGlass(
                      colors: const [Color(0xF2FFFFFF), Color(0xE6FFFFFF)],
                      child: TabBarView(
                        children: <Widget>[
                          _StatementTab(
                            api: widget.api,
                            apiReqFor: 'getPIDStatement',
                            columns: _statementColumns,
                          ),
                          _StatementTab(
                            api: widget.api,
                            apiReqFor: 'getTopUpDetails',
                            columns: _topUpColumns,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The balance with the actions beside it, or under it on a phone.
  Widget _top(double gap) {
    final balanceCard = _BalanceCard(
      balance: _balance,
      isLoading: _balanceLoading,
      isFailed: _balanceFailed,
      error: _balanceError,
      activation: _activation,
      onRefresh: _refreshBalance,
    );

    List<Widget> actions({required bool isSmall}) => [
          _ActionTile(
            icon: Icons.add_card,
            title: 'Top Up',
            subtitle: 'Add money from the bank page',
            isSmall: isSmall,
            onTap: startWalletTopUp,
          ),
          if (Pay2CorpConfig.isWalletRefundEnabled)
            _ActionTile(
              icon: Icons.account_balance,
              title: 'Transfer to Bank',
              subtitle: 'Send balance to your bank account',
              isSmall: isSmall,
              onTap: () async {
                final moved = await transferWalletToBank();

                if (moved && mounted) _refreshBalance();
              },
            ),
        ];

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 640
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: <Widget>[
                balanceCard,
                Row(
                  spacing: gap,
                  children: <Widget>[
                    for (final action in actions(isSmall: true))
                      Expanded(child: action),
                  ],
                ),
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: <Widget>[
                  Expanded(flex: 3, child: balanceCard),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: <Widget>[
                        for (final action in actions(isSmall: false))
                          Expanded(child: action),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Statement / Top Up details as a glass pill with a sliding white thumb.
class _GlassTabs extends StatelessWidget {
  const _GlassTabs(this.labels);

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: LiquidGlass(
          radius: 24,
          colors: _clearGlass,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: TabBar(
              dividerColor: Colors.transparent,
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                color: const Color(0xF2FFFFFF),
                borderRadius: BorderRadius.circular(20),
              ),
              splashBorderRadius: BorderRadius.circular(20),
              labelColor: VardhmanColors.darkGrey,
              unselectedLabelColor: Colors.white,
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              labelPadding: const EdgeInsets.symmetric(horizontal: 8),
              tabs: [
                for (final label in labels) Tab(height: 40, text: label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass for white text: darkened enough to read on every theme's picture.
const _clearGlass = [Color(0x33000000), Color(0x4D000000)];

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.isLoading,
    required this.isFailed,
    this.error,
    required this.activation,
    required this.onRefresh,
  });

  final double? balance;

  final bool isLoading;

  final bool isFailed;

  final String? error;

  final ({String? code, String? error})? activation;

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeVariants.current;

    return LiquidGlass(
      radius: 24,
      colors: [
        // The theme's button gradient, deepened so that white reads on it.
        for (final color in theme.primaryGradient)
          Color.lerp(color, Colors.black, .45)!.withValues(alpha: .62),
      ],
      child: Stack(
        children: <Widget>[
          // A large faint wallet in the corner, as on a bank card.
          const Positioned(
            right: -18,
            bottom: -24,
            child: Icon(
              Icons.account_balance_wallet,
              size: 130,
              color: Colors.white10,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
            child: _balanceContent(context),
          ),
        ],
      ),
    );
  }

  Widget _balanceContent(BuildContext context) {
    final hasNoMotion = MediaQuery.disableAnimationsOf(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'WALLET BALANCE',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  letterSpacing: .8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              AnimatedSwitcher(
                duration: Duration(milliseconds: hasNoMotion ? 0 : 300),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: isLoading
                    ? const SizedBox(
                        key: ValueKey('loading'),
                        height: 46,
                        width: 160,
                        child: Center(
                          child: LinearProgressIndicator(
                            color: Colors.white,
                            backgroundColor: Colors.white24,
                            semanticsLabel: 'Loading the balance',
                          ),
                        ),
                      )
                    : SizedBox(
                        key: ValueKey(isFailed ? 'failed' : balance),
                        // As tall as while loading: nothing jumps.
                        height: isFailed ? null : 46,
                        child: isFailed
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: <Widget>[
                                  const Text(
                                    'Unable to fetch wallet balance',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (error != null)
                                    Text(
                                      error!,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              )
                            : FittedBox(
                                // A large balance shrinks, never wraps.
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  rupees(balance ?? 0),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                      ),
              ),
              const SizedBox(height: 10),
              // Room kept while loading.
              Visibility.maintain(
                visible: !isLoading,
                child: _ActivationChip(activation: activation),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Refresh balance and status',
          onPressed: isLoading ? null : onRefresh,
          style: IconButton.styleFrom(
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white38,
          ),
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }
}

/// A Wallet action on glass: icon, title and a line on what it does.
/// [isSmall]: two side by side on a phone, without that line.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isSmall = false,
  });

  final IconData icon;

  final String title;

  final String subtitle;

  final bool isSmall;

  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: LiquidGlass(
        colors: _clearGlass,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSmall ? 10 : 16,
            vertical: 10,
          ),
          child: Row(
            spacing: isSmall ? 8 : 14,
            children: <Widget>[
              Container(
                padding: EdgeInsets.all(isSmall ? 8 : 10),
                decoration: BoxDecoration(
                  gradient: ThemeVariants.current.primaryFill(),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white38),
                ),
                child: Icon(icon, color: Colors.white, size: isSmall ? 18 : 22),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isSmall ? 13 : 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isSmall)
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
              if (!isSmall)
                const Icon(Icons.chevron_right, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

/// The PID's activation status (getPayerActivationStatus) on the balance
/// card: a coloured dot and its name.
class _ActivationChip extends StatelessWidget {
  const _ActivationChip({required this.activation});

  final ({String? code, String? error})? activation;

  @override
  Widget build(BuildContext context) {
    final code = activation?.code;

    final (label, color) = switch (code) {
      '3' => ('Active', Colors.greenAccent.shade400),
      '0' => ('New (not yet active)', Colors.amberAccent),
      '4' => ('Deactivated', Colors.orangeAccent),
      '5' => ('Permanently closed', Colors.grey.shade300),
      null => ('Status not available', Colors.white54),
      _ => ('Status $code', Colors.white54),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: <Widget>[
          Icon(Icons.circle, size: 10, color: color),
          Flexible(
            child: Text(
              'PID status: $label',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A column of a statement table: its title, how wide (flex) and its text
/// from a row.
typedef _Column = (String, int, String Function(Map<String, Object?> row));

String _text(Map<String, Object?> row, String key) => clean(row[key]) ?? '';

String _amount(Map<String, Object?> row, String key) {
  final value = double.tryParse(_text(row, key));

  return value == null || value == 0 ? _text(row, key) : rupees(value);
}

final List<_Column> _statementColumns = <_Column>[
  ('Date time', 3, (row) => _text(row, 'txnDateTime')),
  ('Type', 2, (row) => _text(row, 'txnType')),
  (
    'Credit',
    2,
    (row) => (double.tryParse(_text(row, 'deposit')) ?? 0) > 0
        ? _amount(row, 'deposit')
        : ''
  ),
  (
    'Debit',
    2,
    (row) => (double.tryParse(_text(row, 'withdrawals')) ?? 0) > 0
        ? _amount(row, 'withdrawals')
        : ''
  ),
  ('Balance', 3, (row) => _amount(row, 'pidBalance')),
  ('Merchant Txn ID', 3, (row) => _text(row, 'merchantTxnId')),
  ('UTR', 3, (row) => _text(row, 'utrNumber')),
  ('Remarks', 3, (row) => _text(row, 'remarks')),
];

final List<_Column> _topUpColumns = <_Column>[
  ('Date time', 3, (row) => _text(row, 'topup-date-time')),
  ('Amount', 2, (row) => _amount(row, 'amount')),
  ('UTR No', 3, (row) => _text(row, 'utr-no')),
];

/// Statement or Top Up details for a date range picked by the user.
class _StatementTab extends StatefulWidget {
  const _StatementTab({
    required this.api,
    required this.apiReqFor,
    required this.columns,
  });

  final WalletApi api;

  final String apiReqFor;

  final List<_Column> columns;

  @override
  State<_StatementTab> createState() => _StatementTabState();
}

class _StatementTabState extends State<_StatementTab>
    with AutomaticKeepAliveClientMixin {
  late DateTimeRange _range = DateTimeRange(
    start: DateUtils.dateOnly(
      OrderDateRange.lastThirtyDays.startDate(DateTime.now()),
    ),
    end: DateUtils.dateOnly(DateTime.now()),
  );

  List<Map<String, Object?>>? _rows;

  String? _error;

  bool _loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();

    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await widget.api.statement(
      apiReqFor: widget.apiReqFor,
      from: _range.start,
      to: _range.end,
    );

    if (!mounted) return;

    setState(() {
      _loading = false;
      _rows = result.rows;
      _error = result.rows == null
          ? (result.error ?? 'Unable to fetch statement')
          : null;
    });
  }

  /// [context]: of the date button, which the calendar opens under.
  Future<void> _pickRange(BuildContext context) async {
    final picked = await showDateRangePopover(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialRange: _range,
    );

    if (picked == null || picked == _range || !mounted) return;

    _range = picked;

    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final format = DateFormat('dd MMM yyyy');

    final rows = _rows ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Flexible(
                child: Builder(
                  builder: (context) => OutlinedButton.icon(
                    onPressed: _loading ? null : () => _pickRange(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: VardhmanColors.darkGrey,
                      iconColor: VardhmanColors.red,
                      minimumSize: const Size(0, 44),
                      side: const BorderSide(color: Color(0x33000000)),
                    ),
                    icon: const Icon(Icons.date_range, size: 18),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${format.format(_range.start)} - ${format.format(_range.end)}',
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: ThreadLoader())
              : _error != null
                  ? _EmptyState(
                      icon: Icons.cloud_off,
                      text: _error!,
                      color: VardhmanColors.error,
                      onRetry: _load,
                    )
                  : rows.isEmpty
                      ? const _EmptyState(
                          icon: Icons.receipt_long,
                          text: 'No entries for these dates',
                        )
                      : context.isCompact
                          ? _Cards(columns: widget.columns, rows: rows)
                          : _Table(columns: widget.columns, rows: rows),
        ),
      ],
    );
  }
}

/// Columns with money: right-aligned, digits under each other.
const _moneyColumns = {'Credit', 'Debit', 'Balance', 'Amount'};

Color? _moneyColor(String column) => switch (column) {
      'Credit' => VardhmanColors.green,
      'Debit' => VardhmanColors.error,
      _ => null,
    };

class _Table extends StatelessWidget {
  const _Table({required this.columns, required this.rows});

  final List<_Column> columns;

  final List<Map<String, Object?>> rows;

  @override
  Widget build(BuildContext context) {
    Widget line(List<String> texts, {bool isHeader = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 20,
          children: <Widget>[
            for (final (index, (title, flex, _)) in columns.indexed)
              Expanded(
                flex: flex,
                child: SelectableText(
                  texts[index],
                  textAlign: _moneyColumns.contains(title)
                      ? TextAlign.right
                      : TextAlign.left,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isHeader || _moneyColumns.contains(title)
                        ? FontWeight.w600
                        : FontWeight.normal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color:
                        isHeader ? VardhmanColors.darkGrey : _moneyColor(title),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // Wide enough for every column; scrolls sideways on a narrow window.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(960, constraints.maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ColoredBox(
                color: VardhmanColors.dividerGrey.withValues(alpha: .7),
                child: line(
                  [for (final column in columns) column.$1],
                  isHeader: true,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Color(0x14000000)),
                  itemBuilder: (context, index) => line(
                    [for (final column in columns) column.$3(rows[index])],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The table on a phone: one entry under the other, with everything the
/// table shows and no sideways scrolling.
class _Cards extends StatelessWidget {
  const _Cards({required this.columns, required this.rows});

  final List<_Column> columns;

  final List<Map<String, Object?>> rows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      itemCount: rows.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: Color(0x1F000000)),
      itemBuilder: (context, index) => _card(rows[index]),
    );
  }

  Widget _card(Map<String, Object?> row) {
    final texts = {
      for (final (title, _, text) in columns)
        if (text(row).isNotEmpty) title: text(row),
    };

    // The amount and the kind of entry on top, the rest below.
    final amountOf =
        ['Credit', 'Debit', 'Amount'].where(texts.containsKey).firstOrNull;

    final amount = texts.remove(amountOf);

    final type = texts.remove('Type') ?? amountOf ?? '';

    final dateTime = texts.remove('Date time') ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      type,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(dateTime, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              if (amount != null)
                Text(
                  // Not by colour alone.
                  switch (amountOf) {
                    'Credit' => '+ $amount',
                    'Debit' => '− $amount',
                    _ => amount,
                  },
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _moneyColor(amountOf!),
                  ),
                ),
            ],
          ),
          for (final MapEntry(key: title, value: text) in texts.entries)
            SelectableText(
              '$title: $text',
              style: const TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
            ),
        ],
      ),
    );
  }
}

/// An icon and a line in place of the table: nothing to show, or an error
/// with Retry.
class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.text,
    this.color,
    this.onRetry,
  });

  final IconData icon;

  final String text;

  final Color? color;

  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: <Widget>[
            Icon(icon, size: 44, color: color ?? Colors.grey.shade400),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: color ?? VardhmanColors.darkGrey),
            ),
            if (onRetry != null)
              SecondaryButton(
                text: 'Retry',
                iconData: Icons.refresh,
                onPressed: onRetry,
              ),
          ],
        ),
      ),
    );
  }
}
