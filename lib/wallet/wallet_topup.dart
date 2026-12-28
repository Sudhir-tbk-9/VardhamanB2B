import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/common/app_url.dart';
import 'package:vardhman_b2b/common/payment_log.dart';
import 'package:vardhman_b2b/common/payment_return.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/home/home_controller.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialog.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';

/// sessionStorage key set just before leaving for the bank's Top Up page,
/// so the Wallet opens again (with a fresh balance) once the user is back.
const _topUpReturnKey = 'walletTopUpReturn';

/// Older than this, the marker is ignored.
const _topUpReturnMaxAge = Duration(minutes: 30);

/// Wallet > Top Up (guide section 5): asks the amount, has the payload
/// encrypted and posts it to the bank's Top Up page in this tab. The bank
/// sends the user back to the app ([appReturnUrl]), which logs them back
/// in and reopens the Wallet ([reopenWalletAfterTopUp]).
Future<void> startWalletTopUp() async {
  final amount = await _askAmount();

  if (amount == null) return;

  final txnId = newTxnId('TU');

  final plainText = {
    'txn-id': txnId,
    'txn-session-id': txnId,
    'user-code': Pay2CorpConfig.pidUserCode,
    'clientCode': Pay2CorpConfig.clientCode,
    'txn-amount': amount.toStringAsFixed(2),
    'txn-datetime': bankDateTime(),
    'txn-for': 'PID Top Up',
    'payment-mode': '2',
    'challan-expiry-date': '',
    'return-url': appReturnUrl,
    'cancel-url': appCancelUrl,
    'email-id': '',
  };

  final encrypted = await Api.encryptInputString(plainText);

  if (encrypted == null) {
    toastification.show(
      autoCloseDuration: const Duration(seconds: 4),
      primaryColor: VardhmanColors.red,
      title: const Text('Unable to start top up'),
    );

    return;
  }

  final form = html.FormElement()
    ..method = 'POST'
    ..action = Pay2CorpConfig.topUpUrl
    ..target = '_self'
    ..append(html.InputElement(type: 'hidden')
      ..name = 'clientCode'
      ..value = Pay2CorpConfig.clientCode)
    ..append(html.InputElement(type: 'hidden')
      ..name = 'collectRequestMessage'
      ..value = encrypted);

  html.document.body?.append(form);

  // Back from the bank: logged in again on this tab, Wallet reopened.
  await savePaymentReturn(
    navRailIndex: Get.find<HomeController>().rxNavRailIndex.value,
  );

  try {
    html.window.sessionStorage[_topUpReturnKey] = jsonEncode({
      'txnId': txnId,
      'savedAt': DateTime.now().toIso8601String(),
    });
  } catch (e) {
    log('wallet top up marker error - $e');
  }

  logPayment('wallet_topup_submit', receiptNumber: txnId, data: {
    'action': Pay2CorpConfig.topUpUrl,
    'amount': amount.toStringAsFixed(2),
  });

  form.submit();
}

/// After login: when the user is back from the bank's Top Up page, opens
/// the Wallet so the new balance shows. The bank is the source of truth,
/// so nothing else is checked here.
void reopenWalletAfterTopUp() {
  String? json;

  try {
    json = html.window.sessionStorage.remove(_topUpReturnKey);
  } catch (_) {
    return;
  }

  if (json == null) return;

  try {
    final marker = jsonDecode(json) as Map<String, dynamic>;

    final savedAt = DateTime.parse(marker['savedAt'] as String);

    if (DateTime.now().difference(savedAt) > _topUpReturnMaxAge) return;

    logPayment('wallet_topup_return', receiptNumber: '${marker['txnId']}');
  } catch (_) {
    return;
  }

  // Once home has replaced the login screen.
  Timer(const Duration(seconds: 1), () => Get.dialog(const WalletDialog()));
}

/// The Top Up amount: a number above 0, up to 2 decimals.
Future<double?> _askAmount() {
  final controller = TextEditingController();

  double? valid(String text) {
    if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(text.trim())) return null;

    final value = double.parse(text.trim());

    return paise(value) > 0 ? value : null;
  }

  return Get.dialog<double>(
    WalletDialogFrame(
      icon: Icons.add_card,
      title: 'Top Up wallet',
      maxWidth: 420,
      child: StatefulBuilder(
        builder: (context, setState) {
          final amount = valid(controller.text);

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
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Amount (₹)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const Text(
                  'You will be taken to the bank page to pay. You come back '
                  'here once it is done.',
                  style: TextStyle(fontSize: 12),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: PrimaryButton(
                    text: amount == null ? 'Continue' : 'Pay ${rupees(amount)}',
                    iconData: Icons.arrow_forward,
                    onPressed: amount == null
                        ? null
                        : () async => Navigator.of(context).pop(amount),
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
