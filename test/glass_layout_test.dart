import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/widgets/app_glass.dart';
import 'package:today_schedule/widgets/home_widget_views.dart';

void main() {
  for (final size in [
    const Size(338, 158),
    const Size(360, 170),
    const Size(292, 141),
  ]) {
    testWidgets('medium widget lists today and tomorrow at $size', (
      tester,
    ) async {
      final now = DateTime(2030, 6, 3, 11, 40);
      Schedule at(String id, String title, double from, double to) => Schedule(
        id: id,
        title: title,
        startTime: DateTime(
          2030,
          6,
          3,
        ).add(Duration(minutes: (from * 60).round())),
        endTime: DateTime(2030, 6, 3).add(Duration(minutes: (to * 60).round())),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppBackdrop(
                child: TwoDayWidgetView(
                  now: now,
                  width: size.width,
                  height: size.height,
                  schedules: [
                    at('done', '치과', 10, 11),
                    at('now', '근무', 9, 18),
                    at('lunch', '점심', 12.5, 13.5),
                    at('call', '통화', 15, 15.5),
                    at('late', '택시', 23, 23.5),
                    at('t1', '주간 근무', 31, 39),
                    at('t2', '헬스', 40, 41),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('오늘 3일 (월)'), findsOneWidget);
      expect(find.text('내일 4일 (화)'), findsOneWidget);
      expect(find.text('치과'), findsNothing); // already over
      expect(find.text('근무'), findsOneWidget);
      expect(find.text('진행 중 · ~18:00'), findsOneWidget);
      // Four left today; what does not fit is counted, not cut off.
      expect(find.textContaining('개 더'), findsOneWidget);
      expect(find.text('주간 근무'), findsOneWidget);
      expect(find.text('07:00–15:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'large and combined widget previews retain readable central information without overflow',
    (tester) async {
      final day = DateTime(2030, 6, 1);
      for (final preview in <Widget>[
        DayCircularWidgetView(
          targetDay: day,
          schedules: const [],
          width: 338,
          height: 354,
          displayTime: const TimeOfDay(hour: 9, minute: 30),
        ),
        CombinedWidgetView(
          targetMonth: day,
          targetDay: day,
          schedules: const [],
          displayTime: const TimeOfDay(hour: 9, minute: 30),
        ),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: Center(child: preview)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('예정된 일정 없음'), findsOneWidget);
        expect(find.text('일정 0개'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('glass tabs and day header fit a compact iPhone', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const TodayScheduleApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // The first-run guide is shown once per install, not on every launch.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const TodayScheduleApp());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-skip')), findsNothing);

    await tester.tap(find.text('하루'));
    await tester.pumpAndSettle();
    expect(find.text('일정'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('근무표'));
    await tester.pumpAndSettle();
    expect(find.text('사진 입력'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
