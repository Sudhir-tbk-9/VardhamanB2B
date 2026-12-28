import 'dart:developer';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';
import 'package:universal_html/html.dart' as html;
import 'package:vardhman_b2b/wallet/wallet_topup.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/bulk/bulk_controller.dart';
import 'package:vardhman_b2b/catalog/catalog_controller.dart';
import 'package:vardhman_b2b/common/payment_log.dart';
import 'package:vardhman_b2b/common/payment_return.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/dtm/dtm_controller.dart';
import 'package:vardhman_b2b/home/home_controller.dart';
import 'package:vardhman_b2b/login/idle_logout.dart';
import 'package:vardhman_b2b/invoices/invoices_controller.dart';
import 'package:vardhman_b2b/labdip/labdip_controller.dart';
import 'package:vardhman_b2b/orders/order_review_controller.dart';
import 'package:vardhman_b2b/orders/orders_controller.dart';
import 'package:vardhman_b2b/sampling/sampling_controller.dart';
import 'package:vardhman_b2b/segment/segment_controller.dart';
import 'package:vardhman_b2b/user/user_controller.dart';
import 'package:video_player/video_player.dart';

enum LoginState {
  /// At app start and right after a logout: the saved user is being looked
  /// up (and JDE asked for a token), so a loader is shown. Showing User ID
  /// meanwhile, then switching to Password, moved the cursor out of the
  /// Password field on the web.
  unknown,
  loggedOut,
  otp,
  setPassword,
  password,

  /// Back from the payment gateway or an external link, or the page was
  /// refreshed while logged in: the saved session is being restored, so a
  /// loader is shown instead of the login form.
  resuming,
  loggedIn,
}

class LoginController extends GetxController {
  final _database = Get.find<Database>();

  late final VideoPlayerController videoPlayerController;

  final rxUserId = ''.obs;

  final rxOtp = ''.obs;

  final rxPassword = ''.obs;

  final rxConfirmPassword = ''.obs;

  final rxUserDetail = Rxn<UserDetail>();

  final rxLoginState = LoginState.unknown.obs;

  /// Whether the last login resumed a session (page refresh, back from the
  /// payment gateway or an external link) rather than one the user typed in.
  /// Only a resumed session reopens the tab it was on; a fresh login starts
  /// on Sampling (see appRouter).
  bool isSessionResumed = false;

  String _otp = '';
  String? _password;

  final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

  LoginController() {
    rxPassword.listen(passwordListener);

    // _init assigns videoPlayerController before its first await. The video
    // streams from the network, so the saved-session check runs alongside it
    // instead of waiting for it to buffer.
    _init();

    _checkUser();

    _idleLogout.start();
  }

  /// Logs the user out after 5 minutes without activity.
  late final _idleLogout = IdleLogout(
    isLoggedIn: () => rxLoginState.value == LoginState.loggedIn,
    onTimeout: _logOutWhenIdle,
  );

  void _logOutWhenIdle() {
    debugPrint('[SESSION] Logged out after '
        '${_idleLogout.timeout.inMinutes} minutes of inactivity');

    lockUser();

    toastification.show(
      autoCloseDuration: Duration(seconds: 8),
      primaryColor: VardhmanColors.orange,
      title: Text('You were logged out after '
          '${_idleLogout.timeout.inMinutes} minutes of inactivity'),
    );
  }

  @override
  void onClose() {
    _idleLogout.stop();

    super.onClose();
  }

  void passwordListener(String newPassword) {
    if (newPassword.trim().isEmpty) {
      rxConfirmPassword.value = '';
    }
  }

  Future<void> _init() async {
    try {
      videoPlayerController = VideoPlayerController.networkUrl(
        Uri.parse('https://b2b.amefird.in/vytlold/assets/img/B2B.mp4'),
        videoPlayerOptions: VideoPlayerOptions(
          webOptions: VideoPlayerWebOptions(
            allowRemotePlayback: true,
          ),
        ),
      );

      await videoPlayerController.initialize();

      await videoPlayerController.setVolume(0);

      await videoPlayerController.setLooping(true);

      await videoPlayerController.play();
    } catch (e, stack) {
      log('Video initialization error: $e', stackTrace: stack);
    }
  }

