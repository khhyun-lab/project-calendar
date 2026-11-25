import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/day_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/day_view_store.dart';
import 'package:today_schedule/widgets/circular_schedule.dart';
import 'package:today_schedule/widgets/schedule_dial_layout.dart';

void main() {
  test('ring layout reserves separate hollow bands for every event even without overlap', () {
    final day = DateTime(2030, 6, 1);
    final items = [
      for (final hour in [8, 12, 18])
        Schedule(
          id: '$hour',
          title: '일정',
          startTime: DateTime(2030, 6, 1, hour),
          endTime: DateTime(2030, 6, 1, hour + 2),
        ),
    ];
    final layout = ScheduleDialLayout.forDay(
      day: day,
      schedules: items,
      size: const Size(340, 340),
      separateRings: true,
    );
    expect(layout.separateRings, isTrue);
    expect(layout.sectors, hasLength(3));
    for (final band in layout.sectors) {
      expect(band.innerRadius, greaterThan(0));
      expect(band.sweepAngle, closeTo(2 / 24 * 2 * 3.141592653589793, .00001));
      for (final other in layout.sectors.where(
        (s) => s.schedule.id != band.schedule.id,
      )) {
        expect(
          band.outerRadius < other.innerRadius ||
              other.outerRadius < band.innerRadius,
          isTrue,
        );
      }
    }
  });
  test(
    'view preference survives reopening and invalid cache falls back to rings',
    () async {
      SharedPreferences.setMockInitialValues({'view-test': 'old-format'});
      final views = DayViewStore(key: 'view-test');
      await views.load();
      expect(views.view, DayScheduleView.rings);
      await views.save(DayScheduleView.timeline);
      final restored = DayViewStore(key: 'view-test');
      await restored.load();
      expect(restored.view, DayScheduleView.timeline);
      views.dispose();
      restored.dispose();
    },
  );
  for (final sample in [
    (const Size(320, 568), 1.3),
    (const Size(390, 844), 1.0),
  ]) {
    testWidgets(
      'view selector stays beside life planning, persists across dates and reopening at ${sample.$1}',
      (tester) async {
        tester.view.physicalSize = sample.$1;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = sample.$2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        SharedPreferences.setMockInitialValues({});
        final views = DayViewStore(key: 'widget-view');
        addTearDown(views.dispose);
        final now = DateTime.now();
        final store = ScheduleStore(
          initialSchedules: [
            Schedule(
              id: 'a',
              title: '오전',
              startTime: DateTime(now.year, now.month, now.day, 8),
              endTime: DateTime(now.year, now.month, now.day, 10),
            ),
            Schedule(
              id: 'b',
              title: '저녁',
              startTime: DateTime(now.year, now.month, now.day, 18),
              endTime: DateTime(now.year, now.month, now.day, 20),
            ),
          ],
        );
        addTearDown(store.dispose);
        Widget app(DayViewStore options) => MaterialApp(
          home: DayScreen(store: store, viewStore: options),
        );
        await tester.pumpWidget(app(views));
        await tester.pumpAndSettle();
        expect(
          tester.widget<CircularSchedule>(find.byType(CircularSchedule)).view,
          DayScheduleView.rings,
        );
        expect(find.text('겹치는 일정'), findsNothing);
        final life = tester.getRect(
          find.byKey(const ValueKey('life-plan-settings')),
        );
        final selector = tester.getRect(
          find.byKey(const ValueKey('day-view-mode')),
        );
        expect(selector.center.dy, closeTo(life.center.dy, 5));
        expect(selector.left, greaterThanOrEqualTo(life.right));
        await tester.tap(find.byKey(const ValueKey('day-view-mode')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('day-view-timeline-option')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('timeline-event-a')), findsOneWidget);
        await tester.tap(find.byTooltip('다음 날짜'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<CircularSchedule>(find.byType(CircularSchedule)).view,
          DayScheduleView.timeline,
        );
        await tester.tap(find.byTooltip('이전 날짜'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('timeline-event-a')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        final restored = DayViewStore(key: 'widget-view');
        addTearDown(restored.dispose);
        await restored.load();
        await tester.pumpWidget(app(restored));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('timeline-event-a')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('day-view-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('day-view-rings-option')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('schedule-dial-touch')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('timeline-event-a')), findsNothing);
        expect(find.text('겹치는 일정'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
