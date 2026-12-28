import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/common/payment_log.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialog.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';

/// Pays the selected invoices from the Pay2Corp wallet (guide section 8):
/// balance check, confirm, batch number, `paymentAPI`, status check when
/// the answer is unclear, then the JDE entries (paid or pending only) and
/// the result. Never shows "failed" for an answer it cannot read.
Future<void> payInvoicesFromWallet() async {
  final invoicesController = Get.find<InvoicesController>();

  final customer =
      Get.find<UserController>(tag: 'userController').rxCustomerDetail.value;

  final invoiceInfos = invoicesController.rxSelectedInvoiceInfos.toList();

  final amount = invoicesController.selectedDiscountedAmount;

  if (paise(amount) <= 0) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Nothing to pay',
      message: 'The selected invoices have no amount to pay.',
    );

    return;
  }

  final balance = await whileMoneyMoves(
    'Checking your wallet balance...',
    Pay2CorpService.balance,
  );

  if (balance == null) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Unable to check wallet',
      message: 'The wallet balance could not be read. Please try again.',
    );

    return;
  }

  if (paise(balance) < paise(amount)) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Insufficient wallet balance',
      facts: {
        'Wallet balance': rupees(balance),
        'Amount to pay': rupees(amount),
        'Short by': rupees((paise(amount) - paise(balance)) / 100),
      },
      extra: (context) => PrimaryButton(
        text: 'Top Up',
        iconData: Icons.add_card,
        onPressed: () async {
          Navigator.of(context).pop();

          Get.dialog(const WalletDialog());
        },
      ),
    );

    return;
  }

  final confirmed = await confirmWallet(
    title: 'Pay from Wallet',
    icon: Icons.account_balance_wallet,
    facts: {
      'Invoices': '${invoiceInfos.length}',
      'Wallet balance': rupees(balance),
      'Amount to pay': rupees(amount),
      'Balance after payment': rupees((paise(balance) - paise(amount)) / 100),
    },
    confirmText: 'Pay ${rupees(amount)}',
  );

  if (!confirmed) return;

  final result = await whileMoneyMoves(
    'Paying ${rupees(amount)} from your wallet...',
    () => _pay(
      invoiceInfos: invoiceInfos,
      amount: amount,
      customerNumber: customer.soldToNumber,
      company: customer.companyCode,
    ),
  );

  if (result == null) {
    await showWalletResult(
      kind: WalletResultKind.failed,
      title: 'Could not start payment',
      message: 'No amount was deducted from your wallet. Please try again.',
    );

    return;
  }

  final (status, receiptNumber, jdeSaved) = result;

  final facts = <String, String>{
    'Receipt No': receiptNumber,
    'Amount': rupees(amount),
    if (status.bankRefId != null) 'Bank Ref': status.bankRefId!,
    if (status.p2cTxnId != null) 'Pay2Corp ID': status.p2cTxnId!,
    if (status.message != null) 'Bank message': status.message!,
    if (!jdeSaved &&
        (status.outcome == TxnOutcome.success ||
            status.outcome == TxnOutcome.pending))
      'JDE': 'Not recorded yet. Please share the Receipt No with Vardhman.',
  };

  switch (status.outcome) {
    case TxnOutcome.success:
      // Paid: the list no longer shows them as open.
      invoicesController.rxSelectedInvoiceInfos.clear();

      invoicesController.refreshInvoices();

      // Off the invoice review as well: nothing left to pay there.
      Get.back();

      await showWalletResult(
        kind: WalletResultKind.success,
        title: 'Payment successful',
        message: 'The invoices were paid from your wallet.',
        facts: facts,
      );
    case TxnOutcome.pending:
      invoicesController.refreshInvoices();

      await showWalletResult(
        kind: WalletResultKind.pending,
        title: 'Payment processing',
        message: 'The bank is still processing this payment. Please check '
            'again in a while before paying these invoices again.',
        facts: facts,
      );
    case TxnOutcome.unknown:
      await showWalletResult(
        kind: WalletResultKind.unknown,
        title: 'Status not confirmed',
        message: 'We could not confirm this payment with the bank. Money may '
            'or may not have been deducted. Please check your wallet '
            'statement before paying again.',
        facts: facts,
      );
    case TxnOutcome.failed:
      await showWalletResult(
        kind: WalletResultKind.failed,
        title: 'Payment failed',
        message: _friendlyFailure(status.message),
        facts: facts,
      );
  }
}

