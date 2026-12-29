import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:drift/drift.dart';
import 'package:get/get.dart' as getx;
import 'package:http_parser/http_parser.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vardhman_b2b/api/api_activity.dart';
import 'package:vardhman_b2b/api/branch_stock.dart';
import 'package:vardhman_b2b/api/buyer_info.dart';
import 'package:vardhman_b2b/api/invoice_info.dart';
import 'package:vardhman_b2b/api/item_catalog_info.dart';
import 'package:vardhman_b2b/api/labdip_feedback.dart';
import 'package:vardhman_b2b/api/labdip_table_row.dart';
import 'package:vardhman_b2b/api/order_detail_line.dart';
import 'package:vardhman_b2b/api/order_header_line.dart';
import 'package:vardhman_b2b/api/order_inquiry_line.dart';
import 'package:vardhman_b2b/api/order_summary.dart';
import 'package:vardhman_b2b/api/sampling_feedback.dart';
import 'package:vardhman_b2b/api/sampling_table_row.dart';
import 'package:vardhman_b2b/api/user_address.dart';
import 'package:vardhman_b2b/common/payment_log.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/segment/segment_controller.dart';
import 'package:vardhman_b2b/labdip/labdip_controller.dart';
import 'dart:developer';
import 'package:vardhman_b2b/sample_data.dart';
import 'package:vardhman_b2b/sampling/sampling_controller.dart';

/// The invoice PDF server (/invoice-pdf/, proxied to 8081) gave no answer:
/// connection refused, timed out, or blocked by the browser. A server-side
/// issue, not a missing invoice.
class InvoiceServerUnreachable implements Exception {
  InvoiceServerUnreachable([this.message]);

  final String? message;

  @override
  String toString() => 'InvoiceServerUnreachable: $message';
}

class Api {
  static final _fileDio = Dio(
    BaseOptions(
      // baseUrl: 'https://localhost:8081',
      // Invoice PDFs through the main site (443): Apache proxies
      // /invoice-pdf/ to /download/CAMSInvoicing/ of the FTP-HTTPS proxy on
      // 8081, whose self-signed certificate and missing CORS headers
      // browsers refuse (docs/INVOICE_PDF_PROXY.md). Not /download/: PD's
      // web root has a real download/CAMSInvoicing folder.
      // baseUrl: 'https://b2b.amefird.in:8081',
      baseUrl: 'https://b2b.amefird.in',
      headers: {'Authorization': 'Basic dnl0bDpPQUlJSkRvaWpmQCM='},
      // sendTimeout: Duration(seconds: 60),
      // connectTimeout: Duration(seconds: 60),
      // receiveTimeout: Duration(seconds: 60),
      validateStatus: (status) => true,
      receiveDataWhenStatusError: true,
    ),
  )..interceptors.add(
      InterceptorsWrapper(
        onRequest: (requestOptions, handler) {
          ApiActivity.started();
          handler.next(requestOptions);
        },
        onResponse: (response, handler) {
          ApiActivity.finished();
          handler.next(response);
        },
        onError: (error, handler) {
          ApiActivity.finished();
          handler.next(error);
        },
      ),
    );

  // ..httpClientAdapter = IOHttpClientAdapter(
  //     createHttpClient: () =>
  //         HttpClient()..badCertificateCallback = (_, __, ___) => true,
  //   );

