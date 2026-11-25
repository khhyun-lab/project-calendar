import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/services/calendar_sync_service.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/schedule_editor_sheet.dart';
import 'package:today_schedule/widgets/schedule_list.dart';

void main() {
  group('device calendar import', () {
    test('each occurrence of a recurring event keeps its own id', () {
      Schedule make(DateTime start) => CalendarSyncService.scheduleFromEvent(
        calendarId: 'c',
        eventId: 'weekly',
        title: '스터디',
        start: start,
        end: start.add(const Duration(hours: 1)),
        allDay: false,
      )!;
      final a = make(DateTime(2030, 6, 3, 19));
      final b = make(DateTime(2030, 6, 10, 19));
      expect(a.id, isNot(b.id));
    });

    test('multi-day all-day events keep every day', () {
      // iOS reports the last day at 23:59:59.
      final ios = CalendarSyncService.scheduleFromEvent(
        calendarId: 'c',
        eventId: 'trip',
        title: '여행',
        start: DateTime(2030, 6, 3),
        end: DateTime(2030, 6, 5, 23, 59, 59),
        allDay: true,
      )!;
      expect(ios.startTime, DateTime(2030, 6, 3));
      expect(ios.endTime, DateTime(2030, 6, 6));
      expect(ios.isAllDay, isTrue);

      // Android reports UTC midnight, exclusive.
      final android = CalendarSyncService.scheduleFromEvent(
        calendarId: 'c',
        eventId: 'trip',
        title: '여행',
        start: DateTime.utc(2030, 6, 3),
        end: DateTime.utc(2030, 6, 6),
        allDay: true,
      )!;
      expect(android.startTime, DateTime(2030, 6, 3));
      expect(android.endTime, DateTime(2030, 6, 6));

      final store = ScheduleStore(initialSchedules: [android]);
      addTearDown(store.dispose);
      for (final day in [3, 4, 5]) {
        expect(store.getSchedulesForDay(DateTime(2030, 6, day)), hasLength(1));
      }
      expect(store.getSchedulesForDay(DateTime(2030, 6, 6)), isEmpty);
      expect(scheduleTimeText(android, DateTime(2030, 6, 4)), '종일 · 6/3–6/5');
    });
  });

  test('shift undo restores exactly what the touched days had', () {
    final before = Schedule(
      id: 'shift_2030_6_3',
      title: '주간',
      isShift: true,
      startTime: DateTime(2030, 6, 3, 9),
      endTime: DateTime(2030, 6, 3, 18),
    );
    final store = ScheduleStore(initialSchedules: [before]);
    addTearDown(store.dispose);
    final days = [DateTime(2030, 6, 3), DateTime(2030, 6, 4)];
    final snapshot = store.shiftsStartingOn(days);
    store.replaceShiftsForDays([
      for (final d in days)
        Schedule(
          id: 'shift_${d.day}',
          title: '야간',
          isShift: true,
          startTime: d.add(const Duration(hours: 21)),
          endTime: d.add(const Duration(hours: 31)),
        ),
    ]);
    expect(store.schedules.where((s) => s.title == '야간'), hasLength(2));
    store.restoreShifts(days, snapshot);
    expect(store.schedules.single.id, 'shift_2030_6_3');
  });

  group('schedule editor', () {
    Future<void> open(
      WidgetTester tester,
      ValueChanged<Schedule?> onSave, {
      Schedule? schedule,
      VoidCallback? onDelete,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => onSave(
                  await ScheduleEditorSheet.show(
                    context,
                    day: DateTime(2030, 6, 1),
                    schedule: schedule,
                    onDelete: onDelete,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('date can be changed and the length is kept', (tester) async {
      Schedule? saved;
      await open(tester, (v) => saved = v);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-title')),
        '진료',
      );
      await tester.tap(find.byKey(const ValueKey('schedule-start-date')));
      await tester.pumpAndSettle();
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2030, 6, 12));
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.startTime, DateTime(2030, 6, 12, 9));
      expect(saved!.endTime, DateTime(2030, 6, 12, 10));
    });

    testWidgets('equal start and end times block saving', (tester) async {
      Schedule? saved;
      await open(tester, (v) => saved = v);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-title')),
        '회의',
      );
      await tester.tap(find.byKey(const ValueKey('schedule-end')));
      await tester.pumpAndSettle();
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2026, 1, 1, 9));
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();
      expect(find.text('시작과 종료 시간이 같아요.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.byKey(const ValueKey('schedule-title')), findsOneWidget);
    });

    testWidgets('all-day saves a midnight-to-midnight span', (tester) async {
      Schedule? saved;
      await open(tester, (v) => saved = v);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-title')),
        '휴가',
      );
      await tester.tap(find.byKey(const ValueKey('schedule-all-day')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('schedule-start')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.startTime, DateTime(2030, 6, 1));
      expect(saved!.endTime, DateTime(2030, 6, 2));
      expect(saved!.isAllDay, isTrue);
    });

    testWidgets('delete asks first, then calls back', (tester) async {
      var deleted = false;
      await open(
        tester,
        (_) {},
        schedule: Schedule(
          id: 'x',
          title: '회의',
          startTime: DateTime(2030, 6, 1, 9),
          endTime: DateTime(2030, 6, 1, 10),
        ),
        onDelete: () => deleted = true,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-delete')));
      await tester.tap(find.byKey(const ValueKey('schedule-delete')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.text('취소'),
        ),
      );
      await tester.pumpAndSettle();
      expect(deleted, isFalse);
      await tester.tap(find.byKey(const ValueKey('schedule-delete')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.text('삭제'),
        ),
      );
      await tester.pumpAndSettle();
      expect(deleted, isTrue);
    });
  });
}
