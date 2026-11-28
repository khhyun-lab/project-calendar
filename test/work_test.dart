import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/features/work/work_models.dart';
import 'package:today_schedule/features/work/work_screen.dart';
import 'package:today_schedule/features/work/work_store.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/shift_type_store.dart';
import 'package:today_schedule/sync/app_collections.dart';
import 'package:today_schedule/sync/cloud_sync.dart';
import 'package:today_schedule/sync/sync_state_database.dart';

import 'cloud_sync_test.dart' show FakeRemote;
import 'helpers/ledger_repository_fake.dart';

const day = ShiftType(
  id: 'day',
  name: '주간',
  startTime: TimeOfDay(hour: 9, minute: 0),
  endTime: TimeOfDay(hour: 18, minute: 0),
  colorIndex: 0,
);
const night = ShiftType(
  id: 'night',
  name: '야간',
  startTime: TimeOfDay(hour: 18, minute: 0),
  endTime: TimeOfDay(hour: 9, minute: 0),
  colorIndex: 3,
);
const leave = ShiftType(
  id: 'leave',
  name: '연차',
  colorIndex: 5,
  isOff: true,
  leaveDays: 1,
);
const half = ShiftType(
  id: 'half',
  name: '반차',
  colorIndex: 5,
  isOff: true,
  leaveDays: 0.5,
);
const types = [day, night, leave, half];

// June 2030: the 1st is a Saturday.
final month = DateTime(2030, 6);
List<Schedule> sample() => [
  day.scheduleOn(DateTime(2030, 6, 3)), // Mon 9 h, 1 h break → 8 h
  night.scheduleOn(DateTime(2030, 6, 1)), // Sat 15 h, 1 h break, 8 h night
  leave.scheduleOn(DateTime(2030, 6, 10)),
  half.scheduleOn(DateTime(2030, 6, 11)),
  leave.scheduleOn(DateTime(2029, 12, 31)), // previous leave year
  Schedule(
    id: 'meeting',
    title: '회의',
    startTime: DateTime(2030, 6, 4, 9),
    endTime: DateTime(2030, 6, 4, 10),
  ),
];

