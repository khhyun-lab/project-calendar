import 'package:flutter/material.dart' show DateUtils;

import '../../models/schedule.dart';
import '../../models/shift_type.dart';
import '../../widgets/schedule_list.dart' show isOffShift;

int _int(Object? v, int fallback, {int min = 0, int max = 1 << 40}) =>
    ((v as num?)?.toInt() ?? fallback).clamp(min, max);

/// How pay is estimated. Both an hourly wage and a monthly base with
/// per-shift allowances are supported, since hospitals and factories differ.
class PaySettings {
  const PaySettings({
    this.hourlyWage = 0,
    this.basePay = 0,
    this.nightPremium = true,
    this.weekendPremium = false,
    this.breakMinutes,
    this.allowances = const {},
    this.payday = 25,
    this.paidNextMonth = true,
  });

  final int hourlyWage, basePay;

  /// +50% for hours between 22:00 and 06:00.
  final bool nightPremium;

  /// +50% for shifts starting on Saturday or Sunday.
  final bool weekendPremium;

  /// Unpaid break per shift; null follows the legal minimum
  /// (30 min from 4 h, 60 min from 8 h).
  final int? breakMinutes;

  /// Fixed amount per shift, by shift type id.
  final Map<String, int> allowances;

  final int payday;
  final bool paidNextMonth;

  bool get configured =>
      hourlyWage > 0 || basePay > 0 || allowances.values.any((v) => v > 0);

  static const breakChoices = <int?>[null, 0, 30, 60, 90, 120];

  PaySettings copyWith({
    int? hourlyWage,
    int? basePay,
    bool? nightPremium,
    bool? weekendPremium,
    int? Function()? breakMinutes,
    Map<String, int>? allowances,
    int? payday,
    bool? paidNextMonth,
  }) => PaySettings(
    hourlyWage: hourlyWage ?? this.hourlyWage,
    basePay: basePay ?? this.basePay,
    nightPremium: nightPremium ?? this.nightPremium,
    weekendPremium: weekendPremium ?? this.weekendPremium,
    breakMinutes: breakMinutes == null ? this.breakMinutes : breakMinutes(),
    allowances: allowances ?? this.allowances,
    payday: payday ?? this.payday,
    paidNextMonth: paidNextMonth ?? this.paidNextMonth,
  );

  Map<String, Object?> toJson() => {
    'hourlyWage': hourlyWage,
    'basePay': basePay,
    'nightPremium': nightPremium,
    'weekendPremium': weekendPremium,
    'breakMinutes': breakMinutes,
    'allowances': allowances,
    'payday': payday,
    'paidNextMonth': paidNextMonth,
  };

  factory PaySettings.fromJson(Map json) {
    final brk = (json['breakMinutes'] as num?)?.toInt();
    return PaySettings(
      hourlyWage: _int(json['hourlyWage'], 0, max: 10000000),
      basePay: _int(json['basePay'], 0, max: 1000000000),
      nightPremium: json['nightPremium'] != false,
      weekendPremium: json['weekendPremium'] == true,
      breakMinutes: breakChoices.contains(brk) ? brk : null,
      allowances: {
        for (final e in ((json['allowances'] as Map?) ?? const {}).entries)
          if (e.value is num && (e.value as num) > 0)
            '${e.key}': _int(e.value, 0, max: 100000000),
      },
      payday: _int(json['payday'], 25, min: 1, max: 31),
      paidNextMonth: json['paidNextMonth'] != false,
    );
  }
}

class PayEstimate {
  const PayEstimate({
    required this.shifts,
    required this.workedMinutes,
    required this.nightMinutes,
    required this.weekendMinutes,
    required this.base,
    required this.hourly,
    required this.night,
    required this.weekend,
    required this.allowances,
  });
  final int shifts, workedMinutes, nightMinutes, weekendMinutes;
  final int base, hourly, night, weekend, allowances;
  int get total => base + hourly + night + weekend + allowances;
}

int _overlap(DateTime a0, DateTime a1, DateTime b0, DateTime b1) {
  final s = a0.isAfter(b0) ? a0 : b0;
  final e = a1.isBefore(b1) ? a1 : b1;
  return e.isAfter(s) ? e.difference(s).inMinutes : 0;
}

/// Minutes of [s] between 22:00 and 06:00.
int nightMinutesOf(Schedule s) {
  final end = s.effectiveEndTime;
  var total = 0;
  for (
    var day = DateUtils.dateOnly(s.startTime).subtract(const Duration(days: 1));
    day.isBefore(end);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    total += _overlap(
      s.startTime,
      end,
      DateTime(day.year, day.month, day.day, 22),
      DateTime(day.year, day.month, day.day + 1, 6),
    );
  }
  return total;
}

int breakFor(int minutes, int? setting) =>
    setting ?? (minutes >= 480 ? 60 : (minutes >= 240 ? 30 : 0));

