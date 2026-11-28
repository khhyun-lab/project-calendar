import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../models/schedule.dart';
import '../stores/schedule_store.dart';
import '../widgets/schedule_list.dart' show isOffShift;

/// The device calendar, behind an interface so tests need no plugin.
abstract class CalendarGateway {
  /// [ask] shows the system prompt when access was never decided.
  Future<bool> permission({bool ask = true});
  Future<List<Calendar>> calendars();
  Future<String?> createCalendar(String name);
  Future<String?> upsert(Event event);
  Future<bool> delete(String calendarId, String eventId);
  Future<Location> location();
}

class DeviceCalendarGateway implements CalendarGateway {
  final _plugin = DeviceCalendarPlugin();
  Location? _location;

  @override
  Future<bool> permission({bool ask = true}) async {
    final has = await _plugin.hasPermissions();
    if (has.isSuccess && has.data == true) return true;
    if (!ask) return false;
    final asked = await _plugin.requestPermissions();
    return asked.isSuccess && asked.data == true;
  }

  @override
  Future<List<Calendar>> calendars() async =>
      (await _plugin.retrieveCalendars()).data?.toList() ?? const [];

  @override
  Future<String?> createCalendar(String name) async =>
      (await _plugin.createCalendar(name)).data;

  @override
  Future<String?> upsert(Event event) async =>
      (await _plugin.createOrUpdateEvent(event))?.data;

  @override
  Future<bool> delete(String calendarId, String eventId) async =>
      (await _plugin.deleteEvent(calendarId, eventId)).data == true;

  @override
  Future<Location> location() async {
    if (_location case final l?) return l;
    tzdata.initializeTimeZones();
    try {
      final id = (await FlutterTimezone.getLocalTimezone()).identifier;
      return _location = getLocation(id);
    } catch (_) {
      return _location = getLocation('Asia/Seoul');
    }
  }
}

class ExportSettings {
  const ExportSettings({
    this.calendarId,
    this.shifts = true,
    this.events = true,
    this.months = 3,
    this.auto = false,
  });
  final String? calendarId;
  final bool shifts, events, auto;
  final int months;

  static const monthChoices = [3, 6, 12];

  Map<String, Object?> toJson() => {
    'calendarId': calendarId,
    'shifts': shifts,
    'events': events,
    'months': months,
    'auto': auto,
  };

  factory ExportSettings.fromJson(Map json) => ExportSettings(
    calendarId: json['calendarId'] as String?,
    shifts: json['shifts'] != false,
    events: json['events'] != false,
    months: monthChoices.contains(json['months']) ? json['months'] as int : 3,
    auto: json['auto'] == true,
  );
}

class ExportResult {
  const ExportResult(this.added, this.updated, this.removed, this.failed);
  final int added, updated, removed, failed;
  bool get unchanged => added + updated + removed + failed == 0;

  String get message {
    if (unchanged) return '기기 캘린더가 이미 최신이에요';
    final parts = [
      if (added > 0) '$added개 추가',
      if (updated > 0) '$updated개 수정',
      if (removed > 0) '$removed개 삭제',
    ];
    final done = parts.isEmpty ? '' : '기기 캘린더에 ${parts.join(', ')}했어요';
    if (failed == 0) return done;
    return [if (done.isNotEmpty) done, '$failed개는 내보내지 못했어요'].join(' · ');
  }
}

/// One-way copy of AIOS schedules into a device calendar. Events it made are
/// remembered, so running again updates or removes them instead of adding
/// duplicates; events the user made in that calendar are never touched.
class CalendarExporter {
  CalendarExporter({CalendarGateway? gateway, this.prefix = 'aios.export'})
    : gateway = gateway ?? DeviceCalendarGateway();
  final CalendarGateway gateway;
  final String prefix;

  String get _settingsKey => '$prefix.settings.v1';
  String _mapKey(String calendarId) => '$prefix.map.v1.$calendarId';

  Future<ExportSettings> settings() async {
    final raw = (await SharedPreferences.getInstance()).getString(_settingsKey);
    if (raw == null) return const ExportSettings();
    try {
      return ExportSettings.fromJson(jsonDecode(raw) as Map);
    } catch (_) {
      return const ExportSettings();
    }
  }

  Future<void> saveSettings(ExportSettings value) async =>
      (await SharedPreferences.getInstance()).setString(
        _settingsKey,
        jsonEncode(value.toJson()),
      );

