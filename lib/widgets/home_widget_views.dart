import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_glass.dart';
import 'day_widget_data.dart';
import 'schedule_dial_layout.dart';

import '../models/schedule.dart';
import '../theme/app_style.dart';

/// Text colors for widget previews. The iPhone widget itself is native and
/// follows the system; these drawings follow the app's mode, except the
/// Android images, which are always drawn light.
class _Tone extends InheritedWidget {
  const _Tone({required this.dark, required super.child});
  final bool dark;
  static _Tone of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Tone>() ??
      _Tone(dark: AppColors.isDark, child: const SizedBox());
  Color get label => dark ? Colors.white : const Color(0xFF1C1C1E);
  Color get secondary =>
      dark ? const Color(0xFF98989F) : const Color(0xFF68707A);
  Color get red => dark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30);
  Color get blue => dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
  Color get track => dark ? const Color(0x1AFFFFFF) : const Color(0x0C1C1C1E);
  Color get divider => dark ? const Color(0x2EFFFFFF) : const Color(0x181C1C1E);
  @override
  bool updateShouldNotify(_Tone old) => old.dark != dark;
}

Widget _toned(bool dark, Widget child) => _Tone(
  dark: dark,
  child: Builder(
    builder: (context) => DefaultTextStyle.merge(
      style: TextStyle(color: _Tone.of(context).label),
      child: child,
    ),
  ),
);

// =============================================================================
// 1. 4x2 위젯: 1달치 캘린더 (clear surface)
// =============================================================================
class MonthWidgetView extends StatelessWidget {
  final DateTime targetMonth;
  final List<Schedule> schedules;
  final double? width;
  final double? height;
  final bool glass;

  /// Null follows the app; the Android image passes false.
  final bool? dark;

  const MonthWidgetView({
    this.dark,
    super.key,
    required this.targetMonth,
    required this.schedules,
    this.width = 360,
    this.height = 170,
    this.glass = true,
  });