  /// The build whose login is saved in this browser (see [_thisBuild]), in
  /// localStorage.
  static const _loginBuildKey = 'loginBuild';

  /// This build: its base address, e.g. https://b2b.amefird.in/vytldev/ (PY)
  /// or https://b2b.amefird.in/ (PD), set by --base-href at build time.
  String get _thisBuild {
    try {
      return html.document.baseUri ?? Uri.base.origin;
    } catch (_) {
      return Uri.base.origin;
    }
  }

  /// PY and PD run on the same origin, so they share the browser storage:
  /// the session marker, the saved user and the saved password. Without this,
  /// changing the URL from the PY build to the PD build in a logged in tab
  /// logged straight into PD, past its OTP. A login saved by another build
  /// (or saved before the build was recorded) is forgotten, so this build
  /// asks for the User ID and OTP again.
  Future<void> _forgetLoginOfOtherBuild() async {
    String? savedBuild;

    try {
      savedBuild = html.window.localStorage[_loginBuildKey];
    } catch (_) {}

    final thisBuild = _thisBuild;

    if (savedBuild == thisBuild) {
      return;
    }

    final hasSavedUser =
        (await _database.managers.userDetails.get()).isNotEmpty;

    if (!hasSavedUser && savedBuild == null) {
      return;
    }

    debugPrint('[LOGIN] Saved login is from ${savedBuild ?? 'an unrecorded '
        'build'}, this build is $thisBuild: it is forgotten, so User ID and '
        'OTP are asked again');

    await _database.managers.userDetails.delete();

    final sharedPreferences = await SharedPreferences.getInstance();

    await sharedPreferences.remove('password');

    _setSessionActive(false);

    await clearPaymentReturn();

