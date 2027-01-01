import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/wallet/wallet_dialog.dart';

/// No bank: answers what the test sets.
class _FakeApi implements WalletApi {
  _FakeApi({this.isFailing = false});

  final bool isFailing;

  int balanceCalls = 0;

  /// Ranges asked for, with what for.
  final ranges = <(String, DateTime, DateTime)>[];

  @override
  Future<({double? balance, String? error})> balance() async {
    balanceCalls++;

    return isFailing
        ? (balance: null, error: 'The bank did not answer.')
        : (balance: 1234567.5, error: null);
  }

  @override
  Future<({String? code, String? error})> activation() async =>
      (code: isFailing ? null : '3', error: null);

  @override
  Future<({List<Map<String, Object?>>? rows, String? error})> statement({
    required String apiReqFor,
    required DateTime from,
    required DateTime to,
  }) async {
    ranges.add((apiReqFor, from, to));

    if (isFailing) return (rows: null, error: 'Statement not available');

    return (
      rows: apiReqFor == 'getTopUpDetails'
          ? [
              {
                'topup-date-time': '30/12/2026 10:15',
                'amount': '5000',
                'utr-no': 'UTR777',
              },
            ]
          : [
              {
                'txnDateTime': '31/12/2026 11:20',
                'txnType': 'Payment',
                'deposit': '0',
                'withdrawals': '2500',
                'pidBalance': '1234567.5',
                'merchantTxnId': 'TXN001',
                'utrNumber': 'UTR001',
                'remarks': 'Invoice 4711',
              },
              {
                'txnDateTime': '30/12/2026 10:15',
                'txnType': 'Top Up',
                'deposit': '5000',
                'withdrawals': '0',
                'pidBalance': '1237067.5',
                'merchantTxnId': 'TXN002',
                'utrNumber': 'UTR002',
                'remarks': '',
              },
            ],
      error: null,
    );
  }
}

// The thread loader repeats: no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_FakeApi> _open(
  WidgetTester tester,
  Size size, {
  bool isFailing = false,
  AppThemeVariant variant = ThemeVariants.defaultVariant,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  ThemeVariants.current = variant;
  addTearDown(() => ThemeVariants.current = ThemeVariants.defaultVariant);

  final api = _FakeApi(isFailing: isFailing);

  await tester.pumpWidget(
    GetMaterialApp(
      theme: ThemeVariants.themeData(variant),
      home: const Scaffold(),
    ),
  );
  unawaited(Get.dialog<void>(WalletDialog(api: api)));
  await _settle(tester);

  return api;
}

