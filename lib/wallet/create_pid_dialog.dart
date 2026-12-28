import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/upper_case_text_formatter.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/user/user_controller.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';
import 'package:intl/intl.dart';

/// Characters the bank takes in a name or an address line.
const _nameChars = r'a-zA-Z0-9 .,/\-_';

/// [value] with every character outside [allowed] as a space, spaces
/// collapsed, cut to [maxLength]: auto-filled JDE data as the bank takes it.
String sanitizePidText(String? value, String allowed, int maxLength) {
  final text = (value ?? '')
      .replaceAll(RegExp('[^$allowed]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  return text.length > maxLength ? text.substring(0, maxLength).trim() : text;
}

/// Side menu > Create PID (guide section 3): registers a customer as a
/// payer with the bank. The User Code is searched and verified in JDE first
/// (name, company, email, mobile and address filled in), then the form goes
/// to the bank (`registerPayer`) and, once the bank made the PID, to JDE
/// (ORCH_55_REGISTER_PAYER_PID). A failed JDE save can be retried without
/// calling the bank again.
class CreatePidDialog extends StatefulWidget {
  const CreatePidDialog({super.key});

  @override
  State<CreatePidDialog> createState() => _CreatePidDialogState();
}

class _CreatePidDialogState extends State<CreatePidDialog> {
  final _formKey = GlobalKey<FormState>();

  final _userCode = TextEditingController();
  final _userName = TextEditingController();
  final _address1 = TextEditingController();
  final _address2 = TextEditingController();
  final _address3 = TextEditingController();
  final _email = TextEditingController();
  final _mobile = TextEditingController();
  final _bankName = TextEditingController();
  final _ifsc = TextEditingController();
  final _account = TextEditingController();

  DateTime? _dob;

  /// The User Code JDE confirmed; null until searched.
  String? _verifiedCode;

  String? _companyCode;

  String? _searchError;

  bool _searching = false;

  bool _submitting = false;

  bool get _isVerified =>
      _verifiedCode != null && _verifiedCode == _userCode.text.trim();

  @override
  void initState() {
    super.initState();

    final soldTo = Get.find<UserController>(tag: 'userController')
        .rxCustomerDetail
        .value
        .soldToNumber
        .replaceAll(RegExp(r'\D'), '');

    _userCode.text = soldTo.length > 13 ? soldTo.substring(0, 13) : soldTo;
  }

  @override
  void dispose() {
    for (final controller in [
      _userCode,
      _userName,
      _address1,
      _address2,
      _address3,
      _email,
      _mobile,
      _bankName,
      _ifsc,
      _account,
    ]) {
      controller.dispose();
    }

    super.dispose();
  }

  /// Every field below the User Code back to empty, verification reset.
  void _resetVerification() {
    for (final controller in [
      _userName,
      _address1,
      _address2,
      _address3,
      _email,
      _mobile,
      _bankName,
      _ifsc,
      _account,
    ]) {
      controller.clear();
    }

    _dob = null;
    _verifiedCode = null;
    _companyCode = null;
  }

  Future<void> _search() async {
    final code = _userCode.text.trim();

    if (code.isEmpty || _searching) return;

    setState(() {
      _searching = true;
      _searchError = null;
      _resetVerification();
    });

    final response = await Api.postOrchestrator(
      Pay2CorpConfig.validateUserOrchestrator,
      {'Address_number': code},
    );

    final data = asMap(response?.data);

    String? error;
    Map<String, Object?>? user;

    if (response?.statusCode != 200 ||
        clean(data?['jde__status']) != 'SUCCESS') {
      error = 'Could not verify the user. Please search again.';
    } else {
      final details = data?['userDetails'];

      user =
          details is List && details.isNotEmpty ? asMap(details.first) : null;

      if (clean(data?['status']) != 'SUCCESS' || user == null) {
        error = 'No user exists with this User Code';
      }
    }

    if (error != null || user == null) {
      if (!mounted) return;

      setState(() {
        _searching = false;
        _searchError = error;
      });

      return;
    }

    // fetchBillingAddress saves the zone (AC01) of the address it reads:
    // keep the logged-in user's.
    final prefs = Get.find<SharedPreferences>();
    final zone = prefs.getString('rxZoneAC01');

    final (userData, address) = await (
      Api.fetchUserData(code),
      Api.fetchBillingAddress(code),
    ).wait.catchError((_) => (null, null));

    if (zone != null) {
      await prefs.setString('rxZoneAC01', zone);
    }

    if (!mounted || _userCode.text.trim() != code) return;

    setState(() {
      _searching = false;
      _verifiedCode = code;

      _userName.text =
          sanitizePidText('${user!['Alpha Name'] ?? ''}', _nameChars, 100);

      _companyCode = clean(user['Business Unit']) ??
          clean(userData?.companyCode.present == true
              ? userData!.companyCode.value
              : null);

      _email.text = _firstEmail(
        userData?.email.present == true ? userData!.email.value : null,
      );

      _mobile.text = _firstMobile(
        userData?.mobileNumber.present == true
            ? userData!.mobileNumber.value
            : null,
      );

      if (address != null) {
        _address1.text = sanitizePidText(address.addressLine1, _nameChars, 200);
        _address2.text = sanitizePidText(
          [address.addressLine2, address.addressLine3, address.addressLine4]
              .where((line) => line.trim().isNotEmpty)
              .join(', '),
          _nameChars,
          200,
        );
        _address3.text = sanitizePidText(
          [address.city, address.state, address.postalCode]
              .where((line) => line.trim().isNotEmpty)
              .join(', '),
          _nameChars,
          200,
        );
      }
    });
  }

  /// The first valid email of a list separated by , ; or spaces.
  static String _firstEmail(String? emails) {
    for (final email in (emails ?? '').split(RegExp(r'[,;\s]+'))) {
      if (email.length <= 100 && GetUtils.isEmail(email)) return email;
    }

    return '';
  }

  /// The first number of a list, as 10 digits (91 or 0 prefix dropped).
  static String _firstMobile(String? mobiles) {
    final first = (mobiles ?? '').split(RegExp(r'[,;/]')).first;

    var digits = first.replaceAll(RegExp(r'\D'), '');

    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    return digits.length == 10 ? digits : '';
  }

  Future<void> _submit() async {
    if (_submitting || !_isVerified) return;

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);

    final userCode = _verifiedCode!;

    final message = <String, Object?>{
      'user-code': userCode,
      'user-name': _userName.text.trim(),
      'address-line1': _address1.text.trim(),
      'address-line2': _address2.text.trim(),
      'address-line3': _address3.text.trim(),
      'email-id': _email.text.trim(),
      'mobile-no': _mobile.text.trim(),
      'user-bank-name': _bankName.text.trim().toUpperCase(),
      'user-ifsc-code': _ifsc.text.trim().toUpperCase(),
      'user-bank-account': _account.text.trim(),
      'request-date-time': bankDateTime(),
      'user-dob': _dob == null ? '' : bankDate(_dob!),
    }..removeWhere((_, value) => '$value'.isEmpty);

    final reply = await whileMoneyMoves(
      'Creating the PID with the bank...',
      () => Pay2CorpService.call('registerPayer', message, logId: userCode),
    );

    if (!mounted) return;

    setState(() => _submitting = false);

    if (reply.isBankError) {
      // Clear refusal: the form stays as it is, to fix and try again.
      await showWalletResult(
        kind: WalletResultKind.failed,
        title: 'PID not created',
        message: reply.errorMessage ?? 'The bank did not create the PID.',
      );

      return;
    }

    final result = reply.message;
    final pid = clean(result?['pid']);

    if (!reply.isBankSuccess || pid == null) {
      setState(_resetVerification);

      await showWalletResult(
        kind: WalletResultKind.unknown,
        title: 'Status not confirmed',
        message: 'We could not read the bank response. The PID may or may '
            'not have been created. Please check before trying again.',
      );

      return;
    }

    final bankName = _bankName.text.trim().toUpperCase();
    final account = _account.text.trim();
    final remarks = clean(result?['remarks']) ?? '';
    final companyCode = _companyCode ?? '';

    Future<bool> saveInJde() => _saveInJde(
          companyCode: companyCode,
          userCode: userCode,
          pid: pid,
          bankName: bankName,
          account: account,
          remarks: remarks,
        );

    var saved = await whileMoneyMoves('Saving the PID in JDE...', saveInJde);

    if (!mounted) return;

    setState(_resetVerification);

    final facts = {
      'PID': pid,
      'User Code': clean(result?['user-code']) ?? userCode,
      'Status': _pidStatus(clean(result?['status'])),
      if (remarks.isNotEmpty) 'Remarks': remarks,
      if (clean(result?['response-date-time']) != null)
        'Date': clean(result?['response-date-time'])!,
    };

    // Retry save calls JDE again only, never the bank.
    while (true) {
      var retry = false;

      await showWalletResult(
        kind: saved ? WalletResultKind.success : WalletResultKind.pending,
        title: 'PID created',
        facts: {
          ...facts,
          'JDE': saved
              ? 'Saved in JDE'
              : 'Not saved in JDE. Please retry, or share the PID with '
                  'Vardhman.',
        },
        extra: saved
            ? null
            : (context) => SecondaryButton(
                  text: 'Retry save',
                  iconData: Icons.refresh,
                  onPressed: () async {
                    retry = true;

                    Navigator.of(context).pop();
                  },
                ),
      );

      if (!retry) break;

      saved = await whileMoneyMoves('Saving the PID in JDE...', saveInJde);
    }
  }

  static String _pidStatus(String? code) => switch (code) {
        '0' => 'Pending',
        '3' => 'Activated',
        '4' => 'Deactivated',
        '5' => 'Account Closed',
        _ => code ?? '',
      };

  Future<bool> _saveInJde({
    required String companyCode,
    required String userCode,
    required String pid,
    required String bankName,
    required String account,
    required String remarks,
  }) async {
    final userName =
        Get.find<UserController>(tag: 'userController').rxUserDetail.value.name;

    final response = await Api.postOrchestrator(
      Pay2CorpConfig.savePidOrchestrator,
      {
        'Company_Code': companyCode,
        'Customer_Code': userCode,
        'PID_No': pid,
        'Bank_Name': bankName,
        'Bank_Account_Number': account,
        'PID_Date_Effective_To': jdeDate(_oneYearOn(DateTime.now())),
        'remark': remarks,
        'PID_Created_By': userName,
        'PID_Last_Modified_By': userName,
      },
    );

    final data = asMap(response?.data);
    final status = clean(data?['status']);

    return response?.statusCode == 200 &&
        clean(data?['jde__status']) == 'SUCCESS' &&
        (status == null || status == 'SUCCESS');
  }

  /// Same day next year; 29 Feb becomes 28 Feb.
  static DateTime _oneYearOn(DateTime date) {
    final year = date.year + 1;

    final isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;

    final day = date.month == 2 && date.day == 29 && !isLeap ? 28 : date.day;

    return DateTime(year, date.month, day);
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: now,
      initialDate: _dob ?? DateTime(now.year - 30, now.month, now.day),
    );

    if (picked != null) setState(() => _dob = picked);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required IconData icon,
    bool required = true,
    int? maxLength,
    String? allowed,
    bool upperCase = false,
    String? helper,
    String? Function(String text)? check,
  }) {
    return TextFormField(
      controller: controller,
      enabled: _isVerified && !_submitting,
      maxLength: maxLength,
      inputFormatters: [
        if (allowed != null)
          FilteringTextInputFormatter.allow(RegExp('[$allowed]')),
        if (upperCase) UpperCaseTextFormatter(),
      ],
      decoration: _decoration(
        required ? '$label *' : label,
        icon: icon,
        helper: helper,
      ),
      validator: (value) {
        final text = value?.trim() ?? '';

        if (text.isEmpty) return required ? 'Required' : null;

        return check?.call(text);
      },
    );
  }

  static InputDecoration _decoration(
    String label, {
    required IconData icon,
    String? helper,
    bool enabled = true,
    Widget? suffix,
  }) {
    return InputDecoration(
      isDense: true,
      counterText: '',
      enabled: enabled,
      labelText: label,
      helperText: helper,
      prefixIcon: Icon(icon, size: 18),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFF8F8F8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDDDDDD)),
      ),
    );
  }

  /// Fields side by side on a wide dialog, one under the other on a phone.
  static Widget _pair(Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 520
          ? Column(spacing: 14, children: <Widget>[first, second])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: <Widget>[
                Expanded(child: first),
                Expanded(child: second),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditable = _isVerified && !_submitting;

    return PopScope(
      canPop: !_submitting,
      child: WalletDialogFrame(
        icon: Icons.badge,
        title: 'Create PID',
        subtitle: 'Register a customer as a payer with the bank',
        canClose: !_submitting,
        maxWidth: 1180,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) =>
                        constraints.maxWidth >= _landscapeWidth
                            ? _landscapeForm(isEditable)
                            : _portraitForm(isEditable),
                  ),
                ),
              ),
              // Always in view, under the scrolling form.
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0xFFEAEAEA))),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _isVerified
                            ? 'Fields marked * are required. The PID is '
                                'registered with the bank, then saved in JDE.'
                            : 'Search and verify the User Code to fill in '
                                'the form.',
                        style: TextStyle(
                          fontSize: 12,
                          color: VardhmanColors.darkGrey,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    PrimaryButton(
                      text: 'Create PID',
                      iconData: Icons.done,
                      onPressed: isEditable ? _submit : null,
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

  /// From this width the form is laid out landscape: the search across the
  /// top, then the three parts of the form side by side.
  static const double _landscapeWidth = 900;

  Widget _findSection() {
    return _Section(
      step: 1,
      title: 'Find the customer',
      done: _isVerified,
      child: _userCodeField(),
    );
  }

  /// Landscape: step 1 as a strip with a hint beside the search, then
  /// steps 2 to 4 as three columns of the same height.
  Widget _landscapeForm(bool isEditable) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: <Widget>[
        _Section(
          step: 1,
          title: 'Find the customer',
          done: _isVerified,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 20,
            children: <Widget>[
              SizedBox(width: 380, child: _userCodeField()),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: <Widget>[
                      Icon(
                        _isVerified
                            ? Icons.check_circle_outline
                            : Icons.info_outline,
                        size: 18,
                        color: _isVerified
                            ? VardhmanColors.green
                            : VardhmanColors.darkGrey,
                      ),
                      Expanded(
                        child: Text(
                          _isVerified
                              ? 'Details are filled in from JDE. Check '
                                  'them, add what is missing, then press '
                                  'Create PID.'
                              : 'Enter the customer\'s User Code and press '
                                  'Enter or the search icon. The details, '
                                  'address and bank fields open once the '
                                  'code is verified.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: VardhmanColors.darkGrey,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: <Widget>[
              Expanded(
                child: _detailsSection(isEditable, isLandscape: true),
              ),
              Expanded(child: _addressSection(isLandscape: true)),
              Expanded(child: _bankSection(isLandscape: true)),
            ],
          ),
        ),
      ],
    );
  }

  /// Portrait (phone or narrow window): the four steps one under the other.
  Widget _portraitForm(bool isEditable) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: <Widget>[
        _findSection(),
        _detailsSection(isEditable, isLandscape: false),
        _addressSection(isLandscape: false),
        _bankSection(isLandscape: false),
      ],
    );
  }

  Widget _detailsSection(bool isEditable, {required bool isLandscape}) {
    final email = _field(
      _email,
      'Email ID',
      icon: Icons.mail_outline,
      maxLength: 100,
      check: (text) => GetUtils.isEmail(text) ? null : 'Enter a valid email',
    );

    final mobile = _field(
      _mobile,
      'Mobile No',
      icon: Icons.phone_android,
      maxLength: 10,
      allowed: '0-9',
      check: (text) => text.length == 10 ? null : 'Enter 10 digits',
    );

    return _Section(
      step: 2,
      title: 'Customer details',
      isLocked: !_isVerified,
      child: Column(
        spacing: 14,
        children: <Widget>[
          _field(
            _userName,
            'User Name',
            icon: Icons.person_outline,
            maxLength: 100,
            allowed: _nameChars,
          ),
          if (isLandscape) ...[
            email,
            mobile,
            _dobField(isEditable),
          ] else ...[
            _pair(email, mobile),
            _pair(_dobField(isEditable), const SizedBox()),
          ],
        ],
      ),
    );
  }

  Widget _addressSection({required bool isLandscape}) {
    final line2 = _field(
      _address2,
      'Address Line 2',
      icon: Icons.signpost_outlined,
      required: false,
      maxLength: 200,
      allowed: _nameChars,
    );

    final line3 = _field(
      _address3,
      'Address Line 3',
      icon: Icons.location_city_outlined,
      required: false,
      maxLength: 200,
      allowed: _nameChars,
    );

    return _Section(
      step: 3,
      title: 'Address',
      isLocked: !_isVerified,
      child: Column(
        spacing: 14,
        children: <Widget>[
          _field(
            _address1,
            'Address Line 1',
            icon: Icons.home_outlined,
            maxLength: 200,
            allowed: _nameChars,
            helper: 'Enter NA if not available',
          ),
          if (isLandscape) ...[line2, line3] else _pair(line2, line3),
        ],
      ),
    );
  }

  Widget _bankSection({required bool isLandscape}) {
    final ifsc = _field(
      _ifsc,
      'IFSC Code',
      icon: Icons.qr_code_2,
      maxLength: 11,
      allowed: 'a-zA-Z0-9',
      upperCase: true,
      check: (text) => text.length == 11 ? null : 'Enter the 11-character IFSC',
    );

    final account = _field(
      _account,
      'Bank Account No',
      icon: Icons.credit_card,
      maxLength: 30,
      allowed: '0-9',
    );

    return _Section(
      step: 4,
      title: 'Bank account',
      isLocked: !_isVerified,
      child: Column(
        spacing: 14,
        children: <Widget>[
          _field(
            _bankName,
            'Bank Name',
            icon: Icons.account_balance_outlined,
            maxLength: 50,
            allowed: r'a-zA-Z0-9 \-',
            upperCase: true,
          ),
          if (isLandscape) ...[ifsc, account] else _pair(ifsc, account),
        ],
      ),
    );
  }

  Widget _userCodeField() {
    final helper = _searchError ??
        (_isVerified
            ? 'User verified${_userName.text.isEmpty ? '' : ': ${_userName.text}'}'
            : 'Press Enter or the search icon to verify the User Code');

    final helperColor = _searchError != null
        ? VardhmanColors.red
        : _isVerified
            ? VardhmanColors.green
            : VardhmanColors.darkGrey;

    return TextFormField(
      controller: _userCode,
      enabled: !_submitting,
      maxLength: 13,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (value) {
        // Another code than the one verified: start over.
        if (_verifiedCode != null && value.trim() != _verifiedCode) {
          setState(_resetVerification);
        } else {
          setState(() {});
        }
      },
      onFieldSubmitted: (_) => _search(),
      decoration: _decoration(
        'User Code *',
        icon: Icons.tag,
        suffix: _searching
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : _isVerified
                ? Icon(Icons.verified, color: VardhmanColors.green)
                : IconButton(
                    tooltip: 'Search',
                    onPressed: _search,
                    icon: const Icon(Icons.search),
                  ),
      ).copyWith(
        helperText: helper,
        helperStyle: TextStyle(color: helperColor),
      ),
    );
  }

  Widget _dobField(bool isEditable) {
    return InkWell(
      onTap: isEditable ? _pickDob : null,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        isEmpty: _dob == null,
        decoration: _decoration(
          'Date of Birth',
          icon: Icons.cake_outlined,
          enabled: isEditable,
          suffix: const Icon(Icons.calendar_today, size: 18),
        ),
        child: Text(
          _dob == null ? '' : DateFormat('dd/MM/yyyy').format(_dob!),
        ),
      ),
    );
  }
}

/// A numbered card of the Create PID form. [isLocked]: greyed out until
/// the User Code is verified; [done]: a tick instead of the number.
class _Section extends StatelessWidget {
  const _Section({
    required this.step,
    required this.title,
    required this.child,
    this.isLocked = false,
    this.done = false,
  });

  final int step;

  final String title;

  final bool isLocked;

  final bool done;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = done ? VardhmanColors.green : VardhmanColors.red;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: isLocked ? .55 : 1,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEAEAEA)),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: <Widget>[
            Row(
              spacing: 10,
              children: <Widget>[
                CircleAvatar(
                  radius: 12,
                  backgroundColor: isLocked ? Colors.grey : color,
                  child: done
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : Text(
                          '$step',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (isLocked) ...[
                  const Spacer(),
                  const Icon(Icons.lock_outline, size: 16, color: Colors.grey),
                ],
              ],
            ),
            child,
          ],
        ),
      ),
    );
  }
}