  @override
  Widget build(BuildContext context) {
    final days = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
    final offset = DateTime(targetMonth.year, targetMonth.month, 1).weekday % 7;
    final rows = ((offset + days) / 7).ceil();
    final now = DateTime.now();
    final inCurrentMonth =
        now.year == targetMonth.year && now.month == targetMonth.month;
    final today = inCurrentMonth ? now.day : null;
    final todaySchedules = schedules
        .where(
          (s) =>
              s.startTime.isBefore(
                DateTime(now.year, now.month, now.day + 1),
              ) &&
              s.effectiveEndTime.isAfter(
                DateTime(now.year, now.month, now.day),
              ),
        )
        .length;
    final tone = _Tone(dark: dark ?? AppColors.isDark, child: const SizedBox());
    final ink = tone.label;
    Color columnColor(int column) => column == 0
        ? tone.red
        : column == 6
        ? tone.blue
        : ink;

    return _toned(
      tone.dark,
      AppGlass(
        enabled: glass,
        width: width,
        height: height,
        radius: 24,
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final summaryWidth = math.min(76.0, constraints.maxWidth * 0.25);
            final gridWidth = math.max(
              0.0,
              constraints.maxWidth - summaryWidth - 16,
            );
            final cellWidth = gridWidth / 7;
            final rowHeight = math.max(
              0.0,
              (constraints.maxHeight - 20) / rows,
            );
            final numberSize = math.min(20.0, math.max(12.0, rowHeight - 4));
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: summaryWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${targetMonth.month}월',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: tone.red,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        today?.toString() ?? '${targetMonth.year}',
                        style: TextStyle(
                          fontSize: today == null ? 22 : 38,
                          height: 1.15,
                          fontWeight: FontWeight.w400,
                          color: ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        inCurrentMonth ? '${now.month}월 ${now.day}일' : '월간 캘린더',
                        style: TextStyle(fontSize: 10, color: tone.secondary),
                      ),
                      const Spacer(),
                      Text(
                        inCurrentMonth && todaySchedules > 0
                            ? '일정 $todaySchedules개'
                            : '오늘 일정 없음',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: tone.secondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: gridWidth,
                  child: Column(
                    children: [
                      Row(
                        children: List.generate(
                          7,
                          (column) => SizedBox(
                            width: cellWidth,
                            height: 16,
                            child: Center(
                              child: Text(
                                ['일', '월', '화', '수', '목', '금', '토'][column],
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                  color: columnColor(column)
                                      .withValues(alpha: 0.65),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...List.generate(
                        rows,
                        (row) => Row(
                          children: List.generate(7, (column) {
                            final day = row * 7 + column - offset + 1;
                            final valid = day > 0 && day <= days;
                            final selected = valid && day == today;
                            final events = valid
                                ? schedules
                                      .where(
                                        (s) =>
                                            s.startTime.isBefore(
                                              DateTime(
                                                targetMonth.year,
                                                targetMonth.month,
                                                day + 1,
                                              ),
                                            ) &&
                                            s.effectiveEndTime.isAfter(
                                              DateTime(
                                                targetMonth.year,
                                                targetMonth.month,
                                                day,
                                              ),
                                            ),
                                      )
                                      .toList()
                                : <Schedule>[];
                            return SizedBox(
                              width: cellWidth,
                              height: rowHeight,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: numberSize,
                                    height: numberSize,
                                    alignment: Alignment.center,
                                    decoration: selected
                                        ? BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: tone.red,
                                          )
                                        : null,
                                    child: Text(
                                      valid ? '$day' : '',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: selected
                                            ? Colors.white
                                            : columnColor(column),
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Container(
                                    width: 2,
                                    height: 2,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: events.isEmpty
                                          ? Colors.transparent
                                          : events.first.color,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// =============================================================================
// 2. 4x4 위젯: 24시간 원형 일정 (clear surface)
// =============================================================================
class DayCircularWidgetView extends StatelessWidget {
  final DateTime targetDay;
  final List<Schedule> schedules;
  final TimeOfDay? displayTime;
  final double? width, height;
  final bool glass;
  final bool? dark;
  const DayCircularWidgetView({
    this.dark,
    super.key,
    required this.targetDay,
    required this.schedules,
    this.displayTime,
    this.width = 360,
    this.height = 360,
    this.glass = true,
  });

  @override
  Widget build(BuildContext context) {
    final time = displayTime ?? TimeOfDay.now();
    final data = DayWidgetData(
      day: targetDay,
      schedules: schedules,
      time: time,
    );
    return _toned(
      dark ?? AppColors.isDark,
      AppGlass(
        enabled: glass,
        width: width,
        height: height,
        radius: 28,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WidgetDayHeader(day: targetDay, time: time, data: data),
            Expanded(
              child: WidgetDayDisk(
                day: targetDay,
                time: time,
                schedules: data.visible,
              ),
            ),
            if (data.remaining.isNotEmpty)
              _WidgetAgendaRow(
                item: data.remaining.first,
                active: data.active(data.remaining.first),
              )
            else
              Builder(
                builder: (context) => Text(
                  data.visible.isEmpty ? '예정된 일정 없음' : '오늘 일정을 모두 마쳤어요',
                  style: TextStyle(
                    fontSize: 12,
                    color: _Tone.of(context).secondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WidgetDayHeader extends StatelessWidget {
  const _WidgetDayHeader({
    required this.day,
    required this.time,
    required this.data,
  });
  final DateTime day;
  final TimeOfDay time;
  final DayWidgetData data;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${day.month}월 ${day.day}일',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 3),
            Text(
              data.visible.isEmpty
                  ? '일정 0개'
                  : '오늘 ${data.visible.length}개 · 남은 일정 ${data.remaining.length}개',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: _Tone.of(context).secondary,
              ),
            ),
          ],
        ),
      ),
      Text(
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

class _WidgetAgendaRow extends StatelessWidget {
  const _WidgetAgendaRow({required this.item, required this.active});
  final Schedule item;
  final bool active;
  static String clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 3,
        height: 28,
        decoration: BoxDecoration(
          color: item.color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            Text(
              '${clock(item.startTime)}–${clock(item.effectiveEndTime)}',
              style: TextStyle(
                fontSize: 11,
                color: _Tone.of(context).secondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
      if (active)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Text(
            '진행 중',
            style: TextStyle(fontSize: 10, color: _Tone.of(context).secondary),
          ),
        ),
    ],
  );
}

class WidgetDayDisk extends StatelessWidget {
  const WidgetDayDisk({
    super.key,
    required this.day,
    required this.time,
    required this.schedules,
  });
  final DateTime day;
  final TimeOfDay time;
  final List<Schedule> schedules;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '24시간 하루 일정',
    child: CustomPaint(
      painter: _WidgetDayDiskPainter(
        day,
        time,
        schedules,
        Theme.of(context).textTheme.bodyMedium?.fontFamily,
        _Tone.of(context),
      ),
      size: Size.infinite,
    ),
  );
}

class _WidgetDayDiskPainter extends CustomPainter {
  _WidgetDayDiskPainter(
    this.day,
    this.time,
    this.schedules,
    this.fontFamily,
    this.tone,
  );
  final _Tone tone;
  final DateTime day;
  final TimeOfDay time;
  final List<Schedule> schedules;
  final String? fontFamily;
  @override
  void paint(Canvas canvas, Size size) {
    final layout = ScheduleDialLayout.forDay(
      day: day,
      schedules: schedules,
      size: size,
      fontFamily: fontFamily,
      outerPadding: 20,
    );
    final center = layout.center;
    final radius = layout.radius;
    canvas.drawCircle(center, radius, Paint()..color = tone.track);
    for (final sector in layout.sectors) {
      final outer = Rect.fromCircle(center: center, radius: sector.outerRadius);
      final path = Path();
      if (sector.innerRadius == 0) {
        path.moveTo(center.dx, center.dy);
      } else {
        path.moveTo(
          center.dx + math.cos(sector.startAngle) * sector.innerRadius,
          center.dy + math.sin(sector.startAngle) * sector.innerRadius,
        );
      }
      path.arcTo(outer, sector.startAngle, sector.sweepAngle, false);
      if (sector.innerRadius > 0) {
        path.arcTo(
          Rect.fromCircle(center: center, radius: sector.innerRadius),
          sector.startAngle + sector.sweepAngle,
          -sector.sweepAngle,
          false,
        );
      }
      path.close();
      canvas.drawPath(path, Paint()..color = sector.color);
    }
    for (final hour in [0, 6, 12, 18]) {
      final angle = -math.pi / 2 + hour / 24 * math.pi * 2;
      final text = TextPainter(
        text: TextSpan(
          text: hour.toString().padLeft(2, '0'),
          style: TextStyle(
            fontFamily: fontFamily,
            fontSize: 9,
            color: tone.secondary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos =
          center + Offset(math.cos(angle), math.sin(angle)) * (radius + 13);
      text.paint(canvas, pos - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
    for (final content in layout.contents.take(4)) {
      final painter = TextPainter(
        text: TextSpan(text: content.text, style: content.style),
        maxLines: 2,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: content.bounds.width);
      painter.paint(
        canvas,
        content.bounds.center - Offset(painter.width / 2, painter.height / 2),
      );
      painter.dispose();
    }
    final angle =
        -math.pi / 2 + (time.hour * 60 + time.minute) / 1440 * math.pi * 2;
    canvas.drawLine(
      center,
      center + Offset(math.cos(angle), math.sin(angle)) * (radius + 3),
      Paint()
        ..color = const Color(0xFFD1383B)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _WidgetDayDiskPainter old) =>
      old.day != day ||
      old.time != time ||
      old.schedules != schedules ||
      old.tone.dark != tone.dark;
}

/// 4×6: one clear hierarchy — daily shape, then readable remaining events.
class CombinedWidgetView extends StatelessWidget {
  final DateTime targetMonth, targetDay;
  final List<Schedule> schedules;
  final TimeOfDay? displayTime;
  final double? width, height;
  final bool? dark;
  const CombinedWidgetView({
    this.dark,
    super.key,
    required this.targetMonth,
    required this.targetDay,
    required this.schedules,
    this.displayTime,
    this.width = 360,
    this.height = 540,
  });
  @override
  Widget build(BuildContext context) {
    final time = displayTime ?? TimeOfDay.now();
    final data = DayWidgetData(
      day: targetDay,
      schedules: schedules,
      time: time,
    );
    return _toned(
      dark ?? AppColors.isDark,
      AppGlass(
        width: width,
        height: height,
        radius: 28,
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final limit = constraints.maxHeight < 500 ? 3 : 4;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WidgetDayHeader(day: targetDay, time: time, data: data),
                Expanded(
                  child: WidgetDayDisk(
                    day: targetDay,
                    time: time,
                    schedules: data.visible,
                  ),
                ),
                Divider(height: 25, color: _Tone.of(context).divider),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '남은 일정',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (data.remaining.length > limit)
                      Text(
                        '+${data.remaining.length - limit}개',
                        style: TextStyle(
                          fontSize: 11,
                          color: _Tone.of(context).secondary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (data.remaining.isEmpty)
                  SizedBox(
                    height: 58,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        data.visible.isEmpty ? '예정된 일정 없음' : '오늘 일정을 모두 마쳤어요',
                        style: TextStyle(
                          fontSize: 14,
                          color: _Tone.of(context).secondary,
                        ),
                      ),
                    ),
                  )
                else
                  for (final item in data.remaining.take(limit))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _WidgetAgendaRow(
                        item: item,
                        active: data.active(item),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}
