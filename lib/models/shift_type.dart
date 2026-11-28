import 'package:flutter/material.dart';

import 'schedule_color.dart';
import 'schedule.dart';

class ShiftType {
  final String id;
  final String name;
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;
  final int colorIndex;
  final bool isOff;
  final int? customColorValue;
  final String? displayText;

  /// Annual leave this shift uses: 0 (none), 0.5 (half day) or 1.
  final double leaveDays;
  Color get color => customColorValue == null
      ? ScheduleColor.colors[colorIndex.clamp(
          0,
          ScheduleColor.colors.length - 1,
        )]
      : Color(customColorValue! | 0xFF000000);

  const ShiftType({
    required this.id,
    required this.name,
    this.startTime,
    this.endTime,
    required this.colorIndex,
    this.isOff = false,
    this.customColorValue,
    this.displayText,
    this.leaveDays = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'start': startTime == null
        ? null
        : startTime!.hour * 60 + startTime!.minute,
    'end': endTime == null ? null : endTime!.hour * 60 + endTime!.minute,
    'colorIndex': colorIndex,
    'customColorValue': customColorValue,
    'displayText': displayText,
    'isOff': isOff,
    if (leaveDays > 0) 'leaveDays': leaveDays,
  };
  factory ShiftType.fromJson(Map<String, dynamic> json) {
    TimeOfDay? time(Object? raw) {
      if (raw == null) return null;
      final value = raw as int;
      if (value < 0 || value > 1439) throw const FormatException('잘못된 근무 시간');
      return TimeOfDay(hour: value ~/ 60, minute: value % 60);
    }

    return ShiftType(
      id: json['id'] as String,
      name: json['name'] as String,
      startTime: time(json['start']),
      endTime: time(json['end']),
      colorIndex: json['colorIndex'] as int,
      customColorValue: json['customColorValue'] as int?,
      displayText: json['displayText'] as String?,
      isOff: json['isOff'] == true,
      leaveDays: switch ((json['leaveDays'] as num?)?.toDouble()) {
        0.5 => 0.5,
        1.0 => 1,
        _ => 0,
      },
    );
  }

  Schedule scheduleOn(DateTime day) {
    final start = startTime ?? const TimeOfDay(hour: 9, minute: 0);
    final end = endTime ?? const TimeOfDay(hour: 18, minute: 0);
    return Schedule(
      id: 'shift_${day.year}_${day.month}_${day.day}',
      title: name,
      displayText: displayText,
      startTime: DateTime(
        day.year,
        day.month,
        day.day,
        isOff ? 0 : start.hour,
        isOff ? 0 : start.minute,
      ),
      endTime: DateTime(
        day.year,
        day.month,
        day.day + (isNextDay ? 1 : 0),
        isOff ? 23 : end.hour,
        isOff ? 59 : end.minute,
      ),
      colorIndex: colorIndex,
      customColorValue: customColorValue,
      isShift: true,
      shiftTypeId: id,
    );
  }

  bool get isNextDay {
    if (isOff || startTime == null || endTime == null) return false;
    final startMinutes = startTime!.hour * 60 + startTime!.minute;
    final endMinutes = endTime!.hour * 60 + endTime!.minute;
    return endMinutes <= startMinutes;
  }

  // 기본 시작 예시 (사용자가 모두 수정/삭제 가능)
  static List<ShiftType> get initialTypes => [
    const ShiftType(
      id: 'day',
      name: '주간',
      startTime: TimeOfDay(hour: 9, minute: 0),
      endTime: TimeOfDay(hour: 18, minute: 0),
      colorIndex: 0,
    ),
    const ShiftType(
      id: 'night',
      name: '야간',
      startTime: TimeOfDay(hour: 18, minute: 0),
      endTime: TimeOfDay(hour: 9, minute: 0),
      colorIndex: 3,
    ),
    const ShiftType(
      id: 'duty',
      name: '당직',
      startTime: TimeOfDay(hour: 9, minute: 0),
      endTime: TimeOfDay(hour: 9, minute: 0),
      colorIndex: 2,
    ),
    const ShiftType(id: 'off', name: 'OFF', colorIndex: 5, isOff: true),
  ];
}