/// The payment itself: null when it could not start (no batch number);
/// otherwise the bank's status, the receipt and whether JDE has it.
Future<(TxnStatus, String, bool)?> _pay({
  required List<InvoiceInfo> invoiceInfos,
  required double amount,
  required String customerNumber,
  required String company,
}) async {
  final batchNumber = await Api.fetchPaymentBatchNumber();

  if (batchNumber == null) return null;

  // As the portal's gateway payments: P and the batch number.
  final receiptNumber = 'P$batchNumber';

  final now = DateTime.now();

  final reply = await Pay2CorpService.call(
    'paymentAPI',
    {
      'txn-id': receiptNumber,
      'txn-session-id': receiptNumber,
      'user-code': Pay2CorpConfig.pidUserCode,
      'txn-datetime': bankDateTime(now),
      // A string, as the mobile app sends it.
      'txn-amount': amount.toStringAsFixed(2),
      'txn-for': 'Invoice Payment',
      'additional-param1': receiptNumber,
      'additional-param2': customerNumber,
    },
    logId: receiptNumber,
  );

  var status = _statusOf(reply);

  // Unclear: ask the status API, and once more after 4 s while pending.
  if (status.outcome == TxnOutcome.unknown) {
    final checked = await Pay2CorpService.status(receiptNumber);

    if (checked.outcome != TxnOutcome.unknown) status = checked;
  }

  if (status.outcome == TxnOutcome.pending) {
    await Future<void>.delayed(const Duration(seconds: 4));

    final checked = await Pay2CorpService.status(receiptNumber);

    if (checked.outcome != TxnOutcome.unknown) status = checked;
  }

  logPayment(
    'wallet_payment_outcome',
    receiptNumber: receiptNumber,
    data: {
      'outcome': status.outcome.name,
      'code': status.statusCode,
      'bankRefId': status.bankRefId,
      'p2cTxnId': status.p2cTxnId,
      'message': status.message,
    },
  );

  var jdeSaved = false;

  if (status.outcome == TxnOutcome.success ||
      status.outcome == TxnOutcome.pending) {
    jdeSaved = await _recordInJde(
      invoiceInfos: invoiceInfos,
      batchNumber: batchNumber,
      receiptNumber: receiptNumber,
      customerNumber: customerNumber,
      company: company,
      date: now,
      status: status,
    );
  }

  return (status, receiptNumber, jdeSaved);
}

/// Reads the `paymentAPI` reply. Only bank code 8017 (invalid request)
/// proves no money moved; a JDE error, a timeout or an unclear answer is
/// unknown and goes to the status API.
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

    // Not a clear refusal: the bank may still be working on it.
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
    outcome: outcomeOfCode(code),
    statusCode: code,
    p2cTxnId: clean(message['p2c-txn-id']),
    bankRefId: clean(message['p2c-bank-ref-id']),
    message: clean(message['txn-remarks'] ?? message['remarks']),
  );
}

/// The invoice entries and the request update in JDE, as a gateway payment
/// records them. [status] success: paid (S_P ""); pending: "I".
Future<bool> _recordInJde({
  required List<InvoiceInfo> invoiceInfos,
  required int batchNumber,
  required String receiptNumber,
  required String customerNumber,
  required String company,
  required DateTime date,
  required TxnStatus status,
}) async {
  final isPaid = status.outcome == TxnOutcome.success;

  final entriesCreated = await Api.createInvoicePaymentEntry(
    paymentDetails: invoiceInfos
        .map(
          (invoiceInfo) => {
            'Batch_Number': batchNumber,
            'Company': invoiceInfo.company,
            'Source_Mobile_Portal': 'P',
            'Customer_Number': invoiceInfo.customerNumber,
            'Invoice_Number': invoiceInfo.invoiceNumber,
            'Invoice_Type': invoiceInfo.docType,
            'Invoice_Company': invoiceInfo.company,
            'Receipt_Number': receiptNumber,
            'Payment_Amount': invoiceInfo.status == InvoiceStatus.discounted
                ? invoiceInfo.discountAmount.toStringAsFixed(2)
                : invoiceInfo.openAmount.toStringAsFixed(2),
            'Payment_Reference': '',
            'Payment_Remark': '',
            'Bank_Account': '',
            'Payment_Date': jdeDate(date),
          },
        )
        .toList(),
  );

  if (!entriesCreated) return false;

  return Api.updateInvoicePaymentRequest(
    batchNumber: batchNumber,
    receiptNumber: receiptNumber,
    company: company,
    customerNumber: customerNumber,
    sp: isPaid ? '' : 'I',
    paymentReference: status.bankRefId ?? '',
    paymentRemark: isPaid
        ? 'Paid via Wallet'
        : (status.message ?? 'Wallet payment pending'),
  );
}

String _friendlyFailure(String? bankMessage) {
  final message = bankMessage?.toLowerCase() ?? '';

  if (message.contains('insufficient')) {
    return 'Your wallet balance is not enough for this payment.';
  }

  if (message.contains('inactive') || message.contains('deactivat')) {
    return 'Your wallet (PID) is not active. Please contact Vardhman.';
  }

  return 'The bank did not accept this payment. No amount was deducted.';
}
