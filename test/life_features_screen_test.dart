import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/features/life_plan/life_plan_sheet.dart';
import 'package:today_schedule/features/life_plan/life_plan.dart';
import 'package:today_schedule/screens/day_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/circular_schedule.dart';
import 'package:today_schedule/features/life_plan/life_plan_store.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/widgets/ledger_entry_sheet.dart';

import 'helpers/ledger_repository_fake.dart';

void main() {
  testWidgets(
    'day keeps life planning beside date and opens free time from settings without occupying agenda space',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final old = LifePlanStore.instance.settings;
      LifePlanStore.instance.settings = const LifePlanSettings(enabled: true);
      addTearDown(() => LifePlanStore.instance.settings = old);
      final now = DateTime.now();
      final store = ScheduleStore(
        initialSchedules: [
          Schedule(
            id: 'visit',
            title: '진료',
            startTime: DateTime(now.year, now.month, now.day, 10),
            endTime: DateTime(now.year, now.month, now.day, 11),
          ),
        ],
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(MaterialApp(home: DayScreen(store: store)));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('life-plan-settings'));
      expect(button.hitTestable(), findsOneWidget);
      expect(find.text('근무에 맞춘 생활 계획'), findsNothing);
      final heading = tester.getRect(find.text('일정'));
      final dial = tester.getRect(find.byType(CircularSchedule));
      expect(heading.top - dial.bottom, lessThan(60));
      expect(tester.getRect(button).bottom, lessThan(dial.top));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('근무에 맞춘 생활 계획'), findsOneWidget);
      await tester.ensureVisible(find.byType(ActionChip).first);
      await tester.tap(find.byType(ActionChip).first);
      await tester.pumpAndSettle();
      expect(find.text('새 일정'), findsOneWidget);
      expect(store.schedules, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'life planning fits compact large text and invalid clock input cannot silently save',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final plans = LifePlanStore();
      addTearDown(plans.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => LifePlanSheet.show(
                  context,
                  DateTime(2026, 11, 7),
                  [],
                  plans,
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '99');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('확인하고 적용'));
      await tester.tap(find.text('확인하고 적용'));
      await tester.pumpAndSettle();
      expect(find.text('입력한 시각을 확인해 주세요.'), findsOneWidget);
      expect(plans.settings.enabled, isFalse);
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '08');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('확인하고 적용'));
      await tester.tap(find.text('확인하고 적용'));
      await tester.pumpAndSettle();
      expect(plans.settings.enabled, isTrue);
      expect(plans.settings.availableFrom, 480);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'expense linking requires saving, can be removed and preserves the existing transaction',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 11, 7);
      final ledger = LedgerStore(
        FakeLedgerRepository([
          LedgerEntry(
            id: 'expense',
            kind: LedgerKind.expense,
            amount: 12345,
            title: '점심',
            date: date,
            category: '식비',
            note: '메모',
          ),
        ]),
      );
      addTearDown(ledger.dispose);
      await ledger.refresh();
      final events = [
        Schedule(
          id: 'trip',
          title: '주말 여행',
          startTime: date,
          endTime: date.add(const Duration(hours: 18)),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => LedgerEntrySheet.show(
                  context,
                  store: ledger,
                  day: date,
                  entry: ledger.entries.single,
                  schedules: events,
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      Future<void> openLink() async {
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('ledger-schedule-link')),
        );
        await tester.tap(find.byKey(const ValueKey('ledger-schedule-link')));
        await tester.pumpAndSettle();
      }

      await openLink();
      await tester.tap(find.text('주말 여행'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('내역 닫기'));
      await tester.tap(find.byTooltip('내역 닫기'));
      await tester.pumpAndSettle();
      expect(ledger.entries.single.scheduleId, isNull);
      await openLink();
      await tester.tap(find.text('주말 여행'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(ledger.entries.single.scheduleId, 'trip');
      await openLink();
      await tester.tap(find.text('연결 안 함'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(ledger.entries.single.scheduleId, isNull);
      expect(ledger.entries.single.amount, 12345);
      expect(ledger.entries.single.note, '메모');
      expect(tester.takeException(), isNull);
    },
  );
}
