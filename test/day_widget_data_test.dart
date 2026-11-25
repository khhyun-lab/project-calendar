import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/widgets/day_widget_data.dart';
import 'package:today_schedule/widgets/home_widget_views.dart';

void main() {
  final day = DateTime(2026, 11, 7);
  Schedule event(
    String id,
    int start,
    int end, {
    int startDay = 7,
    int endDay = 7,
  }) => Schedule(
    id: id,
    title: '$id 아주 긴 일정 제목도 한 줄로 표시',
    startTime: DateTime(2026, 11, startDay, start),
    endTime: DateTime(2026, 11, endDay, end),
  );
  test('remaining agenda excludes exact-ended events, includes overnight and prioritizes active overlaps', () {
    final data = DayWidgetData(
      day: day,
      time: const TimeOfDay(hour: 9, minute: 0),
      schedules: [
        event('later', 14, 16),
        event('ended', 7, 9),
        event('active', 8, 12),
        event('overnight', 22, 10, startDay: 6),
        event('tomorrow', 0, 1, startDay: 8, endDay: 8),
      ],
    );
    expect(data.visible.map((s) => s.id), [
      'overnight',
      'ended',
      'active',
      'later',
    ]);
    expect(data.remaining.map((s) => s.id), ['overnight', 'active', 'later']);
    expect(data.active(data.remaining.first), isTrue);
    expect(data.active(data.remaining.last), isFalse);
  });
  for (final size in [
    const Size(320, 480),
    const Size(360, 540),
    const Size(396, 650),
  ]) {
    testWidgets(
      'portrait agenda fits $size with large text, overlaps and extra events',
      (tester) async {
        tester.view.physicalSize = const Size(430, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.3),
                  ),
                  child: CombinedWidgetView(
                    targetMonth: day,
                    targetDay: day,
                    displayTime: const TimeOfDay(hour: 9, minute: 0),
                    width: size.width,
                    height: size.height,
                    schedules: [
                      event('active', 8, 12),
                      event('overlap', 9, 10),
                      event('next', 13, 14),
                      event('later', 14, 15),
                      event('last', 22, 23),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('진행 중'), findsNWidgets(2));
        expect(find.textContaining('active 아주 긴'), findsOneWidget);
        expect(find.text(size.height < 540 ? '+2개' : '+1개'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
