import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/features/event_repeat/event_repeat.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/schedule_list.dart';

void main() {
  final first = Schedule(
    id: 'x',
    title: '요가',
    startTime: DateTime(2030, 1, 31, 19),
    endTime: DateTime(2030, 1, 31, 20, 30),
    colorIndex: 3,
  );
  List<DateTime> starts(List<Schedule> l) => [for (final s in l) s.startTime];

  test('weekly and every-two-weeks repeats stop at the end date', () {
    final weekly = expandRepeat(
      first,
      RepeatRule(RepeatFrequency.weekly, DateTime(2030, 2, 21)),
      series: '1',
    );
    expect(starts(weekly), [
      DateTime(2030, 1, 31, 19),
      DateTime(2030, 2, 7, 19),
      DateTime(2030, 2, 14, 19),
      DateTime(2030, 2, 21, 19),
    ]);
    expect(weekly.map((s) => s.id).toSet(), hasLength(4));
    expect(weekly.every((s) => seriesOf(s.id) == '1'), isTrue);
    expect(weekly.last.endTime, DateTime(2030, 2, 21, 20, 30));
    expect(weekly.last.colorIndex, 3);
    final biweekly = expandRepeat(
      first,
      RepeatRule(RepeatFrequency.biweekly, DateTime(2030, 2, 21)),
    );
    expect(starts(biweekly), [
      DateTime(2030, 1, 31, 19),
      DateTime(2030, 2, 14, 19),
    ]);
  });

  test('monthly on the 31st skips short months', () {
    final monthly = expandRepeat(
      first,
      RepeatRule(RepeatFrequency.monthly, DateTime(2030, 6, 30)),
    );
    expect(starts(monthly).map((d) => d.month), [1, 3, 5]);
  });

  test('overnight and all-day events keep their shape', () {
    final night = Schedule(
      id: 'n',
      title: '야간 알바',
      startTime: DateTime(2030, 3, 1, 22),
      endTime: DateTime(2030, 3, 2, 6),
    );
    final daily = expandRepeat(
      night,
      RepeatRule(RepeatFrequency.daily, DateTime(2030, 3, 3)),
    );
    expect(daily.last.startTime, DateTime(2030, 3, 3, 22));
    expect(daily.last.endTime, DateTime(2030, 3, 4, 6));
    final birthday = Schedule(
      id: 'b',
      title: '생일',
      startTime: DateTime(2030, 3, 1),
      endTime: DateTime(2030, 3, 2),
    );
    final yearly = expandRepeat(
      birthday,
      RepeatRule(RepeatFrequency.yearly, DateTime(2031, 12, 31)),
    );
    expect(yearly, hasLength(2));
    expect(yearly.last.isAllDay, isTrue);
  });

  test('a far end date is capped', () {
    final daily = expandRepeat(
      first,
      RepeatRule(RepeatFrequency.daily, DateTime(2040)),
    );
    expect(daily.length, lessThanOrEqualTo(RepeatRule.maxCount));
    expect(
      daily.last.startTime.isBefore(
        first.startTime.add(RepeatRule.maxSpan + const Duration(days: 1)),
      ),
      isTrue,
    );
  });

  test('editing "this and following" moves only the later ones', () {
    final all = expandRepeat(
      first,
      RepeatRule(RepeatFrequency.weekly, DateTime(2030, 2, 21)),
      series: '7',
    );
    final third = all[2];
    final edited = Schedule(
      id: third.id,
      title: '필라테스',
      startTime: DateTime(2030, 2, 15, 7),
      endTime: DateTime(2030, 2, 15, 8),
      colorIndex: 1,
    );
    final changed = applyToFollowing(all, third, edited);
    expect(changed.map((s) => s.id), [all[2].id, all[3].id]);
    expect(starts(changed), [
      DateTime(2030, 2, 15, 7),
      DateTime(2030, 2, 22, 7),
    ]);
    expect(changed.every((s) => s.title == '필라테스'), isTrue);
    expect(followingInSeries(all, all[0]), hasLength(4));
    expect(seriesOf('1700000000000000'), isNull);
  });

  Future<ScheduleStore> openEditor(
    WidgetTester tester,
    ScheduleStore store, {
    Schedule? schedule,
  }) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => editSchedule(
                context,
                store,
                day: DateTime(2030, 1, 31),
                schedule: schedule,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('a new weekly event is added on every week', (tester) async {
    final store = await openEditor(tester, ScheduleStore());
    await tester.enterText(find.byKey(const ValueKey('schedule-title')), '요가');
    await tester.tap(find.byKey(const ValueKey('schedule-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('매주'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('schedule-repeat-until')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();
    // Default end: six months later, inclusive.
    expect(store.schedules.length, 26);
    expect(store.schedules.every((s) => s.title == '요가'), isTrue);
    expect(find.text('매주 반복 일정 26개를 추가했어요'), findsOneWidget);
  });

  testWidgets('deleting a repeat asks which ones and can be undone', (
    tester,
  ) async {
    final all = expandRepeat(
      first,
      RepeatRule(RepeatFrequency.weekly, DateTime(2030, 2, 21)),
    );
    final store = ScheduleStore(initialSchedules: all);
    await openEditor(tester, store, schedule: all[1]);
    await tester.tap(find.byKey(const ValueKey('schedule-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이후 일정 모두 삭제'));
    await tester.pumpAndSettle();
    expect(store.schedules.map((s) => s.id), [all[0].id]);
    await tester.tap(find.text('실행 취소'));
    await tester.pumpAndSettle();
    expect(store.schedules, hasLength(4));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await openEditor(tester, store, schedule: all[1]);
    await tester.enterText(find.byKey(const ValueKey('schedule-title')), '수영');
    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 일정만 저장'));
    await tester.pumpAndSettle();
    expect(store.schedules.map((s) => s.title).toList()..sort(), [
      '수영',
      '요가',
      '요가',
      '요가',
    ]);
  });
}
