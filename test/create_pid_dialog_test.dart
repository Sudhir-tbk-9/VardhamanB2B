import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/drift/database.dart';
import 'package:vardhman_b2b/user/user_controller.dart';
import 'package:vardhman_b2b/wallet/create_pid_api.dart';
import 'package:vardhman_b2b/wallet/create_pid_dialog.dart';
import 'package:vardhman_b2b/wallet/pay2corp_parse.dart';

class _FakeUserController extends GetxController implements UserController {
  @override
  final rxCustomerDetail = const UserDetail(
    soldToNumber: '105960',
    isMobileUser: false,
    mobileNumber: '9800000000',
    canSendSMS: true,
    whatsAppNumber: '',
    canSendWhatsApp: false,
    email: 'buyer@example.com',
    name: 'ACME KNITS',
    companyCode: '10901',
    companyName: 'Vardhman Yarns',
    role: 'CUSTOMER',
    category: 'A',
    discountPercent: 3,
  ).obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Pay2CorpReply _reply({
  String? errorStatus,
  String? errorMessage,
  Map<String, Object?>? message,
}) =>
    Pay2CorpReply(
      reachedJde: true,
      jdeStatus: 'SUCCESS',
      raw: null,
      decrypted: null,
      errorStatus: errorStatus,
      errorMessage: errorMessage,
      message: message,
    );

final _created = _reply(
  errorStatus: '0',
  message: {'pid': 'PID0012345678', 'status': '3'},
);

/// No JDE, no bank: answers what the test sets and records the calls.
class _FakeApi implements CreatePidApi {
  final bankReply = Completer<Pay2CorpReply>();

  /// Answers of the JDE save, in order.
  final saves = <bool>[];

  final registered = <Map<String, Object?>>[];

  final saved = <String>[];

  @override
  Future<({PidCustomer? customer, String? error})> findCustomer(
    String code,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));

    return code == '105960'
        ? (
            customer: const PidCustomer(
              code: '105960',
              name: 'ACME KNITS PVT LTD',
              companyCode: '10901',
              email: 'buyer@example.com',
              mobile: '9800000000',
              address1: 'Plot 12, Industrial Area',
              address3: 'Ludhiana, Punjab, 141001',
            ),
            error: null,
          )
        : (customer: null, error: 'No user exists with this User Code');
  }

  @override
  Future<Pay2CorpReply> register(
    Map<String, Object?> message, {
    required String userCode,
  }) {
    registered.add(message);

    return bankReply.future;
  }

  @override
  Future<bool> saveInJde({
    required String companyCode,
    required String userCode,
    required String pid,
    required String bankName,
    required String account,
    required String remarks,
  }) async {
    saved.add('$companyCode $userCode $pid $bankName $account');

    return saves.removeAt(0);
  }
}

// The loaders repeat: no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await _settle(tester);
}

Finder _fieldOf(String label) => find.widgetWithText(TextFormField, label);

Future<_FakeApi> _open(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  Get.put<UserController>(_FakeUserController(), tag: 'userController');
  addTearDown(Get.reset);

  final api = _FakeApi();

  await tester.pumpWidget(
    GetMaterialApp(
      theme: ThemeVariants.themeData(ThemeVariants.current),
      home: const Scaffold(),
    ),
  );
  Get.dialog<void>(CreatePidDialog(api: api));
  await _settle(tester);

  return api;
}

bool _hasFocus(WidgetTester tester, String label) => tester
    .widget<EditableText>(
      find.descendant(of: _fieldOf(label), matching: find.byType(EditableText)),
    )
    .focusNode
    .hasFocus;

/// From the User Code to the review.
Future<void> _fillIn(WidgetTester tester) async {
  await _tap(tester, 'Verify');
  await _tap(tester, 'Continue');
  await _tap(tester, 'Continue');
  await tester.enterText(_fieldOf('Bank Name *'), 'hdfc bank');
  await tester.enterText(_fieldOf('IFSC Code *'), 'hdfc0001234');
  await tester.enterText(_fieldOf('Bank Account No *'), '50100123456789');
  await _tap(tester, 'Continue');
}

/// The Create PID button (the header has the same words).
Future<void> _create(WidgetTester tester) async {
  await tester.tap(find.text('Create PID').last);
  await _settle(tester);
}

