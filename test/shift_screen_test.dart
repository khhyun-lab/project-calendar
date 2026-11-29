import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:today_schedule/widgets/schedule_editor_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/screens/shift_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/shift_type_store.dart';
import 'package:today_schedule/widgets/app_glass.dart';
import 'package:today_schedule/features/shift_photo/shift_photo_parser.dart';

void main() {
  for (final sample in [
    (const Size(320, 568), 1.3),
    (const Size(375, 667), 1.0),
    (const Size(390, 844), 1.3),
  ]) {
    testWidgets(
      'six week shift month fits ${sample.$1} without scrolling and last day stays tappable',
      (tester) async {
        tester.view.physicalSize = sample.$1;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = sample.$2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final now = DateTime.now();
        var month = DateTime(now.year, now.month);
        var steps = 0;
        while ((DateTime(month.year, month.month, 1).weekday % 7 +
                    DateTime(month.year, month.month + 1, 0).day +
                    6) ~/
                7 !=
            6) {
          month = DateTime(month.year, month.month + 1);
          steps++;
        }
        final days = DateTime(month.year, month.month + 1, 0).day;
        final store = ScheduleStore(
          initialSchedules: [
            for (var day = 1; day <= days; day++)
              Schedule(
                id: 'shift-$day',
                title: day.isEven ? '야간' : '주간',
                isShift: true,
                shiftTypeId: 'day',
                startTime: DateTime(month.year, month.month, day, 9),
                endTime: DateTime(month.year, month.month, day, 18),
                customColorValue: 0xFF247C83,
              ),
          ],
        );
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(TodayScheduleApp(scheduleStore: store));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('근무표'));
        await tester.pumpAndSettle();
        for (var i = 0; i < steps; i++) {
          await tester.tap(find.byTooltip('근무표 다음 달'));
          await tester.pumpAndSettle();
        }
        final grid = tester.getRect(
          find.byKey(const ValueKey('shift-month-grid')),
        );
        final first = tester.getRect(find.byKey(const ValueKey('shift-day-1')));
        final last = tester.getRect(find.byKey(ValueKey('shift-day-$days')));
        expect(grid.contains(first.center), isTrue);
        expect(grid.contains(last.center), isTrue);
        expect(
          find.byKey(ValueKey('shift-day-$days')).hitTestable(),
          findsOneWidget,
        );
        expect(last.bottom, lessThanOrEqualTo(grid.bottom));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'shift editor shares calendar palette, preserves colors and applies them to existing and new shifts',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final types = ShiftTypeStore(key: 'test-shift-colors');
      final now = DateTime.now();
      final store = ScheduleStore(
        initialSchedules: [
          Schedule(
            id: 'existing',
            title: '주간',
            isShift: true,
            shiftTypeId: 'day',
            startTime: DateTime(now.year, now.month, 1, 9),
            endTime: DateTime(now.year, now.month, 1, 18),
          ),
        ],
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AppBackdrop(
            child: ShiftScreen(store: store, types: types),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('근무 종류'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('수정').first);
      await tester.pumpAndSettle();
      expect(find.text('근무 수정'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-display')),
        '근무',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
      await tester.tap(find.byKey(const ValueKey('custom-color')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('palette-hex')),
        '247C83',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('이 색상 사용'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(types.types.first.customColorValue, 0xFF247C83);
      expect(store.schedules.single.customColorValue, 0xFF247C83);
      expect(store.schedules.single.startTime.hour, 9);
      final restored = ShiftTypeStore(key: 'test-shift-colors');
      await restored.load();
      expect(restored.types.first.color.toARGB32(), 0xFF247C83);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shift-day-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shift-stamp-day')));
      await tester.pumpAndSettle();
      expect(
        store.schedules
            .singleWhere((s) => s.startTime.day == 2)
            .customColorValue,
        0xFF247C83,
      );
      expect(
        store.schedules.singleWhere((s) => s.startTime.day == 2).displayText,
        '근무',
      );
      // The undo button goes away by itself.
      expect(find.text('실행 취소'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('실행 취소'), findsNothing);
      final fromPhoto = ShiftPhotoParser.schedule(
        DateTime(now.year, now.month),
        3,
        restored.types.first,
      );
      expect(fromPhoto.customColorValue, 0xFF247C83);
      expect(fromPhoto.displayText, '근무');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'compact shift editor supports time picker, custom palette and OFF with enlarged text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      ShiftType? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                child: const Text('open'),
                onPressed: () async {
                  result = await ScheduleEditorSheet.showShiftType(
                    context,
                    type: ShiftType.initialTypes[1],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-start')));
      await tester.tap(find.byKey(const ValueKey('schedule-start')));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoDatePicker), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
      await tester.tap(find.byKey(const ValueKey('custom-color')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('이 색상 사용'));
      await tester.tap(find.text('이 색상 사용'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('shift-type-off')));
      await tester.tap(find.byKey(const ValueKey('shift-type-off')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('schedule-start')), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(result!.isOff, isTrue);
      expect(result!.startTime, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'shift presets round trip custom colors, notes, OFF and overnight times',
    () {
      final type = ShiftType(
        id: 'night',
        name: '야간',
        startTime: const TimeOfDay(hour: 22, minute: 30),
        endTime: const TimeOfDay(hour: 7, minute: 0),
        colorIndex: 0,
        customColorValue: 0xFFF2DC6A,
        displayText: '근무',
      );
      final restored = ShiftType.fromJson(type.toJson());
      expect(restored.isNextDay, isTrue);
      expect(restored.color.toARGB32(), 0xFFF2DC6A);
      expect(restored.displayText, '근무');
      expect(
        ShiftType.fromJson(ShiftType.initialTypes.last.toJson()).isOff,
        isTrue,
      );
    },
  );
}
