import 'package:flutter/material.dart' show DateUtils;

import '../../models/schedule.dart';
import '../../models/shift_type.dart';
import '../../widgets/schedule_list.dart' show isOffShift;

int _int(Object? v, int fallback, {int min = 0, int max = 1 << 40}) =>
    ((v as num?)?.toInt() ?? fallback).clamp(min, max);

/// What the base amount means.
enum PayBasis {
  hourly('시급'),
  monthly('월급'),
  annual('연봉');

  const PayBasis(this.label);
  final String label;
}

/// How an extra for night or weekend work is paid.
enum PremiumMode {
  none('없음'),
  rate('가산율'),
  perHour('시간당'),
  perShift('1회당');

  const PremiumMode(this.label);
  final String label;
}

/// An extra for night or weekend work: a percentage of the hourly rate,
/// a fixed amount per hour, or a fixed amount per shift.
class Premium {
  const Premium(this.mode, [this.value = 0]);
  static const off = Premium(PremiumMode.none);
  static const legal = Premium(PremiumMode.rate, 50);

  final PremiumMode mode;

  /// Percent for [PremiumMode.rate], won otherwise.
  final int value;

  bool get active => mode != PremiumMode.none && value > 0;

  int amount({
    required int minutes,
    required int shifts,
    required double rate,
  }) => !active
      ? 0
      : switch (mode) {
          PremiumMode.rate => (minutes / 60 * rate * value / 100).round(),
          PremiumMode.perHour => (minutes / 60 * value).round(),
          PremiumMode.perShift => shifts * value,
          PremiumMode.none => 0,
        };

  Map<String, Object?> toJson() => {'mode': mode.name, 'value': value};

