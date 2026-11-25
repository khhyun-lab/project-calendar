import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/schedule_dial_layout.dart';

Schedule item(int from, int to, {String? id}) => Schedule(
  id: id ?? '$from-$to',
  title: '일정',
  startTime: DateTime(2030, 6, 1, from),
  endTime: DateTime(2030, 6, 1, to),
);
ScheduleDialLayout layout(List<Schedule> items, {DateTime? day}) =>
    ScheduleDialLayout.forDay(
      day: day ?? DateTime(2030, 6, 1),
      schedules: items,
      size: const Size(300, 300),
      fontFamily: 'DialTestFont',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final bytes = await File('test/assets/Roboto-Regular.ttf').readAsBytes();
    await (FontLoader(
      'DialTestFont',
    )..addFont(Future.value(bytes.buffer.asByteData()))).load();
  });
  test(
    'ordinary events fill a sector from the center to the full circle edge',
    () {
      final result = layout([item(9, 12), item(13, 17)]);
      expect(result.radius, 106);
      expect(result.sectors, hasLength(2));
      for (final sector in result.sectors) {
        expect(sector.innerRadius, 0);
        expect(sector.outerRadius, result.radius);
      }
      expect(
        result.times.map((label) => label.text),
        containsAll(['09:00', '12:00', '13:00', '17:00']),
      );
      expect(result.contents, isEmpty);
      for (final label in result.times) {
        for (final point in [
          label.bounds.topLeft,
          label.bounds.topRight,
          label.bounds.bottomLeft,
          label.bounds.bottomRight,
        ]) {
          expect((point - result.center).distance, greaterThan(result.radius));
        }
        expect(
          (Offset.zero & const Size(300, 300)).contains(label.bounds.topLeft),
          isTrue,
        );
      }
    },
  );
  test('only explicitly entered content appears inside the disk and survives normalization', () {
    final event = Schedule(
      id: 'note',
      title: '제목은 원에 자동 표시하지 않음',
      displayText: '휴식',
      startTime: DateTime(2030, 6, 1, 21),
      endTime: DateTime(2030, 6, 1, 7),
    );
    expect(event.normalized.displayText, '휴식');
    final result = layout([event.normalized], day: DateTime(2030, 6, 2));
    expect(result.contents.single.text, '휴식');
    expect(layout([item(9, 12)]).contents, isEmpty);
  });
  test(
    'cardinal times including the rightmost 06:00 remain within the canvas',
    () {
      final result = layout([
        item(0, 6),
        item(9, 12),
        item(13, 17),
        item(21, 24),
      ]);
      expect(
        result.times.map((label) => label.text),
        containsAll([
          '00:00',
          '06:00',
          '09:00',
          '12:00',
          '13:00',
          '17:00',
          '21:00',
        ]),
      );
    },
  );
  test('an optional note remains visible for a one-hour event', () {
    final result = layout([
      Schedule(
        id: 'short-note',
        title: '개인 일정',
        displayText: '운동',
        startTime: DateTime(2030, 6, 1, 9),
        endTime: DateTime(2030, 6, 1, 10),
      ),
    ]);
    expect(result.contents.single.text, '운동');
  });
  test('short and dense events stay present without colliding text', () {
    final events = [
      for (var hour = 0; hour < 24; hour++)
        Schedule(
          id: '$hour',
          title: '짧은 일정',
          startTime: DateTime(2030, 6, 1, hour),
          endTime: DateTime(2030, 6, 1, hour, 20),
        ),
    ];
    final result = layout(events);
    expect(result.sectors, hasLength(24));
    expect(result.times.length, lessThanOrEqualTo(8));
    for (var i = 0; i < result.times.length; i++) {
      for (var j = i + 1; j < result.times.length; j++) {
        expect(
          result.times[i].bounds.inflate(5).overlaps(result.times[j].bounds),
          isFalse,
        );
      }
    }
  });
  test('overlapping events share radial space without covering each other', () {
    final result = layout([
      item(8, 18, id: 'a'),
      item(10, 16, id: 'b'),
      item(12, 14, id: 'c'),
    ]);
    expect(result.sectors.map((sector) => sector.schedule.id).toSet(), {
      'a',
      'b',
      'c',
    });
    // Each event is a single continuous sector even through three-way overlap.
    expect(result.sectors, hasLength(3));
    for (var index = 0; index < 3; index++) {
      final sector = result.sectors.singleWhere(
        (s) => s.schedule.id == ['a', 'b', 'c'][index],
      );
      expect(
        sector.sweepAngle,
        closeTo([10, 6, 2][index] / 24 * 2 * math.pi, .0001),
      );
      for (final other in result.sectors.where(
        (s) => s.schedule.id != sector.schedule.id,
      )) {
        expect(
          sector.outerRadius <= other.innerRadius ||
              other.outerRadius <= sector.innerRadius,
          isTrue,
        );
      }
    }
  });
  test('chained overlaps reuse free lanes while isolated events still fill the disk', () {
    final events = [
      item(8, 11, id: 'a'),
      item(10, 14, id: 'b'),
      item(13, 16, id: 'c'),
      item(18, 20, id: 'd'),
    ];
    final result = layout(events);
    final a = result.sectors.singleWhere((s) => s.schedule.id == 'a');
    final c = result.sectors.singleWhere((s) => s.schedule.id == 'c');
    final d = result.sectors.singleWhere((s) => s.schedule.id == 'd');
    expect(result.sectors, hasLength(4));
    expect(a.innerRadius, c.innerRadius);
    expect(a.outerRadius, c.outerRadius);
    expect(d.innerRadius, 0);
    expect(d.outerRadius, result.radius);
    final reversed = layout(events.reversed.toList());
    for (final sector in result.sectors) {
      final match = reversed.sectors.singleWhere(
        (s) => s.schedule.id == sector.schedule.id,
      );
      expect(match.innerRadius, sector.innerRadius);
      expect(match.outerRadius, sector.outerRadius);
    }
  });
  test(
    'overnight events appear on both days with the right angular durations',
    () {
      final night = item(21, 31);
      final first = layout([night]);
      final next = layout([night], day: DateTime(2030, 6, 2));
      expect(
        first.sectors.single.sweepAngle,
        closeTo(3 / 24 * 2 * math.pi, 0.0001),
      );
      expect(
        next.sectors.single.sweepAngle,
        closeTo(7 / 24 * 2 * math.pi, 0.0001),
      );
      expect(
        first.times.map((label) => label.text),
        containsAll(['21:00', '24:00']),
      );
      expect(
        next.times.map((label) => label.text),
        containsAll(['00:00', '07:00']),
      );
      expect(first.contents, isEmpty);
      expect(next.contents, isEmpty);
      expect(layout([night], day: DateTime(2030, 6, 3)).sectors, isEmpty);
    },
  );
  test('legacy same-day overnight end times are normalized before querying either day', () {
    final night = Schedule(
      id: 'legacy',
      title: '야간',
      startTime: DateTime(2030, 6, 1, 21),
      endTime: DateTime(2030, 6, 1, 7),
    );
    final store = ScheduleStore(initialSchedules: [night]);
    addTearDown(store.dispose);
    expect(store.schedules.single.endTime, DateTime(2030, 6, 2, 7));
    expect(store.getSchedulesForDay(DateTime(2030, 6, 1)), hasLength(1));
    expect(store.getSchedulesForDay(DateTime(2030, 6, 2)), hasLength(1));
    expect(layout([night]).sectors, isNotEmpty);
    expect(layout([night], day: DateTime(2030, 6, 2)).sectors, isNotEmpty);
  });
  test('an event ending at midnight does not continue into the next day', () {
    final store = ScheduleStore(initialSchedules: [item(21, 24)]);
    addTearDown(store.dispose);
    expect(store.getSchedulesForDay(DateTime(2030, 6, 1)), hasLength(1));
    expect(store.getSchedulesForDay(DateTime(2030, 6, 2)), isEmpty);
    expect(layout([item(0, 24)]).times.single.text, '00:00');
    expect(layout([]).times, isEmpty);
  });
}
