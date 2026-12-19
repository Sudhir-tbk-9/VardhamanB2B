import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/new_order_text_field.dart';
import 'package:vardhman_b2b/common/primary_button.dart';
import 'package:vardhman_b2b/common/secondary_button.dart';
import 'package:vardhman_b2b/common/upper_case_text_formatter.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/login/login_controller.dart';
import 'package:video_player/video_player.dart';

/// Whether a step's action (Enter in its field or its button) is running,
/// so a second Enter, a held key or a click meanwhile does not run it again
/// (two Send OTPs at once each log out of JDE, losing the other's token).
final _rxIsSubmitting = false.obs;

/// Runs [action] for Enter in a field or a click on its button. [action]
/// is null while that button is disabled.
Future<void> _submit(Future<void> Function()? action) async {
  if (action == null || _rxIsSubmitting.value) {
    return;
  }

  _rxIsSubmitting.value = true;

  final loginController = Get.find<LoginController>();

  final loginState = loginController.rxLoginState.value;

  // Let go of the keyboard first, as clicking the button does. The next step
  // can disable this field (User ID during OTP), and on the web a field
  // disabled while it has the keyboard leaves its browser input read-only:
  // back on User ID after Cancel, nothing typed reached it.
  final focusNode = FocusManager.instance.primaryFocus;

  focusNode?.unfocus();

  try {
    await action();
  } finally {
    _rxIsSubmitting.value = false;

    // Still on the same step (wrong OTP, unknown user): back to the field.
    // A new step puts the cursor in its own field.
    if (loginController.rxLoginState.value == loginState) {
      focusNode?.requestFocus();
    }
  }
}

class LoginView extends StatefulWidget {
  const LoginView({super.key});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  // Kept for the whole login flow: the router builds a new LoginView on
  // every step, and focus nodes made afresh each time (while the old field
  // still held focus) left User ID untypeable on the web after going back
  // from the OTP step.
  final FocusNode _userIdFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();
  final FocusNode _otpFocusNode = FocusNode();
  final FocusNode _newPasswordFocusNode = FocusNode();
  final FocusNode _confirmPasswordFocusNode = FocusNode();

  /// The step whose field was last given the cursor.
  LoginState? _focusedLoginState;

  @override
  void dispose() {
    _userIdFocusNode.dispose();
    _passwordFocusNode.dispose();
    _otpFocusNode.dispose();
    _newPasswordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();

    super.dispose();
  }

  /// Gives [loginState]'s field the cursor when the step changes, so the user
  /// can type and press Enter straight away. Done after the frame, once the
  /// field is built and enabled for the step (User ID is disabled during
  /// the others).
  void _focusFieldOf(LoginState loginState) {
    if (loginState == _focusedLoginState) {
      return;
    }

    _focusedLoginState = loginState;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      final focusNode = switch (loginState) {
        LoginState.password => _passwordFocusNode,
        LoginState.otp => _otpFocusNode,
        LoginState.setPassword => _newPasswordFocusNode,
        _ => _userIdFocusNode,
      };

      focusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final loginController = Get.find<LoginController>();

    // Phone sized: smaller header, and the page scrolls (see below).
    final isCompact = context.isCompact;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Obx(
        () {
          _focusFieldOf(loginController.rxLoginState.value);

          // Built in here: they read the observables this Obx tracks.
          // Sized from the controller, which loads after the screen shows.
          final video = RepaintBoundary(
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: loginController.videoPlayerController,
              builder: (context, video, child) => FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: video.size.width,
                  height: video.size.height,
                  child: child,
                ),
              ),
              child: VideoPlayer(loginController.videoPlayerController),
            ),
          );

