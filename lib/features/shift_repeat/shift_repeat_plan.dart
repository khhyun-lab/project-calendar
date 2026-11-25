import '../../models/schedule.dart';
import '../../models/shift_type.dart';

class ShiftRepeatPlan {
  static DateTime endAfterMonths(DateTime start, int months) {
    final target = DateTime(start.year, start.month + months);
    final last = DateTime(target.year, target.month + 1, 0).day;
    final anniversary = DateTime(
      target.year,
      target.month,
      start.day.clamp(1, last),
    );
    return DateTime(anniversary.year, anniversary.month, anniversary.day - 1);
  }

  static List<Schedule> generate({
    required DateTime start,
    required DateTime end,
    required List<ShiftType> pattern,
    int? intervalDays,
  }) {
    final cycle = intervalDays ?? pattern.length;
    if (pattern.isEmpty || cycle < pattern.length || cycle > 366) {
      throw ArgumentError('반복 주기는 패턴 길이 이상, 366일 이하로 입력해 주세요.');
    }
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    if (last.isBefore(first) ||
        last.isAfter(DateTime(first.year + 3, first.month, first.day))) {
      throw ArgumentError('기간은 최대 3년까지 정할 수 있어요.');
    }
    final result = <Schedule>[];
    var offset = 0;
    for (
      var date = first;
      !date.isAfter(last);
      date = DateTime(first.year, first.month, first.day + ++offset)
    ) {
      final index = offset % cycle;
      if (index < pattern.length) result.add(pattern[index].scheduleOn(date));
    }
    return result;
  }
}
