import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/payment_notification.dart';
import 'package:today_schedule/screens/ledger_screen.dart';
import 'package:today_schedule/stores/ledger_store.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/screens/settings_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';

import 'helpers/ledger_repository_fake.dart';

void main() {
  testWidgets(
    'forwarded inbox alerts can be reviewed, cancelled and dismissed without creating a transaction',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeLedgerRepository();
      repository.inbox.add(
        PaymentNotification(
          id: 'inbox-ui',
          body: '8,750원\n동네식당',
          sourceApp: '테스트은행',
          receivedAt: DateTime(2026, 10, 31),
        ),
      );
      final store = LedgerStore(repository);
      addTearDown(store.dispose);
      await store.refresh();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LedgerScreen(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      // Pending payments show as a banner instead of a toolbar button.
      expect(
        find.byKey(const ValueKey('ledger-payment-automation')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('ledger-inbox')));
      await tester.pumpAndSettle();
      expect(find.text('확인이 필요한 알림 1개'), findsOneWidget);
      await tester.tap(find.text('분석하고 확인'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('ledger-amount')))
            .controller!
            .text,
        '8,750',
      );
      expect(repository.rows, isEmpty);
      await tester.tap(find.byTooltip('내역 닫기'));
      await tester.pumpAndSettle();
      expect(store.inbox, hasLength(1));
      await tester.tap(find.byTooltip('이 알림 무시'));
      await tester.pumpAndSettle();
      expect(store.inbox, isEmpty);
      expect(repository.rows, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification parsing prefills an editable draft and only saves after explicit confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeLedgerRepository();
      SharedPreferences.setMockInitialValues({});
      final store = LedgerStore(repository);
      addTearDown(store.dispose);
      await store.refresh();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LedgerScreen(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ledger-automation-tip')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('payment-manual-expand')),
      );
      await tester.tap(find.byKey(const ValueKey('payment-manual-expand')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('payment-notification-text')),
        '[Web발신]\n테스트카드1234승인\n8,750원 일시불\n10/31 12:34\n동네식당\n누적 50,000원',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('payment-notification-parse')),
      );
      await tester.tap(
        find.byKey(const ValueKey('payment-notification-parse')),
      );
      await tester.pumpAndSettle();
      expect(repository.rows, isEmpty);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('ledger-amount')))
            .controller!
            .text,
        '8,750',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('ledger-title')))
            .controller!
            .text,
        '동네식당',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ledger-amount')),
        '9000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ledger-title')),
        '저녁 식사',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(repository.rows.single.amount, 9000);
      expect(repository.rows.single.title, '저녁 식사');
      expect(repository.rows.single.source, 'notification');
      expect(repository.rows.single.note, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'manual entry validates, persists edits, and deletes only after confirmation on a small screen',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeLedgerRepository();
      final store = LedgerStore(repository);
      addTearDown(store.dispose);
      await store.refresh();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('ko')],
          home: Scaffold(body: LedgerScreen(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ledger-add')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(find.text('0원보다 큰 금액을 입력해 주세요'), findsOneWidget);
      expect(find.text('내역을 입력해 주세요'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-amount')));
      await tester.enterText(
        find.byKey(const ValueKey('ledger-amount')),
        '12500',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ledger-title')),
        '점심 식사',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-note')));
      await tester.enterText(
        find.byKey(const ValueKey('ledger-note')),
        '동료와 함께',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(repository.rows.single.amount, 12500);
      expect(repository.rows.single.note, '동료와 함께');
      expect(find.text('−12,500원'), findsWidgets);
      await tester.ensureVisible(find.text('점심 식사'));
      await tester.tap(find.text('점심 식사'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ledger-amount')),
        '15000',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(repository.rows, hasLength(1));
      expect(repository.rows.single.amount, 15000);
      await tester.ensureVisible(find.text('점심 식사'));
      await tester.tap(find.text('점심 식사'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-delete')));
      await tester.tap(find.byKey(const ValueKey('ledger-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(repository.rows, hasLength(1));
      await tester.tap(find.byKey(const ValueKey('ledger-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('삭제'));
      await tester.pumpAndSettle();
      expect(repository.rows, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'month switching and income filter show the right ledger entries at larger text size',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      final repository = FakeLedgerRepository([
        LedgerEntry(
          id: 'income',
          kind: LedgerKind.income,
          amount: 3500000,
          title: '급여',
          date: now,
          category: '급여',
          paymentMethod: '계좌이체',
        ),
        LedgerEntry(
          id: 'expense',
          kind: LedgerKind.expense,
          amount: 100000,
          title: '긴 내역이 표시될 때에도 금액과 글자가 겹치지 않는지 확인',
          date: now,
          category: '기타',
        ),
        LedgerEntry(
          id: 'next',
          kind: LedgerKind.expense,
          amount: 5000,
          title: '다음 달 내역',
          date: DateTime(now.year, now.month + 1),
          category: '기타',
        ),
      ]);
      final store = LedgerStore(repository);
      addTearDown(store.dispose);
      await store.refresh();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!,
          ),
          home: Scaffold(body: LedgerScreen(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('수입 +3,500,000   지출 −100,000'), findsOneWidget);
      final cell = find.byKey(ValueKey('ledger-day-${now.day}'));
      expect(
        find.descendant(of: cell, matching: find.text('+350만')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cell, matching: find.text('−10만')),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.text('+3,500,000원')).right,
        closeTo(tester.getRect(find.text('−100,000원')).right, 0.1),
      );
      await tester.tap(find.text('수입').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ledger-row-income')), findsOneWidget);
      expect(find.byKey(const ValueKey('ledger-row-expense')), findsNothing);
      await tester.tap(find.byTooltip('가계부 다음 달'));
      await tester.pumpAndSettle();
      expect(find.text('이 분류의 내역 없음'), findsOneWidget);
      await tester.tap(find.text('전체'));
      await tester.pumpAndSettle();
      expect(find.text('다음 달 내역'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar day narrows the list, tip opens setup once, and settings lists automation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final month = DateTime(DateTime.now().year, DateTime.now().month);
      final store = LedgerStore(
        FakeLedgerRepository([
          LedgerEntry(
            id: 'a',
            kind: LedgerKind.expense,
            amount: 4800,
            title: '커피',
            date: DateTime(month.year, month.month, 3, 9),
            category: '카페',
          ),
          LedgerEntry(
            id: 'b',
            kind: LedgerKind.expense,
            amount: 12000,
            title: '점심',
            date: DateTime(month.year, month.month, 5, 12),
            category: '식비',
          ),
        ]),
      );
      addTearDown(store.dispose);
      await store.refresh();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LedgerScreen(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('일정별 지출'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('ledger-day-3')));
      await tester.pumpAndSettle();
      expect(find.text('커피'), findsOneWidget);
      expect(find.text('점심'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('ledger-day-clear')));
      await tester.pumpAndSettle();
      expect(find.text('점심'), findsOneWidget);

      expect(
        find.byKey(const ValueKey('ledger-automation-tip')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('ledger-automation-tip')));
      await tester.pumpAndSettle();
      expect(find.text('결제 자동 기록'), findsOneWidget);
      await tester.tap(find.byTooltip('알림 가져오기 닫기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ledger-automation-tip')), findsNothing);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'aios.ledger.automation_tip_seen.v1',
        ),
        isTrue,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(store: ScheduleStore(), ledger: store),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('결제 자동 기록'));
      await tester.pumpAndSettle();
      expect(find.text('사용내역 캡처로 한꺼번에 넣기'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
