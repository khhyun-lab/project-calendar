import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter/foundation.dart';

import '../models/schedule.dart';
import '../services/widget_service.dart';
import '../repositories/schedule_repository.dart';
import '../sync/cloud_sync.dart';

class ScheduleStore extends ChangeNotifier {
  final List<Schedule> _schedules = [];
  final ScheduleRepository? repository;
  Future<void> _pendingSave = Future.value();
  bool _disposed = false;
  String? persistenceError;

  ScheduleStore({
    Iterable<Schedule> initialSchedules = const [],
    this.repository,
  }) {
    _schedules.addAll(initialSchedules.map((schedule) => schedule.normalized));
  }

  List<Schedule> get schedules => List.unmodifiable(_schedules);

  Future<void> load() async {
    if (repository == null) return;
    final restored = await repository!.readAll();
    _schedules
      ..clear()
      ..addAll(restored);
    if (!_disposed) notifyListeners();
  }

  Future<void> get saved => _pendingSave;

  void _saveAndSync({bool fromCloud = false}) {
    if (!fromCloud) LocalChanges.instance.bump();
    final snapshot = schedules;
    _pendingSave = _pendingSave.then((_) async {
      try {
        await repository?.replaceAll(snapshot);
        persistenceError = null;
        _triggerAutoSync();
      } catch (_) {
        persistenceError = '일정을 저장하지 못했어요. 저장 공간을 확인한 뒤 다시 저장해 주세요.';
      }
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Server changes (null deletes). [stillExpected] skips records the user
  /// edited while the sync was running.
  void applyRemote(
    Map<String, Schedule?> changes,
    bool Function(String id, Schedule? current) stillExpected,
  ) {
    final index = {
      for (var i = 0; i < _schedules.length; i++) _schedules[i].id: i,
    };
    final removed = <String>{};
    var changed = false;
    for (final MapEntry(:key, :value) in changes.entries) {
      final i = index[key];
      if (!stillExpected(key, i == null ? null : _schedules[i])) continue;
      if (value == null) {
        if (i != null) removed.add(key);
      } else if (i == null) {
        index[key] = _schedules.length;
        _schedules.add(value.normalized);
      } else {
        _schedules[i] = value.normalized;
      }
      changed = true;
    }
    if (!changed) return;
    _schedules.removeWhere((s) => removed.contains(s.id));
    if (!_disposed) notifyListeners();
    _saveAndSync(fromCloud: true);
  }

  List<Schedule> getSchedulesForDay(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day + 1);

    return _schedules.where((schedule) {
      return schedule.startTime.isBefore(dayEnd) &&
          schedule.effectiveEndTime.isAfter(dayStart);
    }).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  void _triggerAutoSync() {
    WidgetService.syncAllWidgets(store: this).catchError((e) {
      debugPrint('ScheduleStore auto-sync error: $e');
      return false;
    });
  }

  void saveSchedule(Schedule schedule) {
    schedule = schedule.normalized;
    final index = _schedules.indexWhere((item) => item.id == schedule.id);

    if (index == -1) {
      _schedules.add(schedule);
    } else {
      _schedules[index] = schedule;
    }

    notifyListeners();
    _saveAndSync();
  }

  void saveMultipleSchedules(
    List<Schedule> newSchedules, {
    Set<String> removeIds = const {},
  }) {
    if (removeIds.isNotEmpty) {
      _schedules.removeWhere((item) => removeIds.contains(item.id));
    }
    for (final original in newSchedules) {
      final schedule = original.normalized;
      final index = _schedules.indexWhere((item) => item.id == schedule.id);
      if (index == -1) {
        _schedules.add(schedule);
      } else {
        _schedules[index] = schedule;
      }
    }
    notifyListeners();
    _saveAndSync();
  }

  void replaceShiftsForDays(List<Schedule> replacements) {
    final days = replacements
        .map(
          (s) => DateTime(s.startTime.year, s.startTime.month, s.startTime.day),
        )
        .toSet();
    _schedules.removeWhere(
      (s) =>
          s.isShift &&
          days.contains(
            DateTime(s.startTime.year, s.startTime.month, s.startTime.day),
          ),
    );
    _schedules.addAll(replacements.map((s) => s.normalized));
    notifyListeners();
    _saveAndSync();
  }

  /// Shifts that start on [day], for undoing stamp/eraser edits.
  List<Schedule> shiftsStartingOn(Iterable<DateTime> days) {
    final keys = days.map(DateUtils.dateOnly).toSet();
    return _schedules
        .where(
          (s) => s.isShift && keys.contains(DateUtils.dateOnly(s.startTime)),
        )
        .toList();
  }

  /// Makes [days] contain exactly [shifts]; general schedules are untouched.
  void restoreShifts(Iterable<DateTime> days, List<Schedule> shifts) {
    final keys = days.map(DateUtils.dateOnly).toSet();
    _schedules.removeWhere(
      (s) => s.isShift && keys.contains(DateUtils.dateOnly(s.startTime)),
    );
    _schedules.addAll(shifts.map((s) => s.normalized));
    notifyListeners();
    _saveAndSync();
  }

  void deleteSchedule(String id) {
    _schedules.removeWhere((schedule) => schedule.id == id);
    notifyListeners();
    _saveAndSync();
  }

  // 특정 기간 내의 당직/교대 일정 일괄 삭제
  void clearShiftsInRange(DateTime startDate, DateTime endDate) {
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);

    _schedules.removeWhere((schedule) {
      if (!schedule.isShift) return false;
      return !schedule.startTime.isBefore(start) &&
          !schedule.startTime.isAfter(end);
    });

    notifyListeners();
    _saveAndSync();
  }

  bool hasShiftsInRange(DateTime startDate, DateTime endDate) {
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);

    return _schedules.any(
      (schedule) =>
          schedule.isShift &&
          !schedule.startTime.isBefore(start) &&
          !schedule.startTime.isAfter(end),
    );
  }

  // 기존 호환용 메서드
  void clearShiftsForMonth(int year, int month) {
    final monthStart = DateTime(year, month, 1);
    final nextMonth = DateTime(year, month + 1, 1);
    final monthEnd = nextMonth.subtract(const Duration(days: 1));
    clearShiftsInRange(monthStart, monthEnd);
  }

  bool hasShiftsForMonth(int year, int month) {
    final monthStart = DateTime(year, month, 1);
    final nextMonth = DateTime(year, month + 1, 1);
    final monthEnd = nextMonth.subtract(const Duration(days: 1));
    return hasShiftsInRange(monthStart, monthEnd);
  }
}
