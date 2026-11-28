import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../features/event_repeat/event_repeat.dart';

import '../models/schedule.dart';
import '../theme/app_style.dart';
import 'schedule_editor_sheet.dart';
import '../stores/schedule_store.dart';

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

bool isOffShift(Schedule s) {
  final end = s.effectiveEndTime;
  return s.isShift &&
      s.startTime.hour == 0 &&
      s.startTime.minute == 0 &&
      end.hour == 23 &&
      end.minute == 59;
}

/// Times outside [day] carry their date, so overnight and multi-day events
/// read correctly on every day they cover.
String scheduleTimeText(Schedule s, DateTime day) {
  final end = s.effectiveEndTime;
  if (isOffShift(s)) return '휴무';
  if (s.isAllDay) {
    final last = end.subtract(const Duration(days: 1));
    return DateUtils.isSameDay(s.startTime, last)
        ? '종일'
        : '종일 · ${s.startTime.month}/${s.startTime.day}–${last.month}/${last.day}';
  }
  String label(DateTime t) =>
      DateUtils.isSameDay(t, day) ? _hm(t) : '${t.month}/${t.day} ${_hm(t)}';
  return '${label(s.startTime)}–${label(end)}';
}

/// Opens the editor for [schedule] (or a new one on [day]) and saves the result.
Future<void> editSchedule(
  BuildContext context,
  ScheduleStore store, {
  required DateTime day,
  Schedule? schedule,
  DateTime? initialStart,
  DateTime? initialEnd,
}) async {
  final repeating = schedule != null && seriesOf(schedule.id) != null;
  final result = await ScheduleEditorSheet.edit(
    context,
    day: day,
    schedule: schedule,
    initialStart: initialStart,
    initialEnd: initialEnd,
    onDelete: schedule == null
        ? null
        : () => deleteScheduleWithUndo(context, store, schedule),
    onDeleteFollowing: repeating
        ? () => deleteFollowingWithUndo(context, store, schedule)
        : null,
  );
  if (result == null) return;
  if (result.repeat case final rule?) {
    final all = expandRepeat(result.schedule, rule);
    store.saveMultipleSchedules(all);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              '${rule.frequency.label} 반복 일정 ${all.length}개를 추가했어요',
            ),
          ),
        );
    }
  } else if (result.following && schedule != null) {
    store.saveMultipleSchedules(
      applyToFollowing(store.schedules, schedule, result.schedule),
    );
  } else {
    store.saveSchedule(result.schedule);
  }
}

void _undoSnack(BuildContext context, String text, VoidCallback undo) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(text),
        duration: const Duration(seconds: 4),
        // Snackbars with an action stay until dismissed unless told otherwise.
        persist: false,
        action: SnackBarAction(label: '실행 취소', onPressed: undo),
      ),
    );
}

void deleteScheduleWithUndo(
  BuildContext context,
  ScheduleStore store,
  Schedule schedule,
) {
  store.deleteSchedule(schedule.id);
  _undoSnack(
    context,
    '\'${schedule.title}\' 삭제됨',
    () => store.saveSchedule(schedule),
  );
}

/// Deletes [schedule] and the later occurrences of its repeat.
void deleteFollowingWithUndo(
  BuildContext context,
  ScheduleStore store,
  Schedule schedule,
) {
  final removed = followingInSeries(store.schedules, schedule);
  store.saveMultipleSchedules(
    const [],
    removeIds: {for (final s in removed) s.id},
  );
  _undoSnack(
    context,
    '\'${schedule.title}\' ${removed.length}개 삭제됨',
    () => store.saveMultipleSchedules(removed),
  );
}

/// Inset grouped list: tap to edit, swipe left to delete.
class ScheduleList extends StatelessWidget {
  const ScheduleList({
    super.key,
    required this.schedules,
    required this.day,
    required this.store,
    this.keyPrefix = 'schedule-row',
  });

  final List<Schedule> schedules;
  final DateTime day;
  final ScheduleStore store;
  final String keyPrefix;

  Widget _row(BuildContext context, Schedule schedule, bool last) {
    final time = scheduleTimeText(schedule, day);
    final row = InkWell(
      onTap: () => editSchedule(context, store, day: day, schedule: schedule),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 38,
              decoration: BoxDecoration(
                color: schedule.color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    schedule.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                      color: AppColors.label,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          schedule.isShift && !isOffShift(schedule)
                              ? '근무 · $time'
                              : time,
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.secondaryLabel,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (seriesOf(schedule.id) != null)
                        Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Icon(
                            CupertinoIcons.repeat,
                            size: 13,
                            semanticLabel: '반복',
                            color: AppColors.secondaryLabel,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Dismissible(
      key: ValueKey('$keyPrefix-${schedule.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.destructive,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Text(
          '삭제',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
      ),
      onDismissed: (_) => deleteScheduleWithUndo(context, store, schedule),
      child: Column(
        children: [
          row,
          if (!last)
            Divider(
              height: 0.5,
              thickness: 0.5,
              indent: 30,
              color: AppColors.separator,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Material(
      color: Colors.transparent,
      child: Column(
        children: [
          for (var i = 0; i < schedules.length; i++)
            _row(context, schedules[i], i == schedules.length - 1),
        ],
      ),
    ),
  );
}
