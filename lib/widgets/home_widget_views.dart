import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_glass.dart';
import 'day_widget_data.dart';
import 'schedule_dial_layout.dart';

import '../models/schedule.dart';
import '../stores/widget_settings_store.dart';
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
// 1. 4x2 위젯: 오늘 | 내일 (matches the native NativeTwoDayView)
// =============================================================================
class TwoDayWidgetView extends StatelessWidget {
  final DateTime now;
  final List<Schedule> schedules;
  final double? width;
  final double? height;
  final bool glass;

  /// Null follows the app; the Android image passes false.
  final bool? dark;

  const TwoDayWidgetView({
    super.key,
    required this.now,
    required this.schedules,
    this.dark,
    this.width = 360,
    this.height = 170,
    this.glass = true,
    this.hideFinished = true,
  });

  /// Off: today keeps finished items, dimmed.
  final bool hideFinished;

  @override
  Widget build(BuildContext context) {
    final day = DateTime(now.year, now.month, now.day);
    final next = DateTime(now.year, now.month, now.day + 1);
    final after = DateTime(now.year, now.month, now.day + 2);
    int order(Schedule a, Schedule b) {
      final c = a.startTime.compareTo(b.startTime);
      return c != 0 ? c : a.id.compareTo(b.id);
    }

    final todayAll = schedules
        .where(
          (s) => s.startTime.isBefore(next) && s.effectiveEndTime.isAfter(day),
        )
        .toList();
    final today =
        todayAll
            .where((s) => !hideFinished || s.effectiveEndTime.isAfter(now))
            .toList()
          ..sort(order);
    // What starts tomorrow, plus all-day items covering it.
    final tomorrow =
        schedules
            .where(
              (s) =>
                  (!s.startTime.isBefore(next) &&
                      s.startTime.isBefore(after)) ||
                  (!s.startTime.isAfter(next) &&
                      !s.effectiveEndTime.isBefore(after)),
            )
            .toList()
          ..sort(order);
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    String label(DateTime d) => '${d.day}일 (${weekdays[d.weekday - 1]})';
    final tone = _Tone(dark: dark ?? AppColors.isDark, child: const SizedBox());
    return _toned(
      tone.dark,
      AppGlass(
        enabled: glass,
        width: width,
        height: height,
        radius: 24,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _DayColumn(
                title: '오늘',
                label: label(day),
                items: today,
                empty: todayAll.isEmpty ? '일정 없음' : '남은 일정 없음',
                now: now,
              ),
            ),
            const SizedBox(width: 12),
            Container(width: 0.5, color: tone.divider),
            const SizedBox(width: 12),
            Expanded(
              child: _DayColumn(
                title: '내일',
                label: label(next),
                items: tomorrow,
                empty: '일정 없음',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.title,
    required this.label,
    required this.items,
    required this.empty,
    this.now,
    this.columns = 1,
  });
  final String title, label, empty;
  final List<Schedule> items;

  /// Wide spaces split the list into two columns.
  final int columns;

  /// Set for today: started items read "진행 중".
  final DateTime? now;

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _time(Schedule s) {
    if (s.isAllDay) return '종일';
    if (now != null &&
        !s.startTime.isAfter(now!) &&
        s.effectiveEndTime.isAfter(now!)) {
      return '진행 중 · ~${_clock(s.effectiveEndTime)}';
    }
    return '${_clock(s.startTime)}–${_clock(s.effectiveEndTime)}';
  }

  Widget _row(Schedule s, _Tone tone) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Opacity(
      opacity: now != null && !s.effectiveEndTime.isAfter(now!) ? 0.45 : 1,
      child: Row(
        children: [
          Container(
            width: 3,
            height: 24,
            decoration: BoxDecoration(
              color: s.color,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _time(s),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10,
                    color: tone.secondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tone = _Tone.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final fit = math.max(1, ((box.maxHeight - 22) / 32).floor());
        final capacity = fit * columns;
        final shown = items.length > capacity
            ? math.max(1, capacity - 1)
            : capacity;
        final visible = items.take(shown).toList();
        final more = items.length - visible.length;
        // One column while it fits; then balanced, so 4 items read 2 + 2.
        final slots = visible.length + (more > 0 ? 1 : 0);
        final perColumn = slots <= fit
            ? fit
            : math.max(1, (slots + columns - 1) ~/ columns);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: now != null ? tone.red : tone.label,
                    ),
                  ),
                  TextSpan(
                    text: ' $label',
                    style: TextStyle(fontSize: 11, color: tone.secondary),
                  ),
                ],
              ),
              maxLines: 1,
            ),
            const SizedBox(height: 6),
            if (items.isEmpty)
              Text(empty, style: TextStyle(fontSize: 12, color: tone.secondary))
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < columns; c++) ...[
                    if (c > 0) const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final s
                              in visible.skip(c * perColumn).take(perColumn))
                            _row(s, tone),
                          if (c == columns - 1 && more > 0)
                            Text(
                              '+$more개 더',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: tone.secondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
          ],
        );
      },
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
    final tip =
        center + Offset(math.cos(angle), math.sin(angle)) * (radius + 3);
    // A halo in the widget color keeps the hand visible over a red event.
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = tone.dark ? const Color(0xFF1C1C1E) : Colors.white
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      center,
      tip,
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
    this.hideFinished = true,
  });
  final bool hideFinished;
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
            final list = hideFinished ? data.remaining : data.visible;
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
                    Expanded(
                      child: Text(
                        hideFinished ? '남은 일정' : '오늘 일정',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (list.length > limit)
                      Text(
                        '+${list.length - limit}개',
                        style: TextStyle(
                          fontSize: 11,
                          color: _Tone.of(context).secondary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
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
                  for (final item in list.take(limit))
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

/// Today only, one column.
class TodayWidgetView extends StatelessWidget {
  const TodayWidgetView({
    super.key,
    required this.now,
    required this.schedules,
    this.dark,
    this.width = 360,
    this.height = 170,
    this.glass = true,
    this.hideFinished = true,
  });
  final DateTime now;
  final List<Schedule> schedules;
  final bool? dark;
  final double? width, height;
  final bool glass, hideFinished;

  @override
  Widget build(BuildContext context) {
    final data = DayWidgetData(
      day: now,
      schedules: schedules,
      time: TimeOfDay.fromDateTime(now),
    );
    return _toned(
      dark ?? AppColors.isDark,
      AppGlass(
        enabled: glass,
        width: width,
        height: height,
        radius: 24,
        padding: const EdgeInsets.all(14),
        child: _DayColumn(
          title: '오늘',
          label: _dayLabel(now),
          items: hideFinished ? data.remaining : data.visible,
          empty: data.visible.isEmpty ? '일정 없음' : '남은 일정 없음',
          now: now,
          columns: 2,
        ),
      ),
    );
  }
}

/// The day disk with today's list beside it.
class DialListWidgetView extends StatelessWidget {
  const DialListWidgetView({
    super.key,
    required this.now,
    required this.schedules,
    this.dark,
    this.width = 360,
    this.height = 170,
    this.glass = true,
    this.hideFinished = true,
  });
  final DateTime now;
  final List<Schedule> schedules;
  final bool? dark;
  final double? width, height;
  final bool glass, hideFinished;

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay.fromDateTime(now);
    final data = DayWidgetData(day: now, schedules: schedules, time: time);
    return _toned(
      dark ?? AppColors.isDark,
      AppGlass(
        enabled: glass,
        width: width,
        height: height,
        radius: 24,
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, box) {
            final tall = box.maxHeight > 200;
            final list = _DayColumn(
              title: '오늘',
              label: _dayLabel(now),
              items: hideFinished ? data.remaining : data.visible,
              empty: data.visible.isEmpty ? '일정 없음' : '남은 일정 없음',
              now: now,
              columns: tall ? 2 : 1,
            );
            final disk = WidgetDayDisk(
              day: now,
              time: time,
              schedules: data.visible,
            );
            // Square: the disk on top, two rows of the list below.
            if (tall) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: disk),
                  const SizedBox(height: 8),
                  SizedBox(height: 96, child: list),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: math.min(box.maxHeight, box.maxWidth * 0.5),
                  child: disk,
                ),
                const SizedBox(width: 12),
                Expanded(child: list),
              ],
            );
          },
        ),
      ),
    );
  }
}