void main() {
  test('night minutes cover 22:00 to 06:00 across midnight', () {
    expect(nightMinutesOf(night.scheduleOn(DateTime(2030, 6, 1))), 480);
    expect(nightMinutesOf(day.scheduleOn(DateTime(2030, 6, 3))), 0);
    expect(breakFor(9 * 60, null), 60);
    expect(breakFor(5 * 60, null), 30);
    expect(breakFor(3 * 60, null), 0);
    expect(breakFor(9 * 60, 0), 0);
  });

  test('hourly pay with night and weekend premiums, leave excluded', () {
    const p = PaySettings(
      hourlyWage: 10000,
      weekendPremium: true,
      allowances: {'night': 50000},
    );
    final e = estimatePay(month, sample(), types, p);
    expect(e.shifts, 2);
    expect(e.workedMinutes, 8 * 60 + 14 * 60);
    expect(e.nightMinutes, 480);
    expect(e.weekendMinutes, 14 * 60);
    expect(e.hourly, 220000);
    expect(e.night, 40000);
    expect(e.weekend, 70000);
    expect(e.allowances, 50000);
    expect(e.total, 380000);
    final salaried = estimatePay(
      month,
      sample(),
      types,
      const PaySettings(basePay: 3000000, nightPremium: false),
    );
    expect(salaried.total, 3000000);
  });

  test('leave counts within the leave year, half days included', () {
    final u = leaveUsage(
      DateTime(2030, 6, 20),
      sample(),
      types,
      const LeaveSettings(totalDays: 15),
    );
    expect(u.used, 1.5);
    expect(u.remaining, 13.5);
    expect(u.days.map((d) => d.$2), [1, 0.5]);
    final fromMarch = const LeaveSettings(startMonth: 3)
        .periodOf(DateTime(2030, 2, 1));
    expect(fromMarch, (DateTime(2029, 3), DateTime(2030, 3)));
  });

  test('settings and swaps survive JSON and reject junk', () {
    const p = PaySettings(
      hourlyWage: 9860,
      breakMinutes: 30,
      allowances: {'night': 40000},
      payday: 10,
      paidNextMonth: false,
    );
    expect(PaySettings.fromJson(p.toJson()).toJson(), p.toJson());
    expect(PaySettings.fromJson({'payday': 99, 'breakMinutes': 7}).payday, 31);
    expect(ShiftType.fromJson(half.toJson()).leaveDays, 0.5);
    expect(ShiftType.fromJson({...day.toJson(), 'leaveDays': 3}).leaveDays, 0);
    expect(ShiftSwap.fromJson({'id': '', 'date': '2030-06-01'}), isNull);
    final swap = ShiftSwap.fromJson({
      'id': 'a',
      'date': '2030-06-01',
      'before': '주간',
      'after': '야간',
    })!;
    expect(ShiftSwap.fromJson(swap.toJson())!.toJson(), swap.toJson());
  });

  group('screen', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<(ScheduleStore, WorkStore, LedgerStore)> open(
      WidgetTester tester, {
      WorkTab tab = WorkTab.pay,
    }) async {
      tester.view.physicalSize = const Size(375, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = ScheduleStore(initialSchedules: sample());
      final work = WorkStore(prefix: 'test.work');
      final typeStore = ShiftTypeStore(key: 'test.types')..types = types;
      final ledger = LedgerStore(FakeLedgerRepository());
      await tester.pumpWidget(
        MaterialApp(
          home: WorkScreen(
            store: store,
            ledger: ledger,
            work: work,
            types: typeStore,
            initialMonth: month,
            initialTab: tab,
            today: DateTime(2030, 6, 20),
          ),
        ),
      );
      return (store, work, ledger);
    }

    testWidgets('set an hourly wage, see the estimate, add it as income', (
      tester,
    ) async {
      final (_, work, ledger) = await open(tester);
      await tester.tap(find.byKey(const ValueKey('pay-setup')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('pay-wage')), '10000');
      await tester.tap(find.byKey(const ValueKey('pay-save')));
      await tester.pumpAndSettle();
      expect(work.pay.hourlyWage, 10000);
      expect(find.text('260,000원'), findsOneWidget); // 220,000 + 40,000 night
      await tester.tap(find.byKey(const ValueKey('pay-to-ledger')));
      await tester.pumpAndSettle();
      final income = ledger.entries.single;
      expect(income.kind, LedgerKind.income);
      expect(income.amount, 260000);
      expect(income.date, DateTime(2030, 7, 25));
      expect(income.category, '급여');
      expect(tester.takeException(), isNull);
    });

    testWidgets('leave tab shows what is left', (tester) async {
      await open(tester, tab: WorkTab.leave);
      expect(find.text('남은 연차 13.5일'), findsOneWidget);
      expect(find.textContaining('반차'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a swap is noted and changes the shift table', (tester) async {
      final (store, work, _) = await open(tester, tab: WorkTab.swaps);
      await tester.tap(find.byKey(const ValueKey('swap-add')));
      await tester.pumpAndSettle();
      expect(find.text('없음'), findsOneWidget); // nothing on 20 June
      await tester.tap(find.byKey(const ValueKey('swap-after-night')));
      await tester.enterText(find.byKey(const ValueKey('swap-partner')), '김간호');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap-save')));
      await tester.pumpAndSettle();
      expect(work.swaps.single.after, '야간');
      expect(work.swaps.single.partner, '김간호');
      expect(
        store.schedules.where(
          (s) => s.isShift && s.startTime == DateTime(2030, 6, 20, 18),
        ),
        hasLength(1),
      );
      expect(find.textContaining('김간호'), findsOneWidget);
    });
  });

  test('pay, leave and swaps sync, and wait for the server column', () async {
    SharedPreferences.setMockInitialValues({});
    final remote = FakeRemote()..unsupported = {'pay_settings'};
    final work = WorkStore(prefix: 'sync.work');
    await work.savePay(const PaySettings(hourlyWage: 12000));
    await work.saveLeave(const LeaveSettings(totalDays: 20));
    final engine = CloudSyncEngine(
      remote: remote,
      state: MemorySyncState(),
      collections: [PreferencesCollection(work: work)],
    );
    await engine.run('u1');
    final prefs = remote.table('preferences');
    expect(prefs.containsKey('pay_settings'), isFalse);
    expect(prefs['leave_settings']!['value'], containsPair('totalDays', 20.0));

    // After the migration runs, the stored pay goes up too.
    remote.unsupported = {};
    await engine.run('u1');
    expect(prefs['pay_settings']!['value'], containsPair('hourlyWage', 12000));

    // Another device's swaps come down.
    prefs['shift_swaps'] = {
      'id': 'shift_swaps',
      'value': [
        {'id': 's1', 'date': '2030-06-02', 'before': '주간', 'after': '야간'},
      ],
    };
    await engine.run('u1');
    expect(work.swaps.single.after, '야간');
    expect(canonicalJson(work.swapsJson), contains('2030-06-02'));
  });
}
