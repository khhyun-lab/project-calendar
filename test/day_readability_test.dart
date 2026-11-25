import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/day_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/app_glass.dart';
import 'package:today_schedule/widgets/circular_schedule.dart';
import 'package:today_schedule/stores/day_view_store.dart';

class _DayStore extends ScheduleStore {
  final List<Schedule> items;
  _DayStore(this.items);
  @override
  List<Schedule> getSchedulesForDay(DateTime day) => items;
}

void main() {
  testWidgets(
    'long schedule titles remain legible at larger text sizes without glass over content',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      const title = '다음 주 일정 조율과 회의 준비를 위한 긴 제목의 일정';
      final store = _DayStore([
        Schedule(
          id: 'readability',
          title: title,
          startTime: DateTime(now.year, now.month, now.day, 9),
          endTime: DateTime(now.year, now.month, now.day, 12),
        ),
      ]);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: AppBackdrop(child: DayScreen(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text('09:00–12:00'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppContentSurface),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'overlaps open as independent aligned time bars, including a very short event at midnight',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final day = DateTime(2030, 6, 1);
      final items = [
        Schedule(
          id: 'a',
          title: '주간',
          startTime: DateTime(2030, 6, 1, 9),
          endTime: DateTime(2030, 6, 1, 18),
        ),
        Schedule(
          id: 'b',
          title: '일본어 공부',
          startTime: DateTime(2030, 6, 1, 11),
          endTime: DateTime(2030, 6, 1, 21),
        ),
        Schedule(
          id: 'late',
          title: '짧은 일정',
          startTime: DateTime(2030, 6, 1, 23, 59, 59),
          endTime: DateTime(2030, 6, 2, 1),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CircularSchedule(
                  rangeStart: day,
                  rangeEnd: DateTime(2030, 6, 2),
                  schedules: items,
                  view: DayScheduleView.timeline,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('schedule-dial-touch')), findsNothing);
      final first = tester.getRect(
        find.byKey(const ValueKey('timeline-bar-a')),
      );
      final second = tester.getRect(
        find.byKey(const ValueKey('timeline-bar-b')),
      );
      final track = tester.getRect(
        find.byKey(const ValueKey('timeline-track-a')),
      );
      expect(second.top, greaterThan(first.bottom));
      expect((first.left - track.left) / track.width, closeTo(9 / 24, .001));
      expect((second.left - track.left) / track.width, closeTo(11 / 24, .001));
      final late = tester.getRect(
        find.byKey(const ValueKey('timeline-bar-late')),
      );
      final lateTrack = tester.getRect(
        find.byKey(const ValueKey('timeline-track-late')),
      );
      expect(late.right, lessThanOrEqualTo(lateTrack.right + .001));
      expect(find.text('09:00–18:00'), findsOneWidget);
      expect(find.text('11:00–21:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
