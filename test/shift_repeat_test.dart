import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/features/shift_repeat/shift_repeat_plan.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/shift_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/shift_type_store.dart';

void main() {
  test(
    'weekly pattern skips gaps and overnight shifts cross year boundary',
    () {
      final night = ShiftType.initialTypes[1];
      final generated = ShiftRepeatPlan.generate(
        start: DateTime(2026, 12, 31),
        end: DateTime(2027, 1, 14),
        pattern: [night, ShiftType.initialTypes.last],
        intervalDays: 7,
      );
      expect(generated.map((s) => s.startTime), [
        DateTime(2026, 12, 31, 18),
        DateTime(2027, 1, 1),
        DateTime(2027, 1, 7, 18),
        DateTime(2027, 1, 8),
        DateTime(2027, 1, 14, 18),
      ]);
      expect(generated.first.endTime, DateTime(2027, 1, 1, 9));
      expect(generated[1].endTime, DateTime(2027, 1, 1, 23, 59));
      expect(
        () => ShiftRepeatPlan.generate(
          start: DateTime(2026),
          end: DateTime(2027),
          pattern: [night, night],
          intervalDays: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => ShiftRepeatPlan.generate(
          start: DateTime(2026),
          end: DateTime(2025),
          pattern: [night],
        ),
        throwsArgumentError,
      );
    },
  );
  test('duration handles month ends, leap year and consecutive repetition', () {
    expect(
      ShiftRepeatPlan.endAfterMonths(DateTime(2028, 1, 31), 1),
      DateTime(2028, 2, 28),
    );
    expect(
      ShiftRepeatPlan.endAfterMonths(DateTime(2026, 11, 8), 1),
      DateTime(2026, 12, 7),
    );
    expect(
      ShiftRepeatPlan.endAfterMonths(DateTime(2027, 1, 1), 12),
      DateTime(2027, 12, 31),
    );
    final items = ShiftRepeatPlan.generate(
      start: DateTime(2028, 2, 28),
      end: DateTime(2028, 3, 1),
      pattern: ShiftType.initialTypes.take(2).toList(),
    );
    expect(items.map((s) => s.shiftTypeId), ['day', 'night', 'day']);
    expect(items[1].startTime.day, 29);
  });
  testWidgets('tap dates to shade them, then a shift fills them all at once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final next = DateTime(now.year, now.month + 1);
    final previous = Schedule(
      id: 'previous-night',
      title: '이전 야간',
      isShift: true,
      startTime: DateTime(now.year, now.month, 0, 18),
      endTime: DateTime(now.year, now.month, 1, 9),
    );
    final ordinary = Schedule(
      id: 'normal',
      title: '일반 일정',
      startTime: DateTime(now.year, now.month, 1, 12),
      endTime: DateTime(now.year, now.month, 1, 13),
    );
    final untouched = ShiftType.initialTypes.first.scheduleOn(
      DateTime(now.year, now.month, 2),
    );
    final store = ScheduleStore(
      initialSchedules: [
        previous,
        ordinary,
        untouched,
        ShiftType.initialTypes.first.scheduleOn(month),
      ],
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ShiftScreen(
          store: store,
          types: ShiftTypeStore(key: 'test-batch'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    int shaded() => find
        .byWidgetPredicate(
          (w) => w is Semantics && w.properties.selected == true,
        )
        .evaluate()
        .length;
    // A shift with nothing selected only asks for a date first.
    await tester.tap(find.byKey(const ValueKey('shift-stamp-night')));
    await tester.pump();
    expect(find.text('먼저 달력에서 날짜를 눌러 주세요'), findsOneWidget);
    expect(store.schedules, hasLength(4));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    await tester.tap(find.byKey(const ValueKey('shift-day-1')));
    await tester.tap(find.byKey(const ValueKey('shift-day-2')));
    await tester.tap(find.byKey(const ValueKey('shift-day-2')));
    await tester.tap(find.byKey(const ValueKey('shift-day-3')));
    await tester.pumpAndSettle();
    expect(shaded(), 2);
    expect(store.schedules, hasLength(4));
    await tester.tap(find.byKey(const ValueKey('shift-stamp-night')));
    await tester.pumpAndSettle();
    expect(store.schedules, containsAll([previous, ordinary, untouched]));
    expect(
      store.schedules
          .where((s) => s.shiftTypeId == 'night')
          .map((s) => s.startTime),
      unorderedEquals([
        DateTime(month.year, month.month, 1, 18),
        DateTime(month.year, month.month, 3, 18),
      ]),
    );
    expect(shaded(), 0);

    // Undo puts the month back, then filling again works.
    await tester.tap(find.byKey(const ValueKey('shift-undo')));
    await tester.pumpAndSettle();
    expect(store.schedules.where((s) => s.shiftTypeId == 'night'), isEmpty);
    await tester.tap(find.byKey(const ValueKey('shift-day-1')));
    await tester.tap(find.byKey(const ValueKey('shift-day-3')));
    await tester.tap(find.byKey(const ValueKey('shift-stamp-night')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shift-undo')), findsOneWidget);

    // Erase removes only the shifts on the selected days.
    await tester.tap(find.byKey(const ValueKey('shift-day-3')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('shift-erase')));
    await tester.tap(find.byKey(const ValueKey('shift-erase')));
    await tester.pumpAndSettle();
    expect(
      store.schedules.where((s) => s.startTime.day == 3 && s.isShift),
      isEmpty,
    );
    expect(store.schedules, contains(untouched));

    // Dragging across dates shades them all; dragging from a shaded date
    // clears what it passes over.
    Offset c(int d) => tester.getCenter(find.byKey(ValueKey('shift-day-$d')));
    var drag = await tester.startGesture(c(8));
    for (final d in [9, 10, 11]) {
      await drag.moveTo(c(d));
      await tester.pump();
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(shaded(), 4);
    drag = await tester.startGesture(c(10));
    await drag.moveTo(c(11));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(shaded(), 2);
    await tester.tap(find.byKey(const ValueKey('shift-stamp-day')));
    await tester.pumpAndSettle();
    expect(
      store.schedules
          .where((s) => s.shiftTypeId == 'day' && s.startTime.day >= 8)
          .map((s) => s.startTime.day),
      unorderedEquals([8, 9]),
    );

    // 지우기 with no date picked offers to clear the month.
    await tester.tap(find.byKey(const ValueKey('shift-erase')));
    await tester.pumpAndSettle();
    expect(find.text('이번 달 근무 삭제'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(store.schedules, contains(untouched));

    // Moving to another month drops the selection.
    await tester.tap(find.byKey(const ValueKey('shift-day-5')));
    await tester.tap(find.byTooltip('근무표 다음 달'));
    await tester.pumpAndSettle();
    expect(shaded(), 0);
    expect(find.byKey(const ValueKey('shift-undo')), findsNothing);
    expect(next.month, isNot(month.month));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'compact repeat sheet supports custom period and weekly interval with validation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final now = DateTime.now();
      final start = DateTime(now.year, now.month);
      final gap = ShiftType.initialTypes[2].scheduleOn(
        DateTime(now.year, now.month, 4),
      );
      final store = ScheduleStore(initialSchedules: [gap]);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ShiftScreen(
            store: store,
            types: ShiftTypeStore(key: 'test-repeat'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 근무 반복 is a button above the calendar.
      await tester.tap(find.byKey(const ValueKey('shift-tool-repeat')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('repeat-duration')));
      await tester.pumpAndSettle();
      expect(find.text('2달 로테이션'), findsNothing);
      expect(find.text('3달 반복'), findsOneWidget);
      await tester.tap(find.text('직접 지정').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('repeat-end')), findsOneWidget);
      for (final id in ['day', 'night']) {
        await tester.ensureVisible(find.byKey(ValueKey('repeat-type-$id')));
        await tester.tap(find.byKey(ValueKey('repeat-type-$id')));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(
        find.byKey(const ValueKey('repeat-cycle-mode')),
      );
      await tester.tap(find.byKey(const ValueKey('repeat-cycle-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('직접 지정한 일수마다 반복').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('repeat-cycle-days')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('repeat-cycle-days')),
        '1',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('repeat-save')));
      await tester.tap(find.byKey(const ValueKey('repeat-save')));
      await tester.pumpAndSettle();
      expect(find.text('반복 간격은 근무 2개 이상, 366일 이하로 입력해 주세요.'), findsOneWidget);
      expect(store.schedules, hasLength(1));
      await tester.ensureVisible(
        find.byKey(const ValueKey('repeat-cycle-days')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('repeat-cycle-days')),
        '7',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('repeat-save')));
      await tester.tap(find.byKey(const ValueKey('repeat-save')));
      await tester.pumpAndSettle();
      expect(store.schedules, contains(gap));
      expect(
        store.schedules
            .where((s) => s.id != gap.id)
            .map((s) => s.startTime.day)
            .isNotEmpty,
        isTrue,
      );
      final expected = ShiftRepeatPlan.generate(
        start: start,
        end: ShiftRepeatPlan.endAfterMonths(start, 2),
        pattern: ShiftType.initialTypes.take(2).toList(),
        intervalDays: 7,
      );
      expect(store.schedules.length, expected.length + 1);
      expect(tester.takeException(), isNull);
    },
  );
}
