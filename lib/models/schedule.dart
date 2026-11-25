import 'package:flutter/material.dart';

import 'schedule_color.dart';

class Schedule {
  final String id;
  final String title;
  final String? displayText;
  final DateTime startTime;
  final DateTime endTime;
  final int colorIndex;
  final int? customColorValue;

  Color get color => customColorValue != null
      ? Color(customColorValue! | 0xFF000000)
      : ScheduleColor.colors[colorIndex.clamp(
          0,
          ScheduleColor.colors.length - 1,
        )];
  final bool isShift;
  final String? shiftTypeId;

  const Schedule({
    required this.id,
    required this.title,
    this.displayText,
    required this.startTime,
    required this.endTime,
    this.colorIndex = 0,
    this.customColorValue,
    this.isShift = false,
    this.shiftTypeId,
  });

  /// Midnight-to-midnight spans (imported all-day events and ones made with the 종일 switch).
  bool get isAllDay {
    final end = effectiveEndTime;
    bool midnight(DateTime t) =>
        t.hour == 0 && t.minute == 0 && t.second == 0 && t.millisecond == 0;
    return !isShift &&
        midnight(startTime) &&
        midnight(end) &&
        end.isAfter(startTime);
  }

  /// Legacy same-day end times at or before the start represent overnight work.
  DateTime get effectiveEndTime {
    if (endTime.isAfter(startTime)) return endTime;
    if (endTime.year != startTime.year ||
        endTime.month != startTime.month ||
        endTime.day != startTime.day) {
      return endTime;
    }
    return endTime.isUtc
        ? DateTime.utc(
            endTime.year,
            endTime.month,
            endTime.day + 1,
            endTime.hour,
            endTime.minute,
            endTime.second,
            endTime.millisecond,
            endTime.microsecond,
          )
        : DateTime(
            endTime.year,
            endTime.month,
            endTime.day + 1,
            endTime.hour,
            endTime.minute,
            endTime.second,
            endTime.millisecond,
            endTime.microsecond,
          );
  }

  Schedule get normalized {
    final end = effectiveEndTime;
    return end == endTime
        ? this
        : Schedule(
            id: id,
            title: title,
            displayText: displayText,
            startTime: startTime,
            endTime: end,
            colorIndex: colorIndex,
            customColorValue: customColorValue,
            isShift: isShift,
            shiftTypeId: shiftTypeId,
          );
  }
}
