import 'package:flutter/material.dart' show DateUtils;

import '../../models/schedule.dart';

enum RepeatFrequency {
  daily('매일'),
  weekly('매주'),
  biweekly('2주마다'),
  monthly('매월'),
  yearly('매년');

  const RepeatFrequency(this.label);
  final String label;
}

/// Repeats are stored as ordinary events (sync, widgets and the dial need
/// no changes). Their ids carry the series: `rep_<series>_<yyyymmdd>`.
class RepeatRule {
  const RepeatRule(this.frequency, this.until);
  final RepeatFrequency frequency;

  /// Last day an occurrence may start on (inclusive).
  final DateTime until;

  static const maxSpan = Duration(days: 366 * 2);
  static const maxCount = 800;

  static DateTime defaultUntil(DateTime start) {
    final d = DateUtils.dateOnly(start);
    return DateTime(d.year, d.month + 6, d.day);
  }
}

final _seriesId = RegExp(r'^rep_(\d+)_\d{8}$');

String? seriesOf(String id) => _seriesId.firstMatch(id)?.group(1);

String _occurrenceId(String series, DateTime day) =>
    'rep_${series}_${day.year.toString().padLeft(4, '0')}'
    '${day.month.toString().padLeft(2, '0')}'
    '${day.day.toString().padLeft(2, '0')}';

/// [first] moved to [day], keeping its time of day and length in calendar
/// terms (an overnight event still ends the next morning).
Schedule _placedOn(Schedule first, DateTime day, String id) {
  final s = first.normalized;
  final endDays = DateUtils.dateOnly(s.endTime)
      .difference(DateUtils.dateOnly(s.startTime))
      .inDays;
  return Schedule(
    id: id,
    title: s.title,
    displayText: s.displayText,
    startTime: DateTime(
      day.year,
      day.month,
      day.day,
      s.startTime.hour,
      s.startTime.minute,
    ),
    endTime: DateTime(
      day.year,
      day.month,
      day.day + endDays,
      s.endTime.hour,
      s.endTime.minute,
    ),
    colorIndex: s.colorIndex,
    customColorValue: s.customColorValue,
  );
}

DateTime? _nth(DateTime start, RepeatFrequency f, int i) {
  switch (f) {
    case RepeatFrequency.daily:
      return DateTime(start.year, start.month, start.day + i);
    case RepeatFrequency.weekly:
      return DateTime(start.year, start.month, start.day + 7 * i);
    case RepeatFrequency.biweekly:
      return DateTime(start.year, start.month, start.day + 14 * i);
    case RepeatFrequency.monthly:
      final d = DateTime(start.year, start.month + i, start.day);
      // No 31st this month: skip it, like the system Calendar.
      return d.day == start.day ? d : null;
    case RepeatFrequency.yearly:
      final d = DateTime(start.year + i, start.month, start.day);
      return d.day == start.day ? d : null;
  }
}

/// All occurrences from [first]'s date through [rule.until].
List<Schedule> expandRepeat(Schedule first, RepeatRule rule, {String? series}) {
  series ??= DateTime.now().microsecondsSinceEpoch.toString();
  final startDay = DateUtils.dateOnly(first.startTime);
  var until = DateUtils.dateOnly(rule.until);
  final cap = startDay.add(RepeatRule.maxSpan);
  if (until.isAfter(cap)) until = cap;
  final out = <Schedule>[];
  for (var i = 0; out.length < RepeatRule.maxCount; i++) {
    final day = _nth(startDay, rule.frequency, i);
    if (day == null) continue;
    if (day.isAfter(until)) break;
    out.add(_placedOn(first, day, _occurrenceId(series, day)));
  }
  return out;
}

/// The occurrences of [original]'s series from it onward.
List<Schedule> followingInSeries(Iterable<Schedule> all, Schedule original) {
  final series = seriesOf(original.id);
  if (series == null) return [original];
  return all
      .where(
        (s) =>
            seriesOf(s.id) == series &&
            !s.startTime.isBefore(original.startTime),
      )
      .toList()
    ..sort((a, b) => a.startTime.compareTo(b.startTime));
}

/// Applies the edit of [original] into [edited] to every following
/// occurrence: same title and colour, same time of day and length, and the
/// same number of days moved if the date changed.
List<Schedule> applyToFollowing(
  Iterable<Schedule> all,
  Schedule original,
  Schedule edited,
) {
  final shift = DateUtils.dateOnly(edited.startTime)
      .difference(DateUtils.dateOnly(original.startTime))
      .inDays;
  return [
    for (final s in followingInSeries(all, original))
      _placedOn(
        edited,
        DateTime(s.startTime.year, s.startTime.month, s.startTime.day + shift),
        s.id,
      ),
  ];
}
