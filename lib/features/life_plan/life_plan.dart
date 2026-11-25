import '../../models/schedule.dart';

class LifePlanSettings {
  const LifePlanSettings({
    this.enabled = false,
    this.commuteBefore = 30,
    this.commuteAfter = 30,
    this.sleepMinutes = 420,
    this.availableFrom = 8 * 60,
    this.availableUntil = 23 * 60,
  });
  final bool enabled;
  final int commuteBefore,
      commuteAfter,
      sleepMinutes,
      availableFrom,
      availableUntil;
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'commuteBefore': commuteBefore,
    'commuteAfter': commuteAfter,
    'sleepMinutes': sleepMinutes,
    'availableFrom': availableFrom,
    'availableUntil': availableUntil,
  };
  factory LifePlanSettings.fromJson(Map<String, dynamic> json) {
    int number(String key, int fallback, int max) =>
        ((json[key] as num?)?.toInt() ?? fallback).clamp(0, max);
    final from = number('availableFrom', 480, 1380);
    final until = number('availableUntil', 1380, 1439);
    return LifePlanSettings(
      enabled: json['enabled'] == true,
      commuteBefore: number('commuteBefore', 30, 180),
      commuteAfter: number('commuteAfter', 30, 180),
      sleepMinutes: number('sleepMinutes', 420, 720),
      availableFrom: from,
      availableUntil: until > from ? until : 1439,
    );
  }
}

class FreeWindow {
  const FreeWindow(this.start, this.end);
  final DateTime start, end;
  int get minutes => end.difference(start).inMinutes;
}

class LifePlanResult {
  const LifePlanResult(this.blocks, this.free, this.conflicts);
  final List<Schedule> blocks;
  final List<FreeWindow> free;
  final int conflicts;
}

class LifePlanner {
  static bool isOff(Schedule s) =>
      s.isShift &&
      (s.shiftTypeId == 'off' ||
          (s.startTime.hour == 0 &&
              s.startTime.minute == 0 &&
              s.effectiveEndTime.hour == 23 &&
              s.effectiveEndTime.minute == 59));

  static LifePlanResult forDay(
    DateTime day,
    List<Schedule> events,
    LifePlanSettings settings,
  ) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final work = events.where((s) => s.isShift && !isOff(s)).toList();
    final generated = <Schedule>[];
    void block(
      Schedule parent,
      String kind,
      String label,
      DateTime from,
      DateTime until,
    ) {
      if (!until.isAfter(from) ||
          !from.isBefore(end) ||
          !until.isAfter(start)) {
        return;
      }
      generated.add(
        Schedule(
          id: 'life:${parent.id}:$kind',
          title: label,
          displayText: label,
          startTime: from,
          endTime: until,
          customColorValue: kind == 'sleep' ? 0xFFB5ABD2 : 0xFFB1BEC7,
        ),
      );
    }

    if (settings.enabled) {
      for (final shift in work) {
        block(
          shift,
          'outbound',
          '출근 이동',
          shift.startTime.subtract(Duration(minutes: settings.commuteBefore)),
          shift.startTime,
        );
        final home = shift.effectiveEndTime.add(
          Duration(minutes: settings.commuteAfter),
        );
        block(shift, 'inbound', '퇴근 이동', shift.effectiveEndTime, home);
        final night =
            shift.effectiveEndTime.day != shift.startTime.day ||
            shift.effectiveEndTime.month != shift.startTime.month ||
            shift.effectiveEndTime.year != shift.startTime.year;
        if (night) {
          block(
            shift,
            'sleep',
            '근무 후 수면',
            home,
            home.add(Duration(minutes: settings.sleepMinutes)),
          );
        }
      }
    }
    final real = events
        .where(
          (s) =>
              !isOff(s) &&
              s.startTime.isBefore(end) &&
              s.effectiveEndTime.isAfter(start),
        )
        .toList();
    final conflicts = generated
        .where(
          (block) => real.any(
            (s) =>
                block.startTime.isBefore(s.effectiveEndTime) &&
                block.effectiveEndTime.isAfter(s.startTime),
          ),
        )
        .length;
    final windowStart = DateTime(
      day.year,
      day.month,
      day.day,
      settings.availableFrom ~/ 60,
      settings.availableFrom % 60,
    );
    final windowEnd = DateTime(
      day.year,
      day.month,
      day.day,
      settings.availableUntil ~/ 60,
      settings.availableUntil % 60,
    );
    final busy = [...real, ...generated]
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    var cursor = windowStart;
    final free = <FreeWindow>[];
    for (final item in busy) {
      if (!item.effectiveEndTime.isAfter(cursor) ||
          !item.startTime.isBefore(windowEnd)) {
        continue;
      }
      final next = item.startTime.isBefore(windowEnd)
          ? item.startTime
          : windowEnd;
      if (next.difference(cursor).inMinutes >= 60) {
        free.add(FreeWindow(cursor, next));
      }
      if (item.effectiveEndTime.isAfter(cursor)) cursor = item.effectiveEndTime;
      if (!cursor.isBefore(windowEnd)) break;
    }
    if (windowEnd.difference(cursor).inMinutes >= 60) {
      free.add(FreeWindow(cursor, windowEnd));
    }
    return LifePlanResult(generated, free, conflicts);
  }
}