String _dayLabel(DateTime d) =>
    '${d.day}일 (${const ['월', '화', '수', '목', '금', '토', '일'][d.weekday - 1]})';

/// One widget as the user set it up in 설정 > 홈 화면 위젯.
class HomeWidgetView extends StatelessWidget {
  const HomeWidgetView({
    super.key,
    required this.size,
    required this.settings,
    required this.now,
    required this.schedules,
    this.dark,
    this.glass = true,
  });
  final WidgetSize size;
  final WidgetSettings settings;
  final DateTime now;
  final List<Schedule> schedules;
  final bool? dark;
  final bool glass;

  static Size dimensions(WidgetSize size) => switch (size) {
    WidgetSize.medium => const Size(360, 170),
    WidgetSize.large => const Size(360, 360),
    WidgetSize.extraLarge => const Size(360, 540),
  };

  @override
  Widget build(BuildContext context) {
    final box = dimensions(size);
    final w = box.width, h = box.height;
    final items = settings.showShifts
        ? schedules
        : schedules.where((s) => !s.isShift).toList();
    final hide = settings.hideFinished;
    return switch (settings.layout(size)) {
      WidgetLayout.twoDay => TwoDayWidgetView(
        now: now,
        schedules: items,
        dark: dark,
        width: w,
        height: h,
        glass: glass,
        hideFinished: hide,
      ),
      WidgetLayout.today => TodayWidgetView(
        now: now,
        schedules: items,
        dark: dark,
        width: w,
        height: h,
        glass: glass,
        hideFinished: hide,
      ),
      WidgetLayout.dial => DayCircularWidgetView(
        targetDay: now,
        schedules: items,
        displayTime: TimeOfDay.fromDateTime(now),
        dark: dark,
        width: w,
        height: h,
        glass: glass,
      ),
      WidgetLayout.dialList when size == WidgetSize.extraLarge =>
        CombinedWidgetView(
          targetMonth: now,
          targetDay: now,
          schedules: items,
          displayTime: TimeOfDay.fromDateTime(now),
          dark: dark,
          width: w,
          height: h,
          hideFinished: hide,
        ),
      WidgetLayout.dialList => DialListWidgetView(
        now: now,
        schedules: items,
        dark: dark,
        width: w,
        height: h,
        glass: glass,
        hideFinished: hide,
      ),
    };
  }
}