void main() {
  for (final MapEntry(key: name, value: size) in const {
    'phone': Size(360, 640),
    'desktop': Size(1440, 900),
    'short window': Size(1000, 480),
  }.entries) {
    testWidgets('$name: from the User Code to the PID', (tester) async {
      final api = await _open(tester, size)
        ..saves.add(true);

      await _fillIn(tester);

      expect(find.text('ACME KNITS PVT LTD'), findsOneWidget);
      expect(find.text('HDFC0001234'), findsOneWidget);
      expect(api.registered, isEmpty);

      await _create(tester);

      expect(find.text('Creating the PID with the bank...'), findsOneWidget);

      api.bankReply.complete(_created);
      await _settle(tester);

      expect(find.text('PID created'), findsOneWidget);
      expect(find.text('PID0012345678'), findsOneWidget);
      expect(find.text('Activated'), findsOneWidget);

      expect(api.registered, hasLength(1));
      expect(
        api.registered.single..remove('request-date-time'),
        {
          'user-code': '105960',
          'user-name': 'ACME KNITS PVT LTD',
          'address-line1': 'Plot 12, Industrial Area',
          'address-line3': 'Ludhiana, Punjab, 141001',
          'email-id': 'buyer@example.com',
          'mobile-no': '9800000000',
          'user-bank-name': 'HDFC BANK',
          'user-ifsc-code': 'HDFC0001234',
          'user-bank-account': '50100123456789',
        },
      );
      expect(
        api.saved,
        ['10901 105960 PID0012345678 HDFC BANK 50100123456789'],
      );

      await _tap(tester, 'Done');
      expect(find.byType(CreatePidDialog), findsNothing);
    });
  }

  testWidgets('an unknown User Code goes no further', (tester) async {
    await _open(tester, const Size(1440, 900));

    await tester.enterText(_fieldOf('User Code *'), '999');
    await _tap(tester, 'Verify');

    expect(find.text('No user exists with this User Code'), findsOneWidget);

    await _tap(tester, 'Continue');
    expect(find.text('Find the customer'), findsOneWidget);
  });

  testWidgets('a wrong field keeps its step; going back keeps the values',
      (tester) async {
    await _open(tester, const Size(1440, 900));

    await _tap(tester, 'Verify');
    await _tap(tester, 'Continue');

    await tester.enterText(_fieldOf('Mobile No *'), '98');
    await _tap(tester, 'Continue');

    expect(find.text('Enter 10 digits, you entered 2'), findsOneWidget);
    expect(find.text('Check the marked fields'), findsOneWidget);

    await tester.enterText(_fieldOf('Mobile No *'), '9811111111');
    await _tap(tester, 'Continue');
    await tester.enterText(_fieldOf('Bank Name *'), 'sbi');

    // Back and forth faster than the slide.
    await tester.tap(find.text('Back'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Continue'));
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('SBI'), findsOneWidget);
  });

  testWidgets('Retry save calls JDE again, never the bank', (tester) async {
    final api = await _open(tester, const Size(1440, 900))
      ..saves.addAll([false, true]);

    await _fillIn(tester);
    await _create(tester);
    api.bankReply.complete(_created);
    await _settle(tester);

    expect(find.text('PID created, not saved in JDE'), findsOneWidget);

    // Not closed by a tap outside: the PID would be lost.
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);
    expect(find.text('PID0012345678'), findsOneWidget);

    await _tap(tester, 'Retry save');

    expect(find.text('PID created'), findsOneWidget);
    expect(api.registered, hasLength(1));
    expect(api.saved, hasLength(2));
    expect(api.saved.first, api.saved.last);
  });

  testWidgets('a refusal by the bank keeps the form', (tester) async {
    final api = await _open(tester, const Size(1440, 900));

    await _fillIn(tester);
    await _create(tester);
    api.bankReply.complete(
      _reply(errorStatus: '1', errorMessage: 'Payer already registered'),
    );
    await _settle(tester);

    expect(find.text('Payer already registered'), findsOneWidget);

    await _tap(tester, 'Edit and try again');
    expect(find.text('HDFC0001234'), findsOneWidget);
    expect(api.saved, isEmpty);
  });

  testWidgets('an unread bank answer cannot be sent again', (tester) async {
    final api = await _open(tester, const Size(1440, 900));

    await _fillIn(tester);
    await _create(tester);
    api.bankReply.completeError(Exception('network'));
    await _settle(tester);

    expect(find.text('Status not confirmed'), findsOneWidget);
    expect(find.text('Edit and try again'), findsNothing);
    expect(api.saved, isEmpty);
  });

  for (final MapEntry(key: name, value: close)
      in <String, Future<void> Function(WidgetTester)>{
    'Esc': (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
    'a tap outside': (tester) => tester.tapAt(const Offset(5, 5)),
    'the cross': (tester) => tester.tap(find.byTooltip('Close')),
  }.entries) {
    testWidgets('$name asks before losing input', (tester) async {
      await _open(tester, const Size(1440, 900));
      await _tap(tester, 'Verify');
      await _tap(tester, 'Continue');
      await tester.enterText(_fieldOf('Mobile No *'), '9811111111');

      await close(tester);
      await _settle(tester);
      expect(find.text('Discard this PID?'), findsOneWidget);

      // Enter takes the default, Keep editing.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(find.text('Discard this PID?'), findsNothing);
      expect(find.text('9811111111'), findsOneWidget);

      await close(tester);
      await _settle(tester);
      await _tap(tester, 'Discard');
      expect(find.byType(CreatePidDialog), findsNothing);
    });

    testWidgets('$name just closes an untouched form', (tester) async {
      await _open(tester, const Size(1440, 900));

      await close(tester);
      await _settle(tester);

      expect(find.byType(CreatePidDialog), findsNothing);
    });
  }

  testWidgets('from the User Code to the review with the keyboard only',
      (tester) async {
    final api = await _open(tester, const Size(1440, 900));

    Future<void> enter() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
    }

    // The field has the focus: its Enter verifies.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(find.text('Verified in JDE'), findsOneWidget);

    // Then Continue has it.
    await enter();
    expect(find.text('Customer details'), findsOneWidget);
    expect(_hasFocus(tester, 'User Name *'), isTrue);

    await _tap(tester, 'Continue');
    expect(_hasFocus(tester, 'Bank Name *'), isTrue);

    await tester.enterText(_fieldOf('Bank Name *'), 'hdfc bank');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(_hasFocus(tester, 'IFSC Code *'), isTrue);

    await tester.enterText(_fieldOf('IFSC Code *'), 'hdfc0001234');
    await tester.enterText(_fieldOf('Bank Account No *'), '50100123456789');

    // Tab: Back, then Continue.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await enter();
    expect(find.text('HDFC0001234'), findsOneWidget);

    // One Enter too many sends nothing.
    await enter();
    expect(api.registered, isEmpty);
  });

  for (final MapEntry(key: name, value: size) in const {
    'phone': Size(360, 640),
    'desktop': Size(1440, 900),
  }.entries) {
    testWidgets('$name: Continue goes to the first wrong field',
        (tester) async {
      await _open(tester, size);
      await _tap(tester, 'Verify');
      await _tap(tester, 'Continue');
      await tester.enterText(_fieldOf('Email ID *'), 'buyer');
      await tester.enterText(_fieldOf('Address Line 1 *'), '');
      await _tap(tester, 'Continue');

      expect(_hasFocus(tester, 'Email ID *'), isTrue);
      expect(find.text('Enter the address, or NA'), findsOneWidget);
      expect(
        find.text('Enter an email like name@company.com').hitTestable(),
        findsOneWidget,
      );

      // Gone as soon as it is right.
      await tester.enterText(_fieldOf('Email ID *'), 'buyer@example.com');
      await tester.pump();
      expect(find.text('Enter an email like name@company.com'), findsNothing);
    });
  }

  testWidgets('an empty field left is not an error yet', (tester) async {
    await _open(tester, const Size(1440, 900));
    await _tap(tester, 'Verify');
    await _tap(tester, 'Continue');
    await _tap(tester, 'Continue');

    await tester.enterText(_fieldOf('IFSC Code *'), 'hdfc00012');
    await tester.tap(_fieldOf('Bank Account No *'));
    await _settle(tester);

    expect(find.text('IFSC has 11 characters, you entered 9'), findsOneWidget);
    expect(find.text('Enter the bank name'), findsNothing);
  });

  testWidgets('a pasted mobile loses its prefix, never its last digits',
      (tester) async {
    await _open(tester, const Size(1440, 900));
    await _tap(tester, 'Verify');
    await _tap(tester, 'Continue');

    for (final MapEntry(key: pasted, value: kept) in const {
      '+91 98000 00001': '9800000001',
      '0091-9800000002': '9800000002',
      '09800000003': '9800000003',
      // A number may start with 91 itself.
      '9198000000': '9198000000',
      '98000000045': '98000000045',
    }.entries) {
      await tester.enterText(_fieldOf('Mobile No *'), pasted);
      await tester.pump();

      expect(find.text(kept), findsOneWidget, reason: pasted);
    }

    await _tap(tester, 'Continue');
    expect(find.text('Enter 10 digits, you entered 11'), findsOneWidget);
  });

  testWidgets('phone: the field stays in view above the keyboard',
      (tester) async {
    await _open(tester, const Size(360, 640));
    await _tap(tester, 'Verify');
    await _tap(tester, 'Continue');

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.tap(_fieldOf('User Name *'));
    await _settle(tester);

    await tester.ensureVisible(_fieldOf('Address Line 1 *'));
    await tester.tap(_fieldOf('Address Line 1 *'));
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text('Continue')).bottom,
      lessThanOrEqualTo(340),
    );

    final field = tester.getRect(_fieldOf('Address Line 1 *'));
    final page = tester.getRect(find.byType(SingleChildScrollView).last);
    expect(field.top, greaterThanOrEqualTo(page.top));
    expect(field.bottom, lessThanOrEqualTo(page.bottom));
  });
}
