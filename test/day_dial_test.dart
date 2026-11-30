import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/widgets/circular_schedule.dart';
import 'package:today_schedule/widgets/day_dial.dart';

void main() {
  final day = DateTime(2030, 6, 1);
  DateTime at(double h) => day.add(Duration(minutes: (h * 60).round()));
  double angle(double h) => -math.pi / 2 + h / 24 * 2 * math.pi;

  final shift = Schedule(
    id: 'shift',
    title: '주간',
    isShift: true,
    startTime: at(9),
    endTime: at(18),
  );
  final lunch = Schedule(
    id: 'lunch',
    title: '점심',
    startTime: at(12),
    endTime: at(13.5),
    colorIndex: 4,
  );

  test('midnight is at the top and 18:00 on the left', () {
    final g = DialGeometry.forDay(
      day: day,
      schedules: [
        Schedule(id: 'n', title: '야간', startTime: at(18), endTime: at(33)),
      ],
      size: const Size(300, 300),
    );
    final arc = g.arcs.single;
    expect(arc.startAngle, closeTo(math.pi, 1e-9));
    expect(arc.sweep, closeTo(math.pi / 2, 1e-9)); // 18–24 on this date
  });

  test('the track is shared only while events overlap', () {
    final g = DialGeometry.forDay(
      day: day,
      schedules: [shift, lunch],
      size: const Size(300, 300),
    );
    final shiftArcs = g.arcs.where((a) => a.schedule.id == 'shift').toList();
    // 9–12 and 13:30–18 use the whole track, 12–13:30 the outer half.
    final full = shiftArcs.where(
      (a) => a.outer == g.radius && a.inner == g.trackInner,
    );
    expect(full, hasLength(2));
    final shared = shiftArcs.singleWhere((a) => a.inner > g.trackInner);
    expect(shared.startAngle, closeTo(angle(12), 1e-9));
    final lunchArc = g.arcs.singleWhere((a) => a.schedule.id == 'lunch');
    expect(lunchArc.outer, lessThanOrEqualTo(shared.inner));
    expect(shiftArcs.where((a) => a.opens), hasLength(1));
    expect(shiftArcs.where((a) => a.closes), hasLength(1));
  });

  test('an inner event keeps its height when a middle one ends first', () {
    // Blue 17–21, orange 18–20:30 above green 19–20:45 — like a work block,
    // a meeting and a call. Green must not jump outward when orange ends.
    final g = DialGeometry.forDay(
      day: day,
      schedules: [
        Schedule(id: 'blue', title: '근무', startTime: at(17), endTime: at(21)),
        Schedule(
          id: 'orange',
          title: '회의',
          startTime: at(18),
          endTime: at(20.5),
        ),
        Schedule(
          id: 'green',
          title: '통화',
          startTime: at(19),
          endTime: at(20.75),
        ),
      ],
      size: const Size(300, 300),
    );
    final green = g.arcs.where((a) => a.schedule.id == 'green').toList();
    expect(green, hasLength(2)); // with orange, then after orange ends
    expect(green.map((a) => a.outer).toSet(), hasLength(1));
    expect(green.map((a) => a.inner).toSet(), {g.trackInner});
    // Blue widens inward to meet green instead of leaving a gap.
    final blueAfter = g.arcs.singleWhere(
      (a) =>
          a.schedule.id == 'blue' && (a.startAngle - angle(20.5)).abs() < 1e-9,
    );
    expect(blueAfter.inner, closeTo(green.first.outer + 1, 1e-9));
  });

  test('range text names the neighbouring day for overnight events', () {
    final night = Schedule(
      id: 'n',
      title: '야간',
      startTime: at(18),
      endTime: at(33),
    );
    expect(DayDial.rangeText(night, day), '18:00–다음 날 09:00');
    expect(
      DayDial.rangeText(night, day.add(const Duration(days: 1))),
      '전날 18:00–09:00',
    );
    expect(DayDial.rangeText(shift, day), '09:00–18:00');
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('tapping an arc shows it in the center at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      Widget app(DateTime date) => MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CircularSchedule(
              rangeStart: date,
              rangeEnd: date.add(const Duration(days: 1)),
              schedules: [shift, lunch],
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(day));
      await tester.pumpAndSettle();
      expect(find.text('일정 2개'), findsOneWidget);

      final dial = tester.getRect(
        find.byKey(const ValueKey('schedule-dial-touch')),
      );
      final g = DialGeometry.forDay(
        day: day,
        schedules: [shift, lunch],
        size: dial.size,
      );
      Offset pointOn(DialArc a) {
        final mid = a.startAngle + a.sweep / 2;
        return dial.topLeft +
            g.center +
            Offset(math.cos(mid), math.sin(mid)) * ((a.inner + a.outer) / 2);
      }

      final lunchArc = g.arcs.singleWhere((a) => a.schedule.id == 'lunch');
      await tester.tapAt(pointOn(lunchArc));
      await tester.pumpAndSettle();
      final center = tester.getRect(
        find.byKey(const ValueKey('dial-selected-time')),
      );
      expect(center.center.dx, closeTo(dial.center.dx, 1));
      expect(center.center.dy, closeTo(dial.center.dy, 1));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dial-selected-time')),
          matching: find.text('12:00–13:30'),
        ),
        findsOneWidget,
      );

      // Same arc again clears; the empty center returns to the summary.
      await tester.tapAt(pointOn(lunchArc));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dial-selected-time')), findsNothing);

      final shiftArc = g.arcs.firstWhere((a) => a.schedule.id == 'shift');
      await tester.tapAt(pointOn(shiftArc));
      await tester.pumpAndSettle();
      expect(find.text('09:00–18:00'), findsOneWidget);
      await tester.pumpWidget(app(DateTime(2030, 6, 2)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dial-selected-time')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('today shows the time now and what is on', (tester) async {
    final clock = ValueNotifier(at(10.5));
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 340,
            child: CircularSchedule(
              rangeStart: day,
              rangeEnd: day.add(const Duration(days: 1)),
              schedules: [shift, lunch],
              clock: clock,
            ),
          ),
        ),
      ),
    );
    expect(find.text('10:30'), findsOneWidget);
    expect(find.text('주간 · 18:00까지'), findsOneWidget);
    clock.value = at(19);
    await tester.pump();
    expect(find.text('남은 일정 없음'), findsOneWidget);
    clock.value = at(7);
    await tester.pump();
    expect(find.text('다음 주간 · 09:00'), findsOneWidget);
  });

  testWidgets('the now marker moves clockwise and hides on other dates', (
    tester,
  ) async {
    final clock = ValueNotifier(day);
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: CircularSchedule(
              rangeStart: day,
              rangeEnd: day.add(const Duration(days: 1)),
              schedules: const [],
              clock: clock,
            ),
          ),
        ),
      ),
    );
    final size = tester.getSize(
      find.byKey(const ValueKey('schedule-dial-touch')),
    );
    Future<List<int>> pixel(Offset p) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (final element
          in find
              .descendant(
                of: find.byKey(const ValueKey('schedule-dial-touch')),
                matching: find.byType(CustomPaint),
              )
              .evaluate()) {
        (element.widget as CustomPaint).painter?.paint(canvas, size);
      }
      final picture = recorder.endRecording();
      final image = await tester.runAsync(
        () => picture.toImage(size.width.round(), size.height.round()),
      );
      final data = await tester.runAsync(
        () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      final i = (p.dy.round() * size.width.round() + p.dx.round()) * 4;
      final rgb = [
        data!.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      ];
      image!.dispose();
      picture.dispose();
      return rgb;
    }

    final g = DialGeometry.forDay(day: day, schedules: const [], size: size);
    Offset onTrack(double h) =>
        g.center +
        Offset(math.cos(angle(h)), math.sin(angle(h))) *
            ((g.radius + g.trackInner) / 2);
    final red = predicate<List<int>>(
      (rgb) => rgb[0] > 220 && rgb[1] < 120 && rgb[2] < 120,
    );
    expect(await pixel(onTrack(0)), red);
    clock.value = at(6);
    await tester.pump();
    expect(await pixel(onTrack(6)), red);
    expect(await pixel(onTrack(0)), isNot(red));
    clock.value = day.add(const Duration(days: 1, hours: 6));
    await tester.pump();
    expect(await pixel(onTrack(6)), isNot(red));
  });
}