  static Premium fromJson(Object? json, Premium fallback) {
    if (json is! Map) return fallback;
    final mode = PremiumMode.values
        .where((m) => m.name == json['mode'])
        .firstOrNull;
    if (mode == null) return fallback;
    return Premium(
      mode,
      _int(json['value'], 0, max: mode == PremiumMode.rate ? 1000 : 10000000),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Premium && other.mode == mode && other.value == value;

  @override
  int get hashCode => Object.hash(mode, value);
}

/// How pay is estimated. Workplaces differ, so the basis (hourly, monthly,
/// yearly), night and weekend extras and breaks are all set by the user.
class PaySettings {
  const PaySettings({
    this.basis = PayBasis.hourly,
    this.amount = 0,
    this.ordinaryHourly,
    this.monthlyHours = 209,
    this.night = Premium.legal,
    this.nightStart = 22,
    this.nightEnd = 6,
    this.weekend = Premium.off,
    this.breakMinutes,
    this.allowances = const {},
    this.payday = 25,
    this.paidNextMonth = true,
  });

  final PayBasis basis;

  /// Pre-tax hourly wage, monthly salary or annual salary, by [basis].
  final int amount;

  /// Hourly rate used for extras on a monthly or yearly salary. null works
  /// it out from the salary and [monthlyHours].
  final int? ordinaryHourly;

  /// Paid hours a month (209 is the usual full-time figure in Korea).
  final int monthlyHours;

  final Premium night;

  /// Night hours, e.g. 22 → 6 (the legal window).
  final int nightStart, nightEnd;

  /// For shifts starting on Saturday or Sunday.
  final Premium weekend;

  /// Unpaid break per shift; null follows the legal minimum
  /// (30 min from 4 h, 60 min from 8 h).
  final int? breakMinutes;

  /// Fixed amount per shift, by shift type id.
  final Map<String, int> allowances;

  final int payday;
  final bool paidNextMonth;

  bool get configured => amount > 0 || allowances.values.any((v) => v > 0);

  /// Monthly salary before extras (0 for hourly pay).
  int get monthlyBase => switch (basis) {
    PayBasis.hourly => 0,
    PayBasis.monthly => amount,
    PayBasis.annual => (amount / 12).round(),
  };

  /// Hourly rate worked out from the salary.
  double get derivedHourly => basis == PayBasis.hourly
      ? amount.toDouble()
      : monthlyHours <= 0
      ? 0
      : monthlyBase / monthlyHours;

  /// Hourly rate that percentage extras are based on.
  double get hourlyRate => basis == PayBasis.hourly
      ? amount.toDouble()
      : (ordinaryHourly?.toDouble() ?? derivedHourly);

  PaySettings copyWith({
    PayBasis? basis,
    int? amount,
    int? Function()? ordinaryHourly,
    int? monthlyHours,
    Premium? night,
    int? nightStart,
    int? nightEnd,
    Premium? weekend,
    int? Function()? breakMinutes,
    Map<String, int>? allowances,
    int? payday,
    bool? paidNextMonth,
  }) => PaySettings(
    basis: basis ?? this.basis,
    amount: amount ?? this.amount,
    ordinaryHourly: ordinaryHourly == null
        ? this.ordinaryHourly
        : ordinaryHourly(),
    monthlyHours: monthlyHours ?? this.monthlyHours,
    night: night ?? this.night,
    nightStart: nightStart ?? this.nightStart,
    nightEnd: nightEnd ?? this.nightEnd,
    weekend: weekend ?? this.weekend,
    breakMinutes: breakMinutes == null ? this.breakMinutes : breakMinutes(),
    allowances: allowances ?? this.allowances,
    payday: payday ?? this.payday,
    paidNextMonth: paidNextMonth ?? this.paidNextMonth,
  );

  Map<String, Object?> toJson() => {
    'basis': basis.name,
    'amount': amount,
    'ordinaryHourly': ordinaryHourly,
    'monthlyHours': monthlyHours,
    'night': night.toJson(),
    'nightStart': nightStart,
    'nightEnd': nightEnd,
    'weekend': weekend.toJson(),
    'breakMinutes': breakMinutes,
    'allowances': allowances,
    'payday': payday,
    'paidNextMonth': paidNextMonth,
  };

  factory PaySettings.fromJson(Map json) {
    final brk = (json['breakMinutes'] as num?)?.toInt();
    var basis = PayBasis.values
        .where((b) => b.name == json['basis'])
        .firstOrNull;
    var amount = _int(json['amount'], 0, max: 100000000000);
    // Settings saved before the basis existed.
    if (basis == null) {
      final wage = _int(json['hourlyWage'], 0, max: 10000000);
      final base = _int(json['basePay'], 0, max: 1000000000);
      basis = wage == 0 && base > 0 ? PayBasis.monthly : PayBasis.hourly;
      amount = basis == PayBasis.monthly ? base : wage;
    }
    final ordinary = (json['ordinaryHourly'] as num?)?.toInt();
    return PaySettings(
      basis: basis,
      amount: amount,
      ordinaryHourly: ordinary == null || ordinary <= 0
          ? null
          : ordinary.clamp(1, 10000000),
      monthlyHours: _int(json['monthlyHours'], 209, min: 1, max: 744),
      night: json.containsKey('night')
          ? Premium.fromJson(json['night'], Premium.legal)
          : json['nightPremium'] == false
          ? Premium.off
          : Premium.legal,
      nightStart: _int(json['nightStart'], 22, max: 23),
      nightEnd: _int(json['nightEnd'], 6, max: 23),
      weekend: json.containsKey('weekend')
          ? Premium.fromJson(json['weekend'], Premium.off)
          : json['weekendPremium'] == true
          ? Premium.legal
          : Premium.off,
      breakMinutes: brk?.clamp(0, 720),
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
    required this.nightShifts,
    required this.weekendMinutes,
    required this.weekendShifts,
    required this.base,
    required this.hourly,
    required this.night,
    required this.weekend,
    required this.allowances,
  });
  final int shifts, workedMinutes;
  final int nightMinutes, nightShifts, weekendMinutes, weekendShifts;
  final int base, hourly, night, weekend, allowances;
  int get total => base + hourly + night + weekend + allowances;
}

int _overlap(DateTime a0, DateTime a1, DateTime b0, DateTime b1) {
  final s = a0.isAfter(b0) ? a0 : b0;
  final e = a1.isBefore(b1) ? a1 : b1;
  return e.isAfter(s) ? e.difference(s).inMinutes : 0;
}

/// Minutes of [s] inside the night window, 22:00 to 06:00 unless given.
int nightMinutesOf(Schedule s, {int start = 22, int end = 6}) {
  if (start == end) return 0;
  final shiftEnd = s.effectiveEndTime;
  var total = 0;
  for (
    var day = DateUtils.dateOnly(s.startTime).subtract(const Duration(days: 1));
    day.isBefore(shiftEnd);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    total += _overlap(
      s.startTime,
      shiftEnd,
      DateTime(day.year, day.month, day.day, start),
      DateTime(day.year, day.month, day.day + (end < start ? 1 : 0), end),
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
  var worked = 0, night = 0, nightShifts = 0, weekend = 0, weekendShifts = 0;
  var allowances = 0;
  final shifts = workShiftsIn(month, schedules, byId);
  for (final s in shifts) {
    final length = s.effectiveEndTime.difference(s.startTime).inMinutes;
    final w = (length - breakFor(length, p.breakMinutes)).clamp(0, length);
    worked += w;
    final n = nightMinutesOf(s, start: p.nightStart, end: p.nightEnd);
    if (n > 0) nightShifts++;
    night += n > w ? w : n;
    if (s.startTime.weekday >= DateTime.saturday) {
      weekend += w;
      weekendShifts++;
    }
    allowances += p.allowances[s.shiftTypeId] ?? 0;
  }
  final rate = p.hourlyRate;
  return PayEstimate(
    shifts: shifts.length,
    workedMinutes: worked,
    nightMinutes: night,
    nightShifts: nightShifts,
    weekendMinutes: weekend,
    weekendShifts: weekendShifts,
    base: p.monthlyBase,
    hourly: p.basis == PayBasis.hourly ? (worked / 60 * p.amount).round() : 0,
    night: p.night.amount(minutes: night, shifts: nightShifts, rate: rate),
    weekend: p.weekend.amount(
      minutes: weekend,
      shifts: weekendShifts,
      rate: rate,
    ),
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
