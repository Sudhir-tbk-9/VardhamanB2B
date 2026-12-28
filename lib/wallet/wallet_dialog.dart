import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';
import 'package:vardhman_b2b/wallet/wallet_refund_flow.dart';
import 'package:vardhman_b2b/wallet/wallet_topup.dart';

/// The Pay2Corp wallet (side menu > Wallet): balance with refresh, Top Up,
/// Transfer to Bank, and the Statement and Top Up details for a date range
/// (last 30 days at first).
class WalletDialog extends StatefulWidget {
  const WalletDialog({super.key});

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
      Pay2CorpService.balanceOrError(),
      Pay2CorpService.activationStatus(),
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

    return WalletDialogFrame(
      icon: Icons.account_balance_wallet,
      title: 'Wallet',
      subtitle: 'PID ${Pay2CorpConfig.pidUserCode}',
      maxWidth: 980,
      child: SizedBox(
        height: size.height * .8,
        child: DefaultTabController(
          length: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final balanceCard = _BalanceCard(
                      balance: _balance,
                      isLoading: _balanceLoading,
                      isFailed: _balanceFailed,
                      error: _balanceError,
                      activation: _activation,
                      onRefresh: _refreshBalance,
                    );

                    final actions = Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: <Widget>[
                        _ActionTile(
                          icon: Icons.add_card,
                          title: 'Top Up',
                          subtitle: 'Add money from the bank page',
                          onTap: startWalletTopUp,
                        ),
                        if (Pay2CorpConfig.isWalletRefundEnabled)
                          _ActionTile(
                            icon: Icons.account_balance,
                            title: 'Transfer to Bank',
                            subtitle: 'Send balance to your bank account',
                            onTap: () async {
                              final moved = await transferWalletToBank();

                              if (moved) _refreshBalance();
                            },
                          ),
                      ],
                    );

                    if (constraints.maxWidth < 640) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: <Widget>[balanceCard, actions],
                      );
                    }

                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 16,
                        children: <Widget>[
                          Expanded(flex: 3, child: balanceCard),
                          Expanded(flex: 2, child: actions),
                        ],
                      ),
                    );
                  },
                ),
              ),
              TabBar(
                labelColor: VardhmanColors.red,
                indicatorColor: VardhmanColors.red,
                unselectedLabelColor: VardhmanColors.darkGrey,
                tabs: const <Tab>[
                  Tab(text: 'Statement'),
                  Tab(text: 'Top Up details'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: <Widget>[
                    _StatementTab(
                      apiReqFor: 'getPIDStatement',
                      columns: _statementColumns,
                    ),
                    _StatementTab(
                      apiReqFor: 'getTopUpDetails',
                      columns: _topUpColumns,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: theme.primaryFill(),
        borderRadius: BorderRadius.circular(16),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: theme.primary.withValues(alpha: .3),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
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
            child: _balanceContent(),
          ),
        ],
      ),
    );
  }

  Widget _balanceContent() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'WALLET BALANCE  ·  PID ${Pay2CorpConfig.pidUserCode}',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  letterSpacing: .8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              if (isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: SizedBox(
                    width: 160,
                    child: LinearProgressIndicator(
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                )
              else
                Text(
                  isFailed
                      ? 'Unable to fetch wallet balance'
                      : rupees(balance ?? 0),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isFailed ? 15 : 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (isFailed && error != null) ...[
                const SizedBox(height: 4),
                Text(
                  error!,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              if (!isLoading) _ActivationChip(activation: activation),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Refresh balance and status',
          onPressed: isLoading ? null : onRefresh,
          icon: const Icon(Icons.refresh, color: Colors.white),
        ),
      ],
    );
  }
}

/// A Wallet action: icon, title and a line on what it does.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;

  final String title;

  final String subtitle;

  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    final primary = ThemeVariants.current.primary;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE6E6E6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            spacing: 12,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: .1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: primary, size: 22),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: VardhmanColors.darkGrey,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: VardhmanColors.darkGrey),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(20),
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
  ('Balance', 2, (row) => _amount(row, 'pidBalance')),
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
  const _StatementTab({required this.apiReqFor, required this.columns});

  final String apiReqFor;

  final List<_Column> columns;

  @override
  State<_StatementTab> createState() => _StatementTabState();
}

class _StatementTabState extends State<_StatementTab>
    with AutomaticKeepAliveClientMixin {
  late DateTimeRange _range = DateTimeRange(
    start:
        DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 30)),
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

    final result = await Pay2CorpService.statement(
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

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _range,
    );

    if (picked == null) return;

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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: _loading ? null : _pickRange,
                icon: const Icon(Icons.date_range, size: 18),
                label: Text(
                  '${format.format(_range.start)} - ${format.format(_range.end)}',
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
                      color: VardhmanColors.red,
                      onRetry: _load,
                    )
                  : rows.isEmpty
                      ? const _EmptyState(
                          icon: Icons.receipt_long,
                          text: 'No entries for these dates',
                        )
                      : _Table(columns: widget.columns, rows: rows),
        ),
      ],
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.columns, required this.rows});

  final List<_Column> columns;

  final List<Map<String, Object?>> rows;

  @override
  Widget build(BuildContext context) {
    Color? colorOf(String column, bool isHeader) {
      if (isHeader) return VardhmanColors.darkGrey;
      if (column == 'Credit') return VardhmanColors.green;
      if (column == 'Debit') return VardhmanColors.red;

      return null;
    }

    Widget line(List<String> texts, {bool isHeader = false, int index = 0}) {
      return Container(
        color: isHeader || index.isEven ? null : const Color(0xFFFAFAFA),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: <Widget>[
            for (var i = 0; i < columns.length; i++)
              Expanded(
                flex: columns[i].$2,
                child: SelectableText(
                  texts[i],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isHeader ||
                            columns[i].$1 == 'Credit' ||
                            columns[i].$1 == 'Debit'
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: colorOf(columns[i].$1, isHeader),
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
          width: constraints.maxWidth < 900 ? 900 : constraints.maxWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ColoredBox(
                color: VardhmanColors.dividerGrey,
                child: line(
                  [for (final column in columns) column.$1],
                  isHeader: true,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) => line(
                    [for (final column in columns) column.$3(rows[index])],
                    index: index,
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
