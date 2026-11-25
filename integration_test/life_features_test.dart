import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:today_schedule/features/shift_photo/shift_photo_screen.dart';
import 'package:today_schedule/features/life_plan/life_plan.dart';
import 'package:today_schedule/features/life_plan/life_plan_store.dart';
import 'package:today_schedule/features/event_spending/event_spending_screen.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/screens/day_screen.dart';
import 'package:today_schedule/screens/ledger_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/repositories/schedule_repository.dart';
import 'package:today_schedule/repositories/ledger_repository.dart';
import 'package:today_schedule/widgets/app_glass.dart';
import 'package:today_schedule/services/widget_service.dart';

Widget app(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: const Locale('ko', 'KR'),
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  supportedLocales: const [Locale('ko', 'KR')],
  builder: (context, child) => AppBackdrop(child: child!),
  home: child,
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Vision reads a roster image, chosen person is reviewed, then SQLite persists only confirmed shifts',
    (tester) async {
      await WidgetService.initialize();
      const channel = MethodChannel('aios/shift_photo');
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}/photo-shifts-${DateTime.now().microsecondsSinceEpoch}.sqlite';
      final repository = ScheduleDatabase(path: path);
      final store = ScheduleStore(repository: repository);
      try {
        await store.load();
        await tester.pumpWidget(
          app(
            Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: FilledButton(
                    child: const Text('검사 시작'),
                    onPressed: () => Navigator.push(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => ShiftPhotoScreen(
                          store: store,
                          month: DateTime(2026, 11),
                          types: ShiftType.initialTypes,
                          readPhoto: () async {
                            final data = await channel
                                .invokeMapMethod<Object?, Object?>(
                                  'recognizeTestRoster',
                                );
                            return data;
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('검사 시작'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('roster-photo-pick')));
        await tester.pumpAndSettle();
        expect(store.schedules, isEmpty);
        expect(find.byKey(const ValueKey('roster-person')), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('roster-person')));
        await tester.tap(find.byKey(const ValueKey('roster-person')));
        await tester.pumpAndSettle();
        expect(find.textContaining('김민지'), findsWidgets);
        await tester.tap(find.textContaining('김민지').last);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('roster-day-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('roster-day-7')), findsOneWidget);
        expect(await repository.readAll(), isEmpty);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('roster-save')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await binding.takeScreenshot('shift-photo-reviewed');
        await tester.tap(find.byKey(const ValueKey('roster-save')));
        await tester.pumpAndSettle();
        expect(find.text('확인한 근무를 저장할까요?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, '저장'));
        await tester.pumpAndSettle();
        expect(store.schedules, hasLength(7));
        expect((await repository.readAll()), hasLength(7));
        final night = store.schedules.singleWhere((s) => s.startTime.day == 3);
        expect(night.title, '야간');
        expect(night.endTime, DateTime(2026, 11, 4, 9));
        expect(
          store.schedules.singleWhere((s) => s.startTime.day == 4).shiftTypeId,
          'off',
        );
      } finally {
        await tester.pumpWidget(const SizedBox());
        store.dispose();
        await repository.close();
        await deleteDatabase(path);
      }
    },
  );
  testWidgets(
    'recovery preferences persist and the day screen explains conflicts and usable windows',
    (tester) async {
      final day = DateTime.now();
      final old = LifePlanStore.instance.settings;
      final key = 'aios.qc.life.${DateTime.now().microsecondsSinceEpoch}';
      final custom = LifePlanStore(storageKey: key);
      final store = ScheduleStore(
        initialSchedules: [
          Schedule(
            id: 'night',
            title: '야간 근무',
            isShift: true,
            shiftTypeId: 'night',
            startTime: DateTime(day.year, day.month, day.day - 1, 22),
            endTime: DateTime(day.year, day.month, day.day, 7),
          ),
          Schedule(
            id: 'visit',
            title: '오전 진료',
            startTime: DateTime(day.year, day.month, day.day, 10),
            endTime: DateTime(day.year, day.month, day.day, 11),
          ),
        ],
      );
      try {
        await custom.save(const LifePlanSettings(enabled: true));
        final reopened = LifePlanStore(storageKey: key);
        await reopened.load();
        expect(reopened.settings.sleepMinutes, 420);
        reopened.dispose();
        LifePlanStore.instance.settings = custom.settings;
        await tester.pumpWidget(app(DayScreen(store: store)));
        await tester.pumpAndSettle();
        await binding.takeScreenshot('life-plan-day');
        await tester.ensureVisible(
          find.byKey(const ValueKey('life-plan-settings')),
        );
        await tester.pumpAndSettle();
        expect(find.text('근무에 맞춘 생활 계획'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('life-plan-settings')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.text('기존 일정과 겹치는 생활 구간 1개가 있어요. 저장 전에 확인해 주세요.'),
        );
        await binding.takeScreenshot('life-plan-free-time');
        expect(find.text('확인하고 적용'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await binding.takeScreenshot('life-plan-settings');
      } finally {
        await tester.pumpWidget(const SizedBox());
        LifePlanStore.instance.settings = old;
        await (await SharedPreferences.getInstance()).remove(key);
        custom.dispose();
        store.dispose();
      }
    },
  );
  testWidgets(
    'legacy ledger migrates without data loss; linking survives reopening and appears in reports',
    (tester) async {
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}/linked-ledger-${DateTime.now().microsecondsSinceEpoch}.sqlite';
      final now = DateTime.now();
      final legacy = await openDatabase(path);
      await legacy.execute(LedgerDatabase.schema);
      final entry = LedgerEntry(
        id: 'coffee',
        kind: LedgerKind.expense,
        amount: 8500,
        title: '여행 중 커피',
        date: now,
        category: '카페',
      );
      await legacy.insert(
        'ledger_entries',
        entry.toMap()
          ..remove('schedule_id')
          ..remove('schedule_title'),
      );
      await legacy.close();
      final repository = LedgerDatabase(pathOverride: path);
      final ledger = LedgerStore(repository);
      await ledger.refresh();
      final schedules = ScheduleStore(
        initialSchedules: [
          Schedule(
            id: 'trip',
            title: '주말 여행',
            startTime: DateTime(now.year, now.month, now.day, 9),
            endTime: DateTime(now.year, now.month, now.day, 20),
          ),
        ],
      );
      try {
        expect(ledger.entries.single.amount, 8500);
        await tester.pumpWidget(
          app(
            Scaffold(
              body: LedgerScreen(store: ledger, schedules: schedules),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('여행 중 커피'));
        await tester.tap(find.text('여행 중 커피'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('ledger-schedule-link')),
        );
        await tester.tap(find.byKey(const ValueKey('ledger-schedule-link')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('주말 여행'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
        await tester.tap(find.byKey(const ValueKey('ledger-save')));
        await tester.pumpAndSettle();
        expect(ledger.entries.single.scheduleId, 'trip');
        final separate = LedgerDatabase(pathOverride: path);
        expect((await separate.readAll()).single.scheduleTitle, '주말 여행');
        // Both instances share sqflite's connection; the owning store closes it below.
        await tester.pumpWidget(
          app(
            EventSpendingScreen(
              ledger: ledger,
              schedules: schedules,
              month: now,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('주말 여행'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await binding.takeScreenshot('event-spending-report');
      } finally {
        await tester.pumpWidget(const SizedBox());
        schedules.dispose();
        await repository.close();
        ledger.dispose();
        await deleteDatabase(path);
      }
    },
  );
}