          final header = Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                color: Colors.white,
                height: 100,
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (!isCompact)
                    const SizedBox(
                      width: 140,
                    ),
                  Container(
                    margin: EdgeInsets.only(top: 20),
                    child: Image.asset(
                      'assets/digital-nws.png',
                      height: isCompact ? 40 : 60,
                    ),
                  ),
                  Image.asset(
                    'assets/50_years.png',
                    height: isCompact ? 90 : 140,
                    width: isCompact ? 90 : 140,
                  ),
                ],
              ),
            ],
          );

          // Each button's action, null while the button is disabled. Enter in
          // the step's field runs the same one.
          final sendOtp = loginController.rxUserId.value.isEmpty
              ? null
              : loginController.validateUser;

          final logIn = loginController.rxPassword.value.isEmpty
              ? null
              : loginController.validatePassword;

          final verifyOtp = loginController.rxOtp.value.isEmpty
              ? null
              : loginController.validateOtp;

          final setPassword = loginController.rxPassword.value.trim().isEmpty ||
                  loginController.rxConfirmPassword.value !=
                      loginController.rxPassword.value
              ? null
              : loginController.setPassword;

          final card = Container(
            // margin: EdgeInsets.all(16),
            constraints: const BoxConstraints(maxWidth: 600),
            // padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16.0),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 10,
                  offset: Offset(0, 5),
                ),
              ],
              color: Colors.black26,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(
                  height: 16,
                ),
                const Text(
                  'DIGITAL WORLD',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  height: 16,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: const Text(
                    'Welcome to our Portal which is for Buyers looking to place & track their Orders with ease, comfort and convenience, with a few clicks.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(
                  height: 16,
                ),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(isCompact ? 16 : 32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.zero,
                      bottom: Radius.circular(16),
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      // TextField(
                      //   controller:
                      //       loginController.userIdTextEditingController,
                      //   decoration: InputDecoration(
                      //     labelText: 'User ID',
                      //     border: OutlineInputBorder(),
                      //   ),
                      // ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        runSpacing: 16,
                        children: [
                          SizedBox(
                            width: 150,
                            child: NewOrderTextField(
                              focusNode: _userIdFocusNode,
                              inputFormatters: [UpperCaseTextFormatter()],
                              isEnabled: loginController.rxLoginState.value ==
                                  LoginState.loggedOut,
                              labelText: 'User ID',
                              rxString: loginController.rxUserId,
                              onSubmitted: () => _submit(sendOtp),
                            ),
                          ),
                          if (loginController.rxLoginState.value ==
                              LoginState.password) ...[
                            SizedBox(width: 16),
                            SizedBox(
                              width: 150,
                              child: NewOrderTextField(
                                focusNode: _passwordFocusNode,
                                obscureText: true,
                                labelText: 'Password',
                                rxString: loginController.rxPassword,
                                onSubmitted: () => _submit(logIn),
                              ),
                            ),
                          ],
                          if (loginController.rxLoginState.value ==
                              LoginState.otp) ...[
                            SizedBox(width: 16),
                            SizedBox(
                              width: 150,
                              child: NewOrderTextField(
                                focusNode: _otpFocusNode,
                                labelText: 'OTP',
                                rxString: loginController.rxOtp,
                                onSubmitted: () => _submit(verifyOtp),
                              ),
                            ),
                          ],
                          if (loginController.rxLoginState.value ==
                              LoginState.setPassword) ...[
                            SizedBox(width: 16),
                            SizedBox(
                              width: 150,
                              child: NewOrderTextField(
                                focusNode: _newPasswordFocusNode,
                                obscureText: true,
                                labelText: 'New Password',
                                rxString: loginController.rxPassword,
                                // On to Confirm Password, which is enabled
                                // once a new password is typed.
                                onSubmitted: () {
                                  if (loginController.rxPassword.isNotEmpty) {
                                    _confirmPasswordFocusNode.requestFocus();
                                  }
                                },
                              ),
                            ),
                            SizedBox(width: 16),
                            SizedBox(
                              width: 150,
                              child: NewOrderTextField(
                                focusNode: _confirmPasswordFocusNode,
                                obscureText: true,
                                labelText: 'Confirm Password',
                                isEnabled:
                                    loginController.rxPassword.isNotEmpty,
                                rxString: loginController.rxConfirmPassword,
                                onSubmitted: () => _submit(setPassword),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(
                        height: 32,
                      ),
                      if (loginController.rxLoginState.value ==
                          LoginState.loggedOut)
                        PrimaryButton(
                          iconData: Icons.login_outlined,
                          text: 'Send OTP',
                          onPressed:
                              sendOtp == null ? null : () => _submit(sendOtp),
                          isBusy: _rxIsSubmitting.value,
                        ),
                      if (loginController.rxLoginState.value ==
                          LoginState.password)
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 12,
                          children: [
                            SecondaryButton(
                              text: 'Change User/Password',
                              wait: false,
                              onPressed: loginController.forgotPassword,
                            ),
                            SizedBox(width: 32),
                            PrimaryButton(
                              iconData: Icons.login_outlined,
                              text: 'Login',
                              onPressed:
                                  logIn == null ? null : () => _submit(logIn),
                              isBusy: _rxIsSubmitting.value,
                            ),
                          ],
                        ),
                      if (loginController.rxLoginState.value == LoginState.otp)
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 12,
                          children: [
                            SecondaryButton(
                              text: 'Cancel',
                              wait: false,
                              onPressed: () async {
                                loginController.rxLoginState.value =
                                    LoginState.loggedOut;
                                loginController.rxUserId.value = '';
                                loginController.rxOtp.value = '';
                              },
                            ),
                            SizedBox(width: 32),
                            PrimaryButton(
                              iconData: Icons.login_outlined,
                              text: 'Verify OTP',
                              onPressed: verifyOtp == null
                                  ? null
                                  : () => _submit(verifyOtp),
                              isBusy: _rxIsSubmitting.value,
                            ),
                          ],
                        ),
                      if (loginController.rxLoginState.value ==
                          LoginState.setPassword)
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 12,
                          children: [
                            SecondaryButton(
                              text: 'Cancel',
                              wait: false,
                              onPressed: () async {
                                loginController.rxLoginState.value =
                                    LoginState.loggedOut;
                                loginController.rxUserId.value = '';
                                loginController.rxOtp.value = '';
                              },
                            ),
                            SizedBox(width: 32),
                            PrimaryButton(
                              iconData: Icons.login_outlined,
                              text: 'Set Password',
                              onPressed: setPassword == null
                                  ? null
                                  : () => _submit(setPassword),
                              isBusy: _rxIsSubmitting.value,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );

          // Below this width the branding gets its own line under the
          // address and contacts: beside them it would leave them too
          // little room (the email broke mid-word).
          final isFooterTwoRows =
              !isCompact && MediaQuery.sizeOf(context).width < 1200;

          const address = _FooterLine(
            icon: Icons.location_on,
            text: 'Vardhman Yarns & Threads Ltd, Central Marketing '
                'Office, 1st Floor, Palm Court Sector 16, M.G.Road '
                'Gurugram - 122001',
          );

          const contacts = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: <Widget>[
              _FooterLine(
                icon: Icons.phone,
                // No-break spaces: a narrow footer wraps after the comma,
                // never inside a number.
                text: '+91 124-4981600 , +91 124-4981601',
              ),
              _FooterLine(
                icon: Icons.email,
                text: 'info@vardhmanthreads.in',
              ),
            ],
          );

          // As wide as its content, scaled down rather than squeezed when
          // there is not enough room.
          final branding = ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isCompact || isFooterTwoRows
                  ? double.infinity
                  : MediaQuery.sizeOf(context).width * 0.42,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _FooterBranding(isCompact: isCompact),
            ),
          );

          final footer = Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 16 : 32,
              vertical: 18,
            ),
            color: Colors.black,
            child: DefaultTextStyle(
              style: TextStyle(
                color: Colors.white,
              ),
              child: isCompact
                  // Phone: one under the other.
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 14,
                      children: <Widget>[address, contacts, branding],
                    )
                  // Address | phone + email | branding, with even gaps and a
                  // thin divider between them; on a narrower window the
                  // branding is centred on the line below.
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 14,
                      children: <Widget>[
                        Row(
                          spacing: 24,
                          children: <Widget>[
                            const Expanded(flex: 5, child: address),
                            const _FooterDivider(),
                            const Expanded(flex: 3, child: contacts),
                            if (!isFooterTwoRows) ...<Widget>[
                              const _FooterDivider(),
                              branding,
                            ],
                          ],
                        ),
                        if (isFooterTwoRows) branding,
                      ],
                    ),
            ),
          );

          return SafeArea(
            child: isCompact
                // Phone: header, card and footer scroll as one column over the
                // video, so they never overlap.
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      video,
                      LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                header,
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: card,
                                ),
                                footer,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      video,
                      Align(alignment: Alignment.topCenter, child: header),
                      Align(alignment: Alignment.center, child: card),
                      Align(alignment: Alignment.bottomCenter, child: footer),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

