import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/schedule.dart';
import '../stores/schedule_store.dart';
import '../widgets/day_dial.dart';
import '../widgets/schedule_list.dart' show isOffShift;

/// Per-device reminder preferences (not synced: each phone decides).
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.eventLead = 10,
    this.shiftLead = 60,
    this.allDay = true,
  });

  final bool enabled;

  /// Minutes before the start; null turns that kind off.
  final int? eventLead, shiftLead;

  /// All-day events notify at 09:00 on their first day.
  final bool allDay;

  static const eventChoices = <int?>[null, 0, 5, 10, 15, 30, 60];
  static const shiftChoices = <int?>[null, 30, 60, 90, 120];

  ReminderSettings copyWith({
    bool? enabled,
    int? Function()? eventLead,
    int? Function()? shiftLead,
    bool? allDay,
  }) => ReminderSettings(
    enabled: enabled ?? this.enabled,
    eventLead: eventLead == null ? this.eventLead : eventLead(),
    shiftLead: shiftLead == null ? this.shiftLead : shiftLead(),
    allDay: allDay ?? this.allDay,
  );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'eventLead': eventLead,
    'shiftLead': shiftLead,
    'allDay': allDay,
  };

  factory ReminderSettings.fromJson(Map<String, dynamic> json) {
    int? lead(String key, List<int?> allowed, int? fallback) {
      if (!json.containsKey(key)) return fallback;
      final v = (json[key] as num?)?.toInt();
      return allowed.contains(v) ? v : fallback;
    }

    return ReminderSettings(
      enabled: json['enabled'] == true,
      eventLead: lead('eventLead', eventChoices, 10),
      shiftLead: lead('shiftLead', shiftChoices, 60),
      allDay: json['allDay'] != false,
    );
  }

  static String leadLabel(int? minutes) => switch (minutes) {
    null => '없음',
    0 => '시작할 때',
    60 => '1시간 전',
    90 => '1시간 30분 전',
    120 => '2시간 전',
    final m => '$m분 전',
  };
}

class ReminderSettingsStore extends ChangeNotifier {
  ReminderSettingsStore({this.key = 'aios.reminders.v1'});
  static final instance = ReminderSettingsStore();
  final String key;
  ReminderSettings settings = const ReminderSettings();

  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    if (raw != null) {
      settings = ReminderSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      notifyListeners();
    }
  }

  Future<void> save(ReminderSettings value) async {
    final ok = await (await SharedPreferences.getInstance()).setString(
      key,
      jsonEncode(value.toJson()),
    );
    if (!ok) throw StateError('알림 설정을 저장하지 못했어요.');
    settings = value;
    notifyListeners();
  }
}

class PlannedReminder {
  const PlannedReminder({
    required this.at,
    required this.title,
    required this.body,
    required this.day,
  });
  final DateTime at;
  final String title, body;

  /// The date the reminder is about, opened when it is tapped.
  final DateTime day;

  @override
  bool operator ==(Object other) =>
      other is PlannedReminder &&
      other.at == at &&
      other.title == title &&
      other.body == body;
  @override
  int get hashCode => Object.hash(at, title, body);
}

