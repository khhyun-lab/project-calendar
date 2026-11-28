import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/settings_screen.dart';
import 'package:today_schedule/services/reminders.dart';
import 'package:today_schedule/stores/schedule_store.dart';

class RecordingSink implements ReminderSink {
  final List<List<PlannedReminder>> calls = [];
  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async =>
      calls.add(reminders);
}

void main() {
  final now = DateTime(2030, 5, 10, 8, 0);
  DateTime at(int day, int h, [int m = 0]) => DateTime(2030, 5, day, h, m);
  const on = ReminderSettings(enabled: true);

  Schedule event(String id, DateTime start, {int minutes = 60}) => Schedule(
    id: id,
    title: '회의 $id',
    startTime: start,
    endTime: start.add(Duration(minutes: minutes)),
  );

  test('nothing is planned while reminders are off', () {
    expect(
      planReminders([event('a', at(10, 9))], const ReminderSettings(), now),
      isEmpty,
    );
  });

  test('events, night shifts and all-day events get the right times', () {
    final plan = planReminders(
      [
        event('a', at(10, 9)),
        Schedule(
          id: 'n',
          title: '야간',
          isShift: true,
          startTime: at(10, 18),
          endTime: at(11, 9),
        ),
        Schedule(
          id: 'v',
          title: '휴가',
          startTime: DateTime(2030, 5, 12),
          endTime: DateTime(2030, 5, 14),
        ),
      ],
      on,
      now,
    );
    expect(plan.map((r) => r.at), [at(10, 8, 50), at(10, 17), at(12, 9)]);
    expect(plan[0].body, '10분 후 시작 · 09:00–10:00');
    expect(plan[1].title, '야간 근무');
    expect(plan[1].body, '1시간 후 시작 · 18:00–다음 날 09:00');
    expect(plan[2].body, '오늘 종일');
    expect(plan[2].day, DateTime(2030, 5, 12));
  });

  test('days off, past starts and far-future events are skipped', () {
    final off = Schedule(
      id: 'off',
      title: '휴무',
      isShift: true,
      startTime: DateTime(2030, 5, 11),
      endTime: at(11, 23, 59),
    );
    final plan = planReminders(
      [
        off,
        event('past', at(10, 8, 5)), // reminder would be 07:55
        event('far', at(10, 9).add(const Duration(days: 40))),
      ],
      on,
      now,
    );
    expect(plan, isEmpty);
  });

  test('each kind can be turned off and the list is capped', () {
    final many = [
      for (var i = 0; i < 100; i++)
        event('$i', at(10, 9).add(Duration(hours: i))),
    ];
    final capped = planReminders(many, on, now);
    expect(capped, hasLength(60));
    expect(capped.first.at, at(10, 8, 50));
    final noEvents = on.copyWith(eventLead: () => null);
    expect(planReminders(many, noEvents, now), isEmpty);
    final atStart = on.copyWith(eventLead: () => 0);
    expect(planReminders(many, atStart, now).first.body, startsWith('지금 시작'));
  });

  test('settings survive saving and ignore unknown values', () async {
    SharedPreferences.setMockInitialValues({
      'aios.reminders.v1': '{"enabled":true,"eventLead":7,"shiftLead":null}',
    });
    final store = ReminderSettingsStore();
    await store.load();
    expect(store.settings.enabled, isTrue);
    expect(store.settings.eventLead, 10, reason: '7 is not offered');
    expect(store.settings.shiftLead, isNull);
    expect(store.settings.allDay, isTrue);
  });

  test('the scheduler rebuilds only when the plan changes', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ScheduleStore(initialSchedules: [event('a', at(10, 9))]);
    final settings = ReminderSettingsStore(key: 't.reminders');
    final sink = RecordingSink();
    final scheduler = ReminderScheduler(
      store: store,
      settings: settings,
      sink: sink,
      clock: () => now,
      debounce: const Duration(milliseconds: 10),
    );
    addTearDown(scheduler.dispose);

    await scheduler.refresh();
    expect(sink.calls.single, isEmpty);
    await settings.save(on);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await scheduler.refresh();
    expect(sink.calls, hasLength(2));
    expect(sink.calls.last.single.title, '회의 a');

    await scheduler.refresh();
    expect(sink.calls, hasLength(2), reason: 'same plan, no reschedule');

    store.deleteSchedule('a');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await scheduler.refresh();
    expect(sink.calls.last, isEmpty);
  });

  testWidgets('settings show lead times once reminders are on', (tester) async {
    SharedPreferences.setMockInitialValues({
      'aios.reminders.v1': '{"enabled":true,"eventLead":10,"shiftLead":60}',
    });
    await ReminderSettingsStore.instance.load();
    addTearDown(
      () => ReminderSettingsStore.instance.settings = const ReminderSettings(),
    );
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(store: ScheduleStore())),
    );
    await tester.pump();
    expect(find.text('10분 전'), findsOneWidget);
    expect(find.text('1시간 전'), findsOneWidget);

    await tester.tap(find.text('근무'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2시간 전'));
    await tester.pumpAndSettle();
    expect(ReminderSettingsStore.instance.settings.shiftLead, 120);
    expect(find.text('2시간 전'), findsOneWidget);

    // Turning off keeps the chosen times for next time.
    await tester.tap(find.byKey(const ValueKey('reminders-enabled')));
    await tester.pumpAndSettle();
    expect(ReminderSettingsStore.instance.settings.enabled, isFalse);
    expect(ReminderSettingsStore.instance.settings.shiftLead, 120);
    expect(find.text('근무'), findsNothing);
    expect(find.byType(CupertinoSwitch), findsOneWidget);
  });
}
