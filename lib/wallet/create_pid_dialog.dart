import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/upper_case_text_formatter.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/user/user_controller.dart';
import 'package:vardhman_b2b/wallet/create_pid_api.dart';
import 'package:vardhman_b2b/wallet/create_pid_widgets.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';

/// Side menu > Create PID (guide section 3): registers a customer as a
/// payer with the bank, one step at a time in one dialog. The User Code is
/// verified in JDE first (name, company, email, mobile and address filled
/// in), then details, bank account and a review. The form goes to the bank
/// (`registerPayer`) and, once the bank made the PID, to JDE
/// (ORCH_55_REGISTER_PAYER_PID). A failed JDE save can be retried without
/// calling the bank again.
class CreatePidDialog extends StatefulWidget {
  const CreatePidDialog({super.key, this.api = const CreatePidApi()});

  final CreatePidApi api;

  @override
  State<CreatePidDialog> createState() => _CreatePidDialogState();
}

enum _Phase { form, registering, saving, outcome }

/// A text field of the form and the rules the bank has for it.
class _PidField {
  _PidField(
    this.label, {
    required this.icon,
    required this.maxLength,
    this.missing,
    this.formatter,
    this.allowed,
    this.upperCase = false,
    this.helper,
    this.keyboardType,
    this.check,
  });

  final controller = TextEditingController();

  final String label;

  final IconData icon;

  final int maxLength;

  /// Error when empty; null for a field that may be.
  final String? missing;

  /// Cleans up what is typed or pasted, after [allowed].
  final TextInputFormatter? formatter;

  bool get isRequired => missing != null;

  /// Left at least once: what is in it is checked from then on.
  bool isVisited = false;

  /// The focus of the field on the page shown. A page sliding out keeps the
  /// one it had, so each page shown gets a new one.
  FocusNode focusNode = FocusNode();

  /// Characters taken, as the inside of a RegExp set.
  final String? allowed;

  final bool upperCase;

  final String? helper;

  final TextInputType? keyboardType;

  final String? Function(String text)? check;

  String get text =>
      upperCase ? controller.text.trim().toUpperCase() : controller.text.trim();

  String? get error => text.isEmpty ? missing : check?.call(text);
}

/// Digits only; 91, +91 or 0 before a 10-digit number dropped, so that a
/// pasted "+91 98000 00000" is not cut to its first 10 digits.
class _MobileFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final number = RegExp(r'^(?:(?:00)?91|0)(\d{10})$')
        .firstMatch(newValue.text)
        ?.group(1);

    return number == null
        ? newValue
        : TextEditingValue(
            text: number,
            selection: TextSelection.collapsed(offset: number.length),
          );
  }
}

class _CreatePidDialogState extends State<CreatePidDialog> {
  static const List<PidStep> _steps = [
    (
      title: 'Customer',
      hint: 'Verify the User Code',
      icon: Icons.person_search_outlined
    ),
    (
      title: 'Details',
      hint: 'Contact and address',
      icon: Icons.contact_mail_outlined
    ),
    (
      title: 'Bank account',
      hint: 'Bank, IFSC and account',
      icon: Icons.account_balance_outlined
    ),
    (
      title: 'Review',
      hint: 'Check and create',
      icon: Icons.fact_check_outlined
    ),
  ];

  /// From this width the steps are a panel at the side.
  static const double _wideWidth = 760;

  final _userCode = TextEditingController();

  final _userName = _PidField(
    'User Name',
    missing: 'Enter the customer\'s name',
    icon: Icons.person_outline,
    maxLength: 100,
    allowed: pidNameChars,
  );

  final _email = _PidField(
    'Email ID',
    missing: 'Enter the email',
    icon: Icons.mail_outline,
    maxLength: 100,
    keyboardType: TextInputType.emailAddress,
    check: (text) =>
        GetUtils.isEmail(text) ? null : 'Enter an email like name@company.com',
  );

  final _mobile = _PidField(
    'Mobile No',
    missing: 'Enter the mobile number',
    helper: '10 digits, without +91',
    icon: Icons.phone_android,
    // Room for 0091; more than 10 digits is an error, never cut.
    maxLength: 14,
    formatter: _MobileFormatter(),
    allowed: '0-9',
    keyboardType: TextInputType.phone,
    check: (text) => text.length == 10
        ? null
        : 'Enter 10 digits, you entered ${text.length}',
  );