  // for PD
  // for PY
  static final _dio = Dio(
    BaseOptions(
      baseUrl: 'https://erptest.vardhmanthreads.in/jderest',
      // baseUrl: 'https://erp.vardhmanthreads.in/jderest',
      // TODO - Change this as per environment - erpdev / erptest / erp
      headers: {
        // No Connection / Accept-Encoding: browsers refuse to let a page set
        // them (a console warning per request) and set their own.
        'Content-Type': 'application/json',
        'Accept': '*/*',
      },
      sendTimeout: const Duration(seconds: 180),
      connectTimeout: const Duration(seconds: 180),
      receiveTimeout: const Duration(seconds: 180),
      validateStatus: (status) => true,
      receiveDataWhenStatusError: true,
    ),
  )
    // ..httpClientAdapter = IOHttpClientAdapter(
    //   createHttpClient: () => HttpClient()
    //     ..badCertificateCallback =
    //         (X509Certificate cert, String host, int port) => true,
    // )
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (requestOptions, handler) {
          ApiActivity.started();
          _logOrderRequest(requestOptions);
          if (kDebugMode) {
            log(
              'REQUEST => [${requestOptions.method}] ${requestOptions.path} BODY: ${_logPreview(requestOptions.data)}',
            );
          }
          return handler.next(requestOptions);
        },
        onResponse: (response, handler) async {
          ApiActivity.finished();
          _logOrderResponse(response.requestOptions, response: response);
          if (kDebugMode) {
            log(
              'RESPONSE => [${response.statusCode}] ${response.requestOptions.path} => ${_logPreview(response.data)}',
            );
          }
          // debugPrint, not log(): log() never reaches the browser console,
          // and a JDE 500 only explains itself in its response body.
          if ((response.statusCode ?? 0) >= 500) {
            debugPrint(
              '[JDE ${response.statusCode}] ${response.requestOptions.path}\n'
              'REQUEST: ${jsonEncode(response.requestOptions.data, toEncodable: (value) => '$value')}\n'
              'RESPONSE: ${response.data}',
            );
          }
          if (response.statusCode == 444) {
            log('Token expired');

            final retried = await _retryWithFreshToken(response.requestOptions);

            if (retried != null) {
              return handler.resolve(retried);
            }

            // if (getx.Get.isRegistered<UserController>(tag: 'userController')) {
            //   final UserController userController =
            //       getx.Get.find<UserController>(tag: 'userController');

            //   userController.logOut();

            //   toastification.show(
            //     autoCloseDuration: Duration(seconds: 3),
            //     primaryColor: VardhmanColors.red,
            //     title: Text('Session Expired'),
            //   );
            // }
          }

          handler.next(response);
        },
        onError: (error, handler) {
          ApiActivity.finished();
          _logOrderResponse(
            error.requestOptions,
            response: error.response,
            error: error,
          );
          handler.next(error);
        },
      ),
    );

  /// Tag and label for calls logged in full: a caller's own
  /// `extra['logLabel']` (e.g. the Bulk import checks), else the
  /// `[ORDER]` label, else null for a call that is not logged.
  static String? _callLogLabel(RequestOptions options) {
    final logLabel = options.extra['logLabel'];

    if (logLabel is String) {
      return logLabel;
    }

    final orderLabel = _orderCallLabel(options);

    return orderLabel == null ? null : '[ORDER] $orderLabel';
  }

  /// What an order-related call is, for the `[ORDER]` log, or null for any
  /// other call. Every order type (Labdip, Sampling, both Rematch flows, DTM
  /// and Bulk) is placed through ORCH55CreateStagingData and told apart by
  /// the lines' DocumentType.
  static String? _orderCallLabel(RequestOptions options) {
    final path = options.path;
    final data = options.data;

    if (path.endsWith('/ORCH55CreateStagingData')) {
      final lines = data is Map ? data['Detail'] : null;
      final documentType =
          lines is List && lines.isNotEmpty && lines.first is Map
              ? lines.first['DocumentType']
              : null;

      return switch (documentType) {
        'LD' => 'Labdip order',
        'SA' => 'Sampling order',
        'DT' => 'DTM order',
        'BK' => 'Bulk order',
        _ => 'Order',
      };
    }

    if (path.endsWith('/ORCH55_SendSMSNotification_B2B')) {
      return 'Order SMS';
    }

    if (path == '/v2/file/upload') {
      return 'Order attachment';
    }

    if (path == '/v2/bsfnservice' &&
        data is Map &&
        data['name'] == 'X0010GetNextNumber') {
      return 'Order number';
    }

    return null;
  }

  /// Pretty JSON for the full call log. Multipart bodies list their fields
  /// and file sizes.
  static String _orderLogJson(Object? data) {
    return JsonEncoder.withIndent('  ', (value) => '$value').convert(
      data is FormData
          ? {
              for (final field in data.fields) field.key: field.value,
              for (final file in data.files)
                file.key: '<${file.value.filename ?? 'file'}, '
                    '${file.value.length} bytes>',
            }
          : data,
    );
  }

  /// Logs a tagged call's URL, headers and full payload to the browser
  /// console (debugPrint, so release builds log too). Auth tokens are cut
  /// short.
  static void _logOrderRequest(RequestOptions options) {
    final label = _callLogLabel(options);

    if (label == null) {
      return;
    }

    options.extra['orderLogStart'] = DateTime.now();

    final headers = {
      for (final MapEntry(:key, :value) in options.headers.entries)
        key: key == 'JDE-AIS-Auth' || key == 'Authorization'
            ? '${'$value'.substring(0, math.min(12, '$value'.length))}…'
            : value,
    };

    debugPrint(
      '$label → ${options.method} ${options.uri}\n'
      'HEADERS: ${_orderLogJson(headers)}\n'
      'PAYLOAD: ${_orderLogJson(options.data)}',
    );
  }

  /// Logs a tagged call's status, time taken and full response, or the
  /// error when no response came back.
  static void _logOrderResponse(
    RequestOptions options, {
    Response? response,
    DioException? error,
  }) {
    final label = _callLogLabel(options);

    if (label == null) {
      return;
    }

    final start = options.extra['orderLogStart'];
    final took = start is DateTime
        ? ' in ${DateTime.now().difference(start).inMilliseconds} ms'
        : '';
    final errorLine = error == null
        ? ''
        : 'ERROR: ${error.type.name} ${error.message ?? error.error}\n';

    debugPrint(
      '$label ← ${response?.statusCode ?? 'no response'}$took '
      '${options.method} ${options.uri}\n'
      '${errorLine}RESPONSE: ${_orderLogJson(response?.data)}',
    );
  }

  /// Short description of a request / response body for the debug log.
  /// Stringifying a full JDE rowset (thousands of rows) on every call stalls
  /// the UI thread, so large maps and lists are summarised instead.
  static String _logPreview(Object? data) {
    if (data is Map) {
      return '{${data.keys.take(8).join(', ')}${data.length > 8 ? ', …' : ''}}';
    }

    if (data is List) {
      return '[${data.length} items]';
    }

    final text = '$data';

    return text.length > 500 ? '${text.substring(0, 500)}…' : text;
  }

  static Future<bool>? _tokenRefresh;

  /// Re-issues the AIS token once for the current device and replays the
  /// request, so an expired session does not surface as empty screens.
  static Future<Response?> _retryWithFreshToken(
      RequestOptions requestOptions) async {
    final deviceName = _dio.options.headers['JDE-AIS-Auth-Device'];

    if (requestOptions.path.startsWith('/v2/tokenrequest') ||
        requestOptions.extra['tokenRetried'] == true ||
        deviceName is! String) {
      return null;
    }

    try {
      final isTokenRefreshed =
          await (_tokenRefresh ??= fetchToken(deviceName).whenComplete(
        () => _tokenRefresh = null,
      ));

      if (!isTokenRefreshed) {
        return null;
      }

      requestOptions.extra['tokenRetried'] = true;
      requestOptions.headers['JDE-AIS-Auth'] =
          _dio.options.headers['JDE-AIS-Auth'];

      return await _dio.fetch(requestOptions);
    } catch (e) {
      log('token retry error - $e');
    }

    return null;
  }

  static Future<bool> fetchToken(String deviceName) async {
    try {
      final response = await _dio.post(
        '/v2/tokenrequest',
        data: {
          // "username": "DEV14",
          // "password": "Secure@3",
          "username": "JDEMAPP",
          "password": "AppSecure#2",
          "deviceName": deviceName,
        },
      );

      if (response.statusCode == 200) {
        final token = response.data['userInfo']['token'];

        _dio.options.headers['JDE-AIS-Auth'] = token;
        _dio.options.headers['JDE-AIS-Auth-Device'] = deviceName;

        return true;
      }

      // debugPrint, not log(): shows in the browser console, so a rare
      // "Connection error!" at login can be traced to what AIS answered.
      debugPrint(
        '[TOKEN] tokenrequest failed: ${response.statusCode} ${response.data}',
      );
    } catch (e) {
      debugPrint('[TOKEN] tokenrequest error: $e');
    }

    return false;
  }

  /// Ship-To diagnostics in the browser console (debugPrint, not log(), which
  /// never reaches it). Filter the console on `[SHIPTO]`.
  static void logShipTo(String step, Object? data) {
    debugPrint(
      '[SHIPTO] $step: ${jsonEncode(data, toEncodable: (value) => '$value')}',
    );
  }

  static Future<bool> logout() async {
    // No token yet (first Send OTP of the visit): nothing to log out, and
    // the request only delayed the token request after it.
    if (!_dio.options.headers.containsKey('JDE-AIS-Auth')) {
      return true;
    }

    try {
      final response = await _dio.post(
        '/v2/tokenrequest/logout',
        data: {},
      );
      final sharedPrefs = getx.Get.find<SharedPreferences>();
      if (response.statusCode == 200) {
        _dio.options.headers.remove('JDE-AIS-Auth');
        _dio.options.headers.remove('JDE-AIS-Auth-Device');
        // sharedPrefs.clear();

        return true;
      }
    } catch (e) {
      log('logout error - $e');
    }

    return false;
  }

  static Future<String> generateAndSendOtp(String mobileNumber) async {
    // for PD
    //  final String otp = math.Random().nextInt(9999).toString().padLeft(4, '0');
    // for PY
    final String otp = '1234';
    //  return otp;

    // try {
    //   await _dio.post(
    //     '/orchestrator/ORCH55_SendOTPB2BPortal',
    //     data: {
    //       "OTP": otp,
    //       "Mobilenumber": mobileNumber,
    //     },
    //   );
    // } catch (e) {
    //   log(e.toString());
    // }

    return otp;
  }

  // static Future<void> sendOrderEntrySMS(
  //     {required String orderNumber, required String mobileNumber}) async {
  //   try {
  //     await Dio().post(
  //       'https://digimate.airtel.in:15443/BULK_API/InstantJsonPushV2',
  //       data: {
  //         "keyword": "New Order - VYTL Mobile App",
  //         "timeStamp": DateTime.now().millisecondsSinceEpoch.toString(),
  //         "dataSet": [
  //           {
  //             "UNIQUE_ID": "AIR8409265571",
  //             "OA": "VYTLMA",
  //             "MESSAGE":
  //                 "Your order with Order No.<$orderNumber> has been successfully placed. Thank you for using Vardhman MobileApp",
  //             "MSISDN": mobileNumber,
  //             "CHANNEL": "SMS",
  //             "CAMPAIGN_NAME": "vardhmant_hu",
  //             "CIRCLE_NAME": "DLT_SERVICE_EXPLICT",
  //             "USER_NAME": "vardhmant_hse",
  //             "DLT_TM_ID": "1001096933494158",
  //             "DLT_CT_ID": "1007532797482167224",
  //             "DLT_PE_ID": "1001749328801829990"
  //           }
  //         ]
  //       },
  //     );
  //   } catch (e) {
  //     log(e.toString());
  //   }
  // }

  static Future<void> sendOrderEntrySMS(
      {required String orderNumber, required String mobileNumber}) async {
    try {
      await _dio.post(
        '/orchestrator/ORCH55_SendSMSNotification_B2B', // for PY and PD
        data: {
          "OrderNumber": orderNumber,
          "Mobilenumber": mobileNumber,
        },
      );
    } catch (e) {
      log(e.toString());
    }
  }

  static Future<void> sendOrderEntryWhatsApp({
    required String orderNumber,
    required String mobileNumber,
  }) async {
    try {
      final response = await Dio(
        BaseOptions(
          headers: {'Authorization': 'Basic TVNfVkFSREhNOlZhcmRobUAyMCMj'},
        ),
      ).post(
        'https://iqwhatsapp.airtel.in/gateway/airtel-xchange/basic/whatsapp-manager/v1/template/send',
        data: {
          "templateId": "01jj1c8ddqvjdd5v9hp63d850p",
          "to": mobileNumber,
          "from": "9313503051",
          "message": {
            "headerVars": [orderNumber],
            "variables": [orderNumber]
          }
        },
      );

      log(response.data.toString());
    } catch (e) {
      log(e.toString());
    }
  }

  static Future<bool> submitStatusReport({
    required String email,
    required DateTime fromDate,
    required String soldToNumber,
  }) async {
    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55_EmailOrderDetailsWrapper',
        data: {
          "Customer": soldToNumber,
          "OrderDate": DateFormat('MM/dd/yyyy').format(fromDate),
          "EmailID": email,
        },
      );

      return response.statusCode == 200;
    } catch (e) {
      log('submitStatusReport error - $e');
      return false;
    }
  }

  /// F4101.SRP1 (category) condition limiting an item master query to the
  /// selected segment (see [SegmentController]); all segments before one
  /// is picked. Logged with `[SEGMENT]` and the calling [query].
  static Map<String, Object> _segmentCondition(String query) {
    final categories = getx.Get.isRegistered<SegmentController>()
        ? getx.Get.find<SegmentController>().categories
        : OrderSegment.all.categories;

    logSegment('$query: JDE item master (F4101) limited to categories '
        '${categories.join(', ')}');

    return {
      "controlId": "F4101.SRP1",
      "operator": "LIST",
      "value": [
        for (final category in categories)
          {"specialValueId": "LITERAL", "content": category},
      ],
    };
  }

  static Future<List<String>> fetchShades({
    required String article,
    String uom = '',
    String shadeStartsWith = '',
  }) async {
    final shades = <String>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F4101.SEG3",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F4101.SEG1",
                "operator": "EQUAL",
                "value": [
                  {
                    "specialValueId": "LITERAL",
                    "content": article,
                  }
                ],
              },
              if (uom.isNotEmpty)
                {
                  "controlId": "F4101.SEG2",
                  "operator": "EQUAL",
                  "value": [
                    {
                      "specialValueId": "LITERAL",
                      "content": uom,
                    }
                  ],
                },
              if (shadeStartsWith.isNotEmpty)
                {
                  "controlId": "F4101.SEG3",
                  "operator": "STR_START_WITH",
                  "value": [
                    {
                      "specialValueId": "LITERAL",
                      "content": shadeStartsWith,
                    }
                  ],
                },
              _segmentCondition('fetchShades'),
              {
                "controlId": "F4101.PRP1",
                "operator": "LIST",
                "value": [
                  {"specialValueId": "LITERAL", "content": "Z"},
                  {"specialValueId": "LITERAL", "content": "M"}
                ]
              },
              {
                "controlId": "F4101.STKT",
                "operator": "NOT_EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "O"}
                ]
              }
            ],
          },
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F4101']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          final shade = row['F4101_SEG3'];

          if (!shades.contains(shade)) {
            shades.add(shade);
          }
        }
      }

      debugPrint('[UOM TRACE] 4. F4101 shades: SEG1=$article'
          '${uom.isEmpty ? ' (no SEG2 filter)' : ' SEG2=$uom'}'
          '${shadeStartsWith.isEmpty ? '' : ' SEG3 starts $shadeStartsWith'}'
          ' -> HTTP ${response.statusCode}, ${shades.length} shades'
          '${shades.isEmpty ? '' : ' (first: ${shades.take(5).join(', ')})'}');
    } catch (e) {
      log('fetchShades error - $e');

      debugPrint('[SHADE] fetchShades $article/$uom failed: $e');
    }

    return shades;
  }

  /// Shades of [article] with the UOMs carrying each, from one F4101 query
  /// per catalog UOM in [uoms]: an Article-only query can return nothing for
  /// a large article, while Article + UOM is the query that already works
  /// for the Shade list once a UOM is picked.
  static Future<Map<String, List<String>>> fetchShadeUoms({
    required String article,
    required List<String> uoms,
    String shadeStartsWith = '',
  }) async {
    final shadesPerUom = await Future.wait(
      uoms.map(
        (uom) => fetchShades(
          article: article,
          uom: uom,
          shadeStartsWith: shadeStartsWith,
        ),
      ),
    );

    final shadeUoms = <String, List<String>>{};

    for (var i = 0; i < uoms.length; i++) {
      for (final shade in shadesPerUom[i]) {
        final key = '$shade'.trim();

        if (key.isNotEmpty) {
          (shadeUoms[key] ??= []).add(uoms[i]);
        }
      }
    }

    debugPrint(
      '[SHADE] $article: ${shadeUoms.length} shades over UOMs '
      '${[
        for (var i = 0; i < uoms.length; i++)
          '${uoms[i]}=${shadesPerUom[i].length}'
      ].join(', ')}',
    );

    debugPrint(
      '[UOM TRACE] 4. Shade list of $article built from ${uoms.length} '
      'catalog UOMs [${uoms.join(', ')}]: ${shadeUoms.length} shades. Shades '
      'under more than one UOM: ${shadeUoms.entries.where((entry) => entry.value.length > 1).take(10).map((entry) => '${entry.key}=${entry.value.join('/')}').join(', ')}',
    );

    if (shadeUoms.isEmpty) {
      // No catalog UOMs, or none returned shades: fall back to the
      // Article-only query. Their UOMs stay unknown (empty), so the UOM is
      // then looked up per shade.
      final shades = await fetchShades(
        article: article,
        shadeStartsWith: shadeStartsWith,
      );

      for (final shade in shades) {
        final key = '$shade'.trim();

        if (key.isNotEmpty) {
          shadeUoms[key] = [];
        }
      }

      debugPrint(
        '[SHADE] $article: ${shadeUoms.length} shades from the Article-only '
        'query',
      );
    }

    return shadeUoms;
  }

  /// [fetchUomsForShade] for many Article / Shade pairs in one F4101 query:
  /// the UOMs (SEG2) of each (SEG1, SEG3) pair, upper case and trimmed, with
  /// the same filters (segment, PRP1 Z or M, not obsolete). A pair JDE has no
  /// UOM for is absent. Null when the call fails.
  static Future<Map<(String, String), List<String>>?> fetchUomsForPairs({
    required List<String> articles,
    required List<String> shades,
    String? logLabel,
  }) async {
    List<Map<String, String>> literals(List<String> values) => [
          for (final value in values)
            {"specialValueId": "LITERAL", "content": value},
        ];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F4101.SEG1|F4101.SEG2|F4101.SEG3",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F4101.SEG1",
                "operator": "LIST",
                "value": literals(articles),
              },
              {
                "controlId": "F4101.SEG3",
                "operator": "LIST",
                "value": literals(shades),
              },
              _segmentCondition('fetchUomsForPairs'),
              {
                "controlId": "F4101.PRP1",
                "operator": "LIST",
                "value": [
                  {"specialValueId": "LITERAL", "content": "Z"},
                  {"specialValueId": "LITERAL", "content": "M"}
                ]
              },
              {
                "controlId": "F4101.STKT",
                "operator": "NOT_EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "O"}
                ]
              }
            ],
          },
        },
        options: Options(extra: {if (logLabel != null) 'logLabel': logLabel}),
      );

      if (response.statusCode != 200) {
        return null;
      }

      final rowset = response.data['fs_DATABROWSE_F4101']['data']['gridData']
          ['rowset'] as List;

      final uomsByPair = <(String, String), List<String>>{};

      for (final row in rowset) {
        final pair = (
          '${row['F4101_SEG1'] ?? ''}'.trim().toUpperCase(),
          '${row['F4101_SEG3'] ?? ''}'.trim().toUpperCase(),
        );

        final uom = '${row['F4101_SEG2'] ?? ''}'.trim();

        final uoms = uomsByPair.putIfAbsent(pair, () => []);

        if (uom.isNotEmpty && !uoms.contains(uom)) {
          uoms.add(uom);
        }
      }

      return uomsByPair;
    } catch (e) {
      debugPrint('fetchUomsForPairs error - $e');

      return null;
    }
  }

  /// Whether [shade] is a shade in the JDE item master (F4101.SEG3) under any
  /// article; null when JDE could not be asked.
  static Future<bool?> shadeExists(String shade) async {
    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "1",
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F4101.SEG3",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F4101.SEG3",
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": shade}
                ],
              },
            ],
          },
        },
      );

      if (response.statusCode != 200) {
        debugPrint('[SHADES] shadeExists $shade: HTTP ${response.statusCode}');

        return null;
      }

      final rowset = response.data['fs_DATABROWSE_F4101']['data']['gridData']
          ['rowset'] as List;

      debugPrint('[SHADES] shadeExists $shade (F4101.SEG3, any article): '
          '${rowset.isNotEmpty}');

      return rowset.isNotEmpty;
    } catch (e) {
      debugPrint('[SHADES] shadeExists $shade failed: $e');

      return null;
    }
  }

  /// UOMs (F4101.SEG2) under which [article] (SEG1) carries [shade] (SEG3).
  static Future<List<String>> fetchUomsForShade({
    required String article,
    required String shade,
  }) async {
    final uoms = <String>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F4101.SEG2",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F4101.SEG1",
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": article}
                ],
              },
              {
                "controlId": "F4101.SEG3",
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": shade}
                ],
              },
              _segmentCondition('fetchUomsForShade'),
              {
                "controlId": "F4101.PRP1",
                "operator": "LIST",
                "value": [
                  {"specialValueId": "LITERAL", "content": "Z"},
                  {"specialValueId": "LITERAL", "content": "M"}
                ]
              },
              {
                "controlId": "F4101.STKT",
                "operator": "NOT_EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "O"}
                ]
              }
            ],
          },
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F4101']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          final uom = row['F4101_SEG2'].toString().trim();

          if (uom.isNotEmpty && !uoms.contains(uom)) {
            uoms.add(uom);
          }
        }
      }

      debugPrint('[UOM TRACE] 5. F4101 UOMs: SEG1=$article SEG3=$shade '
          '(no SEG2 filter; segment, PRP1 Z/M, STKT not O) -> HTTP '
          '${response.statusCode}, UOMs [${uoms.join(', ')}]');
    } catch (e) {
      log('fetchUomsForShade error - $e');

      debugPrint('[UOM TRACE] 5. F4101 UOMs for $article / $shade failed: $e');
    }

    return uoms;
  }

  static Future<double?> fetchUnitPrice({
    required String soldToNumber,
    required String shipToNumber,
    required String itemNumber,
    required String businessUnit,
    required DateTime effectiveDate,
    String? logLabel,
  }) async {
    try {
      final response = await _dio.post(
        '/orchestrator/ORCH554074_GetUnitPrice',
        data: {
          "Address_Number": soldToNumber,
          "Ship_To": shipToNumber,
          "Item_Number": itemNumber,
          "Business_Unit": businessUnit,
          "Price_Effective": DateFormat('MM/dd/yyyy').format(effectiveDate),
          "P4074_Version": "VYTL2001"
        },
        options: Options(extra: {if (logLabel != null) 'logLabel': logLabel}),
      );

      if (response.statusCode == 200) {
        final unitPrices = response.data['GetUnitPrice'] as List;
        double totalUnitPrice = 0.0;

        for (var unitPrice in unitPrices) {
          if (['SBP', 'DISC1', 'DISC2', 'CDIS']
              .contains(unitPrice['Adj Name'])) {
            totalUnitPrice += unitPrice['Unit Price'];
          }
        }

        return totalUnitPrice;
      }
    } catch (e) {
      log('fetchUnitPrice error - $e');
    }

    return null;
  }

  static Future<UserDetailsCompanion?> fetchUserData(
    String userId,
  ) async {
    try {
      final response = await _dio.post(
        '/orchestrator/ORCH5541001_GetUserData',
        data: {
          'User': userId,
        },
      );

      if (response.statusCode == 200) {
        final userData = response.data['Get_User_Data'][0];

        return UserDetailsCompanion(
          soldToNumber: (userData['UserRole'] == 'CUSTOMER')
              ? Value(userData['User'])
              : Value(userData['UserName']),
          isMobileUser: Value(userData['MobileOrPortalFlag'] == 'M'),
          mobileNumber: Value(userData['MobileNumber']),
          canSendSMS: Value(userData['SendSMSYN'] == 'Y'),
          whatsAppNumber: Value(userData['WhatAppNumber']),
          canSendWhatsApp: Value(userData['SendWAPYN'] == 'Y'),
          email: Value(userData['EmailAddresses']),
          name: Value(userData['UserName']),
          companyCode: Value(userData['Company Code']),
          companyName: Value(userData['Company']),
          role: Value(userData['UserRole']),
          category: Value(userData['UserCategory']),
          discountPercent: Value(
              double.tryParse(userData['DiscountPercent'].toString()) ?? 0),
        );
      }
    } catch (e) {
      log(e.toString());
    }

    return null;
  }

  static Future<String> fetchLabdipEmailAddresses() async {
    String emails = '';
    final sharedPrefs = getx.Get.find<SharedPreferences>();
    var ac01 = sharedPrefs.getString('rxZoneAC01');
    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F5501002",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F5501002.EMAL",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "P", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.FLAG",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "LAB", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.DL011",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "BRANCH", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.A100",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": ac01, "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.AA10",
                "operator": "EQUAL"
              },
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F5501002']['data']
            ['gridData']['rowset'] as List;
        emails = rowset.map((row) => row['F5501002_EMAL']).join(',');
        return emails;
      }
    } catch (e) {
      log('fetchEmailAddresses error - $e');
    }

    return '';
  }

  static Future<String> fetchSamplingEmailAddresses() async {
    String emails = '';
    final sharedPrefs = getx.Get.find<SharedPreferences>();
    var ac01 = sharedPrefs.getString('rxZoneAC01');
    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F5501002",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F5501002.EMAL",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "P", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.FLAG",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "LAB", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.DL011",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "BRANCH", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.A100",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": ac01, "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.AA10",
                "operator": "EQUAL"
              },
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F5501002']['data']
            ['gridData']['rowset'] as List;
        emails = rowset.map((row) => row['F5501002_EMAL']).join(',');
        return emails;
      }
    } catch (e) {
      log('fetchSamplingEmailAddresses error - $e');
    }

    return '';
  }

  static Future<String> fetchBulkDtmEmailAddresses() async {
    String emails = '';
    final sharedPrefs = getx.Get.find<SharedPreferences>();
    var ac01 = sharedPrefs.getString('rxZoneAC01');
    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F5501002",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F5501002.EMAL",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "P", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.FLAG",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "PODOC", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.DL011",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "BRANCH", "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.A100",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": ac01, "specialValueId": "LITERAL"}
                ],
                "controlId": "F5501002.AA10",
                "operator": "EQUAL"
              },
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F5501002']['data']
            ['gridData']['rowset'] as List;
        emails = rowset.map((row) => row['F5501002_EMAL']).join(',');
        return emails;
      }
    } catch (e) {
      log('fetchEmailAddresses error - $e');
    }

    return '';
  }

  static Future<String> fetchReportEmailAddress(String userID) async {
    String email = '';

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F01151",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F01151.EMAL",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "E", "specialValueId": "LITERAL"}
                ],
                "controlId": "F01151.ETP",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": 1, "specialValueId": "LITERAL"}
                ],
                "controlId": "F01151.RCK7",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": 0, "specialValueId": "LITERAL"}
                ],
                "controlId": "F01151.IDLN",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": userID, "specialValueId": "LITERAL"}
                ],
                "controlId": "F01151.AN8",
                "operator": "EQUAL"
              },
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F01151']['data']['gridData']
            ['rowset'] as List;

        if (rowset.isNotEmpty) {
          email = rowset[0]['F01151_EMAL'];
        }
        // email = rowset.map((row) => row['F01151_EMAL']);
        return email;
      }
    } catch (e) {
      log('fetchEmailAddresses error - $e');
    }

    return '';
  }

  static Future<UserAddress?> fetchBillingAddress(
    String addressNumber,
  ) async {
    final sharedPrefs = getx.Get.find<SharedPreferences>();
    try {
      final response = await _dio.post(
        // The JDE orchestration name really ends in a narrow no-break space
        // (U+202F); without it JDE answers "Endpoint not defined".
        '/orchestrator/ORCH550116_Get_SoldTo_Address\u202F',
        data: {
          'Address Number Input': addressNumber,
        },
      );

      logShipTo('Sold-To address (ORCH550116) for $addressNumber', {
        'status': response.statusCode,
        'response': response.data,
      });

      if (response.statusCode == 200) {
        final ac01 = response.data['ORCH550005_GetUDC_Repeating'][0]
            ['ORCH550005_GetUDC']['AC01'];

        sharedPrefs.setString('rxZoneAC01', ac01);

        final branchUserDetailsCompanion = await fetchUserData(ac01);

        final soldToData = response.data['Get_SoldTo_Address\u202F'][0];

        return UserAddress(
          alphaName: soldToData['Alpha Name'],
          addressLine1: soldToData['Address Line 1'],
          addressLine2: soldToData['Address Line 2'],
          addressLine3: soldToData['Address Line 3'],
          addressLine4: soldToData['Address Line 4'],
          city: soldToData['City'],
          postalCode: soldToData['Postal Code'],
          state: soldToData['State'],
          stateCode: soldToData['State Code'],
          country: soldToData['Country'],
          countryCode: soldToData['Country Code'],
          deliveryAddressNumber: 0,
          branchPlant: response.data['ORCH550005_GetUDC_Repeating'][0]
              ['ORCH550005_GetUDC']['Branch Plant'],
          branchPlantEmail: branchUserDetailsCompanion?.email.value,
          branchPlantPhone: branchUserDetailsCompanion?.mobileNumber.value,
          branchPlantWhatsApp: branchUserDetailsCompanion?.whatsAppNumber.value,
        );
      }
    } catch (e) {
      log('fetchBillingAddress error - $e');

      logShipTo('Sold-To address (ORCH550116) failed', '$e');
    }

    return null;
  }

  static Future<List<UserAddress>> fetchDeliveryAddresses({
    required String soldToNumber,
    required String company,
  }) async {
    final deliveryAddresses = <UserAddress>[];

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH550101K_GetDeliveryAddress',
        data: {
          'SoldToAddress': soldToNumber,
          'Company': company,
        },
      );

      logShipTo('Delivery addresses (ORCH550101K) for $soldToNumber/$company', {
        'status': response.statusCode,
        'response': response.data,
      });

      if (response.statusCode == 200) {
        final deliveryAddressesData = response.data['DeliveryAddress'] ?? [];

        for (var deliveryAddressData in deliveryAddressesData) {
          deliveryAddresses.add(
            UserAddress(
              alphaName: deliveryAddressData['Alpha Name'],
              addressLine1: deliveryAddressData['Address Line 1'],
              addressLine2: deliveryAddressData['Address Line 2'],
              addressLine3: deliveryAddressData['Address Line 3'],
              addressLine4: deliveryAddressData['Address Line 4'],
              city: deliveryAddressData['City'],
              postalCode: deliveryAddressData['Postal Code'],
              state: deliveryAddressData['State'],
              stateCode: deliveryAddressData['State Code'],
              country: deliveryAddressData['Country'],
              countryCode: deliveryAddressData['Country Code'],
              deliveryAddressNumber:
                  deliveryAddressData['DeliveryAddressNumber'],
            ),
          );
        }
      }
    } catch (e) {
      log('fetchDeliveryAddresses error - $e');

      logShipTo('Delivery addresses (ORCH550101K) failed', '$e');
    }

    return deliveryAddresses;
  }

  static Future<List<LabdipFeedback>> fetchLabdipFeedback(
      List<int> orderNumbers) async {
    final labdipFeedbacks = <LabdipFeedback>[];

    // JDE fails a LIST condition with no values (JAS_MSG346).
    if (orderNumbers.isEmpty) {
      return labdipFeedbacks;
    }

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.SBN1|F00092.SBA1|F00092.SBA2|F00092.RMK",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "LDF", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "LD", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": orderNumbers
                    .map(
                      (orderNumber) =>
                          {"content": orderNumber, "specialValueId": "LITERAL"},
                    )
                    .toList(),
                "controlId": "F00092.SBN1",
                "operator": "LIST"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          labdipFeedbacks.add(
            LabdipFeedback(
              orderNumber: row['F00092_SBN1'],
              lineNumber: double.tryParse(row['F00092_SBA2']) ?? 0.0,
              reason: row['F00092_RMK'],
              isPositive: row['F00092_SBA1'] == 'A',
              shouldRematch: false,
            ),
          );
        }
      }
    } catch (e) {
      log('fetchLabdipFeedback error - $e');
    }

    return labdipFeedbacks;
  }

  static Future<List<SamplingFeedback>> fetchSamplingFeedback(
      List<int> orderNumbers) async {
    final samplingFeedbacks = <SamplingFeedback>[];

    // JDE fails a LIST condition with no values (JAS_MSG346).
    if (orderNumbers.isEmpty) {
      return samplingFeedbacks;
    }

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.SBN1|F00092.SBA1|F00092.SBA2|F00092.RMK",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "SAF", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "SA", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": orderNumbers
                    .map(
                      (orderNumber) =>
                          {"content": orderNumber, "specialValueId": "LITERAL"},
                    )
                    .toList(),
                "controlId": "F00092.SBN1",
                "operator": "LIST"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          samplingFeedbacks.add(
            SamplingFeedback(
              orderNumber: row['F00092_SBN1'],
              lineNumber: double.tryParse(row['F00092_SBA2']) ?? 0.0,
              reason: row['F00092_RMK'],
              isPositive: row['F00092_SBA1'] == 'A',
              shouldRematch: false,
            ),
          );
        }
      }
    } catch (e) {
      log('fetchSamplingFeedback error - $e');
    }

    return samplingFeedbacks;
  }

  static Future<List<SamplingFeedback>> fetchIndividualSamplingOrderFeedback(
      List<int> orderNumbers, List<double> lineNumbers) async {
    final samplingFeedbacks = <SamplingFeedback>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.SBN1|F00092.SBA1|F00092.SBA2|F00092.RMK",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "SAF", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "SA", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": orderNumbers
                    .map(
                      (orderNumber) =>
                          {"content": orderNumber, "specialValueId": "LITERAL"},
                    )
                    .toList(),
                "controlId": "F00092.SBN1",
                "operator": "LIST"
              },
              {
                "value": lineNumbers
                    .map(
                      (lineNumber) =>
                          {"content": lineNumber, "specialValueId": "LITERAL"},
                    )
                    .toList(),
                "controlId": "F00092.SBA2",
                "operator": "LIST"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          samplingFeedbacks.add(
            SamplingFeedback(
              orderNumber: row['F00092_SBN1'],
              lineNumber: double.tryParse(row['F00092_SBA2']) ?? 0.0,
              reason: row['F00092_RMK'],
              isPositive: row['F00092_SBA1'] == 'A',
              shouldRematch: false,
            ),
          );
        }
      }
    } catch (e) {
      log('fetchSamplingFeedback error - $e');
    }

    return samplingFeedbacks;
  }

  static Future<List<LabdipFeedback>> fetchLabdipRejectionCount(
      String b2bOrderReference) async {
    final labdipRejections = <LabdipFeedback>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.RMK2",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "LDF", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "LD", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": b2bOrderReference, "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.RMK2",
                "operator": "EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          labdipRejections.add(
            LabdipFeedback(
              reason: row['F00092_RMK2'],
              orderNumber: 0,
              lineNumber: 0,
              isPositive: false,
              shouldRematch: false,
            ),
          );
        }
      }
    } catch (e) {
      log('fetchLabdipRejectionCount error - $e');
    }

    return labdipRejections;
  }

  static Future<List<SamplingFeedback>> fetchSamplingRejectionCount(
      String samplingOrderReference) async {
    final samplingRejections = <SamplingFeedback>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.RMK2",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "SAF", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "SA", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {
                    "content": samplingOrderReference,
                    "specialValueId": "LITERAL"
                  }
                ],
                "controlId": "F00092.RMK2",
                "operator": "EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;
        for (var row in rowset) {
          samplingRejections.add(
            SamplingFeedback(
              reason: row['F00092_RMK2'],
              orderNumber: 0,
              lineNumber: 0,
              isPositive: false,
              shouldRematch: false,
            ),
          );
        }
      }
    } catch (e) {
      log('fetchSamplingRejectionCount error - $e');
    }

    return samplingRejections;
  }

  /// Null when JDE could not be reached or refused the request, so a failed
  /// reload is not mistaken for a customer without orders.
  /// Header menu > Status Report: the order lines of [orderType] ordered
  /// from [fromDate] to [toDate] (ORCH_55_ORDER_INQUIRY_REPORT_B2B, dates
  /// MM/dd/yyyy) for the customer [customerCode] (Sold-To) and its
  /// [businessUnit] (branch plant). [lines] is null and [error] says why
  /// when no list came.
  static Future<({List<OrderInquiryLine>? lines, String? error})>
      fetchOrderInquiryReport({
    required String orderType,
    required DateTime fromDate,
    required DateTime toDate,
    required String customerCode,
    required String businessUnit,
  }) async {
    final request = {
      "customer_code": customerCode,
      "business_unit": businessUnit,
      "order_type": orderType,
      "from_date": OrderInquiryLine.jdeDate.format(fromDate),
      "to_date": OrderInquiryLine.jdeDate.format(toDate),
    };

    // debugPrint, not log(): log() never reaches the browser console.
    debugPrint('[STATUS REPORT] request: ${jsonEncode(request)}');

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH_55_ORDER_INQUIRY_REPORT_B2B',
        data: request,
      );

      var data = response.data;

      if (data is String && data.trim().isNotEmpty) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }

      // The lines come as the reply itself, or as the one list inside it.
      final List? rows = data is List
          ? data
          : data is Map
              ? data.values.whereType<List>().firstOrNull
              : null;

      debugPrint('[STATUS REPORT] response ${response.statusCode}: '
          '${rows == null ? data : '${rows.length} lines'}');

      if (response.statusCode == 200 && rows != null) {
        final lines = <OrderInquiryLine>[];

        for (final row in rows) {
          // One malformed row must not drop every line after it.
          try {
            lines.add(
              OrderInquiryLine.fromJson(Map<String, dynamic>.from(row as Map)),
            );
          } catch (e) {
            debugPrint('[STATUS REPORT] skipped a line - $e');
          }
        }

        return (lines: lines, error: null);
      }

      // A reply with no rows at all is an empty report, not an error.
      if (response.statusCode == 200 &&
          (data == null || (data is Map && data.isEmpty) || data == '')) {
        return (lines: <OrderInquiryLine>[], error: null);
      }

      return (
        lines: null,
        error: 'The report could not be loaded (error '
            '${response.statusCode}). Please try again.',
      );
    } catch (e) {
      debugPrint('[STATUS REPORT] error - $e');

      return (
        lines: null,
        error: 'The report could not be loaded. Please check your '
            'connection and try again.',
      );
    }
  }

  static Future<List<OrderHeaderLine>?> fetchOrders({
    required String soldToNumber,
    DateTime? fromDate,
  }) async {
    final orderHeaderLines = <OrderHeaderLine>[];

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH5542001_GetOrderStatus',
        data: {
          "SoldTo": soldToNumber,
          "FromOrderDate": DateFormat('MM/dd/yyyy')
              .format(fromDate ?? DateTime.now().subtract(Duration(days: 180))),
          "ToOrderDate": DateFormat('MM/dd/yyyy').format(DateTime.now()),
        },
      );

      if (response.statusCode == 200) {
        // A just placed order can come with fields still empty (null) or
        // numbers as text; read them leniently so it is not skipped.
        String text(Object? value) => value?.toString() ?? '';

        num number(Object? value) =>
            value is num ? value : num.tryParse(text(value).trim()) ?? 0;

        for (var orderStatus in response.data["GetOrderStatus"]) {
          // One malformed row must not drop every order after it.
          try {
            final orderNumber = orderStatus['OrderNumber'];

            final OrderHeaderLine orderHeaderLine = OrderHeaderLine(
              // Without an order number or date the row is unusable.
              orderNumber: orderNumber is int
                  ? orderNumber
                  : int.parse(text(orderNumber).trim()),
              orderType: text(orderStatus['OrTy']),
              orderCompany: text(orderStatus['OrderCo']),
              orderDate: DateFormat('MM/dd/yyyy').parse(
                text(orderStatus['OrderDate']).trim(),
              ),
              orderReference: text(orderStatus['OrderReference']),
              holdCode: text(orderStatus['HoldCode']),
              shipTo: number(orderStatus['ShipTo']).toInt(),
              quantityOrdered: number(orderStatus['QuantityOrdered']),
              quantityShipped: number(orderStatus['QuantityShipped']),
              quantityCancelled: number(orderStatus['QuantityCanceled']),
              orderStatus: text(orderStatus['OrderStatus']),
              orderAmount: number(orderStatus['OrderAmount']).toDouble(),
              isDTM: (orderStatus['DTMOrderYN'].toString().trim() == 'Y' ||
                  orderStatus['DTMOrderYN'].toString().trim() == '1' ||
                  orderStatus['DTMOrderYN'].toString().trim() == '2' ||
                  orderStatus['DTMOrderYN'].toString().trim() == '3'),
              canIndent: orderStatus['InderntOrderYN'].toString().trim() == 'Y',
              quantityBackOrdered: number(orderStatus['QuantityBackOrder']),
              poNumber: text(orderStatus['CustomerPO']),
              merchandiser: text(orderStatus['MerchandiserName']),
            );

            orderHeaderLines.add(orderHeaderLine);
          } catch (e) {
            // debugPrint, not log(): log() never reaches the browser console.
            debugPrint(
                '[ORDERS] fetchOrders skipped ${orderStatus['OrderNumber']} - $e');
          }
        }
      } else {
        log('fetchOrders status ${response.statusCode}');

        return null;
      }
    } catch (e) {
      log('fetchOrders error - $e');

      return null;
    }

    return orderHeaderLines;
  }

  static Future<List<OrderDetailLine>> fetchOrderDetails({
    required int orderNumber,
    required String orderType,
    required String orderCompany,
  }) async {
    final orderDetailLines = <OrderDetailLine>[];

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH5542002_GetOrderDetail',
        data: {
          "Order Number": orderNumber,
          "OrderType": orderType,
          "OrderCompany": orderCompany,
        },
      );

      if (response.statusCode == 200) {
        // A new order's lines can come with fields still empty (null) or
        // numbers as text; one such field used to throw and empty the whole
        // Order Details pane.
        String text(Object? value) => value?.toString() ?? '';

        num number(Object? value) =>
            value is num ? value : num.tryParse(text(value).trim()) ?? 0;

        DateTime? date(Object? value) {
          final dateText = text(value).trim();

          return dateText.isEmpty || dateText == 'null'
              ? null
              : DateFormat('MM/dd/yyyy').tryParse(dateText);
        }

        final orderDetailDatas = response.data["OrderDetail"] as List? ?? [];

        // Debug runs only: every field JDE returns for one line, to find
        // where a line's Color/Style No. could be read back (Reorder).
        if (kDebugMode && orderDetailDatas.isNotEmpty) {
          debugPrint('[ORDERS] Order $orderNumber, raw first line: '
              '${jsonEncode(orderDetailDatas.first)}');
        }

        for (var orderDetailData in orderDetailDatas) {
          // One malformed line must not drop the other lines.
          try {
            orderDetailLines.add(
              OrderDetailLine(
                company: text(orderDetailData['Company']),
                orderNumber: number(orderDetailData['Order']).toInt(),
                orderType: text(orderDetailData['Type']),
                lineNumber: number(orderDetailData['Line Number']).toDouble(),
                dateShipped: date(orderDetailData['Date Shipped']),
                dateInvoiced: date(orderDetailData['Date Invoiced']),
                item: text(orderDetailData['Item']),
                itemDescription: text(orderDetailData['Item Description']),
                userComment: text(orderDetailData['Description2']),
                nextStatus: text(orderDetailData['Next Status']),
                nextStatusDescription:
                    text(orderDetailData['Next Status Desc']),
                lastStatus: text(orderDetailData['Last Status']),
                lastStatusDescription:
                    text(orderDetailData['Last Status Desc']),
                quantityOrdered:
                    number(orderDetailData['Quantity Ordered']).toInt(),
                quantityShipped:
                    number(orderDetailData['Quantity Shipped']).toInt(),
                quantityCancelled:
                    number(orderDetailData['Quantity Canceled']).toInt(),
                quantityBackordered:
                    number(orderDetailData['Quantity Backordered']).toInt(),
                invoiceNumber: number(orderDetailData['Invoice']).toInt(),
                invoiceType: text(orderDetailData['Invoice Type']),
                invoiceCompany: text(orderDetailData['Invoice Company']),
                workOrderNumber: number(orderDetailData['WorkOrder']).toInt(),
                catalogName: text(orderDetailData['Catalog Name']),
                woStatus: text(orderDetailData['WOStatus']),
                orderLineReference: text(orderDetailData['OrderLineReference']),
                workOrderType: text(orderDetailData['WorkOrderType']),
                buyerCode: text(orderDetailData['End Use']),
                unitPrice: number(orderDetailData['Unit Price']).toDouble(),
                extendedPrice:
                    number(orderDetailData['Extended Price']).toDouble(),
                lightSource1: text(orderDetailData['Print Message']),
                shipToAttention: text(orderDetailData['ShipToAttention']),
              ),
            );
          } catch (e) {
            debugPrint(
                '[ORDERS] fetchOrderDetails $orderNumber skipped a line: $e');
          }
        }

        debugPrint('[ORDERS] fetchOrderDetails $orderNumber $orderType: '
            '${orderDetailLines.length} of ${orderDetailDatas.length} lines');
      } else {
        debugPrint('[ORDERS] fetchOrderDetails $orderNumber: '
            'HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('[ORDERS] fetchOrderDetails $orderNumber error - $e');
    }

    return orderDetailLines;
  }

  /// The Article / Shade combinations (F4101.SEG1 / F4101.SEG3) of
  /// [articles] and [shades] that exist in the JDE item master (F4101), in
  /// any UOM, obsolete or not: no other filter. Upper case, trimmed. Null
  /// when the call failed.
  static Future<Set<(String, String)>?> fetchArticleShadePairs({
    required List<String> articles,
    required List<String> shades,
    String? logLabel,
  }) async {
    List<Map<String, String>> literals(List<String> values) => [
          for (final value in values)
            {"specialValueId": "LITERAL", "content": value},
        ];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F4101.SEG1|F4101.SEG3",
          "maxPageSize": "No Max",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F4101.SEG1",
                "operator": "LIST",
                "value": literals(articles),
              },
              {
                "controlId": "F4101.SEG3",
                "operator": "LIST",
                "value": literals(shades),
              },
            ]
          }
        },
        options: Options(extra: {if (logLabel != null) 'logLabel': logLabel}),
      );

      if (response.statusCode != 200) {
        return null;
      }

      final rowset = response.data['fs_DATABROWSE_F4101']['data']['gridData']
          ['rowset'] as List;

      return {
        for (final row in rowset)
          (
            '${row['F4101_SEG1'] ?? ''}'.trim().toUpperCase(),
            '${row['F4101_SEG3'] ?? ''}'.trim().toUpperCase(),
          ),
      };
    } catch (e) {
      debugPrint('fetchArticleShadePairs error - $e');

      return null;
    }
  }

  /// Whether the JDE item master (F4101) has any item with [value] in
  /// [controlId] (`F4101.SEG1` for an Article, `F4101.SEG3` for a Shade), on
  /// its own: any UOM, obsolete or not. One row is enough, so only one is
  /// asked for. Null when the call fails.
  static Future<bool?> existsInItemMaster({
    required String controlId,
    required String value,
    String? logLabel,
  }) async {
    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": controlId,
          "maxPageSize": "1",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": controlId,
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": value},
                ],
              },
            ]
          }
        },
        options: Options(extra: {if (logLabel != null) 'logLabel': logLabel}),
      );

      if (response.statusCode != 200) {
        return null;
      }

      final rowset = response.data['fs_DATABROWSE_F4101']['data']['gridData']
          ['rowset'] as List;

      return rowset.isNotEmpty;
    } catch (e) {
      debugPrint('existsInItemMaster $controlId $value error - $e');

      return null;
    }
  }

  static Future<List<LabdipTableRow>> fetchLabdipTableRows(
      {required List<int> workOrderNumbers}) async {
    final labdipTableRows = <LabdipTableRow>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F5630111",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F5630111.WCP3|F5630111.REFERENC|F5630111.DOCO",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F5630111.DOCO",
                "operator": "LIST",
                "value": workOrderNumbers
                    .map(
                      (workOrderNumber) => {
                        "specialValueId": "LITERAL",
                        "content": workOrderNumber
                      },
                    )
                    .toList()
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F5630111']['data']
            ['gridData']['rowset'] as List;

        for (var row in rowset) {
          labdipTableRows.add(
            LabdipTableRow(
              reference: row['F5630111_REFERENC'],
              workOrderNumber: row['F5630111_DOCO'],
              permanentShade: row['F5630111_WCP3'],
            ),
          );
        }
      }
    } catch (e) {
      log('fetchLabdipTableRows error - $e');
    }

    return labdipTableRows;
  }

  static Future<List<SamplingTableRow>> fetchSamplingTableRows(
      {required List<int> workOrderNumbers}) async {
    final samplingTableRows = <SamplingTableRow>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F5630111",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F5630111.WCP3|F5630111.REFERENC|F5630111.DOCO",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F5630111.DOCO",
                "operator": "LIST",
                "value": workOrderNumbers
                    .map(
                      (workOrderNumber) => {
                        "specialValueId": "LITERAL",
                        "content": workOrderNumber
                      },
                    )
                    .toList()
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F5630111']['data']
            ['gridData']['rowset'] as List;

        for (var row in rowset) {
          samplingTableRows.add(
            SamplingTableRow(
              reference: row['F5630111_REFERENC'],
              workOrderNumber: row['F5630111_DOCO'],
              permanentShade: row['F5630111_WCP3'],
            ),
          );
        }
      }
    } catch (e) {
      log('fetchSamplingTableRows error - $e');
    }

    return samplingTableRows;
  }

  static Future<List<ItemCatalogInfo>> fetchItemCatalogInfo() async {
    final itemCatalogInfos = <ItemCatalogInfo>[];

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55_GetItemCatalogInfo',
        data: {},
      );

      if (response.statusCode == 200) {
        for (var itemCatalogInfoData in response.data["GetItemCatalogInfo"]) {
          try {
            final itemCatalogInfo = ItemCatalogInfo(
              article: itemCatalogInfoData['Article'],
              uom: itemCatalogInfoData['UOM'],
              category: itemCatalogInfoData['Category'],
              categoryDesc: itemCatalogInfoData['Category_Desc'],
              subSegment: itemCatalogInfoData['SubSegment'],
              subSegmentDesc: itemCatalogInfoData['SubSegment_Desc'],
              brand: itemCatalogInfoData['Brand'],
              brandDesc: itemCatalogInfoData['Brand_Desc'],
              substrate: itemCatalogInfoData['Substrate'],
              substrateDesc: itemCatalogInfoData['Substrate_Desc'],
              count: itemCatalogInfoData['Value_1'],
              length: itemCatalogInfoData['Value_2'],
              ticket: itemCatalogInfoData['Value_3'],
              tex: itemCatalogInfoData['Value_4'],
              variant: itemCatalogInfoData['Value_5'],
            );

            itemCatalogInfos.add(itemCatalogInfo);

            // log('fetchItemCatalogInfo - addItem - $itemCatalogInfo');
          } catch (e) {
            log('fetchItemCatalogInfo - addItem error - $e');
          }
        }
      }
      debugPrint('[UOM TRACE] 1. ORCH55_GetItemCatalogInfo: HTTP '
          '${response.statusCode}, ${itemCatalogInfos.length} catalog rows, '
          '${itemCatalogInfos.map((item) => item.article.trim()).toSet().length}'
          ' articles');
    } catch (e) {
      log('fetchItemCatalogInfo error - $e');

      debugPrint('[UOM TRACE] 1. ORCH55_GetItemCatalogInfo failed: $e');
    }

    return itemCatalogInfos;
  }

  static Future<bool> supplementalDataEntry({
    required String databaseCode,
    required int orderNumber,
    required int lineNumber,
    required String dataType,
    required String b2bOrderNumber,
    required String soldToNumber,
    required String userName,
  }) async {
    try {
      final response = await _dio.post(
        '/orchestrator/ORCH5500092_SupplementalDataEntry',
        data: {
          "szSupplementalDatabaseCode": databaseCode,
          "cActionCode": "1",
          "mnNumericKey1": orderNumber,
          "szAlphaKey1": lineNumber,
          "szDataType": dataType,
          "jdEndingEffectiveDate":
              DateFormat('MM/dd/yyyy').format(DateTime.now()),
          "szRemark1": b2bOrderNumber,
          "mnNumericKey2": soldToNumber,
          "jdEffectiveDate": DateFormat('MM/dd/yyyy').format(DateTime.now()),
          "szRemark2": userName,
        },
      );

      return response.statusCode == 200;
    } catch (e) {
      log('supplementalDataEntry error - $e');
      return false;
    }
  }

  static Future<bool> supplementalDataWrapper({
    required String databaseCode,
    required String dataType,
    required int orderNumber,
    required int lineNumber,
    required String soldTo,
    required String fileType,
    required String emailAddresses,
  }) async {
    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55_SupplementalDataWrapper',
        data: {
          "SDB Code 1": databaseCode,
          "Ty Dt 1": dataType,
          "LineNo": lineNumber.toString(),
          "OrderNo": orderNumber.toString(),
          "Customer": soldTo,
          "EmailAddress": emailAddresses,
          "filetype": fileType,
        },
      );

      return response.statusCode == 200;
    } catch (e) {
      log('supplementalDataWrapper error - $e');
      return false;
    }
  }

  static Future<bool> uploadMediaAttachment({
    required Uint8List fileBytes,
    required String fileName,
    required String moKey,
    required String moStructure,
    required String version,
    required String formName,
  }) async {
    try {
      var data = FormData.fromMap(
        {
          'file': MultipartFile.fromBytes(fileBytes),
          'moAdd': MultipartFile.fromString(
            json.encode(
              {
                'moStructure': moStructure,
                'moKey': [moKey],
                'formName': formName,
                'version': version,
                "file": {"fileName": fileName},
              },
            ),
            contentType: MediaType.parse('application/json'),
          ),
        },
      );

      var response = await _dio.request(
        '/v2/file/upload',
        options: Options(method: 'POST', contentType: 'multipart/form-data'),
        data: data,
      );

      if (response.statusCode == 200) {
        if (kDebugMode) log(json.encode(response.data));

        return true;
      } else {
        log(response.statusMessage ?? 'Error');
      }
    } catch (e) {
      log('uploadMediaAttachment error - $e');
    }

    return false;
  }

  static Future<int?> fetchLabdipOrderNumber() async {
    int? nextNumber;

    try {
      final response = await _dio.post(
        '/v2/bsfnservice',
        data: {
          "name": "X0010GetNextNumber",
          "isAsync": false,
          "inParams": [
            {"id": 1, "value": "47"},
            {"id": 2, "value": "9"}
          ],
          "outputIds": [8]
        },
      );

      if (response.statusCode == 200) {
        nextNumber = response.data["result"]["output"][0]["value"];
      }
    } catch (e) {
      log('fetchLabdipOrderNumber error - $e');
    }

    return nextNumber;
  }

  static Future<int?> fetchSamplingOrderNumber() async {
    int? nextNumber;

    try {
      final response = await _dio.post(
        '/v2/bsfnservice',
        data: {
          "name": "X0010GetNextNumber",
          "isAsync": false,
          "inParams": [
            {"id": 1, "value": "47"},
            {"id": 2, "value": "6"}
          ],
          "outputIds": [8]
        },
      );

      if (response.statusCode == 200) {
        nextNumber = response.data["result"]["output"][0]["value"];
      }
    } catch (e) {
      log('fetchSamplingOrderNumber error - $e');
    }

    return nextNumber;
  }

  static Future<int?> fetchDtmOrderNumber() async {
    int? nextNumber;

    try {
      final response = await _dio.post(
        '/v2/bsfnservice',
        data: {
          "name": "X0010GetNextNumber",
          "isAsync": false,
          "inParams": [
            {"id": 1, "value": "47"},
            {"id": 2, "value": "8"}
          ],
          "outputIds": [8]
        },
      );

      if (response.statusCode == 200) {
        nextNumber = response.data["result"]["output"][0]["value"];
      }
    } catch (e) {
      log('fetchDtmOrderNumber error - $e');
    }

    return nextNumber;
  }

  static Future<int?> fetchBulkOrderNumber() async {
    int? nextNumber;

    try {
      final response = await _dio.post(
        '/v2/bsfnservice',
        data: {
          "name": "X0010GetNextNumber",
          "isAsync": false,
          "inParams": [
            {"id": 1, "value": "47"},
            {"id": 2, "value": "7"}
          ],
          "outputIds": [8]
        },
      );

      if (response.statusCode == 200) {
        nextNumber = response.data["result"]["output"][0]["value"];
      }
    } catch (e) {
      log('fetchBulkOrderNumber error - $e');
    }

    return nextNumber;
  }

  static Future<int?> fetchDraftOrderNumber() async {
    int? nextNumber;

    try {
      final response = await _dio.post(
        '/v2/bsfnservice',
        data: {
          "name": "X0010GetNextNumber",
          "isAsync": false,
          "inParams": [
            {"id": 1, "value": "55"},
            {"id": 2, "value": "10"}
          ],
          "outputIds": [8]
        },
      );

      if (response.statusCode == 200) {
        nextNumber = response.data["result"]["output"][0]["value"];
      }
    } catch (e) {
      log('fetchDraftOrderNumber error - $e');
    }

    return nextNumber;
  }

  static Future<int?> fetchPaymentBatchNumber() async {
    int? nextNumber;

    try {
      final response = await _dio.post(
        '/v2/bsfnservice',
        data: {
          "name": "X0010GetNextNumber",
          "isAsync": false,
          "inParams": [
            {"id": 1, "value": "03B"},
            {"id": 2, "value": "05"}
          ],
          "outputIds": [8]
        },
      );

      logPayment(
        'jde_batch_number_response',
        data: {'statusCode': response.statusCode, 'response': response.data},
      );

      if (response.statusCode == 200) {
        nextNumber = response.data["result"]["output"][0]["value"];
      }
    } catch (e) {
      log('fetchPaymentNumber error - $e');

      logPayment('jde_batch_number_error', data: '$e');
    }

    return nextNumber;
  }

  static Future<bool> createInvoicePaymentEntry({
    required List<Map<String, dynamic>> paymentDetails,
  }) async {
    final receiptNumber = paymentDetails.isEmpty
        ? null
        : paymentDetails.first["Receipt_Number"]?.toString();

    try {
      final request = {
        "InvoicePayment": paymentDetails,
      };

      logPayment(
        'jde_create_payment_entry_request',
        receiptNumber: receiptNumber,
        data: request,
      );

      final response = await _dio.post(
        '/orchestrator/ORCH55_CreateInvoicePaymentEntry',
        data: request,
      );

      logPayment(
        'jde_create_payment_entry_response',
        receiptNumber: receiptNumber,
        data: {'statusCode': response.statusCode, 'response': response.data},
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log('createInvoicePaymentEntry error - $e');

      logPayment(
        'jde_create_payment_entry_error',
        receiptNumber: receiptNumber,
        data: '$e',
      );
    }

    return false;
  }

  static Future<List<BuyerInfo>> fetchBuyerInfos() async {
    final buyerInfos = <BuyerInfo>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.KY|F00092.RMK|F00092.RMK2|F00092.RMK3",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "BY", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "BY", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;

        for (var row in rowset) {
          buyerInfos.add(
            BuyerInfo(
              code: row['F00092_KY'],
              firstLightSource: row['F00092_RMK'],
              secondLightSource: row['F00092_RMK2'],
              name: row['F00092_RMK3'],
            ),
          );
        }
      }
    } catch (e) {
      log('fetchBuyerInfos error - $e');
    }

    return buyerInfos;
  }

  static Future<List<String>> fetchMerchandiserNames(
      {required String soldToNumber}) async {
    final merchandiserNames = <String>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.RMK",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "MR", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "MR", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": soldToNumber, "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SBN1",
                "operator": "EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;

        for (var row in rowset) {
          merchandiserNames.add(row['F00092_RMK']);
        }
      }
    } catch (e) {
      log('fetchBuyerInfos error - $e');
    }

    return merchandiserNames;
  }

  static Future<List<int>> fetchInvoicesInProcessing(
      String soldToNumber) async {
    final docNumbers = <int>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F550313Z",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F550313Z.DOC",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": soldToNumber, "specialValueId": "LITERAL"}
                ],
                "controlId": "F550313Z.AN8",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "P", "specialValueId": "LITERAL"}
                ],
                "controlId": "F550313Z.EDSP",
                "operator": "NOT_EQUAL"
              },
              {
                "value": [
                  {"content": "E", "specialValueId": "LITERAL"}
                ],
                "controlId": "F550313Z.EDSP",
                "operator": "NOT_EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F550313Z']['data']
            ['gridData']['rowset'] as List;

        for (var row in rowset) {
          docNumbers.add(row['F550313Z_DOC']);
        }
      }
    } catch (e) {
      log('fetchDocumentNumbers error - $e');
    }

    return docNumbers;
  }

  static Future<Map<int, Map<String, dynamic>>> fetchInvoiceReceiptDetailsMap(
      String addressNumber) async {
    final invoiceReceiptDetailsMap = <int, Map<String, dynamic>>{};

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F03B14",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F03B14.CKNU|F03B14.DOC|F03B14.DMTJ",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": addressNumber, "specialValueId": "LITERAL"}
                ],
                "controlId": "F03B14.AN8",
                "operator": "EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F03B14']['data']['gridData']
            ['rowset'] as List;

        for (var row in rowset) {
          var dateString = row['F03B14_DMTJ'];

          dateString =
              '${dateString.substring(0, 4)}/${dateString.substring(4, 6)}/${dateString.substring(6, 8)}';

          final receiptDate = DateFormat('yyyy/MM/dd').parse(dateString);
          invoiceReceiptDetailsMap[row['F03B14_DOC']] = {
            'receiptNumber': row['F03B14_CKNU'],
            'receiptDate': receiptDate,
          };
        }
      }
    } catch (e) {
      log('fetchReceiptNumbers error - $e');
    }

    return invoiceReceiptDetailsMap;
  }

  static Future<List<InvoiceInfo>> fetchInvoices({
    required String customerNumber,
    required String company,
  }) async {
    final invoiceDetailsCompanions = <InvoiceInfo>[];

    // Receipts (F03B14) do not depend on the invoices: asked for alongside
    // them rather than after. Never throws (errors give an empty map).
    final invoiceReceiptNumbersMapFuture =
        fetchInvoiceReceiptDetailsMap(customerNumber);

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH5503B11A_GetInvoices',
        data: {
          "CustomerNumber": customerNumber,
          "Company": company,
        },
      );

      if (response.statusCode == 200) {
        final invoiceReceiptNumbersMap = await invoiceReceiptNumbersMapFuture;

        final openInvoicesData = response.data['OpenInvoices'] as List;

        for (final openInvoiceData in openInvoicesData) {
          final openInvoiceInfo = InvoiceInfo(
            openAmount: openInvoiceData['InvoiceOpenAmount'] + .0,
            grossAmount: openInvoiceData['InvoiceGrossAmount'] + .0,
            discountAmount: openInvoiceData['InvoiceDiscountAvailable'] + .0,
            taxableAmount: openInvoiceData['InvoiceTaxableAmount'] + .0,
            tax: openInvoiceData['InvoiceTax'] + .0,
            customerNumber: openInvoiceData['Customer'].toString(),
            company: openInvoiceData['InvoiceCompany'],
            docType: openInvoiceData['InvoiceDocType'],
            invoiceNumber: openInvoiceData['InvoiceNumber'],
            salesOrderNumber: openInvoiceData['SalesOrderNumber'],
            salesOrderType: openInvoiceData['SalesOrderType'],
            date: DateFormat('MM/dd/yyyy').parse(
              openInvoiceData['InvoiceDate'],
            ),
            discountDueDate: DateFormat('MM/dd/yyyy').parse(
              openInvoiceData['DiscountDueDate'],
            ),
            isOpen: true,
            status: InvoiceStatus.processing,
            receiptNumber:
                invoiceReceiptNumbersMap[openInvoiceData['InvoiceNumber']]
                        ?['receiptNumber'] ??
                    '',
            receiptDate:
                invoiceReceiptNumbersMap[openInvoiceData['InvoiceNumber']]
                        ?['receiptDate'] ??
                    DateTime.now(),
          );

          invoiceDetailsCompanions.add(openInvoiceInfo);
        }

        final paidInvoicesData = response.data['PaidInvoice'] as List;

        for (final paidInvoiceData in paidInvoicesData) {
          final paidInvoiceInfo = InvoiceInfo(
            openAmount: paidInvoiceData['InvoiceOpenAmount'] + .0,
            grossAmount: paidInvoiceData['InvoiceGrossAmount'] + .0,
            discountAmount: paidInvoiceData['InvoiceDiscountAmount'] + .0,
            taxableAmount: paidInvoiceData['InvoiceTaxableAmount'] + .0,
            tax: paidInvoiceData['InvoiceTax'] + .0,
            customerNumber: paidInvoiceData['CustomerNumber'].toString(),
            company: paidInvoiceData['InvoiceCompany'],
            docType: paidInvoiceData['InvoiceDocType'],
            invoiceNumber: paidInvoiceData['InvoiceNumber'],
            salesOrderNumber: paidInvoiceData['SalesOrderNumber'],
            salesOrderType: paidInvoiceData['SalesOrderType'],
            date: DateFormat('MM/dd/yyyy').parse(
              paidInvoiceData['InvoiceDate'],
            ),
            discountDueDate: DateFormat('MM/dd/yyyy').parse(
              paidInvoiceData['DiscountDueDate'],
            ),
            isOpen: false,
            status: InvoiceStatus.processing,
            receiptNumber:
                invoiceReceiptNumbersMap[paidInvoiceData['InvoiceNumber']]
                        ?['receiptNumber'] ??
                    '',
            receiptDate:
                invoiceReceiptNumbersMap[paidInvoiceData['InvoiceNumber']]
                        ?['receiptDate'] ??
                    DateTime.now(),
          );

          invoiceDetailsCompanions.add(paidInvoiceInfo);
        }

        final holdInvoicesData = response.data['HoldInvoice'] as List;

        for (final holdInvoiceData in holdInvoicesData) {
          final holdInvoiceInfo = InvoiceInfo(
            openAmount: holdInvoiceData['InvoiceOpenAmount'] + .0,
            grossAmount: holdInvoiceData['InvoiceGrossAmount'] + .0,
            discountAmount: holdInvoiceData['InvoiceDiscountAvailable'] + .0,
            taxableAmount: holdInvoiceData['InvoiceTaxableAmount'] + .0,
            tax: holdInvoiceData['InvoiceTax'] + .0,
            customerNumber: holdInvoiceData['Customer'].toString(),
            company: holdInvoiceData['InvoiceCompany'],
            docType: holdInvoiceData['InvoiceDocType'],
            invoiceNumber: holdInvoiceData['InvoiceNumber'],
            salesOrderNumber: holdInvoiceData['SalesOrderNumber'],
            salesOrderType: holdInvoiceData['SalesOrderType'],
            date: DateFormat('MM/dd/yyyy').parse(
              holdInvoiceData['InvoiceDate'],
            ),
            discountDueDate: DateFormat('MM/dd/yyyy').parse(
              holdInvoiceData['DiscountDueDate'],
            ),
            isOpen: true,
            status: InvoiceStatus.onHold,
            receiptNumber:
                invoiceReceiptNumbersMap[holdInvoiceData['InvoiceNumber']]
                        ?['receiptNumber'] ??
                    '',
            receiptDate:
                invoiceReceiptNumbersMap[holdInvoiceData['InvoiceNumber']]
                        ?['receiptDate'] ??
                    DateTime.now(),
          );

          invoiceDetailsCompanions.add(holdInvoiceInfo);
        }
      }
    } catch (e) {
      log(
        'Fetch invoices error',
        error: e,
      );
    }

    return invoiceDetailsCompanions;
  }

  static Future<bool> updateInvoicePaymentRequest({
    required int batchNumber,
    required String receiptNumber,
    required String company,
    required String customerNumber,
    required String sp,
    required String paymentReference,
    required String paymentRemark,
  }) async {
    try {
      final request = {
        "Batch_Number": batchNumber,
        "Receipt_Number": receiptNumber,
        "Company": company,
        "Customer_Number": customerNumber,
        "S_P": sp,
        "Payment_Reference": paymentReference,
        "Payment_Remark": paymentRemark,
        "Source_Mobile_Portal": "M",
      };

      logPayment(
        'jde_update_payment_request_request',
        receiptNumber: receiptNumber,
        data: request,
      );

      final response = await _dio.post(
        '/orchestrator/ORCH55_InvoicePaymentReqUpdate',
        data: request,
      );

      logPayment(
        'jde_update_payment_request_response',
        receiptNumber: receiptNumber,
        data: {'statusCode': response.statusCode, 'response': response.data},
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log('updateInvoicePaymentRequest error - $e');

      logPayment(
        'jde_update_payment_request_error',
        receiptNumber: receiptNumber,
        data: '$e',
      );
    }

    return false;
  }

  static Future<bool> submitLabdipOrder({
    required String merchandiserName,
    required String b2bOrderNumber,
    required String soldTo,
    required String shipTo,
    required String branchPlant,
    required String company,
    required String orderTakenBy,
    required List<DraftTableData> labdipOrderLines,
  }) async {
    final payload = {
      "Detail": labdipOrderLines.map(
        (labdipOrderLine) {
          final isOtherBuyer = labdipOrderLine.buyerCode.isEmpty;

          return {
            "BatchNumber": b2bOrderNumber,
            "Company": company,
            "SoldTo": soldTo,
            "ShipTo": shipTo,
            "BranchPlant": branchPlant,
            "ItemNumber": getItemNumber(
              article: labdipOrderLine.article,
              uom: labdipOrderLine.uom,
              shade: labdipOrderLine.shade,
            ),
            "Quantity": 1,
            "OrderTakenBy": orderTakenBy,
            "LineNumber":
                (labdipOrderLines.indexOf(labdipOrderLine) + 1) + 1000,
            "DocumentType": "LD",
            "SourceFlag": "B",
            "MerchandiserName": '$merchandiserName|$b2bOrderNumber',
            "LightSourceRemark": labdipOrderLine.firstLightSource,
            "ColorRemark": labdipOrderLine.colorRemark,
            "EndUse": isOtherBuyer ? 'OTH' : labdipOrderLine.buyerCode,
            "RelatedOrder":
                "| | | |${isOtherBuyer ? 'OTH-${labdipOrderLine.buyer}' : ''}",
            "BillingType": labdipOrderLine.billingType == "Branch" ? "B" : "D",
          };
        },
      ).toList(),
    };

    if (kDebugMode) log(jsonEncode(payload));

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55CreateStagingData',
        data: payload,
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log(
        'Submit order error',
        error: e,
      );
    }

    return false;
  }

  static Future<bool> submitSamplingOrder({
    required String merchandiserName,
    required String b2bOrderNumber,
    required String soldTo,
    required String shipTo,
    required String branchPlant,
    required String company,
    required String orderTakenBy,
    required List<DraftTableData> samplingOrderLines,
  }) async {
    final payload = {
      "Detail": samplingOrderLines.map(
        (samplingOrderLine) {
          final isOtherBuyer = samplingOrderLine.buyerCode.isEmpty;

          return {
            "BatchNumber": b2bOrderNumber,
            "Company": company,
            "SoldTo": soldTo,
            "ShipTo": shipTo,
            "BranchPlant": branchPlant,
            "ItemNumber": getItemNumber(
              article: samplingOrderLine.article,
              uom: samplingOrderLine.uom,
              shade: samplingOrderLine.shade,
            ),
            "Quantity": 1,
            "OrderTakenBy": orderTakenBy,
            "LineNumber":
                (samplingOrderLines.indexOf(samplingOrderLine) + 1) + 1000,
            "DocumentType": "SA",
            "SourceFlag": "B",
            "MerchandiserName": '$merchandiserName|$b2bOrderNumber',
            "LightSourceRemark": samplingOrderLine.firstLightSource,
            "ColorRemark": samplingOrderLine.colorRemark,
            "EndUse": isOtherBuyer ? 'OTH' : samplingOrderLine.buyerCode,
            "RelatedOrder":
                "| | | |${isOtherBuyer ? 'OTH-${samplingOrderLine.buyer}' : ''}",
            "BillingType":
                samplingOrderLine.billingType == "Branch" ? "B" : "D",
          };
        },
      ).toList(),
    };

    if (kDebugMode) log(jsonEncode(payload));

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55CreateStagingData',
        data: payload,
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log(
        'submitSamplingOrder error',
        error: e,
      );
    }

    return false;
  }

  static Future<bool> submitLabdipFeedback({
    required OrderDetailLine orderDetailLine,
    required LabdipFeedback labdipFeedback,
    required String orderReferenceNumber,
  }) async {
    return await _dio.post(
      '/orchestrator/ORCH5500092_SupplementalDataEntry',
      data: {
        "szSupplementalDatabaseCode": "LDF",
        "cActionCode": "A",
        "mnNumericKey1": "${orderDetailLine.orderNumber}",
        "szAlphaKey1": labdipFeedback.isPositive ? 'A' : 'N',
        "szAlphaKey2": "${orderDetailLine.lineNumber}",
        "szDataType": "LD",
        "szRemark1": labdipFeedback.reason,
        "szRemark2": orderReferenceNumber,
      },
    ).then((response) {
      return response.statusCode == 200;
    }).catchError((e) {
      log('submitFeedback error - $e');
      return false;
    });
  }

  static Future<bool> submitSamplingFeedback({
    required OrderDetailLine orderDetailLine,
    required SamplingFeedback samplingFeedback,
    required String orderReferenceNumber,
  }) async {
    return await _dio.post(
      '/orchestrator/ORCH5500092_SupplementalDataEntry',
      data: {
        "szSupplementalDatabaseCode": "SAF",
        "cActionCode": "A",
        "mnNumericKey1": "${orderDetailLine.orderNumber}",
        "szAlphaKey1": samplingFeedback.isPositive ? 'A' : 'N',
        "szAlphaKey2": "${orderDetailLine.lineNumber}",
        "szDataType": "SA",
        "szRemark1": samplingFeedback.reason,
        "szRemark2": orderReferenceNumber,
      },
    ).then((response) {
      return response.statusCode == 200;
    }).catchError((e) {
      log('submitSamplingFeedback error - $e');
      return false;
    });
  }

  static Future<bool> submitLabDipRematchOrder({
    required String merchandiserName,
    required String b2bOrderNumber,
    required String soldTo,
    required String shipTo,
    required String branchPlant,
    required String company,
    required String orderTakenBy,
    required Map<OrderDetailLine, String> orderDetailLinesReasonMap,
  }) async {
    final orderDetailLines = orderDetailLinesReasonMap.keys.toList();

    final LabdipController labdipController = getx.Get.find();

    final payload = {
      "Detail": orderDetailLines.map(
        (orderDetailLine) {
          final labdipTableRows = labdipController
              .getLabdipTableRows(orderDetailLine.workOrderNumber);

          final finalShades = labdipTableRows.map((labdipTableRow) {
            return '${labdipTableRow.permanentShade}-${labdipTableRow.reference}';
          }).join(',');

          return {
            "BatchNumber": b2bOrderNumber,
            "Company": company,
            "SoldTo": soldTo,
            "ShipTo": shipTo,
            "BranchPlant": branchPlant,
            "ItemNumber": orderDetailLine.item,
            "Quantity": 1,
            "OrderTakenBy": orderTakenBy,
            "LineNumber":
                (orderDetailLines.indexOf(orderDetailLine) + 1) + 1000,
            "DocumentType": "LD",
            "SourceFlag": "B",
            "MerchandiserName": '$merchandiserName|$b2bOrderNumber',
            "LightSourceRemark": orderDetailLine.lightSource1,
            "ColorRemark":
                '${orderDetailLine.orderNumber}-$finalShades-${orderDetailLinesReasonMap[orderDetailLine]!}',
            "EndUse": orderDetailLine.buyerCode,
            "BillingType": "B",
            "RelatedOrder":
                "${orderDetailLine.orderNumber}|${orderDetailLine.orderType}|${orderDetailLine.company}|${orderDetailLine.lineNumber}|${orderDetailLine.shipToAttention}",
          };
        },
      ).toList(),
    };

    if (kDebugMode) log(jsonEncode(payload));

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55CreateStagingData',
        data: payload,
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log(
        'Submit order error',
        error: e,
      );
    }

    return false;
  }

  static Future<bool> submitSamplingRematchOrder({
    required String merchandiserName,
    required String b2bOrderNumber,
    required String soldTo,
    required String shipTo,
    required String branchPlant,
    required String company,
    required String orderTakenBy,
    required Map<OrderDetailLine, String> orderDetailLinesReasonMap,
  }) async {
    final orderDetailLines = orderDetailLinesReasonMap.keys.toList();

    final SamplingController samplingController = getx.Get.find();

    final payload = {
      "Detail": orderDetailLines.map(
        (orderDetailLine) {
          final permanentShadeLine = samplingController.getPermanentShadeLine(
            orderDetailLine.workOrderNumber,
          );

          var permanentShade = '';

          if (permanentShadeLine != null) {
            final permanentShadeParts =
                permanentShadeLine.item.split(RegExp('\\s+'));

            if (permanentShadeParts.length == 3) {
              permanentShade = permanentShadeParts[2];
            }
          }

          return {
            "BatchNumber": b2bOrderNumber,
            "Company": company,
            "SoldTo": soldTo,
            "ShipTo": shipTo,
            "BranchPlant": branchPlant,
            "ItemNumber": orderDetailLine.item,
            "Quantity": 1,
            "OrderTakenBy": orderTakenBy,
            "LineNumber":
                (orderDetailLines.indexOf(orderDetailLine) + 1) + 1000,
            "DocumentType": "SA",
            "SourceFlag": "B",
            "MerchandiserName": '$merchandiserName|$b2bOrderNumber',
            "LightSourceRemark": orderDetailLine.lightSource1,
            "ColorRemark":
                '${orderDetailLine.orderNumber}-$permanentShade-${orderDetailLinesReasonMap[orderDetailLine]!}',
            "EndUse": orderDetailLine.buyerCode,
            "BillingType": "B",
            "RelatedOrder":
                "${orderDetailLine.orderNumber}|${orderDetailLine.orderType}|${orderDetailLine.company}|${orderDetailLine.lineNumber}|${orderDetailLine.shipToAttention}",
          };
        },
      ).toList(),
    };

    if (kDebugMode) log(jsonEncode(payload));

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55CreateStagingData',
        data: payload,
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log(
        'Submit order error',
        error: e,
      );
    }

    return false;
  }

  static Future<List<dynamic>> getBillingType(String soldTo) async {
    final billingTypes = <dynamic>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F00092",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F00092.UKID",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "value": [
                  {"content": "BT", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SDB",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "BT", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.TYDT",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": "D", "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.SBA2",
                "operator": "EQUAL"
              },
              {
                "value": [
                  {"content": soldTo, "specialValueId": "LITERAL"}
                ],
                "controlId": "F00092.KY",
                "operator": "EQUAL"
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F00092']['data']['gridData']
            ['rowset'] as List;
        return rowset;
      }
    } catch (e) {
      log('listFiles error - $e');
    }

    return billingTypes;
  }

  static Future<bool> submitDtmOrder({
    required String merchandiserName,
    required String b2bOrderNumber,
    required String soldTo,
    required String shipTo,
    required String branchPlant,
    required String company,
    required String orderTakenBy,
    required List<DraftTableData> dtmEntryLines,
  }) async {
    var billingType = 'B';

    var billingTypeResponse = await getBillingType(soldTo);
    if (billingTypeResponse.isNotEmpty) {
      billingType = 'D';
    }

    final payload = {
      "Detail": dtmEntryLines.map(
        (dtmEntryLine) {
          final isOtherBuyer = dtmEntryLine.buyerCode.isEmpty;

          return {
            "BatchNumber": b2bOrderNumber,
            "Company": company,
            "SoldTo": soldTo,
            "ShipTo": shipTo,
            "BranchPlant": branchPlant,
            "ItemNumber": getItemNumber(
              article: dtmEntryLine.article,
              uom: dtmEntryLine.uom,
              shade: dtmEntryLine.shade,
            ),
            "Quantity": dtmEntryLine.quantity,
            "OrderTakenBy": orderTakenBy,
            "LineNumber": (dtmEntryLines.indexOf(dtmEntryLine) + 1) + 1000,
            "DocumentType": "DT",
            "SourceFlag": "B",
            "MerchandiserName":
                '$merchandiserName|$b2bOrderNumber-${dtmEntryLine.poNumber}',
            "LightSourceRemark": dtmEntryLine.firstLightSource,
            "ColorRemark": dtmEntryLine.colorRemark,
            // A "Direct delivery - TC required" line (billingType 'Plant')
            // is direct billed even when the Sold-To is not BT/D.
            "BillingType":
                dtmEntryLine.billingType == 'Plant' ? 'D' : billingType,
            "EndUse": isOtherBuyer ? 'OTH' : dtmEntryLine.buyerCode,
            "RelatedOrder":
                "| | | |${isOtherBuyer ? 'OTH-${dtmEntryLine.buyer}' : ''}",
            if (dtmEntryLine.requestedDate != null)
              "RequestDate":
                  DateFormat('MM/dd/yyyy').format(dtmEntryLine.requestedDate!),
          };
        },
      ).toList(),
    };

    if (kDebugMode) log(jsonEncode(payload));

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55CreateStagingData',
        data: payload,
      );

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log(
        'Submit order error',
        error: e,
      );
    }

    return false;
  }

  static Future<bool> submitBulkOrder({
    required String merchandiserName,
    required String b2bOrderNumber,
    required String soldTo,
    required String shipTo,
    required String branchPlant,
    required String company,
    required String orderTakenBy,
    required List<DraftTableData> bulkEntryLines,
    String Function(DraftTableData line)? lineTypeOf,
  }) async {
    var billingType = 'B';

    var billingTypeResponse = await getBillingType(soldTo);
    if (billingTypeResponse.isNotEmpty) {
      billingType = 'D';
    }
    final payload = {
      "Detail": bulkEntryLines.map(
        (bulkEntryLine) {
          final isOtherBuyer = bulkEntryLine.buyerCode.isEmpty;

          return {
            "BatchNumber": b2bOrderNumber,
            "Company": company,
            "SoldTo": soldTo,
            "ShipTo": shipTo,
            "BranchPlant": branchPlant,
            "ItemNumber": getItemNumber(
              article: bulkEntryLine.article,
              uom: bulkEntryLine.uom,
              shade: bulkEntryLine.shade,
            ),
            "Quantity": bulkEntryLine.quantity,
            "OrderTakenBy": orderTakenBy,
            "LineNumber": (bulkEntryLines.indexOf(bulkEntryLine) + 1) + 1000,
            "DocumentType": "BK",
            "SourceFlag": "B",
            "MerchandiserName":
                '$merchandiserName|$b2bOrderNumber-${bulkEntryLine.poNumber}',
            "LightSourceRemark": bulkEntryLine.firstLightSource,
            "ColorRemark": bulkEntryLine.colorRemark,
            // A "Direct delivery - TC required" line (billingType 'Plant')
            // is direct billed even when the Sold-To is not BT/D.
            "BillingType":
                bulkEntryLine.billingType == 'Plant' ? 'D' : billingType,
            "EndUse": isOtherBuyer ? 'OTH' : bulkEntryLine.buyerCode,
            "RelatedOrder":
                "| | | |${bulkEntryLine.colorName}${isOtherBuyer ? '-OTH-${bulkEntryLine.buyer}' : ''}",
            if (bulkEntryLine.requestedDate != null)
              "RequestDate":
                  DateFormat('MM/dd/yyyy').format(bulkEntryLine.requestedDate!),
            // 'S' for a line placed from Stock Check. Taken out of the
            // request below: not sent until JDE takes the key.
            "LineType": lineTypeOf?.call(bulkEntryLine) ?? '',
          };
        },
      ).toList(),
    };

    if (kDebugMode) log(jsonEncode(payload));

    // LineType is not sent for now.
    for (final line in payload['Detail']!) {
      line.remove('LineType');
    }

    try {
      final response = await _dio.post(
        '/orchestrator/ORCH55CreateStagingData',
        data: payload,
      );

      // JDE's answer for the chosen Ship-To: shows whether staging accepted
      // it or needs configuration (e.g. Ship-To not linked to the Sold-To).
      logShipTo('Bulk order $b2bOrderNumber submitted to ShipTo $shipTo', {
        'soldTo': soldTo,
        'branchPlant': branchPlant,
        'status': response.statusCode,
        'response': response.data,
      });

      if (response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      log(
        'Submit order error',
        error: e,
      );

      logShipTo('Bulk order $b2bOrderNumber submit failed', '$e');
    }

    return false;
  }

  static Future<int> fetchItemQuantity({
    required String branchPlant,
    required String itemNumber,
  }) async {
    int quantity = 0;

    try {
      final response = await _dio.post(
        '/orchestrator/JDE_ORCH_Customersearch_ItemAvailability',
        data: {
          "Branch_Plant": branchPlant,
          "2nd Item Number 1": itemNumber,
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['ServiceRequest2']['fs_P41202_W41202A']
            ['data']['gridData']['rowset'] as List;

        if (rowset.isNotEmpty) {
          quantity = rowset[0]['z_QAVAL_47']['internalValue'];
        }
      }
    } catch (e) {
      log('getItemQuantity error - $e');
    }

    return quantity;
  }

  /// Stock of [itemNumber] (the JDE 2nd item number, see [getItemNumber]) at
  /// [branchPlant], from ORCH_55_BRANCH_STOCK_CHECK; else why there is none:
  /// [BranchStockError.itemNotFound] when JDE answers error 0267 "Item
  /// Number Invalid", [BranchStockError.failed] for any other answer.
  static Future<BranchStockResult> checkBranchStock({
    required String itemNumber,
    required String branchPlant,
  }) async {
    try {
      final payload = {
        'Item_number': itemNumber,
        'branch_plant': branchPlant,
      };

      if (kDebugMode) log(jsonEncode(payload));

      final response = await _dio.post(
        '/orchestrator/ORCH_55_BRANCH_STOCK_CHECK',
        data: payload,
      );

      if (response.statusCode == 200 && response.data is Map) {
        final data = response.data as Map;

        if ('${data['jde__status']}'.toUpperCase() != 'SUCCESS') {
          return BranchStockResult.error(_branchStockErrorOf(data));
        }

        return BranchStockResult.stock(
          BranchStock(
            available: num.tryParse('${data['Available']}'.trim()) ?? 0,
            location: '${data['Unformatted Location'] ?? ''}'.trim(),
            lot: '${data['Lot/Serial'] ?? ''}'.trim(),
            branchPlant: '${data['Branch/ Plant'] ?? branchPlant}'.trim(),
          ),
        );
      }
    } on DioException catch (e) {
      log('checkBranchStock error - $e');

      // JDE errors can come back with an error status too.
      final data = e.response?.data;

      if (data is Map) {
        return BranchStockResult.error(_branchStockErrorOf(data));
      }
    } catch (e) {
      log('checkBranchStock error - $e');
    }

    return const BranchStockResult.error(BranchStockError.failed);
  }

  /// JDE error code for an item not in the Item Master (P4101).
  static const _itemNumberInvalidCode = '0267';

  /// The JDE errors anywhere in a stock check answer ("Errors/Warnings",
  /// "ServiceRequest1"...): 0267 is [BranchStockError.itemNotFound].
  static BranchStockError _branchStockErrorOf(Map data) {
    final errors = <Map>[];

    void collect(Object? node) {
      if (node is Map) {
        if (node.containsKey('CODE')) errors.add(node);

        node.values.forEach(collect);
      } else if (node is List) {
        node.forEach(collect);
      }
    }

    collect(data);

    for (final error in errors) {
      debugPrint('[STOCK] JDE error ${error['CODE']}: ${error['TITLE']}');
    }

    return errors.any(
      (error) => '${error['CODE']}'.trim() == _itemNumberInvalidCode,
    )
        ? BranchStockError.itemNotFound
        : BranchStockError.failed;
  }

  static Future<bool> isCustomerActive(String soldToNumber) async {
    try {
      final response = await _dio.get(
        '/v2/dataservice/table/F03012?\$field=F03012.AN8&\$field=F03012.CO&\$field=F03012.CUSTS&\$filter=F03012.AN8%20EQ%20$soldToNumber&\$filter=F03012.CO%20EQ%2010901',
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F03012']['data']['gridData']
            ['rowset'] as List;

        if (rowset.isNotEmpty) {
          return rowset[0]['F03012_CUSTS'] != '1';
        }
      }
    } catch (e) {
      log('isCustomerActive error - $e');
    }

    return false;
  }

  static Future<List<String>> listFiles(String directoryName) async {
    final fileNames = <String>[];

    try {
      final response = await _fileDio.get('/list/$directoryName');

      if (response.statusCode == 200) {
        final files = response.data['files'] as List;
        for (var file in files) {
          fileNames.add(file);
        }
      }
    } catch (e) {
      log('listFiles error - $e');
    }

    return fileNames;
  }

  static Future<File?> _downloadFile({
    required String folderName,
    required String fileName,
  }) async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final localFolder = Directory('${directory.path}/$folderName');

      if (!localFolder.existsSync()) {
        localFolder.createSync(recursive: true);
      }

      final localFile = File('${localFolder.path}/$fileName');

      if (localFile.existsSync()) {
        return localFile;
      }
      final response = await _fileDio.get(
        '/invoice-pdf/$fileName',
        options: Options(responseType: ResponseType.bytes),
      );
      log('Invoice PDF $fileName: ${response.statusCode}');
      if (response.statusCode == 200 && _isPdf(response.data)) {
        await localFile.writeAsBytes(
          response.data,
          flush: true,
        );

        return localFile;
      }
    } on DioException catch (e) {
      log('_downloadFile error - $e');
      if (e.response == null) throw InvoiceServerUnreachable(e.message);
    } catch (e) {
      log('_downloadFile error - $e');
    }

    return null;
  }

  static Future<Uint8List?> _downloadFileWeb({
    required String folderName,
    required String fileName,
  }) async {
    try {
      final response = await _fileDio.get(
        '/invoice-pdf/$fileName',
        options: Options(responseType: ResponseType.bytes),
      );

      log('Invoice PDF $fileName: ${response.statusCode}');

      if (response.statusCode == 200 && _isPdf(response.data)) {
        return Uint8List.fromList(response.data);
      }
    } on DioException catch (e) {
      log('_downloadFile error - $e');
      if (e.response == null) throw InvoiceServerUnreachable(e.message);
    } catch (e) {
      log('_downloadFile error - $e');
    }

    return null;
  }

  /// A PDF starts with "%PDF". Anything else (the portal's own index.html,
  /// served for an unknown path while the Apache proxy is not set up) is not
  /// an invoice.
  static bool _isPdf(Object? data) {
    if (data is! List<int> || data.length < 4) return false;

    return data[0] == 0x25 && // %
        data[1] == 0x50 && // P
        data[2] == 0x44 && // D
        data[3] == 0x46; // F
  }

  static Future<Uint8List?> downloadInvoiceWeb({
    required int invoiceNumber,
    required String invoiceType,
  }) async {
    return await _downloadFileWeb(
      folderName: 'Invoices',
      fileName: '${invoiceNumber}_${invoiceType}.pdf',
    );
  }

  static Future<File?> downloadInvoice({
    required int invoiceNumber,
    required String invoiceType,
  }) async {
    return await _downloadFile(
      folderName: 'Invoices',
      fileName: '${invoiceNumber}_$invoiceType.pdf',
    );
  }

  static Future<String?> encryptInputString(Object plainText) async {
    final receiptNumber = plainText is Map
        ? plainText["txn-id"]?.toString()
        : RegExp(r'txn-id=([^|]*)').firstMatch('$plainText')?.group(1);

    try {
      logPayment(
        'gateway_payload_plain',
        receiptNumber: receiptNumber,
        data: plainText,
      );

      final response = await _dio.post(
        '/orchestrator/ORCH_55_EncryptPlainText', // for PY payments
        // '/orchestrator/ORCH55_ICICIEncryptProd', // for PD payments
        data: {
          "plainText": plainText,
        },
      );

      logPayment(
        'gateway_payload_encrypted',
        receiptNumber: receiptNumber,
        data: {'statusCode': response.statusCode, 'response': response.data},
      );

      if (response.statusCode == 200) {
        return response.data["encryptedText"];
      }
    } catch (e) {
      log('encryptInputString error - $e');

      logPayment(
        'gateway_payload_encrypt_error',
        receiptNumber: receiptNumber,
        data: '$e',
      );
    }

    return null;
  }
  // static Future<String?> encryptInputString(String plainText) async {
  //   try {
  //     final response = await _dio.post(
  //       '/orchestrator/ORCH55_ICICIEncrypt', // for PY payments
  //       //'/orchestrator/ORCH55_ICICIEncryptProd', // for PD payments
  //       data: {
  //         "plainText": plainText,
  //       },
  //     );

  //     if (response.statusCode == 200) {
  //       return response.data["encryptedText"];
  //     }
  //   } catch (e) {
  //     log('encryptInputString error - $e');
  //   }

  //   return null;
  // }

  static Future<String?> getPaymentStatus(String receiptNumber) async {
    try {
      final request = {
        // "walletClientCode": "WT-1573", // for PD
        "walletClientCode": "WT-2519", // for PY
        "apiReqFor": "status",
        // "ReceiptNumber": {
        //   "txn-id": receiptNumber,
        // }
        "ReceiptNumber": "txn-id=$receiptNumber|"
      };

      logPayment(
        'payment_status_request',
        receiptNumber: receiptNumber,
        data: request,
      );

      final response = await _dio.post(
        '/orchestrator/ORCH55_GetPaymentWrapper',
        data: request,
      );

      logPayment(
        'payment_status_response',
        receiptNumber: receiptNumber,
        data: {'statusCode': response.statusCode, 'response': response.data},
      );

      if (response.statusCode == 200) {
        return response.data["decryptedText"];
      }
    } catch (e) {
      log('getPaymentStatus error - $e');

      logPayment(
        'payment_status_error',
        receiptNumber: receiptNumber,
        data: '$e',
      );
    }

    return null;
  }

  static Future<Map<String, String>> fetchUoMDescriptions() async {
    final uomDescriptions = <String, String>{};

    dynamic responseData;
    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F0005",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F0005.KY|F0005.DL01",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F0005.SY",
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "55"}
                ]
              },
              {
                "controlId": "F0005.RT",
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "K2"}
                ]
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        responseData = response.data;
      }
    } catch (e) {
      log('fetchUoMDescriptions error - $e');

      responseData = uomDescriptionsResponseData;
    }

    final rowset = responseData['fs_DATABROWSE_F0005']['data']['gridData']
        ['rowset'] as List;
    for (var row in rowset) {
      uomDescriptions[row['F0005_KY'].trim()] = row['F0005_DL01'];
    }

    return uomDescriptions;
  }

  static Future<List<ItemMasterCompanion>> fetchItemMaster(
      {required DateTime fromDate}) async {
    final itemMasterCompanions = <ItemMasterCompanion>[];

    dynamic responseData;

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "maxPageSize": "No Max",
          "targetName": "F4101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F4101.LITM|F4101.URCD|F4101.DSC1|F4101.UPMJ",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F4101.SRP1",
                "operator": "EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "DOM"}
                ]
              },
              {
                "controlId": "F4101.PRP1",
                "operator": "LIST",
                "value": [
                  {"specialValueId": "LITERAL", "content": "Z"},
                  {"specialValueId": "LITERAL", "content": "M"}
                ]
              },
              {
                "controlId": "F4101.STKT",
                "operator": "NOT_EQUAL",
                "value": [
                  {"specialValueId": "LITERAL", "content": "O"}
                ]
              },
              {"controlId": "F4101.SEG1", "operator": "STR_NOT_BLANK"},
              {"controlId": "F4101.SEG2", "operator": "STR_NOT_BLANK"},
              {"controlId": "F4101.SEG3", "operator": "STR_NOT_BLANK"},
              {
                "controlId": "F4101.UPMJ",
                "operator": "GREATER_EQUAL",
                "value": [
                  {
                    "specialValueId": "LITERAL",
                    "content": DateFormat('MM/dd/yyyy').format(fromDate)
                  }
                ]
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        responseData = response.data;
      }
    } catch (e) {
      log('fetchItemMaster error - $e');

      if (fromDate.isAtSameMomentAs(oldestDateTime)) {
        responseData = itemMasterResponseData;
      }
    }

    if (responseData != null) {
      final uomDescriptions = await fetchUoMDescriptions();

      final rowset = responseData['fs_DATABROWSE_F4101']['data']['gridData']
          ['rowset'] as List;
      for (var row in rowset) {
        String itemNumber = row['F4101_LITM'];

        List<String> itemParts = itemNumber.split(RegExp('\\s+'));

        if (itemParts.length == 3) {
          String article = itemParts[0].trim();

          String uom = itemParts[1].trim();

          String shade = itemParts[2].trim();

          String upmj = row['F4101_UPMJ'];

          itemMasterCompanions.add(
            ItemMasterCompanion(
              itemNumber: Value(row['F4101_LITM']),
              article: Value(article),
              articleDescription: Value(row['F4101_DSC1']),
              uom: Value(uom),
              uomDescription: Value(uomDescriptions[uom] ?? ''),
              shade: Value(shade),
              isInShadeCard: Value(row['F4101_URCD'] == 'Y'),
              lastUpdatedDateTime: Value(
                DateTime(
                  int.parse(upmj.substring(0, 4)),
                  int.parse(upmj.substring(4, 6)),
                  int.parse(upmj.substring(6, 8)),
                ),
              ),
            ),
          );
        } else {
          log('incorrect item - $itemNumber');
        }
      }
    }

    return itemMasterCompanions;
  }

  static Future<List<String>> fetchSalsemanCode({
    required String soldToNumber,
  }) async {
    final salsemanCustomerList = <String>[];
    var salsemanCode = '';

    try {
      final responseSalsemanCode = await _dio.get(
        '/v2/dataservice/table/F03012?\$field=F03012.AN8&\$field=F03012.CO&\$field=F03012.AC02&\$filter=F03012.AN8%20EQ%20$soldToNumber&\$filter=F03012.CO%20EQ%2010901',
      );

      if (responseSalsemanCode.statusCode == 200) {
        final rowset = responseSalsemanCode.data['fs_DATABROWSE_F03012']['data']
            ['gridData']['rowset'] as List;

        for (var row in rowset) {
          salsemanCode = row['F03012_AC02'].toString();
        }
      }

      final responseSalsemanCustomerList = await _dio.get(
        '/v2/dataservice/table/F03012?\$field=F03012.AN8&\$field=F03012.CO&\$field=F03012.AC02&\$filter=F03012.AC02%20EQ%20$salsemanCode&\$filter=F03012.CO%20EQ%2010901',
      );

      if (responseSalsemanCustomerList.statusCode == 200) {
        final rowset = responseSalsemanCustomerList.data['fs_DATABROWSE_F03012']
            ['data']['gridData']['rowset'] as List;

        for (var row in rowset) {
          final customerCode = row['F03012_AN8'].toString();
          salsemanCustomerList.add(customerCode);
        }
      }
    } catch (e) {
      log('fetchAllOrdersByDate error - $e');
    }

    return salsemanCustomerList;
  }

  static Future<Map<String, String>> fetchCustomersName({
    required List<String> salsemanCustomerList,
  }) async {
    final salsemanCustomerNameMap = <String, String>{};

    try {
      final responseSalsemanCustomerNameList = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F0101",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs": "F0101.AN8|F0101.ALPH",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F47011.AN8",
                "operator": "LIST",
                "value": salsemanCustomerList
                    .map((customerCode) =>
                        {"content": customerCode, "specialValueId": "LITERAL"})
                    .toList()
              }
            ]
          }
        },
      );

      if (responseSalsemanCustomerNameList.statusCode == 200) {
        final rowset = responseSalsemanCustomerNameList
            .data['fs_DATABROWSE_F0101']['data']['gridData']['rowset'] as List;

        for (var row in rowset) {
          final customerCode = row['F0101_AN8'].toString();
          final customerName = row['F0101_ALPH'].toString();

          salsemanCustomerNameMap[customerCode] = customerName;
        }
      }
    } catch (e) {
      log('fetchAllOrdersByDate error - $e');
    }

    return salsemanCustomerNameMap;
  }

  static Future<List<OrderSummary>> fetchOrderCustomersByDate({
    required List<String> salsemanCustomerList,
    required Map<String, String> orderCustomersNameMap,
    required DateTime fromDate,
    required DateTime throughDate,
  }) async {
    var orderSummaryList = <OrderSummary>[];

    try {
      final response = await _dio.post(
        '/v2/dataservice',
        data: {
          "targetName": "F47011",
          "targetType": "table",
          "dataServiceType": "BROWSE",
          "returnControlIDs":
              "F47011.AN8|F47011.EDBT|F47011.DOCO|F47011.EDCT|F47011.PNID|F47011.EDDT",
          "query": {
            "autoFind": true,
            "condition": [
              {
                "controlId": "F47011.EDDT",
                "operator": "GREATER_EQUAL",
                "value": [
                  {
                    "content": DateFormat('MM/dd/yyyy').format(fromDate),
                    "specialValueId": "LITERAL"
                  }
                ]
              },
              {
                "controlId": "F47011.EDDT",
                "operator": "LESS_EQUAL",
                "value": [
                  {
                    "content": DateFormat('MM/dd/yyyy').format(throughDate),
                    "specialValueId": "LITERAL"
                  }
                ]
              },
              {
                "controlId": "F47011.EDCT",
                "operator": "LIST",
                "value": [
                  {"content": "LD", "specialValueId": "LITERAL"},
                  {"content": "DT", "specialValueId": "LITERAL"},
                  {"content": "BK", "specialValueId": "LITERAL"}
                ]
              },
              {
                "controlId": "F47011.AN8",
                "operator": "LIST",
                "value": salsemanCustomerList
                    .map((customerCode) =>
                        {"content": customerCode, "specialValueId": "LITERAL"})
                    .toList()
              }
            ]
          }
        },
      );

      if (response.statusCode == 200) {
        final rowset = response.data['fs_DATABROWSE_F47011']['data']['gridData']
            ['rowset'] as List;

        for (var row in rowset) {
          final customerCode = row['F47011_AN8'].toString();
          final customerName = orderCustomersNameMap[customerCode].toString();
          final portalOrder = row['F47011_EDBT'].toString();
          final jdeOrder = row['F47011_DOCO'].toString();
          final orderType = row['F47011_EDCT'].toString();
          final orderDate = row['F47011_EDDT'].toString();
          final orderRemark = row['F47011_PNID'].toString();

          var orderSummaryItem = OrderSummary(
            customerCode: customerCode,
            customerName: customerName,
            portalOrder: portalOrder,
            jdeOrder: jdeOrder,
            orderType: orderTypeConstants[orderType].toString(),
            orderDate: orderDate,
            orderRemark: orderRemark,
          );
          orderSummaryList.add(orderSummaryItem);
        }
      }
    } catch (e) {
      log('fetchAllOrdersByDate error - $e');
    }

    return orderSummaryList;
  }
}
