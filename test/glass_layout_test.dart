import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/widgets/app_glass.dart';
import 'package:today_schedule/widgets/home_widget_views.dart';

void main() {
  for (final sample in [
    (DateTime(2037, 2), const Size(338, 158)),
    (DateTime(2030, 2), const Size(360, 170)),
    (DateTime(2030, 6), const Size(338, 158)),
  ]) {
    testWidgets('medium widget aligns seven columns for ${sample.$1}', (
      tester,
    ) async {
      final month = sample.$1;
      final size = sample.$2;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppBackdrop(
                child: MonthWidgetView(
                  targetMonth: month,
                  schedules: const [],
                  width: size.width,
                  height: size.height,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final last = DateTime(month.year, month.month + 1, 0).day;
      expect(find.text('$last'), findsOneWidget);
      final firstFullSunday =
          8 - DateTime(month.year, month.month, 1).weekday % 7;
      final rowY = tester.getCenter(find.text('$firstFullSunday')).dy;
      for (var column = 0; column < 7; column++) {
        final day = tester.getCenter(find.text('${firstFullSunday + column}'));
        final heading = tester.getCenter(
          find.text(['일', '월', '화', '수', '목', '금', '토'][column]),
        );
        expect(day.dx, closeTo(heading.dx, 0.1));
        expect(day.dy, closeTo(rowY, 0.1));
      }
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
    expect(find.text('근무 종류'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