  final _address1 = _PidField(
    'Address Line 1',
    missing: 'Enter the address, or NA',
    icon: Icons.home_outlined,
    maxLength: 200,
    allowed: pidNameChars,
    helper: 'Enter NA if not available',
  );

  final _address2 = _PidField(
    'Address Line 2',
    icon: Icons.signpost_outlined,
    maxLength: 200,
    allowed: pidNameChars,
  );

  final _address3 = _PidField(
    'Address Line 3',
    icon: Icons.location_city_outlined,
    maxLength: 200,
    allowed: pidNameChars,
  );

  final _bankName = _PidField(
    'Bank Name',
    missing: 'Enter the bank name',
    icon: Icons.account_balance_outlined,
    maxLength: 50,
    allowed: r'a-zA-Z0-9 \-',
    upperCase: true,
  );

  final _ifsc = _PidField(
    'IFSC Code',
    missing: 'Enter the IFSC code',
    icon: Icons.qr_code_2,
    maxLength: 11,
    allowed: 'a-zA-Z0-9',
    upperCase: true,
    helper: 'Like HDFC0001234',
    check: (text) => text.length == 11
        ? null
        : 'IFSC has 11 characters, you entered ${text.length}',
  );

  final _account = _PidField(
    'Bank Account No',
    missing: 'Enter the account number',
    helper: 'Digits only, no spaces',
    icon: Icons.credit_card,
    maxLength: 30,
    allowed: '0-9',
    keyboardType: TextInputType.number,
  );

  late final _detailFields = [
    _userName,
    _email,
    _mobile,
    _address1,
    _address2,
    _address3,
  ];

  late final _bankFields = [_bankName, _ifsc, _account];

  late final _fields = [..._detailFields, ..._bankFields];

  FocusNode _userCodeNode = FocusNode();

  /// Nodes of pages left, disposed with the dialog.
  final _oldNodes = <FocusNode>[];

  /// The Continue button of the first step: focused once verified.
  final _continueNode = FocusNode();

  /// The page itself, for one without a field to start in: keys work, and
  /// Enter does nothing by surprise.
  final _pageNode = FocusNode(skipTraversal: true);

  /// The User Code the form opened with.
  String _initialCode = '';

  /// The "Discard this PID?" question is open.
  bool _isAsking = false;

  late final StreamSubscription<void> _leaveWarning;

  DateTime? _dob;

  bool _isDobFocused = false;

  /// The customer JDE confirmed; null until searched.
  PidCustomer? _customer;

  String? _searchError;

  bool _searching = false;

  _Phase _phase = _Phase.form;

  int _step = 0;

  /// Whether the last move was to a later step: the way the steps slide.
  bool _isForward = true;

  /// Steps left with Continue while a field was wrong: their errors show.
  final _checkedSteps = <int>{};

  PidOutcome? _outcome;

  /// Saves the PID the bank made in JDE; kept for Retry save.
  Future<bool> Function()? _saveInJde;

  bool get _isVerified =>
      _customer != null && _customer!.code == _userCode.text.trim();

  /// Something would be lost by closing now.
  bool get _hasInput =>
      _customer != null || _userCode.text.trim() != _initialCode;

  bool get _isBusy => _phase == _Phase.registering || _phase == _Phase.saving;

  @override
  void initState() {
    super.initState();

    final soldTo = Get.find<UserController>(tag: 'userController')
        .rxCustomerDetail
        .value
        .soldToNumber
        .replaceAll(RegExp(r'\D'), '');

    _initialCode = soldTo.length > 13 ? soldTo.substring(0, 13) : soldTo;
    _userCode.text = _initialCode;

    for (final field in _fields) {
      _watchFocus(field);
    }

    _leaveWarning = listenBeforeLeaving(
      when: () => switch (_phase) {
        _Phase.form => _hasInput,
        // A PID not in JDE yet is only on this screen.
        _Phase.outcome => _outcome?.kind == WalletResultKind.pending,
        // The calls warn themselves.
        _ => false,
      },
    );
  }

