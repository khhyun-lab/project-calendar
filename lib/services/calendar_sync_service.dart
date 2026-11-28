import 'package:device_calendar/device_calendar.dart';

import '../models/schedule.dart';
import '../stores/schedule_store.dart';

class CalendarSyncService {
  final DeviceCalendarPlugin _deviceCalendarPlugin = DeviceCalendarPlugin();

  // 1. 캘린더 접근 권한 확인 및 요청
  Future<bool> checkAndRequestPermissions() async {
    var permissionsGranted = await _deviceCalendarPlugin.hasPermissions();
    if (permissionsGranted.isSuccess && (permissionsGranted.data ?? false)) {
      return true;
    }

    final requestResult = await _deviceCalendarPlugin.requestPermissions();
    return requestResult.isSuccess && (requestResult.data ?? false);
  }

  // 2. 기기에 등록된 캘린더 목록 조회 (Google, Apple, 로컬 등)
  Future<List<Calendar>> getDeviceCalendars() async {
    final hasPermission = await checkAndRequestPermissions();
    if (!hasPermission) {
      return [];
    }

    final calendarsResult = await _deviceCalendarPlugin.retrieveCalendars();
    if (calendarsResult.isSuccess && calendarsResult.data != null) {
      return calendarsResult.data!;
    }

    return [];
  }

  // 3. 선택한 캘린더들로부터 특정 기간의 일정을 가져와 ScheduleStore에 등록
  Future<int> importEventsFromCalendars({
    required List<String> calendarIds,
    required DateTime startDate,
    required DateTime endDate,
    required ScheduleStore store,
    int colorIndex = 0,
    // Events AIOS exported itself; importing them would duplicate schedules.
    Set<String> skipEventIds = const {},
  }) async {
    final hasPermission = await checkAndRequestPermissions();
    if (!hasPermission) {
      return 0;
    }

    final importedSchedules = <Schedule>[];
    final staleIds = <String>{};

    for (final calendarId in calendarIds) {
      final eventsResult = await _deviceCalendarPlugin.retrieveEvents(
        calendarId,
        RetrieveEventsParams(startDate: startDate, endDate: endDate),
      );
      if (!eventsResult.isSuccess || eventsResult.data == null) continue;

      final prefix = 'imported_${calendarId}_';
      final fresh = <Schedule>[];
      for (final event in eventsResult.data!) {
        if (skipEventIds.contains(event.eventId)) continue;
        final schedule = scheduleFromEvent(
          calendarId: calendarId,
          eventId: event.eventId,
          title: event.title,
          start: event.start,
          end: event.end,
          allDay: event.allDay ?? false,
          colorIndex: colorIndex,
        );
        if (schedule != null) fresh.add(schedule);
      }
      final freshIds = fresh.map((s) => s.id).toSet();
      // Re-importing a range mirrors it: events deleted or moved at the
      // source disappear here too. Older imports used ids without the
      // start time, so those are replaced as well.
      for (final existing in store.schedules) {
        if (!existing.id.startsWith(prefix) || freshIds.contains(existing.id)) {
          continue;
        }
        final inRange =
            !existing.startTime.isBefore(startDate) &&
            existing.startTime.isBefore(endDate);
        if (inRange) staleIds.add(existing.id);
      }
      importedSchedules.addAll(fresh);
    }

    if (importedSchedules.isNotEmpty || staleIds.isNotEmpty) {
      store.saveMultipleSchedules(importedSchedules, removeIds: staleIds);
    }

    return importedSchedules.length;
  }

  /// One occurrence of a device event. Recurring events share an eventId, so
  /// the start time is part of the id.
  static Schedule? scheduleFromEvent({
    required String calendarId,
    required String? eventId,
    required String? title,
    required DateTime? start,
    required DateTime? end,
    required bool allDay,
    int colorIndex = 0,
  }) {
    if (start == null || end == null) return null;
    DateTime startTime;
    DateTime endTime;
    if (allDay) {
      // All-day dates are calendar dates; read them in the event's own zone
      // instead of converting (a UTC midnight would land at 09:00 in Korea).
      startTime = DateTime(start.year, start.month, start.day);
      final endDay = DateTime(end.year, end.month, end.day);
      final exclusive =
          end.hour == 0 && end.minute == 0 && endDay.isAfter(startTime);
      endTime = exclusive ? endDay : endDay.add(const Duration(days: 1));
    } else {
      startTime = start.toLocal();
      endTime = end.toLocal();
      if (!endTime.isAfter(startTime)) {
        endTime = startTime.add(const Duration(hours: 1));
      }
    }
    final key = eventId ?? '${title ?? ''}_${startTime.millisecondsSinceEpoch}';
    return Schedule(
      id: 'imported_${calendarId}_${key}_${startTime.millisecondsSinceEpoch}',
      title: (title == null || title.trim().isEmpty) ? '제목 없음' : title.trim(),
      startTime: startTime,
      endTime: endTime,
      colorIndex: colorIndex,
    );
  }
}