void main() {
  for (final MapEntry(key: name, value: size) in const {
    'phone': Size(360, 700),
    'laptop': Size(1366, 620),
    'desktop': Size(1920, 1000),
  }.entries) {
    testWidgets('$name: balance, statement and top ups, no overflow',
        (tester) async {
      final api = await _open(tester, size);

      expect(find.text('₹ 12,34,567.50'), findsWidgets);
      expect(find.text('PID status: Active'), findsOneWidget);
      expect(find.textContaining('TXN001'), findsOneWidget);
      expect(find.textContaining('Invoice 4711'), findsOneWidget);
      expect(find.textContaining('₹ 2,500.00'), findsOneWidget);

      await tester.tap(find.text('Top Up details'));
      await _settle(tester);
      expect(find.textContaining('UTR777'), findsOneWidget);

      await tester.tap(find.byTooltip('Refresh balance and status'));
      await _settle(tester);
      expect(api.balanceCalls, 2);
    });

    testWidgets('$name: failures are told', (tester) async {
      await _open(tester, size, isFailing: true);

      expect(find.text('Unable to fetch wallet balance'), findsOneWidget);
      expect(find.text('The bank did not answer.'), findsOneWidget);
      expect(find.text('Statement not available'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  }

  testWidgets('the backdrop is the active theme\'s', (tester) async {
    final variant = ThemeVariants.byId('royal_purple');

    await _open(tester, const Size(1366, 700), variant: variant);

    expect(
      tester.widget<ThemeBackdrop>(find.byType(ThemeBackdrop)).variant,
      variant,
    );
  });

  final today = DateUtils.dateOnly(DateTime.now());

  Finder dateButton() => find.widgetWithIcon(OutlinedButton, Icons.date_range);

  Future<void> openCalendar(WidgetTester tester) async {
    await tester.tap(dateButton());
    await _settle(tester);
  }

  for (final MapEntry(key: name, value: size) in const {
    'phone': Size(360, 640),
    'laptop': Size(1366, 600),
    'desktop': Size(1920, 1000),
  }.entries) {
    testWidgets('$name: the calendar is a small panel, all in view',
        (tester) async {
      await _open(tester, size);
      await openCalendar(tester);

      final panel = tester.getRect(
        find
            .ancestor(of: find.text('Apply'), matching: find.byType(Material))
            .first,
      );

      expect(panel.width, lessThan(500));
      // The test font is twice as wide: more rows of quick ranges.
      expect(panel.height, lessThan(600));
      expect((Offset.zero & size).contains(panel.topLeft), isTrue);
      expect((Offset.zero & size).contains(panel.bottomRight), isTrue);
    });

    testWidgets('$name: a quick range applies at one click', (tester) async {
      final api = await _open(tester, size);
      await openCalendar(tester);
      await tester.tap(find.text('Last 7 Days'));
      await _settle(tester);

      expect(find.text('Apply'), findsNothing);
      expect(
        api.ranges.last,
        (
          'getPIDStatement',
          DateTime(today.year, today.month, today.day - 6),
          today
        ),
      );
    });
  }

  testWidgets('first and last day picked in an earlier month, Top Up tab',
      (tester) async {
    final api = await _open(tester, const Size(1366, 700));
    await tester.tap(find.text('Top Up details'));
    await _settle(tester);
    await openCalendar(tester);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pump();

    // The later day first: picking an earlier one starts over from it.
    await tester.tap(find.text('20'));
    await tester.pump();
    expect(find.text('Pick the last day'), findsOneWidget);
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('14'));
    await tester.pump();
    expect(find.text('10 days'), findsOneWidget);

    await tester.tap(find.text('Apply'));
    await _settle(tester);

    expect(
      api.ranges.last,
      (
        'getTopUpDetails',
        DateTime(today.year, today.month - 1, 5),
        DateTime(today.year, today.month - 1, 14)
      ),
    );

    // The statement keeps its own dates.
    expect(
        api.ranges.where((range) => range.$1 == 'getPIDStatement').length, 1);
  });

  testWidgets('another year is two clicks away; no day after today',
      (tester) async {
    await _open(tester, const Size(1366, 700));
    await openCalendar(tester);

    final month = DateFormat('MMMM yyyy');

    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.chevron_right).last,
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    // A month back, and forward again to this one.
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pump();
    expect(
      find.text(month.format(DateTime(today.year, today.month - 1))),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Next month'));
    await tester.pump();

    await tester.tap(find.text(month.format(today)));
    await tester.pump();
    await tester.tap(find.byTooltip('Previous year'));
    await tester.pump();
    await tester.tap(find.text('Mar'));
    await tester.pump();

    expect(find.text('March ${today.year - 1}'), findsOneWidget);
  });

  testWidgets('Esc and a click outside change nothing and keep the wallet',
      (tester) async {
    final api = await _open(tester, const Size(1366, 700));
    final asked = api.ranges.length;

    await openCalendar(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.text('Apply'), findsNothing);

    await openCalendar(tester);
    await tester.tapAt(const Offset(1300, 20));
    await _settle(tester);
    expect(find.text('Apply'), findsNothing);

    expect(find.byType(WalletDialog), findsOneWidget);
    expect(api.ranges.length, asked);
  });
}