/// Shifts that count as paid work in [month] (by start date). Days off and
/// leave are left out.
List<Schedule> workShiftsIn(
  DateTime month,
  Iterable<Schedule> schedules,
  Map<String, ShiftType> types,
) => [
  for (final s in schedules)
    if (s.isShift &&
        s.startTime.year == month.year &&
        s.startTime.month == month.month &&
        !isOffShift(s) &&
        (types[s.shiftTypeId]?.leaveDays ?? 0) == 0 &&
        types[s.shiftTypeId]?.isOff != true)
      s,
];

PayEstimate estimatePay(
  DateTime month,
  Iterable<Schedule> schedules,
  List<ShiftType> types,
  PaySettings p,
) {
  final byId = {for (final t in types) t.id: t};
  var worked = 0, night = 0, weekend = 0, allowances = 0;
  final shifts = workShiftsIn(month, schedules, byId);
  for (final s in shifts) {
    final length = s.effectiveEndTime.difference(s.startTime).inMinutes;
    final w = (length - breakFor(length, p.breakMinutes)).clamp(0, length);
    worked += w;
    final n = nightMinutesOf(s);
    night += n > w ? w : n;
    if (s.startTime.weekday >= DateTime.saturday) weekend += w;
    allowances += p.allowances[s.shiftTypeId] ?? 0;
  }
  int won(int minutes, double rate) =>
      (minutes / 60 * p.hourlyWage * rate).round();
  return PayEstimate(
    shifts: shifts.length,
    workedMinutes: worked,
    nightMinutes: night,
    weekendMinutes: weekend,
    base: p.basePay,
    hourly: won(worked, 1),
    night: p.nightPremium ? won(night, 0.5) : 0,
    weekend: p.weekendPremium ? won(weekend, 0.5) : 0,
    allowances: allowances,
  );
}

/// Annual leave: a yearly allowance that resets in [startMonth].
class LeaveSettings {
  const LeaveSettings({this.totalDays = 15, this.startMonth = 1});
  final double totalDays;
  final int startMonth;

  Map<String, Object?> toJson() => {
    'totalDays': totalDays,
    'startMonth': startMonth,
  };

  factory LeaveSettings.fromJson(Map json) => LeaveSettings(
    totalDays: ((json['totalDays'] as num?)?.toDouble() ?? 15).clamp(0, 365),
    startMonth: _int(json['startMonth'], 1, min: 1, max: 12),
  );

  /// The leave year containing [day]: [start, end).
  (DateTime, DateTime) periodOf(DateTime day) {
    var start = DateTime(day.year, startMonth);
    if (start.isAfter(day)) start = DateTime(day.year - 1, startMonth);
    return (start, DateTime(start.year + 1, startMonth));
  }
}

class LeaveUsage {
  const LeaveUsage(this.start, this.end, this.used, this.total, this.days);
  final DateTime start, end;
  final double used, total;

  /// Each leave day in the period, with how much it used.
  final List<(Schedule, double)> days;
  double get remaining => total - used;
}

LeaveUsage leaveUsage(
  DateTime today,
  Iterable<Schedule> schedules,
  List<ShiftType> types,
  LeaveSettings settings,
) {
  final (start, end) = settings.periodOf(today);
  final byId = {for (final t in types) t.id: t};
  final days = <(Schedule, double)>[];
  for (final s in schedules) {
    final amount = byId[s.shiftTypeId]?.leaveDays ?? 0;
    if (!s.isShift || amount == 0) continue;
    if (s.startTime.isBefore(start) || !s.startTime.isBefore(end)) continue;
    days.add((s, amount));
  }
  days.sort((a, b) => a.$1.startTime.compareTo(b.$1.startTime));
  final used = days.fold<double>(0, (sum, d) => sum + d.$2);
  return LeaveUsage(start, end, used, settings.totalDays, days);
}

/// A note that a shift was traded with a colleague.
class ShiftSwap {
  const ShiftSwap({
    required this.id,
    required this.date,
    required this.before,
    required this.after,
    this.partner = '',
    this.note = '',
  });
  final String id;
  final DateTime date;
  final String before, after, partner, note;

  Map<String, Object?> toJson() => {
    'id': id,
    'date':
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    'before': before,
    'after': after,
    'partner': partner,
    'note': note,
  };

  static ShiftSwap? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = DateTime.tryParse('${json['date']}');
    final id = json['id'];
    if (date == null || id is! String || id.isEmpty) return null;
    String text(String k, int max) {
      final v = json[k];
      final s = v is String ? v.trim() : '';
      return s.length > max ? s.substring(0, max) : s;
    }

    return ShiftSwap(
      id: id,
      date: DateUtils.dateOnly(date),
      before: text('before', 40),
      after: text('after', 40),
      partner: text('partner', 40),
      note: text('note', 200),
    );
  }
}
