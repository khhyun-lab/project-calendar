import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/stores/day_view_store.dart';
import 'package:today_schedule/screens/day_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/features/life_plan/life_plan_store.dart';
import 'package:today_schedule/features/life_plan/life_plan.dart';

import 'life_features_test.dart' show app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'independent rings and time bars are user selected and persist across dates on iOS',
    (tester) async {
      final day = DateTime.now();
      final key = 'aios.qc.dayview.${DateTime.now().microsecondsSinceEpoch}';
      final views = DayViewStore(key: key);
      final previous = LifePlanStore.instance.settings;
      LifePlanStore.instance.settings = const LifePlanSettings(enabled: false);
      final store = ScheduleStore(
        initialSchedules: [
          Schedule(
            id: 'shift',
            title: '주간',
            isShift: true,
            startTime: DateTime(day.year, day.month, day.day, 9),
            endTime: DateTime(day.year, day.month, day.day, 18),
          ),
          Schedule(
            id: 'nihon',
            title: '일본어 공부',
            displayText: 'nihon',
            customColorValue: 0xFFFF66FF,
            startTime: DateTime(day.year, day.month, day.day, 11),
            endTime: DateTime(day.year, day.month, day.day, 20, 59),
          ),
          Schedule(
            id: 'exercise',
            title: '아침 운동',
            customColorValue: 0xFF39A879,
            startTime: DateTime(day.year, day.month, day.day, 6),
            endTime: DateTime(day.year, day.month, day.day, 7),
          ),
          Schedule(
            id: 'lunch',
            title: '점심 약속',
            customColorValue: 0xFFE5A33D,
            startTime: DateTime(day.year, day.month, day.day, 12),
            endTime: DateTime(day.year, day.month, day.day, 13),
          ),
          Schedule(
            id: 'reading',
            title: '독서',
            customColorValue: 0xFF8D77B6,
            startTime: DateTime(day.year, day.month, day.day, 21),
            endTime: DateTime(day.year, day.month, day.day, 22),
          ),
        ],
      );
      try {
        await tester.pumpWidget(app(DayScreen(store: store, viewStore: views)));
        await tester.pumpAndSettle();
        expect(find.text('겹치는 일정'), findsNothing);
        expect(
          find.byKey(const ValueKey('timeline-event-shift')),
          findsNothing,
        );
        await binding.takeScreenshot('day-concentric-rings');
        final first = tester.getRect(
          find.byKey(const ValueKey('dial-event-exercise')),
        );
        final third = tester.getRect(
          find.byKey(const ValueKey('dial-event-nihon')),
        );
        final fourth = tester.getRect(
          find.byKey(const ValueKey('dial-event-lunch')),
        );
        expect(first.top, closeTo(third.top, .1));
        expect(fourth.top, greaterThan(first.bottom));
        expect(fourth.left, closeTo(first.left, .1));
        await tester.tap(find.byKey(const ValueKey('day-view-mode')));
        await tester.pumpAndSettle();
        await binding.takeScreenshot('day-view-options');
        await tester.tap(
          find.byKey(const ValueKey('day-view-timeline-option')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('timeline-event-shift')),
          findsOneWidget,
        );
        await binding.takeScreenshot('day-selected-timeline');
        await tester.tap(find.byTooltip('다음 날짜'));
        await tester.pumpAndSettle();
        expect(views.view, DayScheduleView.timeline);
        final reopened = DayViewStore(key: key);
        await reopened.load();
        expect(reopened.view, DayScheduleView.timeline);
        reopened.dispose();
        await tester.tap(find.byTooltip('이전 날짜'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('day-view-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('day-view-rings-option')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('dial-event-shift')),
        );
        await tester.tap(find.byKey(const ValueKey('dial-event-shift')));
        await tester.pumpAndSettle();
        expect(find.text('20:59'), findsNothing);
        tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(DayScreen),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.text('09:00'), findsOneWidget);
        await binding.takeScreenshot('day-overlap-focus-shift');
        await tester.tap(find.byKey(const ValueKey('dial-event-nihon')));
        await tester.pumpAndSettle();
        expect(find.text('20:59'), findsOneWidget);
        expect(find.text('09:00'), findsNothing);
        tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(DayScreen),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.text('20:59'), findsOneWidget);
        await binding.takeScreenshot('day-overlap-focus-personal');
        await tester.tap(find.byKey(const ValueKey('dial-event-nihon')));
        await tester.pumpAndSettle();
        expect(find.text('09:00'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        store.dispose();
        LifePlanStore.instance.settings = previous;
        views.dispose();
        await (await SharedPreferences.getInstance()).remove(key);
      }
    },
  );
}
