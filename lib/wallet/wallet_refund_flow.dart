import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';

/// localStorage key of a transfer sent but not settled: [txnId, amount].
/// Saved before sending, so a payout is never sent twice.
String get _pendingKey => 'wallet_refund_pending_${Pay2CorpConfig.pidUserCode}';

/// Wallet > Transfer to Bank (guide section 9). Settles an earlier pending
/// transfer first; then balance and the default verified bank account,
/// amount, confirm, pending saved, `refundR`, status check when unclear,
/// result. True when the balance may have changed.
Future<bool> transferWalletToBank() async {
  final settled = await _settlePending();

  if (settled != null) return settled;

  final (balance, accounts) = await whileMoneyMoves(
    'Checking your wallet...',
    () async {
      final results = await Future.wait<Object?>([
        Pay2CorpService.balance(),
        Pay2CorpService.defaultAccount(),
      ]);

      return (
        results[0] as double?,
        results[1] as ({bool read, BankAccount? account}),
      );
    },
  );

  if (balance == null || !accounts.read) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Unable to check wallet',
      message: 'The wallet balance or bank account could not be read. '
          'Please try again.',
    );

    return false;
  }

  if (paise(balance) <= 0) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Wallet is empty',
      message: 'There is no balance to transfer.',
    );

    return false;
  }

  final account = accounts.account;

  if (account == null) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'No verified bank account',
      message: 'The wallet has no default, verified bank account to '
          'transfer to. Please contact Vardhman.',
    );

    return false;
  }

  final amount = await _askAmount(balance);

  if (amount == null) return false;

  final confirmed = await confirmWallet(
    title: 'Transfer to Bank',
    icon: Icons.account_balance,
    facts: {
      'Amount': rupees(amount),
      'To': '${account.bankName} ${account.masked}',
      'IFSC': account.ifsc,
      'Balance after': rupees((paise(balance) - paise(amount)) / 100),
    },
    confirmText: 'Transfer ${rupees(amount)}',
  );

  if (!confirmed) return false;

  final txnId = newTxnId('RF');

  // Saved first: if this cannot be saved, nothing is sent.
  if (!_savePending(txnId, amount)) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Could not start transfer',
      message: 'Nothing was transferred. Please try again.',
    );

    return false;
  }

  final status = await whileMoneyMoves(
    'Transferring ${rupees(amount)} to your bank...',
    () => _send(txnId, amount),
  );

  if (status.outcome != TxnOutcome.pending) _clearPending();

  await _showResult(status, txnId, amount);

  return true;
}

Future<TxnStatus> _send(String txnId, double amount) async {
  final reply = await Pay2CorpService.call(
    'refundR',
    {
      'txn-id': txnId,
      'txn-session-id': txnId,
      'user-code': Pay2CorpConfig.pidUserCode,
      'txn-datetime': bankDateTime(),
      'txn-for': 'Refund',
      'txn-amount': amount.toStringAsFixed(2),
    },
    logId: txnId,
  );

  var status = _statusOf(reply);

  if (status.outcome == TxnOutcome.unknown) {
    status = await Pay2CorpService.status(txnId, isRefund: true);

    // Still unreadable: kept as pending, checked again next time.
    if (status.outcome == TxnOutcome.unknown) {
      status = const TxnStatus(outcome: TxnOutcome.pending);
    }
  }

  return status;
}

TxnStatus _statusOf(Pay2CorpReply reply) {
  if (!reply.reachedJde || reply.jdeStatus == 'ERROR') {
    return reply.rawText.contains('8017')
        ? TxnStatus(
            outcome: TxnOutcome.failed,
            message: reply.errorMessage ?? 'Invalid request (8017)',
          )
        : TxnStatus.unknown;
  }

  if (reply.isBankError) {
    final message = reply.errorMessage?.toLowerCase() ?? '';

    final isUnclear = <String>[
      'duplicate',
      'timeout',
      'time out',
      'pending',
      'process'
    ].any(message.contains);

    return TxnStatus(
      outcome: isUnclear ? TxnOutcome.unknown : TxnOutcome.failed,
      message: reply.errorMessage,
    );
  }

  final message = reply.message;

  if (message == null) return TxnStatus.unknown;

  final code = clean(message['p2c-txn-status']);

  return TxnStatus(
    outcome: outcomeOfCode(code, isRefund: true),
    statusCode: code,
    p2cTxnId: clean(message['p2c-txn-id']),
    message: clean(message['txn-remarks'] ?? message['remarks']),
    details: {
      if (clean(message['beneficiary-account-name']) != null)
        'Beneficiary': clean(message['beneficiary-account-name'])!,
      if (clean(message['beneficiary-account-no']) != null)
        'Account': maskAccount(clean(message['beneficiary-account-no'])),
      if (clean(message['beneficiary-bank-ifsc-code']) != null)
        'IFSC': clean(message['beneficiary-bank-ifsc-code'])!,
    },
  );
}