  /// schedule id → (event id, fingerprint of what was written).
  Future<Map<String, (String, String)>> _map(String calendarId) async {
    final raw = (await SharedPreferences.getInstance()).getString(
      _mapKey(calendarId),
    );
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          '${e.key}': ('${e.value[0]}', '${e.value[1]}'),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveMap(
    String calendarId,
    Map<String, (String, String)> map,
  ) async => (await SharedPreferences.getInstance()).setString(
    _mapKey(calendarId),
    jsonEncode({
      for (final e in map.entries) e.key: [e.value.$1, e.value.$2],
    }),
  );

  /// Device event ids AIOS created, so importing skips them.
  Future<Set<String>> exportedEventIds() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = <String>{};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith('$prefix.map.v1.')) continue;
      try {
        for (final v in (jsonDecode(prefs.getString(key)!) as Map).values) {
          ids.add('${v[0]}');
        }
      } catch (_) {}
    }
    return ids;
  }

  static bool exportable(Schedule s, ExportSettings settings) {
    if (s.id.startsWith('imported_') || s.id.startsWith('life:')) return false;
    return s.isShift ? settings.shifts : settings.events;
  }

  /// What the device event should look like. All-day events end at 23:59 of
  /// their last day, which is how the system Calendar stores them.
  static ({String title, DateTime start, DateTime end, bool allDay}) shape(
    Schedule s,
  ) {
    final n = s.normalized;
    if (isOffShift(n)) {
      final day = DateUtils.dateOnly(n.startTime);
      return (
        title: n.title,
        start: day,
        end: day.add(const Duration(hours: 23, minutes: 59)),
        allDay: true,
      );
    }
    if (n.isAllDay) {
      return (
        title: n.title,
        start: n.startTime,
        end: n.endTime.subtract(const Duration(minutes: 1)),
        allDay: true,
      );
    }
    return (
      title: n.isShift ? '${n.title} 근무' : n.title,
      start: n.startTime,
      end: n.endTime,
      allDay: false,
    );
  }

  static String fingerprint(Schedule s) {
    final e = shape(s);
    return jsonEncode([
      e.title,
      e.start.toIso8601String(),
      e.end.toIso8601String(),
      e.allDay,
    ]);
  }

  Future<ExportResult> run(
    Iterable<Schedule> schedules,
    ExportSettings settings, {
    DateTime? now,
  }) async {
    final calendarId = settings.calendarId;
    if (calendarId == null) return const ExportResult(0, 0, 0, 0);
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    final from = DateTime(today.year, today.month);
    final to = DateTime(today.year, today.month + settings.months);
    bool inRange(Schedule s) =>
        s.startTime.isBefore(to) && s.normalized.endTime.isAfter(from);

    final location = await gateway.location();
    final map = await _map(calendarId);
    final wanted = {
      for (final s in schedules)
        if (exportable(s, settings) && inRange(s)) s.id: s,
    };
    var added = 0, updated = 0, removed = 0, failed = 0;
    for (final s in wanted.values) {
      final mark = fingerprint(s);
      final known = map[s.id];
      if (known?.$2 == mark) continue;
      final e = shape(s);
      final id = await gateway.upsert(
        Event(
          calendarId,
          eventId: known?.$1,
          title: e.title,
          start: TZDateTime.from(e.start, location),
          end: TZDateTime.from(e.end, location),
          allDay: e.allDay,
          description: 'AIOS에서 내보낸 일정',
        ),
      );
      if (id == null || id.isEmpty) {
        failed++;
        continue;
      }
      map[s.id] = (id, mark);
      if (known == null) {
        added++;
      } else {
        updated++;
      }
    }
    // Remove events whose schedule was deleted or no longer exported.
    // Older events outside the window stay as they are.
    final byId = {for (final s in schedules) s.id: s};
    for (final entry in map.entries.toList()) {
      if (wanted.containsKey(entry.key)) continue;
      final s = byId[entry.key];
      if (s != null && !inRange(s) && exportable(s, settings)) continue;
      if (s == null) {
        // Deleted: only remove if it was in the window we manage.
        final start = DateTime.tryParse(
          (jsonDecode(entry.value.$2) as List)[1] as String,
        );
        if (start != null && (start.isBefore(from) || !start.isBefore(to))) {
          continue;
        }
      }
      if (await gateway.delete(calendarId, entry.value.$1)) {
        map.remove(entry.key);
        removed++;
      } else {
        failed++;
      }
    }
    await _saveMap(calendarId, map);
    return ExportResult(added, updated, removed, failed);
  }
}

/// Re-exports shortly after schedules change, when the user turned on
/// automatic export. Never asks for permission by itself.
class AutoExporter {
  AutoExporter({
    required this.store,
    CalendarExporter? exporter,
    this.debounce = const Duration(seconds: 3),
  }) : exporter = exporter ?? CalendarExporter() {
    store.addListener(_soon);
  }

  final ScheduleStore store;
  final CalendarExporter exporter;
  final Duration debounce;
  Timer? _timer;
  Future<void> _running = Future.value();

  static bool get supported =>
      !kIsWeb &&
      (Platform.isIOS || Platform.isAndroid) &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  void _soon() {
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(runNow()));
  }

  Future<void> runNow() => _running = _running.then((_) async {
    try {
      final settings = await exporter.settings();
      if (!settings.auto || settings.calendarId == null) return;
      if (!await exporter.gateway.permission(ask: false)) return;
      await store.saved;
      await exporter.run(store.schedules, settings);
    } catch (e) {
      debugPrint('Calendar export failed: $e');
    }
  });

  void dispose() {
    _timer?.cancel();
    store.removeListener(_soon);
  }
}
