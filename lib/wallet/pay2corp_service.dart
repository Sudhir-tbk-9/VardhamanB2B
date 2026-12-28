import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/common/payment_log.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';

/// Date and time in a bank request: `dd/MM/yyyy HH:mm:ss`.
String bankDateTime([DateTime? at]) =>
    DateFormat('dd/MM/yyyy HH:mm:ss').format(at ?? DateTime.now());

/// Date in a statement range or a date of birth: `dd/MM/yyyy`.
String bankDate(DateTime date) => DateFormat('dd/MM/yyyy').format(date);

/// Date sent to JDE: `MM/dd/yyyy`.
String jdeDate(DateTime date) => DateFormat('MM/dd/yyyy').format(date);

/// ₹ in the Indian grouping, e.g. ₹ 1,23,456.50.
String rupees(double amount) =>
    NumberFormat.currency(locale: 'en_IN', symbol: '₹ ', decimalDigits: 2)
        .format(amount);

/// Amount in paise, so two amounts compare without float error.
int paise(double amount) => (amount * 100).round();

/// Account number shown as XXXX and its last 4 digits.
String maskAccount(String? account) {
  final digits = account?.trim() ?? '';

  return digits.length <= 4
      ? 'XXXX$digits'
      : 'XXXX${digits.substring(digits.length - 4)}';
}

/// A new transaction ID: [prefix], the time in ms and 4 random A-Z / 0-9,
/// at most 20 characters.
String newTxnId(String prefix) {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final random = Random.secure();

  final suffix =
      List.generate(4, (_) => chars[random.nextInt(chars.length)]).join();

  final id = '$prefix${DateTime.now().millisecondsSinceEpoch}$suffix';

  return id.length > 20 ? id.substring(0, 20) : id;
}

/// Outcome of a payment or refund.
enum TxnOutcome { success, pending, failed, unknown }

/// What the bank says about one wallet transaction.
class TxnStatus {
  const TxnStatus({
    required this.outcome,
    this.statusCode,
    this.p2cTxnId,
    this.bankRefId,
    this.message,
    this.details = const {},
  });

  final TxnOutcome outcome;

  /// `p2c-txn-status`: 100 success, 101 failed, 102 rejected, 106 pending,
  /// 108 cancelled, 110 refunded.
  final String? statusCode;

  final String? p2cTxnId;

  final String? bankRefId;

  /// The bank's own words, when it gave any.
  final String? message;

  /// Further fields to show (beneficiary of a refund...).
  final Map<String, String> details;

  static const unknown = TxnStatus(outcome: TxnOutcome.unknown);
}

/// Payment outcome of a `p2c-txn-status`. [isRefund]: 110 (refunded) is
/// not documented for a refund, so it counts as unknown there.
TxnOutcome outcomeOfCode(String? code, {bool isRefund = false}) {
  switch (code?.toUpperCase()) {
    case '100':
    case 'SUCCESS':
      return TxnOutcome.success;
    case '106':
    case 'PENDING':
      return TxnOutcome.pending;
    case '101':
    case '102':
    case '108':
      return TxnOutcome.failed;
    case '110':
      return isRefund ? TxnOutcome.unknown : TxnOutcome.failed;
    default:
      return TxnOutcome.unknown;
  }
}

/// The Pay2Corp calls. Each one logs its request and reply to the payment
/// log (Invoices > payment log), tagged with [Pay2CorpConfig.pidUserCode]
/// or the transaction ID.
abstract final class Pay2CorpService {
  /// One non-GUI call through [Pay2CorpConfig.orchestrator]. The bank
  /// message goes as a JSON string, not an object.
  static Future<Pay2CorpReply> call(
    String apiReqFor,
    Map<String, Object?> message, {
    String? logId,
  }) async {
    final request = {
      'clientCode': Pay2CorpConfig.clientCode,
      'apiReqFor': apiReqFor,
      'collectRequestMessage': jsonEncode(message),
    };

    logPayment('wallet_${apiReqFor}_request',
        receiptNumber: logId, data: request);

    // Readable copy: the request exactly as sent (one line of JSON), and the
    // bank message inside it as plain JSON. In the payload the message is a
    // JSON string, so DevTools shows its quotes as \".
    debugPrint('[PAY2CORP] $apiReqFor payload: ${jsonEncode(request)}');
    debugPrint('[PAY2CORP] $apiReqFor collectRequestMessage: '
        '${request['collectRequestMessage']}');

    final response =
        await Api.postOrchestrator(Pay2CorpConfig.orchestrator, request);

    logPayment(
      'wallet_${apiReqFor}_response',
      receiptNumber: logId,
      data: response == null
          ? 'No reply'
          : {'statusCode': response.statusCode, 'response': response.data},
    );

    return Pay2CorpReply.of(
      statusCode: response?.statusCode,
      data: response?.data,
    );
  }

  /// The wallet's Pay2Corp registration status (spec 8.4,
  /// `getPayerActivationStatus`): its code (0 new, 3 active, 4 deactivated,
  /// 5 permanently closed), or the bank's error / null when not read.
  static Future<({String? code, String? error})> activationStatus() async {
    final reply = await call(
      'getPayerActivationStatus',
      {'user-code': Pay2CorpConfig.pidUserCode},
      logId: Pay2CorpConfig.pidUserCode,
    );

    if (reply.isBankSuccess) {
      return (code: clean(reply.message?['status']), error: null);
    }

    return (code: null, error: reply.failureText);
  }

