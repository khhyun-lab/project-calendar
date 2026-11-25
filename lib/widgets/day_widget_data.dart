import 'package:flutter/material.dart';

import '../models/schedule.dart';

/// End-exclusive intervals keep finished events out of the remaining agenda.
class DayWidgetData {
  DayWidgetData({
    required DateTime day,
    required List<Schedule> schedules,
    required TimeOfDay time,
  }) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    visible =
        schedules
            .where(
              (s) =>
                  s.startTime.isBefore(end) &&
                  s.effectiveEndTime.isAfter(start),
            )
            .toList()
          ..sort((a, b) {
            final order = a.startTime.compareTo(b.startTime);
            return order == 0 ? a.id.compareTo(b.id) : order;
          });
    remaining = visible.where((s) => s.effectiveEndTime.isAfter(at)).toList()
      ..sort((a, b) {
        final aActive = !at.isBefore(a.startTime);
        final bActive = !at.isBefore(b.startTime);
        if (aActive != bActive) return aActive ? -1 : 1;
        final order = a.startTime.compareTo(b.startTime);
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
  }
  late final DateTime at;
  late final List<Schedule> visible, remaining;
  bool active(Schedule item) =>
      !at.isBefore(item.startTime) && at.isBefore(item.effectiveEndTime);
}
