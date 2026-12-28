/// Pay2Corp (ICICI wallet, "PID") settings. PY / UAT only: every value here
/// is the bank's UAT setup. Not for PD until VYTL gives the production
/// client code, orchestrator and URLs.
/// Source: PID_Web_Implementation_Guide.md (from the mobile app).
abstract final class Pay2CorpConfig {
  /// UAT client code of the wallet.
  static const clientCode = 'WT-2519';

  /// Every non-GUI Pay2Corp call (balance, statement, payment, refund...).
  static const orchestrator = 'ORCH_55_ICICIENCRYPT_TESTING';

  /// Transaction status of a wallet payment or refund.
  static const statusOrchestrator = 'ORCH55_GetPaymentWrapper';

  /// Encrypts the Top Up payload for the bank page.
  static const encryptOrchestrator = 'ORCH_55_EncryptPlainText';

  static const validateUserOrchestrator = 'ORCH_55_VALIDATE_USER_EXIST';

  static const savePidOrchestrator = 'ORCH_55_REGISTER_PAYER_PID';

  /// Bank page the Top Up form is posted to.
  static const topUpUrl =
      'https://digicxuat.icici.bank.in/finhub-collect/topup';

  /// TODO(PID): the logged-in customer's own PID user code. UAT tests on
  /// the bank's SATNAM wallet, as the mobile app does: every user sees and
  /// moves money in this one wallet. Change before any real use.
  static const pidUserCode = 'SATNAM';

  /// "Pay from Wallet" in the invoice review.
  static const isWalletPaymentEnabled = true;

  /// "Transfer to Bank" on the Wallet screen.
  static const isWalletRefundEnabled = true;
}