  @override
  void dispose() {
    unawaited(_leaveWarning.cancel());

    _userCode.dispose();

    for (final field in _fields) {
      field.controller.dispose();
      field.focusNode.dispose();
    }

    for (final node in [
      ..._oldNodes,
      _userCodeNode,
      _continueNode,
      _pageNode,
    ]) {
      node.dispose();
    }

    super.dispose();
  }

  /// Marks [field] visited once it is left.
  void _watchFocus(_PidField field) {
    final node = field.focusNode;

    node.addListener(() {
      if (mounted && !node.hasFocus && !field.isVisited) {
        setState(() => field.isVisited = true);
      }
    });
  }

  /// New focus nodes for the page about to be shown.
  void _renewNodes() {
    _oldNodes.add(_userCodeNode);
    _userCodeNode = FocusNode();

    for (final field in _fields) {
      _oldNodes.add(field.focusNode);
      field.focusNode = FocusNode();
      _watchFocus(field);
    }
  }

  /// Focuses [node] once the page with it is built, scrolled into view.
  void _focusNext(FocusNode node) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || node.context == null) return;

      // A text field scrolls itself into view when it takes the focus, so
      // only one that already had it needs help.
      final hadFocus = node.hasPrimaryFocus;

      node.requestFocus();

      if (hadFocus && node != _pageNode) {
        Scrollable.ensureVisible(
          node.context!,
          alignment: .3,
          duration: pidMotion(context, 200),
        );
      }
    });
  }

  _PidField? _firstWrong(int step) => switch (step) {
        1 => _detailFields,
        2 => _bankFields,
        _ => const <_PidField>[],
      }
          .where((field) => field.error != null)
          .firstOrNull;

  /// Esc, the cross, a tap outside or Back: closes, after asking when
  /// something would be lost.
  Future<void> _close() async {
    if (_phase != _Phase.form || _isAsking) return;

    if (_hasInput) {
      _isAsking = true;

      final isDiscarded = await showDialog<bool>(
        context: context,
        builder: (context) => const _DiscardDialog(),
      );

      _isAsking = false;

      if (isDiscarded != true || !mounted) return;
    }

    Navigator.of(context).pop();
  }

  /// Every field after the User Code back to empty, verification reset.
  void _resetVerification() {
    for (final field in _fields) {
      field.controller.clear();
      field.isVisited = false;
    }

    _dob = null;
    _customer = null;
    _checkedSteps.clear();
  }

  Future<void> _search() async {
    final code = _userCode.text.trim();

    if (code.isEmpty || _searching) return;

    setState(() {
      _searching = true;
      _searchError = null;
      _resetVerification();
    });

    final (:customer, :error) = await widget.api.findCustomer(code);

    if (!mounted) return;

    setState(() {
      _searching = false;
      _searchError = error;

      if (customer == null) return;

      _customer = customer;
      _userName.controller.text = customer.name;
      _email.controller.text = customer.email;
      _mobile.controller.text = customer.mobile;
      _address1.controller.text = customer.address1;
      _address2.controller.text = customer.address2;
      _address3.controller.text = customer.address3;
    });

    _focusNext(customer == null ? _userCodeNode : _continueNode);
  }

  bool _isStepValid(int step) => switch (step) {
        0 => _isVerified,
        1 => _detailFields.every((field) => field.error == null),
        2 => _bankFields.every((field) => field.error == null),
        _ => true,
      };

  void _goTo(int step) {
    setState(() {
      _renewNodes();
      _isForward = step > _step;
      _step = step;
    });

    _focusPage();
  }

  /// Starts the step shown in its first wrong field if it was checked, or
  /// its first field. Not on a phone, where the keyboard would cover the
  /// page before it is read.
  void _focusPage() {
    final wrong = _checkedSteps.contains(_step) ? _firstWrong(_step) : null;

    _focusNext(
      wrong != null
          ? wrong.focusNode
          : context.isCompact
              ? _pageNode
              : switch (_step) {
                  0 => _userCodeNode,
                  1 => _userName.focusNode,
                  2 => _bankName.focusNode,
                  // Not on Create PID: one more Enter would send it.
                  _ => _pageNode,
                },
    );
  }

  Future<void> _continue() async {
    if (_phase != _Phase.form || _step >= _steps.length - 1) return;

    if (!_isStepValid(_step)) {
      setState(() => _checkedSteps.add(_step));

      final wrong = _firstWrong(_step);

      if (wrong != null) _focusNext(wrong.focusNode);

      return;
    }

    _goTo(_step + 1);
  }

  void _showOutcome(PidOutcome outcome) {
    setState(() {
      _isForward = true;
      _outcome = outcome;
      _phase = _Phase.outcome;
    });

    _focusNext(_pageNode);
  }

  Future<void> _submit() async {
    if (_phase != _Phase.form || !_isVerified) return;

    // Never to the bank with a wrong field, whatever step it is on.
    for (final step in [1, 2]) {
      if (!_isStepValid(step)) {
        _checkedSteps.add(step);
        _goTo(step);

        return;
      }
    }

    final customer = _customer!;
    final userCode = customer.code;
    final bankName = _bankName.text;
    final account = _account.text;

    final message = <String, Object?>{
      'user-code': userCode,
      'user-name': _userName.text,
      'address-line1': _address1.text,
      'address-line2': _address2.text,
      'address-line3': _address3.text,
      'email-id': _email.text,
      'mobile-no': _mobile.text,
      'user-bank-name': bankName,
      'user-ifsc-code': _ifsc.text,
      'user-bank-account': account,
      'request-date-time': bankDateTime(),
      'user-dob': _dob == null ? '' : bankDate(_dob!),
    }..removeWhere((_, value) => '$value'.isEmpty);

    setState(() {
      _isForward = true;
      _phase = _Phase.registering;
    });

    Pay2CorpReply? reply;

    try {
      reply = await warnBeforeLeaving(
        () => widget.api.register(message, userCode: userCode),
      );
    } catch (_) {
      // The bank may have made the PID: shown as not confirmed below.
    }

    if (!mounted) return;

    if (reply != null && reply.isBankError) {
      // Clear refusal: the form stays as it is, to fix and try again.
      _showOutcome(
        PidOutcome(
          kind: WalletResultKind.failed,
          title: 'PID not created',
          message: reply.errorMessage ?? 'The bank did not create the PID.',
        ),
      );

      return;
    }

    final result = reply?.message;
    final pid = clean(result?['pid']);

    if (reply == null || !reply.isBankSuccess || pid == null) {
      _resetVerification();

      _showOutcome(
        const PidOutcome(
          kind: WalletResultKind.unknown,
          title: 'Status not confirmed',
          message: 'We could not read the bank response. The PID may or may '
              'not have been created. Please check before trying again.',
        ),
      );

      return;
    }

    final remarks = clean(result?['remarks']) ?? '';

    _saveInJde = () => widget.api.saveInJde(
          companyCode: customer.companyCode ?? '',
          userCode: userCode,
          pid: pid,
          bankName: bankName,
          account: account,
          remarks: remarks,
        );

    await _save(pid, {
      'User Code': clean(result?['user-code']) ?? userCode,
      'Status': _pidStatus(clean(result?['status'])),
      if (remarks.isNotEmpty) 'Remarks': remarks,
      if (clean(result?['response-date-time']) != null)
        'Date': clean(result?['response-date-time'])!,
    });
  }

  /// Saves [pid] in JDE and shows how it went; Retry save calls it again,
  /// never the bank.
  Future<void> _save(String pid, Map<String, String> facts) async {
    setState(() => _phase = _Phase.saving);

    var saved = false;

    try {
      saved = await warnBeforeLeaving(_saveInJde!);
    } catch (_) {
      // Shown as not saved, with Retry save.
    }

    if (!mounted) return;

    _resetVerification();

    _showOutcome(
      PidOutcome(
        kind: saved ? WalletResultKind.success : WalletResultKind.pending,
        title: saved ? 'PID created' : 'PID created, not saved in JDE',
        message: saved
            ? 'The customer is registered with the bank and saved in JDE.'
            : 'The bank created the PID, but JDE did not save it. Please '
                'retry, or share the PID with Vardhman.',
        pid: pid,
        facts: facts,
      ),
    );
  }

  static String _pidStatus(String? code) => switch (code) {
        '0' => 'Pending',
        '3' => 'Activated',
        '4' => 'Deactivated',
        '5' => 'Account Closed',
        _ => code ?? '',
      };

  /// Back to an empty first step, for another customer.
  void _startOver() {
    setState(() {
      _resetVerification();
      _renewNodes();
      _userCode.clear();
      _initialCode = '';
      _searchError = null;
      _saveInJde = null;
      _outcome = null;
      _isForward = false;
      _step = 0;
      _phase = _Phase.form;
    });

    _focusPage();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: now,
      initialDate: _dob ?? DateTime(now.year - 30, now.month, now.day),
    );

    if (picked != null && mounted) setState(() => _dob = picked);
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = context.isCompact;

    // On a phone the keyboard leaves little room: the steps make way.
    final isKeyboardOpen =
        isCompact && MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope(
      // With something to lose, _close asks first. An outcome closes with
      // its own buttons, so it is not missed.
      canPop: _phase == _Phase.form && !_hasInput,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: PidReveal(
        child: WalletDialogFrame(
          icon: Icons.badge,
          title: 'Create PID',
          subtitle: 'Register a customer as a payer with the bank',
          canClose: _phase == _Phase.form,
          onClose: _close,
          maxWidth: 940,
          // One height for every step: the dialog does not jump.
          child: SizedBox(
            height: isCompact ? double.infinity : 640,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= _wideWidth;

                final stepper = PidStepper(
                  steps: _steps,
                  current: _outcome?.pid != null ? _steps.length : _step,
                  isVertical: isWide,
                  onTap: _phase == _Phase.form ? _goTo : null,
                );

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (isWide) stepper,
                    Expanded(
                      key: const ValueKey('main'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (!isWide && !isKeyboardOpen) stepper,
                          Expanded(
                            key: const ValueKey('page'),
                            child: _animatedPage(context),
                          ),
                          // Always in view, under the scrolling page.
                          if (!_isBusy) _footer(constraints.maxWidth),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The current page; it slides in from the side it lies on while the one
  /// before leaves the other way.
  Widget _animatedPage(BuildContext context) {
    final key = ValueKey(
      switch (_phase) {
        _Phase.form => 'step$_step',
        // One page for both, so that its ticks animate.
        _Phase.registering || _Phase.saving => 'progress',
        _Phase.outcome => 'outcome',
      },
    );

    return Focus(
      focusNode: _pageNode,
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: pidMotion(context, 340),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          // Every page fills the space, so short ones start at the top.
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [...previous, if (current != null) current],
          ),
          transitionBuilder: (child, animation) {
            final isComingIn = child.key == key;

            return IgnorePointer(
              ignoring: !isComingIn,
              child: ExcludeFocus(
                excluding: !isComingIn,
                child: FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset(isComingIn == _isForward ? .12 : -.12, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
              ),
            );
          },
          child: KeyedSubtree(
            key: key,
            child: switch (_phase) {
              _Phase.form => _stepPage(),
              _Phase.registering => const PidProgressView(isSaving: false),
              _Phase.saving => const PidProgressView(isSaving: true),
              _Phase.outcome => PidOutcomeView(_outcome!),
            },
          ),
        ),
      ),
    );
  }

  Widget _footer(double width) {
    final outcome = _outcome;
    final isCompact = context.isCompact;

    final hint = _footerHint(width);

    final Widget content;

    if (_phase == _Phase.outcome && outcome != null) {
      final buttons = _outcomeButtons(outcome, isLarge: isCompact);

      content = isCompact
          ? Column(
              key: const ValueKey('outcome'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              // The main button on top.
              children: buttons.reversed.toList(),
            )
          : Row(
              key: const ValueKey('outcome'),
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 10,
              children: buttons,
            );
    } else {
      final back = _step == 0
          ? null
          : SecondaryButton(
              text: 'Back',
              iconData: Icons.arrow_back,
              isLarge: isCompact,
              onPressed: () async => _goTo(_step - 1),
            );

      final next = _step < _steps.length - 1
          ? PrimaryButton(
              text: 'Continue',
              iconData: Icons.arrow_forward,
              isLarge: isCompact,
              focusNode: _step == 0 ? _continueNode : null,
              onPressed: _step == 0 && !_isVerified ? null : _continue,
            )
          : PrimaryButton(
              text: 'Create PID',
              iconData: Icons.done,
              isLarge: isCompact,
              onPressed: _submit,
            );

      content = isCompact
          ? Column(
              key: ValueKey('step$_step'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: <Widget>[
                if (hint != null) hint,
                Row(
                  spacing: 10,
                  children: <Widget>[
                    if (back != null) back,
                    Expanded(child: next),
                  ],
                ),
              ],
            )
          : Row(
              key: ValueKey('step$_step'),
              spacing: 12,
              children: <Widget>[
                if (back != null) back,
                Expanded(child: hint ?? const SizedBox()),
                next,
              ],
            );
    }

    return Container(
      padding: isCompact
          ? const EdgeInsets.fromLTRB(16, 10, 16, 10)
          : const EdgeInsets.fromLTRB(20, 12, 20, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE6E8EB))),
      ),
      child: content,
    );
  }

  Widget? _footerHint(double width) {
    final hasErrors = _checkedSteps.contains(_step) && !_isStepValid(_step);

    final text = hasErrors
        ? 'Check the marked fields'
        : width < 480
            ? null
            : switch (_step) {
                0 => _isVerified ? null : 'Verify the User Code to continue',
                3 => null,
                _ => '* Required',
              };

    if (text == null) return null;

    return Semantics(
      liveRegion: hasErrors,
      child: Text(
        text,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontSize: 12,
          color: hasErrors ? VardhmanColors.error : const Color(0xFF6B7280),
        ),
      ),
    );
  }

  /// The main button last.
  List<Widget> _outcomeButtons(PidOutcome outcome, {required bool isLarge}) {
    Future<void> close() async => Navigator.of(context).pop();

    return switch (outcome.kind) {
      WalletResultKind.failed => [
          SecondaryButton(text: 'Close', isLarge: isLarge, onPressed: close),
          PrimaryButton(
            text: 'Edit and try again',
            iconData: Icons.edit_outlined,
            isLarge: isLarge,
            onPressed: () async {
              setState(() {
                _isForward = false;
                _outcome = null;
                _phase = _Phase.form;
              });

              _focusPage();
            },
          ),
        ],
      WalletResultKind.pending => [
          SecondaryButton(text: 'Done', isLarge: isLarge, onPressed: close),
          PrimaryButton(
            text: 'Retry save',
            iconData: Icons.refresh,
            isLarge: isLarge,
            onPressed: () => _save(outcome.pid!, outcome.facts),
          ),
        ],
      WalletResultKind.success => [
          SecondaryButton(
            text: 'Create another',
            iconData: Icons.add,
            isLarge: isLarge,
            onPressed: () async => _startOver(),
          ),
          PrimaryButton(
            text: 'Done',
            iconData: Icons.done,
            isLarge: isLarge,
            onPressed: close,
          ),
        ],
      WalletResultKind.unknown => [
          PrimaryButton(text: 'Close', isLarge: isLarge, onPressed: close),
        ],
    };
  }

  Widget _stepPage() {
    final (title, subtitle, children) = switch (_step) {
      0 => (
          'Find the customer',
          'Enter the User Code. The name, contact and address are filled in '
              'from JDE.',
          _customerStep(),
        ),
      1 => (
          'Customer details',
          'Check what came from JDE and add what is missing.',
          _detailsStep(),
        ),
      2 => (
          'Bank account',
          'The account to register with this PID.',
          _bankStep(),
        ),
      _ => (
          'Review',
          'Check everything before it goes to the bank.',
          _reviewStep(),
        ),
    };

    return SingleChildScrollView(
      padding: EdgeInsets.all(context.isCompact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 13, color: Color(0xFF555D67)),
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  List<Widget> _customerStep() {
    final customer = _customer;

    final address = [_address1.text, _address2.text, _address3.text]
        .where((line) => line.isNotEmpty)
        .join(', ');

    return [
      _userCodeField(),
      const SizedBox(height: 16),
      AnimatedSwitcher(
        duration: pidMotion(context, 300),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, if (current != null) current],
        ),
        child: _searching
            ? const _CustomerSkeleton()
            : _isVerified && customer != null
                ? PidReveal(
                    key: ValueKey(customer.code),
                    child: PidCustomerCard(
                      name: customer.name,
                      code: customer.code,
                      details: [
                        if (customer.companyCode != null)
                          (
                            Icons.business_outlined,
                            'Company ${customer.companyCode}'
                          ),
                        if (customer.email.isNotEmpty)
                          (Icons.mail_outline, customer.email),
                        if (customer.mobile.isNotEmpty)
                          (Icons.phone_android, customer.mobile),
                        if (address.isNotEmpty)
                          (Icons.location_on_outlined, address),
                      ],
                    ),
                  )
                : _searchError != null
                    ? PidNote(
                        key: const ValueKey('error'),
                        icon: Icons.error_outline,
                        text: _searchError!,
                        color: VardhmanColors.error,
                      )
                    : const SizedBox(width: double.infinity),
      ),
    ];
  }

  List<Widget> _detailsStep() {
    return [
      PidCard(
        icon: Icons.person_outline,
        title: 'Contact',
        child: Column(
          spacing: 16,
          children: <Widget>[
            _pair(_field(_userName), _dobField()),
            _pair(_field(_email), _field(_mobile)),
          ],
        ),
      ),
      const SizedBox(height: 16),
      PidCard(
        icon: Icons.location_on_outlined,
        title: 'Address',
        child: Column(
          spacing: 16,
          children: <Widget>[
            _field(_address1),
            _pair(_field(_address2), _field(_address3, isLast: true)),
          ],
        ),
      ),
    ];
  }

  List<Widget> _bankStep() {
    return [
      PidCard(
        icon: Icons.account_balance_outlined,
        title: 'Account',
        child: Column(
          spacing: 16,
          children: <Widget>[
            _field(_bankName),
            _pair(
              _field(_ifsc),
              _field(_account, isLast: true),
              secondFlex: 3,
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _reviewStep() {
    final address = [_address1.text, _address2.text, _address3.text]
        .where((line) => line.isNotEmpty)
        .join('\n');

    return [
      PidCard(
        icon: Icons.person_outline,
        title: 'Customer',
        onEdit: () => _goTo(1),
        child: PidFacts({
          'User Code': _customer?.code ?? '',
          'User Name': _userName.text,
          'Email ID': _email.text,
          'Mobile No': _mobile.text,
          'Date of Birth':
              _dob == null ? '' : DateFormat('dd/MM/yyyy').format(_dob!),
          'Address': address,
        }),
      ),
      const SizedBox(height: 16),
      PidCard(
        icon: Icons.account_balance_outlined,
        title: 'Bank account',
        onEdit: () => _goTo(2),
        child: PidFacts({
          'Bank Name': _bankName.text,
          'IFSC Code': _ifsc.text,
          'Account No': _account.text,
        }),
      ),
      const SizedBox(height: 16),
      PidNote(
        icon: Icons.info_outline,
        text: 'Create PID registers the customer with the bank, then saves '
            'the PID in JDE.',
        color: VardhmanColors.red,
      ),
    ];
  }

  /// Fields side by side on a wide page, one under the other on a phone;
  /// [secondFlex]: how much wider the second is, the first being 2.
  static Widget _pair(Widget first, Widget second, {int secondFlex = 2}) {
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 480
          ? Column(spacing: 16, children: <Widget>[first, second])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: <Widget>[
                Expanded(flex: 2, child: first),
                Expanded(flex: secondFlex, child: second),
              ],
            ),
    );
  }

  /// [isLast]: Enter goes on to the next step instead of the next field.
  Widget _field(_PidField field, {bool isLast = false}) {
    final isChecked = _checkedSteps.contains(_step);

    return TextFormField(
      controller: field.controller,
      focusNode: field.focusNode,
      maxLength: field.maxLength,
      // Brings the error or helper under the field into view with it.
      scrollPadding: const EdgeInsets.fromLTRB(20, 48, 20, 72),
      keyboardType: field.keyboardType,
      textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
      // Without this the field gives its focus away after Enter, also when
      // it is the one to correct.
      onEditingComplete: isLast ? _continue : null,
      // Updates the footer once the last wrong field is right.
      onChanged: isChecked ? (_) => setState(() {}) : null,
      // An error goes as soon as it is corrected.
      autovalidateMode: AutovalidateMode.always,
      inputFormatters: [
        if (field.allowed != null)
          FilteringTextInputFormatter.allow(RegExp('[${field.allowed}]')),
        if (field.upperCase) UpperCaseTextFormatter(),
        if (field.formatter != null) field.formatter!,
      ],
      decoration: _decoration(
        field.isRequired ? '${field.label} *' : field.label,
        icon: field.icon,
        helper: field.helper,
      ),
      // Nothing is wrong yet with a field still empty or being typed in,
      // until Continue.
      validator: (_) => isChecked || (field.isVisited && field.text.isNotEmpty)
          ? field.error
          : null,
    );
  }

  static InputDecoration _decoration(
    String label, {
    required IconData icon,
    String? helper,
    Widget? suffix,
  }) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      counterText: '',
      labelText: label,
      helperText: helper,
      helperMaxLines: 2,
      errorMaxLines: 2,
      prefixIcon: Icon(icon, size: 18),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFFAFBFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: border(const Color(0xFFD5D9DF)),
      enabledBorder: border(const Color(0xFFD5D9DF)),
      disabledBorder: border(const Color(0xFFE6E8EB)),
      focusedBorder: border(VardhmanColors.red, 1.6),
      errorBorder: border(VardhmanColors.error),
      focusedErrorBorder: border(VardhmanColors.error, 1.6),
      errorStyle: TextStyle(color: VardhmanColors.error),
    );
  }

  Widget _userCodeField() {
    return TextFormField(
      controller: _userCode,
      focusNode: _userCodeNode,
      // Not editable while searching: the answer is for this code.
      enabled: !_searching,
      autofocus: true,
      maxLength: 13,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (value) => setState(() {
        _searchError = null;

        // Another code than the one verified: start over.
        if (_customer != null && value.trim() != _customer!.code) {
          _resetVerification();
        }
      }),
      onEditingComplete: () => _isVerified ? _continue() : _search(),
      decoration: _decoration(
        'User Code *',
        icon: Icons.tag,
        suffix: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_isVerified)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.verified, color: VardhmanColors.green),
                )
              else
                PrimaryButton(
                  text: 'Verify',
                  iconData: Icons.search,
                  isBusy: _searching,
                  isLarge: context.isCompact,
                  onPressed: _userCode.text.trim().isEmpty ? null : _search,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dobField() {
    final dob = _dob;

    return InkWell(
      onTap: _pickDob,
      onFocusChange: (value) => setState(() => _isDobFocused = value),
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        isEmpty: dob == null,
        isFocused: _isDobFocused,
        decoration: _decoration(
          'Date of Birth',
          icon: Icons.cake_outlined,
          suffix: dob == null
              ? const Icon(Icons.calendar_today, size: 18)
              : IconButton(
                  tooltip: 'Clear date of birth',
                  onPressed: () => setState(() => _dob = null),
                  icon: const Icon(Icons.close, size: 18),
                ),
        ),
        child: Text(
          dob == null ? '' : DateFormat('dd/MM/yyyy').format(dob),
          // As the text fields beside it.
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

/// Asks before a half-filled form is closed: true to discard it.
class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'Discard this PID?',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      content: const Text('What you have entered will be lost.'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: VardhmanColors.error,
            minimumSize: const Size(64, 48),
          ),
          child: const Text('Discard'),
        ),
        PrimaryButton(
          text: 'Keep editing',
          autofocus: true,
          isLarge: context.isCompact,
          onPressed: () async => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}

/// The customer card's outline, pulsing while JDE is asked.
class _CustomerSkeleton extends StatefulWidget {
  const _CustomerSkeleton();

  @override
  State<_CustomerSkeleton> createState() => _CustomerSkeletonState();
}

class _CustomerSkeletonState extends State<_CustomerSkeleton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    lowerBound: .4,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(double width) => Container(
          width: width,
          height: 12,
          decoration: BoxDecoration(
            color: const Color(0xFFE3E6EA),
            borderRadius: BorderRadius.circular(6),
          ),
        );

    return Semantics(
      label: 'Verifying the User Code',
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE6E8EB)),
        ),
        child: FadeTransition(
          opacity: _controller,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: <Widget>[
              const CircleAvatar(
                radius: 24,
                backgroundColor: Color(0xFFE3E6EA),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: <Widget>[bar(180), bar(120), bar(220)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
