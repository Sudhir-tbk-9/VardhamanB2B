import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vardhman_b2b/api/api.dart';
import 'package:vardhman_b2b/user/user_controller.dart';
import 'package:vardhman_b2b/wallet/pay2corp_config.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';
import 'package:vardhman_b2b/wallet/pay2corp_service.dart';

/// Characters the bank takes in a name or an address line.
const pidNameChars = r'a-zA-Z0-9 .,/\-_';

/// [value] with every character outside [allowed] as a space, spaces
/// collapsed, cut to [maxLength]: auto-filled JDE data as the bank takes it.
String sanitizePidText(String? value, String allowed, int maxLength) {
  final text = (value ?? '')
      .replaceAll(RegExp('[^$allowed]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  return text.length > maxLength ? text.substring(0, maxLength).trim() : text;
}

/// A customer JDE confirmed, its data cut to what the bank takes.
class PidCustomer {
  const PidCustomer({
    required this.code,
    required this.name,
    this.companyCode,
    this.email = '',
    this.mobile = '',
    this.address1 = '',
    this.address2 = '',
    this.address3 = '',
  });

  final String code;

  final String name;

  final String? companyCode;

  final String email;

  final String mobile;

  final String address1;

  final String address2;

  final String address3;
}

/// The JDE and bank calls of Create PID, apart from its screen so that the
/// flow can be tested without them.
class CreatePidApi {
  const CreatePidApi();

  /// Verifies [code] in JDE and reads the customer's details.
  Future<({PidCustomer? customer, String? error})> findCustomer(
    String code,
  ) async {
    final response = await Api.postOrchestrator(
      Pay2CorpConfig.validateUserOrchestrator,
      {'Address_number': code},
    );

    final data = asMap(response?.data);

    if (response?.statusCode != 200 ||
        clean(data?['jde__status']) != 'SUCCESS') {
      return (
        customer: null,
        error: 'Could not verify the user. Please search again.',
      );
    }

    final details = data?['userDetails'];

    final user =
        details is List && details.isNotEmpty ? asMap(details.first) : null;

    if (clean(data?['status']) != 'SUCCESS' || user == null) {
      return (customer: null, error: 'No user exists with this User Code');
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

    String addressLine(List<String> parts) => sanitizePidText(
          parts.where((part) => part.trim().isNotEmpty).join(', '),
          pidNameChars,
          200,
        );

    return (
      customer: PidCustomer(
        code: code,
        name: sanitizePidText('${user['Alpha Name'] ?? ''}', pidNameChars, 100),
        companyCode: clean(user['Business Unit']) ??
            clean(userData?.companyCode.present == true
                ? userData!.companyCode.value
                : null),
        email: _firstEmail(
          userData?.email.present == true ? userData!.email.value : null,
        ),
        mobile: _firstMobile(
          userData?.mobileNumber.present == true
              ? userData!.mobileNumber.value
              : null,
        ),
        address1: address == null ? '' : addressLine([address.addressLine1]),
        address2: address == null
            ? ''
            : addressLine([
                address.addressLine2,
                address.addressLine3,
                address.addressLine4,
              ]),
        address3: address == null
            ? ''
            : addressLine([address.city, address.state, address.postalCode]),
      ),
      error: null,
    );
  }

  /// Registers the payer with the bank.
  Future<Pay2CorpReply> register(
    Map<String, Object?> message, {
    required String userCode,
  }) =>
      Pay2CorpService.call('registerPayer', message, logId: userCode);

  /// Saves a PID the bank made in JDE; whether JDE took it.
  Future<bool> saveInJde({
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
}