Future<void> _showResult(TxnStatus status, String txnId, double amount) {
  final facts = <String, String>{
    'Transaction ID': txnId,
    'Amount': rupees(amount),
    if (status.p2cTxnId != null) 'Pay2Corp ID': status.p2cTxnId!,
    ...status.details,
    if (status.message != null) 'Bank message': status.message!,
  };

  return switch (status.outcome) {
    TxnOutcome.success => showWalletResult(
        kind: WalletResultKind.success,
        title: 'Transfer successful',
        message: 'The amount was sent to your bank account.',
        facts: facts,
      ),
    TxnOutcome.failed => showWalletResult(
        kind: WalletResultKind.failed,
        title: 'Transfer failed',
        message: 'The bank did not accept this transfer.',
        facts: facts,
      ),
    _ => showWalletResult(
        kind: WalletResultKind.pending,
        title: 'Transfer processing',
        message: 'The bank has not confirmed this transfer yet. It is '
            'checked again the next time you open Transfer to Bank.',
        facts: facts,
      ),
  };
}

/// An earlier transfer still pending: checks it. Null when there was none
/// (go on); otherwise the transfer flow stops here (true: shown a result).
Future<bool?> _settlePending() async {
  final pending = _readPending();

  if (pending == null) return null;

  final (txnId, amount) = pending;

  final status = await whileMoneyMoves(
    'Checking your earlier transfer...',
    () => Pay2CorpService.status(txnId, isRefund: true),
  );

  if (status.outcome == TxnOutcome.pending ||
      status.outcome == TxnOutcome.unknown) {
    await showWalletResult(
      kind: WalletResultKind.pending,
      title: 'Earlier transfer still processing',
      message: 'A new transfer can be made once the bank has confirmed the '
          'earlier one.',
      facts: {'Transaction ID': txnId, 'Amount': rupees(amount)},
    );

    return true;
  }

  _clearPending();

  await _showResult(status, txnId, amount);

  return true;
}

(String, double)? _readPending() {
  try {
    final json = html.window.localStorage[_pendingKey];

    if (json == null) return null;

    final list = jsonDecode(json) as List;

    return ('${list[0]}', (list[1] as num).toDouble());
  } catch (e) {
    log('wallet refund pending read error - $e');

    return null;
  }
}

bool _savePending(String txnId, double amount) {
  try {
    html.window.localStorage[_pendingKey] = jsonEncode([txnId, amount]);

    return html.window.localStorage[_pendingKey] != null;
  } catch (e) {
    log('wallet refund pending save error - $e');

    return false;
  }
}

void _clearPending() {
  try {
    html.window.localStorage.remove(_pendingKey);
  } catch (e) {
    log('wallet refund pending clear error - $e');
  }
}

/// The amount to transfer: up to 2 decimals, above 0, at most [balance].
Future<double?> _askAmount(double balance) {
  final controller = TextEditingController();

  String? errorOf(String text) {
    if (text.trim().isEmpty) return null;

    if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(text.trim())) {
      return 'Enter an amount with up to 2 decimals';
    }

    final value = double.parse(text.trim());

    if (paise(value) <= 0) return 'Enter an amount above 0';

    if (paise(value) > paise(balance)) {
      return 'More than the wallet balance ${rupees(balance)}';
    }

    return null;
  }

  return Get.dialog<double>(
    WalletDialogFrame(
      icon: Icons.account_balance,
      title: 'Transfer to Bank',
      subtitle: 'Wallet balance ${rupees(balance)}',
      maxWidth: 420,
      child: StatefulBuilder(
        builder: (context, setState) {
          final text = controller.text;
          final error = errorOf(text);
          final isValid = text.trim().isNotEmpty && error == null;

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: <Widget>[
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Amount (₹)',
                    errorText: error,
                    border: const OutlineInputBorder(),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: PrimaryButton(
                    text: 'Continue',
                    iconData: Icons.arrow_forward,
                    onPressed: isValid
                        ? () async =>
                            Navigator.of(context).pop(double.parse(text.trim()))
                        : null,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