  /// Wallet balance, or null when it could not be read.
  static Future<double?> balance() async => (await balanceOrError()).balance;

  /// Wallet balance, or why it could not be read.
  static Future<({double? balance, String? error})> balanceOrError() async {
    final reply = await call(
      'payerBalance',
      {'user-code': Pay2CorpConfig.pidUserCode},
      logId: Pay2CorpConfig.pidUserCode,
    );

    final balance = reply.isBankSuccess
        ? double.tryParse(clean(reply.message?['pid-balance']) ?? '')
        : null;

    return (
      balance: balance,
      error: balance == null ? reply.failureText : null,
    );
  }

  /// Rows of the statement (`getPIDStatement`) or of the top-ups
  /// (`getTopUpDetails`) from [from] to [to]; the bank's error otherwise.
  static Future<({List<Map<String, Object?>>? rows, String? error})> statement({
    required String apiReqFor,
    required DateTime from,
    required DateTime to,
  }) async {
    final reply = await call(
      apiReqFor,
      {
        'user-code': Pay2CorpConfig.pidUserCode,
        'date-from': bankDate(from),
        'date-to': bankDate(to),
      },
      logId: Pay2CorpConfig.pidUserCode,
    );

    if (reply.isBankSuccess) {
      return (rows: asMapList(reply.message?['statement']), error: null);
    }

    return (rows: null, error: reply.failureText);
  }

  /// The wallet's default, verified bank account; null when the accounts
  /// could not be read, an empty record when there is none.
  static Future<({bool read, BankAccount? account})> defaultAccount() async {
    final reply = await call(
      'getPayerDetails',
      {'user-code': Pay2CorpConfig.pidUserCode},
      logId: Pay2CorpConfig.pidUserCode,
    );

    if (!reply.isBankSuccess) return (read: false, account: null);

    final accounts =
        asMapList(reply.message?['accounts']).map(BankAccount.of).toList();

    final usable = accounts.where((a) => a.isDefault && a.isVerified);

    return (read: true, account: usable.isEmpty ? null : usable.first);
  }

  /// Status of [txnId] from [Pay2CorpConfig.statusOrchestrator]; unknown
  /// when it cannot be read.
  static Future<TxnStatus> status(String txnId, {bool isRefund = false}) async {
    final request = {
      'ReceiptNumber': 'txn-id=$txnId|',
      'walletClientCode': Pay2CorpConfig.clientCode,
      'apiReqFor': 'status',
    };

    logPayment('wallet_status_request', receiptNumber: txnId, data: request);

    final response =
        await Api.postOrchestrator(Pay2CorpConfig.statusOrchestrator, request);

    logPayment(
      'wallet_status_response',
      receiptNumber: txnId,
      data: response == null
          ? 'No reply'
          : {'statusCode': response.statusCode, 'response': response.data},
    );

    if (response?.statusCode != 200) return TxnStatus.unknown;

    final outer = asMap(response!.data);

    final decryptedRaw = outer?['decryptedText'] ?? outer?['decryptedData'];

    final inner = _keyValueMap(decryptedRaw) ?? asMap(decryptedRaw);

    final fields = asMap(inner?['collectResponseMessage']) ??
        inner ??
        asMap(outer?['collectResponseMessage']);

    if (fields == null) return TxnStatus.unknown;

    final code = clean(fields['p2c-txn-status'] ??
        fields['walletTxnStatus'] ??
        fields['txn-status']);

    return TxnStatus(
      outcome: outcomeOfCode(code, isRefund: isRefund),
      statusCode: code,
      p2cTxnId: clean(fields['p2c-txn-id'] ?? fields['p2cTxnId']),
      bankRefId: clean(fields['p2c-bank-ref-id'] ??
          fields['bank-ref-id'] ??
          fields['bankRefId']),
      message: clean(fields['txn-remarks'] ??
          fields['txnRemarks'] ??
          fields['remarks'] ??
          fields['errorMessage']),
    );
  }

  /// `a=1|b=2|` as a map; null for anything else.
  static Map<String, Object?>? _keyValueMap(Object? value) {
    if (value is! String || !value.contains('|') || value.contains('{')) {
      return null;
    }

    final map = <String, Object?>{};

    for (final pair in value.split('|')) {
      final index = pair.indexOf('=');

      if (index > 0) {
        map[pair.substring(0, index).trim()] = pair.substring(index + 1).trim();
      }
    }

    return map.isEmpty ? null : map;
  }
}

/// A bank account registered to the wallet.
class BankAccount {
  const BankAccount({
    required this.bankName,
    required this.accountNumber,
    required this.ifsc,
    required this.status,
    required this.isDefault,
  });

  factory BankAccount.of(Map<String, Object?> map) => BankAccount(
        bankName: clean(map['user-bank-name']) ?? '',
        accountNumber: clean(map['user-bank-account']) ?? '',
        ifsc: clean(map['user-ifsc-code']) ?? '',
        status: clean(map['user-bank-account-status']) ?? '',
        isDefault: clean(map['user-bank-account-isDefault']) == '1',
      );

  final String bankName;

  final String accountNumber;

  final String ifsc;

  /// "2": registered and verified.
  final String status;

  final bool isDefault;

  bool get isVerified => status == '2';

  String get masked => maskAccount(accountNumber);
}