/// iOS keeps at most 64 pending notifications per app, so only the next ones
/// are scheduled and the list is rebuilt whenever schedules change.
List<PlannedReminder> planReminders(
  Iterable<Schedule> schedules,
  ReminderSettings settings,
  DateTime now, {
  int limit = 60,
  Duration horizon = const Duration(days: 30),
}) {
  if (!settings.enabled) return const [];
  final until = now.add(horizon);
  final out = <PlannedReminder>[];
  String lead(int m) => switch (m) {
    0 => '지금',
    60 => '1시간 후',
    90 => '1시간 30분 후',
    120 => '2시간 후',
    _ => '$m분 후',
  };
  for (final s in schedules) {
    if (s.id.startsWith('life:')) continue;
    final day = DateUtils.dateOnly(s.startTime);
    final range = DayDial.rangeText(s, day);
    if (s.isShift) {
      final m = settings.shiftLead;
      if (m == null || isOffShift(s)) continue;
      out.add(
        PlannedReminder(
          at: s.startTime.subtract(Duration(minutes: m)),
          title: '${s.title} 근무',
          body: '${lead(m)} 시작 · $range',
          day: day,
        ),
      );
    } else if (s.isAllDay) {
      if (!settings.allDay) continue;
      out.add(
        PlannedReminder(
          at: day.add(const Duration(hours: 9)),
          title: s.title,
          body: '오늘 종일',
          day: day,
        ),
      );
    } else {
      final m = settings.eventLead;
      if (m == null) continue;
      out.add(
        PlannedReminder(
          at: s.startTime.subtract(Duration(minutes: m)),
          title: s.title,
          body: m == 0 ? '지금 시작 · $range' : '${lead(m)} 시작 · $range',
          day: day,
        ),
      );
    }
  }
  out.removeWhere((r) => !r.at.isAfter(now) || r.at.isAfter(until));
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.length > limit ? out.sublist(0, limit) : out;
}

/// Where planned reminders go: the OS in the app, a list in tests.
abstract class ReminderSink {
  Future<void> replaceAll(List<PlannedReminder> reminders);
}

class LocalNotificationSink implements ReminderSink {
  LocalNotificationSink._();
  static final instance = LocalNotificationSink._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Dates of tapped reminders, for opening that day.
  final taps = StreamController<DateTime>.broadcast();

  static bool get supported =>
      !kIsWeb &&
      (Platform.isIOS || Platform.isAndroid) &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> init() async {
    if (_ready || !supported) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked from 설정 when the user turns reminders on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _tapped(r.payload),
    );
    _ready = true;
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      // Let the first screen subscribe before replaying the tap.
      Future<void>.delayed(
        const Duration(milliseconds: 300),
        () => _tapped(launch!.notificationResponse?.payload),
      );
    }
  }

  void _tapped(String? payload) {
    final day = payload == null ? null : DateTime.tryParse(payload);
    if (day != null) taps.add(day);
  }

  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    if (Platform.isIOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true) ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      '일정 알림',
      channelDescription: '일정과 근무 시작 전 알림',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(threadIdentifier: 'reminders'),
  );

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    if (!supported) return;
    await init();
    await _plugin.cancelAll();
    for (var i = 0; i < reminders.length; i++) {
      final r = reminders[i];
      await _plugin.zonedSchedule(
        i + 1,
        r.title,
        r.body,
        tz.TZDateTime.from(r.at.toUtc(), tz.UTC),
        _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: DateUtils.dateOnly(r.day).toIso8601String(),
      );
    }
  }
}

/// Keeps the OS's pending reminders in step with schedules and settings.
class ReminderScheduler {
  ReminderScheduler({
    required this.store,
    required this.settings,
    required this.sink,
    DateTime Function()? clock,
    this.debounce = const Duration(seconds: 1),
  }) : clock = clock ?? DateTime.now {
    store.addListener(_soon);
    settings.addListener(_soon);
  }

  final ScheduleStore store;
  final ReminderSettingsStore settings;
  final ReminderSink sink;
  final DateTime Function() clock;
  final Duration debounce;
  Timer? _timer;
  List<PlannedReminder>? _last;
  Future<void> _pending = Future.value();

  void _soon() {
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(refresh()));
  }

  /// Also called on launch and when the app comes back to the foreground,
  /// so the 30-day window keeps moving.
  Future<void> refresh() {
    _timer?.cancel();
    return _pending = _pending.then((_) async {
      final plan = planReminders(store.schedules, settings.settings, clock());
      if (listEquals(plan, _last)) return;
      try {
        await sink.replaceAll(plan);
        _last = plan;
      } catch (e) {
        debugPrint('Reminder scheduling failed: $e');
      }
    });
  }

  void dispose() {
    _timer?.cancel();
    store.removeListener(_soon);
    settings.removeListener(_soon);
  }
}