/// A red icon and its text, wrapping instead of overflowing.
class _FooterLine extends StatelessWidget {
  const _FooterLine({required this.icon, required this.text});

  final IconData icon;

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, color: VardhmanColors.red, size: 20),
        const SizedBox(width: 10),
        Flexible(child: Text(text, style: const TextStyle(height: 1.4))),
      ],
    );
  }
}

/// Thin line between footer blocks when side by side.
class _FooterDivider extends StatelessWidget {
  const _FooterDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 44, color: Colors.white24);
  }
}

/// The footer's last block, as in VYTL's design: logo | STITCH CONNECT over
/// B2B PORTAL | version | Designed & Developed by VYTL IT Team over
/// Innovation · AI · Excellence. On a phone the credit goes under the logo
/// and name, without the second divider.
class _FooterBranding extends StatelessWidget {
  const _FooterBranding({required this.isCompact});

  final bool isCompact;

  static const _titleSize = 16.0;

  static const _textSize = 12.0;

  static const _secondLineStyle = TextStyle(
    color: Color(0xFFD0D0D0),
    fontSize: _textSize,
    height: 1.2,
  );

  @override
  Widget build(BuildContext context) {
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipOval(
          child: Image.asset(
            'assets/vytl_icon_white.png',
            width: 34,
            height: 34,
            // The asset is 1528 px: decode a small copy.
            cacheWidth: 102,
          ),
        ),
        const SizedBox(width: 14),
        const _BrandingDivider(),
        const SizedBox(width: 14),
        const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: <Widget>[
            Text(
              'STITCH CONNECT',
              style: TextStyle(
                fontSize: _titleSize,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            Text('B2B PORTAL | v1.0.0', style: _secondLineStyle),
          ],
        ),
      ],
    );

    // First line as tall as STITCH CONNECT's, so both blocks' lines sit on
    // the same baselines across the divider.
    const credit = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        Text(
          'Designed & Developed by VYTL IT Team',
          style: TextStyle(
            fontSize: _textSize,
            fontWeight: FontWeight.w600,
            height: _titleSize / _textSize,
          ),
        ),
        Text('Innovation · AI · Excellence', style: _secondLineStyle),
      ],
    );

    if (isCompact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: <Widget>[brand, credit],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        brand,
        const SizedBox(width: 19),
        const _BrandingDivider(),
        const SizedBox(width: 14),
        credit,
      ],
    );
  }
}

/// The lighter line inside [_FooterBranding].
class _BrandingDivider extends StatelessWidget {
  const _BrandingDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1.5, height: 32, color: const Color(0xFFBEBEBE));
  }
}
