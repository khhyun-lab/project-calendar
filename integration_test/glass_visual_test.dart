import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/day_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/app_glass.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/services/native_glass_tabs.dart';
import 'package:today_schedule/services/widget_service.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/payment_notification.dart';
import 'package:sqflite/sqflite.dart';
import 'package:today_schedule/repositories/ledger_repository.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/screens/ledger_screen.dart';
import 'package:today_schedule/widgets/ledger_entry_sheet.dart';
import 'package:today_schedule/auth/secure_auth_storage.dart';
import 'package:today_schedule/repositories/schedule_repository.dart';
import 'package:today_schedule/widgets/home_widget_views.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'schedule SQLite survives reopening and failed replacement rolls back',
    (tester) async {
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}/schedule-qc-${DateTime.now().microsecondsSinceEpoch}.sqlite';
      var repository = ScheduleDatabase(path: path);
      final store = ScheduleStore(repository: repository);
      try {
        await store.load();
        store.saveSchedule(
          Schedule(
            id: 'night',
            title: '야간 근무',
            displayText: '근무',
            startTime: DateTime(2026, 12, 31, 22),
            endTime: DateTime(2027, 1, 1, 7),
            customColorValue: 0xFF247C83,
            isShift: true,
            shiftTypeId: 'night',
          ),
        );
        await store.saved;
        expect(store.persistenceError, isNull);
        await repository.close();
        repository = ScheduleDatabase(path: path);
        final restored = (await repository.readAll()).single;
        expect(restored.displayText, '근무');
        expect(restored.customColorValue, 0xFF247C83);
        expect(restored.shiftTypeId, 'night');
        expect(restored.endTime, DateTime(2027, 1, 1, 7));
        final db = await repository.database;
        await db.execute(
          "CREATE TRIGGER reject_schedule BEFORE INSERT ON schedules BEGIN SELECT RAISE(ABORT, 'qc_failure'); END",
        );
        await expectLater(
          repository.replaceAll([restored]),
          throwsA(isA<DatabaseException>()),
        );
        expect((await repository.readAll()).single.title, '야간 근무');
        await db.execute('DROP TRIGGER reject_schedule');
        await repository.replaceAll([]);
        expect(await repository.readAll(), isEmpty);
      } finally {
        store.dispose();
        await repository.close();
        await deleteDatabase(path);
      }
    },
  );

  testWidgets('portrait day agenda is legible and uses the iOS 27 family', (
    tester,
  ) async {
    expect(
      await NativeGlassTabs.channel.invokeMethod<bool>(
        'supportsPortraitWidget',
      ),
      isTrue,
    );
    final day = DateTime.now();
    final samples = <Schedule>[
      for (final event in [
        ('진료', 9, 12, 0xFF247C83),
        ('오후 근무', 14, 18, 0xFF5383CF),
        ('저녁 약속', 19, 21, 0xFFE6A264),
        ('독서', 22, 23, 0xFF9D80BD),
      ])
        Schedule(
          id: event.$1,
          title: event.$1,
          displayText: event.$1,
          startTime: DateTime(day.year, day.month, day.day, event.$2),
          endTime: DateTime(day.year, day.month, day.day, event.$3),
          customColorValue: event.$4,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppBackdrop(
            child: Center(
              child: CombinedWidgetView(
                targetMonth: day,
                targetDay: day,
                schedules: samples,
                displayTime: const TimeOfDay(hour: 10, minute: 30),
                width: 360,
                height: 570,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('진행 중'), findsOneWidget);
    expect(find.text('남은 일정'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await binding.takeScreenshot('portrait-day-agenda');
  });

  testWidgets('auth session and PKCE persist in private iOS Keychain', (
    tester,
  ) async {
    final namespace =
        'aios.auth.integration.${DateTime.now().microsecondsSinceEpoch}';
    final storage = SecureAuthStorage(namespace);
    try {
      await storage.persistSession('integration-session-placeholder');
      await storage.setItem(
        key: 'verifier',
        value: 'integration-pkce-placeholder',
      );
      await storage.rememberAppleToken(
        'test-user',
        'integration-apple-placeholder',
      );
      final reopened = SecureAuthStorage(namespace);
      expect(await reopened.hasAccessToken(), isTrue);
      expect(await reopened.accessToken(), 'integration-session-placeholder');
      expect(
        await reopened.getItem(key: 'verifier'),
        'integration-pkce-placeholder',
      );
      expect(
        await reopened.appleToken('test-user'),
        'integration-apple-placeholder',
      );
    } finally {
      await storage.removePersistedSession();
      await storage.removeItem(key: 'verifier');
      await storage.clearAppleToken('test-user');
    }
    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.getItem(key: 'verifier'), isNull);
    expect(await storage.appleToken('test-user'), isNull);
  });

  testWidgets('native glass remains behind dialogs and follows navigation', (
    tester,
  ) async {
    await WidgetService.initialize();
    await tester.pumpWidget(const TodayScheduleApp());
    await tester.pumpAndSettle();
    expect(
      await NativeGlassTabs.channel.invokeMethod<bool>('isAvailable'),
      isTrue,
    );
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('native-glass-tabs')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await binding.takeScreenshot('calendar-native-glass');
    final month = DateTime(DateTime.now().year, DateTime.now().month + 1, 1);
    await tester.drag(
      find.byType(TableCalendar<Schedule>),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('${month.year}년 ${month.month}월'), findsOneWidget);
    expect(await HomeWidget.getWidgetData<int>('widget_layout_version'), 4);
    final widgets = await HomeWidget.getInstalledWidgets();
    // ignore: avoid_print
    print('HOME_WIDGET_CONFIGURATIONS=$widgets');

    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();
    await binding.takeScreenshot('schedule-editor');
    await tester.enterText(
      find.byKey(const ValueKey('schedule-title')),
      '오전 진료',
    );
    await tester.enterText(
      find.byKey(const ValueKey('schedule-display')),
      '진료',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await binding.takeScreenshot('schedule-editor-filled');
    await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
    await tester.tap(find.byKey(const ValueKey('custom-color')));
    await tester.pumpAndSettle();
    await binding.takeScreenshot('schedule-color-palette');
    await tester.enterText(find.byKey(const ValueKey('palette-hex')), '247C83');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 색상 사용'));
    await tester.pumpAndSettle();
    await binding.takeScreenshot('schedule-editor-custom-color');
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(CupertinoIcons.gear_alt));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await binding.takeScreenshot('settings-no-native-overlay');
    await tester.ensureVisible(find.byKey(const ValueKey('sso-kakao')));
    await tester.pumpAndSettle();
    await binding.takeScreenshot('settings-sso');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('native-glass-tabs')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('day schedule text is clear on a stable reading surface', (
    tester,
  ) async {
    final now = DateTime.now();
    final store = ScheduleStore(
      initialSchedules: [
        Schedule(
          id: 'visual-1',
          customColorValue: 0xFF247C83,
          title: '오전 진료',
          displayText: '진료',
          startTime: DateTime(now.year, now.month, now.day, 9),
          endTime: DateTime(now.year, now.month, now.day, 12),
          colorIndex: 0,
        ),
        Schedule(
          id: 'visual-2',
          title: '오후 근무 및 다음 주 일정 조율',
          displayText: '근무',
          startTime: DateTime(now.year, now.month, now.day, 13),
          endTime: DateTime(now.year, now.month, now.day, 17),
          colorIndex: 1,
        ),
        Schedule(
          id: 'overnight-before',
          title: '야간 근무',
          startTime: DateTime(now.year, now.month, now.day - 1, 22),
          endTime: DateTime(now.year, now.month, now.day, 6),
          colorIndex: 3,
        ),
        Schedule(
          id: 'overnight-after',
          title: '저녁 일정',
          startTime: DateTime(now.year, now.month, now.day, 21),
          endTime: DateTime(now.year, now.month, now.day + 1, 7),
          colorIndex: 4,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'CupertinoSystemText',
          scaffoldBackgroundColor: Colors.transparent,
          colorSchemeSeed: const Color(0xFF007AFF),
        ),
        home: AppBackdrop(
          child: Scaffold(
            appBar: AppBar(title: const Text('하루 일정')),
            body: DayScreen(store: store),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('day-pie-today');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-agenda-overnight-before')),
        matching: find.text(
          '${now.month}.${DateTime(now.year, now.month, now.day - 1).day} 22:00–${now.month}.${now.day} 06:00',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('다음 날짜'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text(
        '${now.month}.${now.day} 21:00–${DateTime(now.year, now.month, now.day + 1).month}.${DateTime(now.year, now.month, now.day + 1).day} 07:00',
      ),
      findsOneWidget,
    );
    await binding.takeScreenshot('day-pie-next-day');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'ledger writes real SQLite data, survives reopening and presents clean sheets',
    (tester) async {
      final temp = await getTemporaryDirectory();
      final directory = await Directory(
        '${temp.path}/ledger-test-${DateTime.now().microsecondsSinceEpoch}',
      ).create();
      final path = '${directory.path}/ledger.sqlite';
      final repository = LedgerDatabase(pathOverride: path);
      final store = LedgerStore(repository);
      await store.refresh();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'CupertinoSystemText',
            colorSchemeSeed: const Color(0xFF007AFF),
            scaffoldBackgroundColor: Colors.transparent,
          ),
          home: AppBackdrop(
            child: Scaffold(
              appBar: AppBar(title: const Text('AIOS')),
              body: LedgerScreen(store: store),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ledger-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ledger-amount')),
        '12500',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ledger-title')),
        '점심 식사',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ledger-category-expense')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('식비').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-note')));
      await tester.enterText(
        find.byKey(const ValueKey('ledger-note')),
        '동료와 함께',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await binding.takeScreenshot('ledger-entry-editor');
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(store.entries.single.amount, 12500);
      expect(store.entries.single.category, '식비');
      final expenseId = store.entries.single.id;
      final now = DateTime.now();
      await tester.tap(find.byKey(const ValueKey('ledger-add')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(LedgerEntrySheet),
          matching: find.text('수입'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ledger-amount')),
        '3500000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ledger-title')),
        '${now.month}월 급여',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      await store.save(
        LedgerEntry(
          id: 'visual-coffee',
          kind: LedgerKind.expense,
          amount: 4500,
          title: '아침 커피',
          date: DateTime(now.year, now.month, now.day, 8),
          category: '카페',
        ),
      );
      await tester.pumpAndSettle();
      await binding.takeScreenshot('ledger-overview');
      expect(find.text('3,483,000원'), findsOneWidget);
      await tester.tap(find.byTooltip('결제 알림 가져오기'));
      await tester.pumpAndSettle();
      await binding.takeScreenshot('ledger-notification-import');
      await tester.ensureVisible(
        find.byKey(const ValueKey('payment-manual-expand')),
      );
      await tester.tap(find.byKey(const ValueKey('payment-manual-expand')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('payment-notification-text')),
        '[Web발신]\n테스트카드 1234승인\n8,750원 일시불\n10/31 12:34\n동네식당\n누적 120,000원',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('payment-notification-parse')),
      );
      await tester.tap(
        find.byKey(const ValueKey('payment-notification-parse')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('ledger-amount')))
            .controller!
            .text,
        '8750',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('ledger-title')))
            .controller!
            .text,
        '동네식당',
      );
      await binding.takeScreenshot('ledger-notification-review');
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('알림 가져오기 닫기'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await repository.close();
      store.dispose();
      final reopened = LedgerDatabase(pathOverride: path);
      final rows = await reopened.readAll();
      expect(rows, hasLength(4));
      expect(rows.singleWhere((entry) => entry.id == expenseId).note, '동료와 함께');
      await reopened.delete(expenseId);
      expect(
        (await reopened.readAll()).any((entry) => entry.id == expenseId),
        isFalse,
      );
      await reopened.close();
      await directory.delete(recursive: true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification handoff queues locally; review commits once and removes raw text',
    (tester) async {
      final repository = LedgerDatabase();
      final marker =
          '__AIOS_NOTIFICATION_TEST_${DateTime.now().microsecondsSinceEpoch}';
      final initial = await repository.readAll();
      String? inboxId;
      try {
        final args = {
          'text': '[Web발신]\n테스트카드 1234승인\n8,750원 일시불\n10/31 12:34\n동네식당\n김테스트\n누적 120,000원',
          'source': marker,
          'identifier': marker,
        };
        expect(
          await NativeGlassTabs.channel.invokeMethod<bool>(
            'importPaymentNotification',
            args,
          ),
          isTrue,
        );
        expect(
          await NativeGlassTabs.channel.invokeMethod<bool>(
            'importPaymentNotification',
            args,
          ),
          isTrue,
        );
        final incoming = (await repository.readInbox())
            .where((item) => item.sourceApp == marker)
            .toList();
        expect(incoming, hasLength(1));
        inboxId = incoming.single.id;
        expect((await repository.readAll()).length, initial.length);
        await repository.close();
        final persisted = (await repository.readInbox()).singleWhere(
          (item) => item.id == inboxId,
        );
        final parsed = PaymentNotificationParser.parse(
          persisted.body,
          receivedAt: persisted.receivedAt,
        );
        expect(parsed.amount, 8750);
        expect(parsed.title, isEmpty);
        final entry = LedgerEntry(
          id: 'notification:$inboxId',
          kind: LedgerKind.expense,
          amount: parsed.amount!,
          title: '동네식당',
          date: parsed.date,
          category: '기타',
          source: 'notification',
        );
        await repository.saveReviewedNotification(entry, inboxId);
        expect(
          (await repository.readAll())
              .singleWhere((row) => row.id == entry.id)
              .source,
          'notification',
        );
        expect(
          (await repository.readInbox()).any((item) => item.id == inboxId),
          isFalse,
        );
        await expectLater(
          repository.saveReviewedNotification(entry, inboxId),
          throwsA(isA<StateError>()),
        );
        await expectLater(
          NativeGlassTabs.channel.invokeMethod('importPaymentNotification', {
            'text': ' ',
            'source': marker,
          }),
          throwsA(isA<PlatformException>()),
        );
        final support = await getApplicationSupportDirectory();
        final raw = await openDatabase(
          '${support.path}/AIOS/ledger.sqlite',
          singleInstance: false,
        );
        try {
          final saved = (await raw.query(
            'payment_inbox',
            where: 'id = ?',
            whereArgs: [inboxId],
          )).single;
          expect(saved['body'], '');
          expect(saved['status'], 'saved');
        } finally {
          await raw.close();
        }
      } finally {
        if (inboxId != null) {
          await repository.delete('notification:$inboxId');
          final support = await getApplicationSupportDirectory();
          final raw = await openDatabase(
            '${support.path}/AIOS/ledger.sqlite',
            singleInstance: false,
          );
          await raw.delete(
            'payment_inbox',
            where: 'id = ?',
            whereArgs: [inboxId],
          );
          await raw.close();
        }
        await repository.close();
      }
    },
  );
  testWidgets(
    'native automatic parser handles purchase formats and routes unsafe texts to review',
    (tester) async {
      final received = DateTime(2026, 10, 31, 18);
      Future<Map<Object?, Object?>?> parse(String text) =>
          NativeGlassTabs.channel.invokeMapMethod('parseAutomaticPayment', {
            'text': text,
            'receivedMs': received.millisecondsSinceEpoch.toDouble(),
          });
      for (final header in [
        'KB국민카드 1234승인',
        '삼성카드 1234 승인',
        '현대카드 체크 승인',
        '이름없는카드 9876승인',
      ]) {
        final parsed = await parse(
          '[Web발신]\n$header\n홍*동님\n12,500원 일시불\n10/31 17:34\n오늘식당\n누적 400,000원\n잔액 300,000원',
        );
        expect(parsed?['amount'], 12500);
        expect(parsed?['title'], '오늘식당');
      }
      final inline = await parse(
        '[신한카드] 홍*동님 10/31 17:34 1234승인 12,500원 일시불 오늘식당 누적 400,000원',
      );
      expect(inline?['title'], '오늘식당');
      expect(inline?['amount'], 12500);
      final bank = await parse('은행 결제완료\n출금 12,500원\n가맹점: 오늘식당\n잔액 100,000원');
      expect(bank?['paymentMethod'], '계좌이체');
      for (final text in [
        '승인취소 12,500원\n오늘식당',
        '환불 12,500원\n오늘식당',
        '승인거절 12,500원\n오늘식당',
        '카드대금 출금 100,000원',
        '결제예정 100,000원\n오늘식당',
        '청구 12,500원\n오늘식당',
        '해외승인 13,000원\n오늘식당',
        'USD 10 승인 / 13,000원\n오늘식당',
        '승인 10,000원 / 20,000원\n오늘식당',
        '0원 승인\n오늘식당',
        '- 12500원 승인\n오늘식당',
        '1000000000000원 승인\n오늘식당',
        '승인 12,500원\n김테스트\n오늘식당',
        '출금 12,500원\n내 계좌',
        '승인 12,500원\n02/31 12:00\n오늘식당',
        '최대 12,500원 캐시백 승인 혜택\n오늘식당',
        '입금 12,500원\n급여',
      ]) {
        expect(await parse(text), isNull, reason: text);
      }
      final newYear = await NativeGlassTabs.channel.invokeMapMethod(
        'parseAutomaticPayment',
        {
          'text': '카드승인\n1,000원 일시불\n12/31 23:59\n편의점',
          'receivedMs': DateTime(
            2027,
            1,
            1,
            0,
            1,
          ).millisecondsSinceEpoch.toDouble(),
        },
      );
      expect(
        newYear?['dateMs'],
        DateTime(2026, 12, 31, 23, 59).millisecondsSinceEpoch,
      );
      expect(
        await NativeGlassTabs.channel.invokeMethod<bool>('hasPaymentShortcut'),
        isTrue,
      );
    },
  );

  testWidgets(
    'automatic handoff saves immediately, deduplicates, and rolls back both records on failure',
    (tester) async {
      final repository = LedgerDatabase();
      final marker = '__AIOS_AUTO_${DateTime.now().microsecondsSinceEpoch}';
      final now = DateTime.now();
      final initial = await repository.readAll();
      final support = await getApplicationSupportDirectory();
      final raw = await openDatabase(
        '${support.path}/AIOS/ledger.sqlite',
        singleInstance: false,
      );
      final trigger = 'auto_test_${now.microsecondsSinceEpoch}';
      final args = {
        'text':
            '테스트카드 1234승인\n9,250원 일시불\n${now.month}/${now.day} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}\n자동기록상점',
        'source': marker,
        'identifier': marker,
      };
      try {
        expect(
          await NativeGlassTabs.channel.invokeMethod(
            'importPaymentNotification',
            args,
          ),
          isTrue,
        );
        expect(
          await NativeGlassTabs.channel.invokeMethod(
            'importPaymentNotification',
            args,
          ),
          isTrue,
        );
        final receipts = await raw.query(
          'payment_inbox',
          where: 'source_app = ?',
          whereArgs: [marker],
        );
        expect(receipts, hasLength(1));
        final receipt = receipts.single;
        expect(receipt['status'], 'auto_saved');
        expect(receipt['body'], '');
        final saved = (await repository.readAll()).singleWhere(
          (entry) => entry.id == 'notification:${receipt['id']}',
        );
        expect(saved.amount, 9250);
        expect(saved.title, '자동기록상점');
        expect(saved.source, 'notification_auto');
        expect((await repository.readAll()).length, initial.length + 1);
        await repository.close();
        expect(
          (await repository.readAll()).any((entry) => entry.id == saved.id),
          isTrue,
        );
        final mirror = {
          ...args,
          'identifier': '$marker-mirror',
          'text': (args['text'] as String).replaceFirst(
            '테스트카드 1234승인',
            '다른은행카드 5678승인',
          ),
        };
        await NativeGlassTabs.channel.invokeMethod(
          'importPaymentNotification',
          mirror,
        );
        expect((await repository.readAll()).length, initial.length + 1);
        expect(
          (await repository.readInbox()).any(
            (item) => item.sourceApp == marker,
          ),
          isTrue,
        );
        // An unkeyed identical alert is preserved for review, not silently lost or counted twice.
        final repeated = {...args}..remove('identifier');
        await NativeGlassTabs.channel.invokeMethod(
          'importPaymentNotification',
          repeated,
        );
        expect((await repository.readAll()).length, initial.length + 1);
        expect(
          (await repository.readInbox()).any(
            (item) => item.sourceApp == marker,
          ),
          isTrue,
        );
        await raw.execute(
          "CREATE TRIGGER $trigger BEFORE INSERT ON ledger_entries WHEN NEW.title = '자동저장검증상점' BEGIN SELECT RAISE(ABORT, 'test_write_failure'); END",
        );
        final failed = {
          ...args,
          'identifier': '$marker-failed',
          'text': '테스트카드 1234승인\n9,300원 일시불\n자동저장검증상점',
        };
        await expectLater(
          NativeGlassTabs.channel.invokeMethod(
            'importPaymentNotification',
            failed,
          ),
          throwsA(isA<PlatformException>()),
        );
        expect(
          await raw.query(
            'ledger_entries',
            where: 'title = ?',
            whereArgs: ['자동저장검증상점'],
          ),
          isEmpty,
        );
        expect(
          await raw.query(
            'payment_inbox',
            where: 'source_app = ? AND body LIKE ?',
            whereArgs: [marker, '%자동저장검증상점%'],
          ),
          isEmpty,
        );
      } finally {
        await raw.execute('DROP TRIGGER IF EXISTS $trigger');
        for (final row in await raw.query(
          'payment_inbox',
          where: 'source_app = ?',
          whereArgs: [marker],
        )) {
          await raw.delete(
            'ledger_entries',
            where: 'id = ?',
            whereArgs: ['notification:${row['id']}'],
          );
        }
        await raw.delete(
          'payment_inbox',
          where: 'source_app = ?',
          whereArgs: [marker],
        );
        await raw.close();
        await repository.close();
      }
    },
  );
}