    try {
      html.window.localStorage.remove(_loginBuildKey);
    } catch (_) {}
  }

  void _recordLoginBuild() {
    try {
      html.window.localStorage[_loginBuildKey] = _thisBuild;
    } catch (e) {
      log('recordLoginBuild error - $e');
    }
  }

  /// Set in the tab's sessionStorage once logged in and removed on logout.
  /// It survives a page refresh but not closing the tab, so a refresh keeps
  /// the user logged in while a new tab still asks for the password.
  static const _sessionActiveKey = 'sessionActive';

  bool get _hasActiveSession {
    try {
      return html.window.sessionStorage[_sessionActiveKey] == 'true';
    } catch (_) {
      return false;
    }
  }

  void _setSessionActive(bool isActive) {
    try {
      if (isActive) {
        html.window.sessionStorage[_sessionActiveKey] = 'true';
      } else {
        html.window.sessionStorage.remove(_sessionActiveKey);

        SegmentController.clearStored();
      }
    } catch (e) {
      log('setSessionActive error - $e');
    }
  }

  /// Logs how the app was opened when it comes back from the gateway: the
  /// return URL with any query parameters and the referring page.
  /// The gateway's result when the app was opened by its return, read before
  /// the query string is cleared from the address bar.
  GatewayResult? _gatewayResult;

  void _logGatewayReturn() {
    final receiptNumber = pendingPaymentReceiptNumber;

    final url = Uri.base;

    _gatewayResult = gatewayResultOf(url);

    if (receiptNumber == null && !url.hasQuery) {
      return;
    }

    logPayment(
      'gateway_return',
      receiptNumber: receiptNumber,
      data: {
        'url': '$url',
        'query': url.queryParameters,
        'referrer': html.document.referrer,
        'returnToNavRailIndex': pendingPaymentReturn,
      },
    );
  }

  /// [canResume] is false after a deliberate logout, so a payment return
  /// marker still in sessionStorage does not log the user straight back in.
  Future<void> _checkUser({bool canResume = true}) async {
    try {
      await _forgetLoginOfOtherBuild();
    } catch (e, stack) {
      log('forgetLoginOfOtherBuild error: $e', stackTrace: stack);

      // Not sure whose login is saved: do not resume it without a login.
      canResume = false;
    }

    if (!canResume) {
      await clearPaymentReturn();

      _setSessionActive(false);
    }

    _logGatewayReturn();

    // Logged above, so the gateway's query string can leave the address bar.
    clearGatewayQueryFromUrl();

    // A failure with no pending receipt (marker expired, or another tab
    // started the payment) is not checked after login: say so right away.
    if (_gatewayResult?.isFailed == true &&
        pendingPaymentReceiptNumber == null) {
      _showPaymentFailed(null);
    }

    final isReturning = pendingPaymentReturn != null;

    // Back from the gateway / an external link, or the page was refreshed
    // while logged in: restore the session instead of asking for the password.
    final canRestore = canResume && (isReturning || _hasActiveSession);

    // A loader either way until _restoreUser settles on User ID, Password or
    // the home screen.
    rxLoginState.value = canRestore ? LoginState.resuming : LoginState.unknown;

    // The loader shows until this settles, so it must
    // not wait forever on JDE or the local database, nor stop on an error.
    try {
      await _restoreUser(canRestore: canRestore, isReturning: isReturning)
          .timeout(const Duration(seconds: 45));
    } catch (e, stack) {
      log('Session restore failed: $e', stackTrace: stack);

      // Still on the loader after a logout: on to the login form.
      if (rxLoginState.value == LoginState.unknown) {
        rxLoginState.value = rxUserDetail.value == null
            ? LoginState.loggedOut
            : LoginState.password;
      }

      if (rxLoginState.value == LoginState.resuming) {
        rxLoginState.value = rxUserDetail.value == null
            ? LoginState.loggedOut
            : LoginState.password;

        toastification.show(
          autoCloseDuration: Duration(seconds: 3),
          primaryColor: VardhmanColors.red,
          title: const Text('Could not restore your session. Please log in.'),
          alignment: Alignment.bottomCenter,
        );

        if (isReturning) {
          logPayment(
            'session_restore_failed',
            receiptNumber: pendingPaymentReceiptNumber,
            data: 'Restore failed ($e), login screen shown',
          );
        }
      }
    }
  }

  Future<void> _restoreUser({
    required bool canRestore,
    required bool isReturning,
  }) async {
    // Normally one row, but browsers that logged in as another user before
    // _registerSession cleared the table have several: take the last saved
    // (getSingleOrNull threw, leaving the loader up for good).
    rxUserDetail.value =
        (await _database.managers.userDetails.get()).lastOrNull;

    if (rxUserDetail.value == null) {
      rxLoginState.value = LoginState.loggedOut;
    }

    if (rxUserDetail.value != null) {
      rxUserId.value = rxUserDetail.value!.soldToNumber;

      final isTokenRefreshed =
          await refreshToken(rxUserDetail.value!.soldToNumber);

      if (isTokenRefreshed) {
        await _refreshUserDetailFromJde();
      }

      final SharedPreferences sharedPreferences =
          await SharedPreferences.getInstance();

      _password = sharedPreferences.getString('password');

      if (_password == null) {
        rxLoginState.value = LoginState.loggedOut;
      } else if (isTokenRefreshed && canRestore) {
        // Back from the payment gateway / external link, or a refresh:
        // resume the session on the tab it was left from instead of asking
        // for the password.
        await _logIn(rxUserDetail.value!, isResumed: true);

        if (rxLoginState.value != LoginState.loggedIn) {
          rxLoginState.value = LoginState.password;

          if (isReturning) {
            logPayment(
              'session_restore_failed',
              receiptNumber: pendingPaymentReceiptNumber,
              data: 'Login failed, password screen shown',
            );
          }
        }
      } else {
        rxLoginState.value = LoginState.password;

        if (isReturning) {
          logPayment(
            'session_restore_failed',
            receiptNumber: pendingPaymentReceiptNumber,
            data: 'JDE token refresh failed, password screen shown',
          );
        }
      }
    }
  }

  /// The saved row keeps the login ID in `soldToNumber` for non-CUSTOMER
  /// roles (see [_registerSession]), which JDE rejects as a customer number.
  /// Rebuild the user from JDE as a fresh login does; keep the saved row if
  /// JDE does not answer.
  Future<void> _refreshUserDetailFromJde() async {
    final userDetailsCompanion = await Api.fetchUserData(rxUserId.value);

    if (userDetailsCompanion == null) {
      return;
    }

    rxUserDetail.value = UserDetail(
      soldToNumber: userDetailsCompanion.soldToNumber.value,
      isMobileUser: userDetailsCompanion.isMobileUser.value,
      mobileNumber: userDetailsCompanion.mobileNumber.value,
      canSendSMS: userDetailsCompanion.canSendSMS.value,
      whatsAppNumber: userDetailsCompanion.whatsAppNumber.value,
      canSendWhatsApp: userDetailsCompanion.canSendWhatsApp.value,
      email: userDetailsCompanion.email.value,
      name: userDetailsCompanion.name.value,
      companyCode: userDetailsCompanion.companyCode.value,
      companyName: userDetailsCompanion.companyName.value,
      role: userDetailsCompanion.role.value,
      category: userDetailsCompanion.category.value,
      discountPercent: userDetailsCompanion.discountPercent.value,
    );
  }

  Future<String> getDeviceInfoString() async {
    String deviceInfoString = 'Unknown Device';

    try {
      if (GetPlatform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        deviceInfoString = '${androidInfo.brand} ${androidInfo.model}';
      } else if (GetPlatform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        deviceInfoString = '${iosInfo.name} ${iosInfo.model}';
      } else if (GetPlatform.isWeb) {
        final webInfo = await deviceInfo.webBrowserInfo;
        deviceInfoString = '${webInfo.browserName} ${webInfo.userAgent}';
      }
    } catch (e) {
      log('Failed to get device name: $e');
    }

    return deviceInfoString;
  }

  Future<bool> refreshToken(String userId) async {
    await Api.logout();

    final deviceInfoString = await getDeviceInfoString();

    final deviceName = '${deviceInfoString}_$userId';

    // A token request now and then fails (network blip, AIS busy): tried
    // up to three times, a moment apart, before "Connection error!".
    var isTokenSuccess = false;

    for (var attempt = 1; attempt <= 3 && !isTokenSuccess; attempt++) {
      if (attempt > 1) {
        await Future.delayed(Duration(seconds: attempt - 1));
      }

      isTokenSuccess = await Api.fetchToken(deviceName);
    }

    // No toast here: the token is behind the scenes, and "Connection error!"
    // only puzzled users. Send OTP shows nothing either; a session restore
    // just shows the password screen. The reason is in the browser console
    // ([TOKEN], Api.fetchToken).
    return isTokenSuccess;
  }

  Future<void> validateUser() async {
    // Token failed even after refreshToken's own retries: Send OTP runs
    // again by itself, a few times and a moment apart, with the button
    // spinning throughout. If JDE still does not answer it stops without a
    // message (the reason is in the console, [TOKEN]); the button can be
    // clicked again. Not endless, so a JDE outage does not spin forever.
    var isTokenRefreshed = false;

    for (var round = 1; round <= 3 && !isTokenRefreshed; round++) {
      if (round > 1) {
        await Future.delayed(const Duration(seconds: 2));
      }

      isTokenRefreshed = await refreshToken(rxUserId.value);
    }

    if (isTokenRefreshed) {
      final userDetailsCompanion = await Api.fetchUserData(rxUserId.value);

      if (userDetailsCompanion != null) {
        if (!userDetailsCompanion.isMobileUser.value) {
          _otp = await Api.generateAndSendOtp(
              userDetailsCompanion.mobileNumber.value);

          // _otp = "1234";

          toastification.show(
            autoCloseDuration: Duration(seconds: 3),
            primaryColor: VardhmanColors.green,
            alignment: Alignment.bottomCenter,
            title: Text(
              'OTP sent to ${userDetailsCompanion.mobileNumber.value}',
            ),
          );

          rxUserDetail.value = UserDetail(
            soldToNumber: userDetailsCompanion.soldToNumber.value,
            isMobileUser: userDetailsCompanion.isMobileUser.value,
            mobileNumber: userDetailsCompanion.mobileNumber.value,
            canSendSMS: userDetailsCompanion.canSendSMS.value,
            whatsAppNumber: userDetailsCompanion.whatsAppNumber.value,
            canSendWhatsApp: userDetailsCompanion.canSendWhatsApp.value,
            email: userDetailsCompanion.email.value,
            name: userDetailsCompanion.name.value,
            companyCode: userDetailsCompanion.companyCode.value,
            companyName: userDetailsCompanion.companyName.value,
            role: userDetailsCompanion.role.value,
            category: userDetailsCompanion.category.value,
            discountPercent: userDetailsCompanion.discountPercent.value,
          );

          rxLoginState.value = LoginState.otp;
        } else {
          toastification.show(
            autoCloseDuration: Duration(seconds: 3),
            primaryColor: VardhmanColors.red,
            title: const Text('User is not a B2B Portal user!'),
            alignment: Alignment.bottomCenter,
          );
        }
      } else {
        toastification.show(
          autoCloseDuration: Duration(seconds: 3),
          primaryColor: VardhmanColors.red,
          title: const Text('User not found!'),
          alignment: Alignment.bottomCenter,
        );
      }
    }
  }

  Future<void> validateOtp() async {
    if (rxOtp.value == _otp) {
      rxLoginState.value = LoginState.setPassword;
    } else {
      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: const Text('Incorrect OTP!'),
        alignment: Alignment.bottomCenter,
      );
    }
  }

  Future<void> validatePassword() async {
    if (rxPassword.value == _password) {
      await _logIn(
        rxUserDetail.value!,
      );
    } else {
      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: const Text('Incorrect password!'),
        alignment: Alignment.bottomCenter,
      );
    }
  }

  Future<void> setPassword() async {
    final SharedPreferences sharedPreferences =
        await SharedPreferences.getInstance();

    var data =
        await sharedPreferences.setString('password', rxConfirmPassword.value);

    if (rxUserDetail.value != null) {
      await _logIn(rxUserDetail.value!);
    }
  }

  Future<void> _logIn(UserDetail userDetail, {bool isResumed = false}) async {
    isSessionResumed = isResumed;

    try {
      await _registerSession(userDetail);
    } catch (e, stack) {
      log('Login error: $e', stackTrace: stack);

      toastification.show(
        autoCloseDuration: Duration(seconds: 3),
        primaryColor: VardhmanColors.red,
        title: const Text('Connection error! Please try again.'),
        alignment: Alignment.bottomCenter,
      );
    }
  }

  Future<void> _registerSession(UserDetail userDetail) async {
    await resetController(
      () => UserController(
        userDetail: userDetail,
        customerDetail: userDetail,
      ),
      tag: 'userController',
    );

    // Before the catalog, which filters its articles by the segment.
    await resetController(() => SegmentController());

    await resetController(() => CatalogController());

    await resetController(() => OrderReviewController());

    await resetController(() => OrdersController());

    await resetController(() => DtmController());

    await resetController(() => SamplingController());

    await resetController(() => LabdipController());

    await resetController(() => BulkController());

    await resetController(() => InvoicesController());

    await resetController(() => HomeController());

    final paymentReturnIndex = pendingPaymentReturn;

    final paymentReceiptNumber = pendingPaymentReceiptNumber;

    if (paymentReturnIndex != null) {
      Get.find<HomeController>().rxNavRailIndex.value = paymentReturnIndex;
    }

    if (paymentReceiptNumber == null) {
      await clearPaymentReturn();
    }

    // One saved user: the table is keyed by user ID, so logging in as
    // someone else would otherwise add a second row (see _restoreUser).
    await _database.managers.userDetails.delete();

    await _database.managers.userDetails.create(
      (o) => UserDetailsCompanion.insert(
        soldToNumber: (rxUserDetail.value!.role == 'CUSTOMER')
            ? rxUserDetail.value!.soldToNumber
            : rxUserId.value,
        isMobileUser: rxUserDetail.value!.isMobileUser,
        mobileNumber: rxUserDetail.value!.mobileNumber,
        canSendSMS: rxUserDetail.value!.canSendSMS,
        whatsAppNumber: rxUserDetail.value!.whatsAppNumber,
        canSendWhatsApp: rxUserDetail.value!.canSendWhatsApp,
        email: rxUserDetail.value!.email,
        name: rxUserDetail.value!.name,
        companyCode: rxUserDetail.value!.companyCode,
        companyName: rxUserDetail.value!.companyName,
        role: rxUserDetail.value!.role,
        category: rxUserDetail.value!.category,
        discountPercent: rxUserDetail.value!.discountPercent,
      ),
      mode: InsertMode.insertOrReplace,
    );

    rxLoginState.value = LoginState.loggedIn;

    _setSessionActive(true);

    _recordLoginBuild();

    toastification.show(
      autoCloseDuration: Duration(seconds: 3),
      primaryColor: VardhmanColors.green,
      title: Text('Logged in as ${userDetail.name}'),
    );

    if (paymentReceiptNumber != null) {
      _checkPaymentStatus(paymentReceiptNumber);
    }

    // Back from the wallet's Top Up page: the Wallet again (PY only).
    reopenWalletAfterTopUp();
  }

  /// Back from the payment gateway: reads the gateway result for the receipt.
  /// Only logged and shown for now, until the status format is known. When
  /// the gateway itself reported a failure, that is shown instead.
  Future<void> _checkPaymentStatus(String receiptNumber) async {
    final isFailed = _gatewayResult?.isFailed == true;

    try {
      if (isFailed) {
        _showPaymentFailed(receiptNumber);

        // The invoice flow saved this payment before leaving; it was not
        // made, so the Open tab should not show it as the last payment.
        await Get.find<InvoicesController>()
            .dismissLastPayment(receiptNumber: receiptNumber);
      }

      final status = await Api.getPaymentStatus(receiptNumber);

      log('Payment status for $receiptNumber: $status');

      logPayment(
        'payment_status_shown',
        receiptNumber: receiptNumber,
        data: status ?? 'No status returned',
      );

      // toastification, not Get.showSnackbar: this runs while home replaces
      // the login view, before GetX's overlay exists ("No Overlay widget
      // found").
      if (!isFailed) {
        toastification.show(
          autoCloseDuration: const Duration(seconds: 10),
          primaryColor: VardhmanColors.green,
          alignment: Alignment.bottomCenter,
          title: Text('Payment status ($receiptNumber)'),
          description: Text(status ?? 'No status returned'),
        );
      }

      Get.find<InvoicesController>().refreshInvoices();
    } catch (e, stack) {
      log('Payment status error: $e', stackTrace: stack);

      logPayment(
        'payment_status_check_error',
        receiptNumber: receiptNumber,
        data: '$e',
      );
    } finally {
      await clearPaymentReturn();
    }
  }

  void _showPaymentFailed(String? receiptNumber) {
    final errorMessage = _gatewayResult?.errorMessage;

    logPayment(
      'payment_failed_shown',
      receiptNumber: receiptNumber,
      data: errorMessage ?? 'No error message returned',
    );

    toastification.show(
      autoCloseDuration: const Duration(seconds: 10),
      primaryColor: VardhmanColors.red,
      alignment: Alignment.bottomCenter,
      title: Text(
        receiptNumber == null
            ? 'Payment not completed'
            : 'Payment not completed ($receiptNumber)',
      ),
      description: Text(
        '${errorMessage ?? 'The payment gateway reported an error.'} '
        'Please try again.',
      ),
    );
  }

  Future<void> resetController<T extends GetxController>(
      T Function() controller,
      {String? tag}) async {
    await Get.delete<T>(tag: tag, force: true);

    Get.put<T>(
      controller(),
      permanent: true,
      tag: tag,
    );
  }

  void lockUser() {
    // Messages from the session (e.g. "Order ... placed successfully!") do
    // not carry over to the login screen or the next login.
    toastification.dismissAll(delayForAnimation: false);

    rxOtp.value = '';

    rxPassword.value = '';

    rxConfirmPassword.value = '';

    _checkUser(canResume: false);
  }

  Future<void> forgotPassword() async {
    _clearAllInputs();

    rxLoginState.value = LoginState.loggedOut;
  }

  void _clearAllInputs() {
    rxUserId.value = '';

    rxOtp.value = '';

    rxPassword.value = '';

    rxConfirmPassword.value = '';
  }
}
