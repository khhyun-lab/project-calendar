import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/schedule.dart';
import '../theme/app_style.dart';

/// 24-hour clock face: midnight at the top, one track around the edge.
/// Events share the track and only split it where they actually overlap.
class DayDial extends StatelessWidget {
  const DayDial({
    super.key,
    required this.day,
    required this.schedules,
    this.clock,
    this.selectedId,
    this.onSelect,
  });

  final DateTime day;
  final List<Schedule> schedules;
  final ValueListenable<DateTime>? clock;
  final String? selectedId;
  final ValueChanged<String?>? onSelect;

  static String hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// "18:00–다음 날 09:00", "전날 22:00–07:00", or "09:00–18:00".
  static String rangeText(Schedule s, DateTime day) {
    final start = DateUtils.dateOnly(day);
    final next = start.add(const Duration(days: 1));
    final end = s.effectiveEndTime;
    String at(DateTime t) {
      if (t.isBefore(start)) return '전날 ${hm(t)}';
      if (!t.isBefore(next) && t != next) return '다음 날 ${hm(t)}';
      return t == next ? '24:00' : hm(t);
    }

    return '${at(s.startTime)}–${at(end)}';
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.maxWidth;
      final geometry = DialGeometry.forDay(
        day: day,
        schedules: schedules,
        size: Size.square(side),
        textScaler: MediaQuery.textScalerOf(context),
        fontFamily: DefaultTextStyle.of(context).style.fontFamily,
        fontFamilyFallback: DefaultTextStyle.of(context)
            .style
            .fontFamilyFallback,
      );
      final selected = geometry.arcs
          .where((a) => a.schedule.id == selectedId)
          .map((a) => a.schedule)
          .firstOrNull;
      return SizedBox.square(
        dimension: side,
        child: GestureDetector(
          key: const ValueKey('schedule-dial-touch'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final hit = geometry.arcs.where(
              (arc) => arc.contains(details.localPosition, geometry.center),
            );
            onSelect?.call(hit.isEmpty ? null : hit.last.schedule.id);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _DialPainter(geometry, selectedId)),
              if (clock != null)
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _NowPainter(geometry, day, clock!),
                  ),
                ),
              for (final label in geometry.labels)
                if (selectedId == null || label.scheduleId == selectedId)
                  Positioned.fromRect(
                    rect: label.bounds,
                    child: ExcludeSemantics(
                      child: Center(
                        child: Text(
                          label.text,
                          style: label.style,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                        ),
                      ),
                    ),
                  ),
              Center(
                child: SizedBox(
                  width: geometry.centerRadius * 1.6,
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.1,
                    child: selected != null
                        ? _SelectedCenter(schedule: selected, day: day)
                        : _Summary(
                            day: day,
                            schedules: schedules,
                            clock: clock,
                            timeSize: (geometry.centerRadius * 0.42).clamp(
                              22.0,
                              34.0,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SelectedCenter extends StatelessWidget {
  const _SelectedCenter({required this.schedule, required this.day});
  final Schedule schedule;
  final DateTime day;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('dial-selected-time'),
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        schedule.title,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: AppColors.label,
        ),
      ),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          DayDial.rangeText(schedule, day),
          style: TextStyle(
            fontSize: 15,
            color: AppColors.secondaryLabel,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ],
  );
}

/// Today: the time now and what is on or next. Other days: a count.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.day,
    required this.schedules,
    this.clock,
    this.timeSize = 34,
  });
  final double timeSize;
  final DateTime day;
  final List<Schedule> schedules;
  final ValueListenable<DateTime>? clock;

  Widget _days(BuildContext context) {
    final real = schedules.where((s) => !s.id.startsWith('life:')).length;
    return Text(
      real == 0 ? '일정 없음' : '일정 $real개',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 17, color: AppColors.secondaryLabel),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clock = this.clock;
    if (clock == null) return _days(context);
    return ValueListenableBuilder<DateTime>(
      valueListenable: clock,
      builder: (context, now, _) {
        if (!DateUtils.isSameDay(now, day)) return _days(context);
        final ordered = [...schedules]
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
        final current = ordered
            .where(
              (s) =>
                  !s.startTime.isAfter(now) && s.effectiveEndTime.isAfter(now),
            )
            .firstOrNull;
        final next = ordered.where((s) => s.startTime.isAfter(now)).firstOrNull;
        final caption = current != null
            ? '${current.title} · ${DayDial.hm(current.effectiveEndTime)}까지'
            : next != null
            ? '다음 ${next.title} · ${DayDial.hm(next.startTime)}'
            : '남은 일정 없음';
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                DayDial.hm(now),
                style: TextStyle(
                  fontSize: timeSize,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.5,
                  color: AppColors.label,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
            ),
          ],
        );
      },
    );
  }
}

class DialArc {
  const DialArc(
    this.schedule,
    this.inner,
    this.outer,
    this.startAngle,
    this.sweep, {
    this.opens = false,
    this.closes = false,
  });
  final Schedule schedule;
  final double inner, outer, startAngle, sweep;

  /// Whether this piece holds the event's own start / end edge.
  final bool opens, closes;

  bool contains(Offset point, Offset center, {double margin = 0}) {
    final v = point - center;
    final d = v.distance;
    if (d < inner + margin || d > outer - margin) return false;
    final a = (math.atan2(v.dy, v.dx) - startAngle) % (2 * math.pi);
    return sweep >= 2 * math.pi - 1e-4 || a <= sweep;
  }
}

class DialLabel {
  const DialLabel(this.text, this.bounds, this.style, this.scheduleId);
  final String text;
  final Rect bounds;
  final TextStyle style;
  final String scheduleId;
}

class DialGeometry {
  DialGeometry._(
    this.center,
    this.radius,
    this.trackInner,
    this.arcs,
    this.labels,
    this.dayStart,
    this.fontFamily,
  );

  final Offset center;
  final double radius;
  final double trackInner;
  final List<DialArc> arcs;
  final List<DialLabel> labels;
  final DateTime dayStart;
  final String? fontFamily;

  /// Free space inside the hour numbers.
  double get centerRadius => math.max(0.0, trackInner - 32);

  double angleOf(DateTime t) =>
      -math.pi / 2 +
      t.difference(dayStart).inMicroseconds /
          const Duration(days: 1).inMicroseconds *
          2 *
          math.pi;

  factory DialGeometry.forDay({
    required DateTime day,
    required List<Schedule> schedules,
    required Size size,
    TextScaler textScaler = TextScaler.noScaling,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    final dayStart = DateUtils.dateOnly(day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final center = size.center(Offset.zero);
    final radius = math.max(0.0, size.shortestSide / 2 - 6);
    final trackInner = radius * 0.64;
    double angle(DateTime t) =>
        -math.pi / 2 +
        t.difference(dayStart).inMicroseconds /
            dayEnd.difference(dayStart).inMicroseconds *
            2 *
            math.pi;

    final visible = <(Schedule, DateTime, DateTime)>[];
    for (final s in schedules) {
      final start = s.startTime.isBefore(dayStart) ? dayStart : s.startTime;
      final end = s.effectiveEndTime.isAfter(dayEnd)
          ? dayEnd
          : s.effectiveEndTime;
      if (end.isAfter(start)) visible.add((s, start, end));
    }
    visible.sort((a, b) {
      final order = a.$2.compareTo(b.$2);
      if (order != 0) return order;
      final longer = b.$3.compareTo(a.$3);
      return longer != 0 ? longer : a.$1.id.compareTo(b.$1.id);
    });

    // Each event gets a stable lane (0 = outer rim). The track is only shared
    // where events actually overlap: every piece of time is split among the
    // events active in it, so a long shift stays full width outside the
    // hour it shares with a lunch.
    final laneEnds = <DateTime>[];
    final laneOf = <Schedule, int>{};
    for (final item in visible) {
      var lane = laneEnds.indexWhere((end) => !end.isAfter(item.$2));
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.add(item.$3);
      } else {
        laneEnds[lane] = item.$3;
      }
      laneOf[item.$1] = lane;
    }
    // Events that overlap, directly or through each other, share one set of
    // lanes. Splitting the rim by that count (not by how many are active at
    // each instant) keeps every event at the same height for its whole span.
    final lanesOf = <Schedule, int>{};
    for (var i = 0; i < visible.length;) {
      var end = visible[i].$3;
      var j = i + 1;
      while (j < visible.length && visible[j].$2.isBefore(end)) {
        if (visible[j].$3.isAfter(end)) end = visible[j].$3;
        j++;
      }
      final group = visible.sublist(i, j);
      final lanes = group.map((v) => laneOf[v.$1]!).reduce(math.max) + 1;
      for (final v in group) {
        lanesOf[v.$1] = lanes;
      }
      i = j;
    }
    final cuts = <DateTime>{
      for (final v in visible) ...[v.$2, v.$3],
    }.toList()..sort();
    final arcs = <DialArc>[];
    final thickness = radius - trackInner;
    for (var i = 0; i + 1 < cuts.length; i++) {
      final from = cuts[i];
      final to = cuts[i + 1];
      final active =
          visible
              .where((v) => !v.$2.isAfter(from) && !v.$3.isBefore(to))
              .toList()
            ..sort((a, b) => laneOf[a.$1]!.compareTo(laneOf[b.$1]!));
      if (active.isEmpty) continue;
      final n = lanesOf[active.first.$1]!;
      double edge(int lane) => radius - thickness * lane / n;
      for (var k = 0; k < active.length; k++) {
        // Each event keeps its own lane's outer edge (the top one reaches the
        // rim) and grows inward over lanes nobody is using at the moment.
        final outer = k == 0 ? radius : edge(laneOf[active[k].$1]!);
        final inner = k + 1 < active.length
            ? edge(laneOf[active[k + 1].$1]!) + 1
            : trackInner;
        arcs.add(
          DialArc(
            active[k].$1,
            inner,
            outer,
            angle(from),
            to.difference(from).inMicroseconds /
                dayEnd.difference(dayStart).inMicroseconds *
                2 *
                math.pi,
            opens: active[k].$2 == from,
            closes: active[k].$3 == to,
          ),
        );
      }
    }

    // Labels: the note or title, only where it fits inside its arc.
    final scale = textScaler.scale(1).clamp(1.0, 1.2);
    final labels = <DialLabel>[];
    final byArea = [...arcs]
      ..sort(
        (a, b) => (b.sweep * (b.outer * b.outer - b.inner * b.inner)).compareTo(
          a.sweep * (a.outer * a.outer - a.inner * a.inner),
        ),
      );
    final labelled = <String>{};
    for (final arc in byArea) {
      final s = arc.schedule;
      if (labelled.contains(s.id)) continue;
      final note = s.displayText?.trim();
      final text = (note == null || note.isEmpty) ? s.title.trim() : note;
      if (text.isEmpty) continue;
      final fill = arcColor(s);
      final style = TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: 12 * scale,
        height: 1.15,
        fontWeight: FontWeight.w600,
        color: fill.computeLuminance() > 0.5
            ? const Color(0xFF1C1C1E)
            : Colors.white,
      );
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: thickness * 1.6);
      final w = painter.width + 4;
      final h = painter.height + 2;
      painter.dispose();
      final mid = arc.startAngle + arc.sweep / 2;
      final at =
          center +
          Offset(math.cos(mid), math.sin(mid)) * ((arc.inner + arc.outer) / 2);
      final box = Rect.fromCenter(center: at, width: w, height: h);
      final corners = [
        box.topLeft,
        box.topRight,
        box.bottomLeft,
        box.bottomRight,
        box.center,
      ];
      final fits =
          corners.every((p) => arc.contains(p, center, margin: 2)) &&
          !labels.any((l) => l.bounds.inflate(4).overlaps(box));
      if (!fits) continue;
      labels.add(DialLabel(text, box, style, s.id));
      labelled.add(s.id);
    }

    return DialGeometry._(
      center,
      radius,
      trackInner,
      arcs,
      labels,
      dayStart,
      fontFamily,
    );
  }

  static Color arcColor(Schedule s) => s.color;
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.g, this.selectedId);
  final DialGeometry g;
  final String? selectedId;
  final bool dark = AppColors.isDark;

  static Color get _track => AppColors.track;

  Path _arcPath(DialArc a) {
    final rectOut = Rect.fromCircle(center: g.center, radius: a.outer);
    final rectIn = Rect.fromCircle(center: g.center, radius: a.inner);
    // Pieces of one event overlap slightly so anti-aliasing leaves no seam.
    final sweep = a.closes ? a.sweep : a.sweep + 0.006;
    if (a.sweep >= 2 * math.pi - 1e-4) {
      return Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(rectOut)
        ..addOval(rectIn);
    }
    return Path()
      ..arcTo(rectOut, a.startAngle, sweep, true)
      ..arcTo(rectIn, a.startAngle + sweep, -sweep, false)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = g.center;
    final r = g.radius;
    final inner = g.trackInner;

    // Track.
    canvas.drawCircle(
      c,
      (r + inner) / 2,
      Paint()
        ..color = _track
        ..style = PaintingStyle.stroke
        ..strokeWidth = r - inner,
    );

    // Events.
    for (final a in g.arcs) {
      final muted = selectedId != null && selectedId != a.schedule.id;
      final color = muted
          ? Color.lerp(DialGeometry.arcColor(a.schedule), _track, .75)!
          : DialGeometry.arcColor(a.schedule);
      final path = _arcPath(a);
      canvas.drawPath(path, Paint()..color = color);
    }
    // Separate neighbouring events at their real edges only, so one event
    // split by an overlap still reads as a single band.
    final edge = Paint()
      ..color = AppDialColors.background
      ..strokeWidth = 1.5;
    for (final a in g.arcs) {
      for (final (show, at) in [
        (a.opens, a.startAngle),
        (a.closes, a.startAngle + a.sweep),
      ]) {
        if (!show || a.sweep >= 2 * math.pi - 1e-4) continue;
        final dir = Offset(math.cos(at), math.sin(at));
        canvas.drawLine(c + dir * a.inner, c + dir * a.outer, edge);
      }
    }

    // Hour ticks just inside the track, numbers every three hours.
    for (var h = 0; h < 24; h++) {
      final a = -math.pi / 2 + h / 24 * 2 * math.pi;
      final dir = Offset(math.cos(a), math.sin(a));
      final major = h % 6 == 0;
      final len = major ? 7.0 : 4.0;
      canvas.drawLine(
        c + dir * (inner - 3),
        c + dir * (inner - 3 - len),
        Paint()
          ..color = major ? AppColors.secondaryLabel : AppColors.tertiaryLabel
          ..strokeWidth = major ? 1.5 : 1,
      );
      if (h % 3 != 0) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: '$h',
          style: TextStyle(
            fontFamily: g.fontFamily,
            fontSize: major ? 13 : 11,
            fontWeight: major ? FontWeight.w600 : FontWeight.w400,
            color: major ? AppColors.secondaryLabel : AppColors.tertiaryLabel,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = c + dir * (inner - 3 - len - 10);
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) =>
      old.g != g || old.selectedId != selectedId || old.dark != dark;
}

class _NowPainter extends CustomPainter {
  _NowPainter(this.g, this.day, this.clock) : super(repaint: clock);
  final DialGeometry g;
  final DateTime day;
  final ValueListenable<DateTime> clock;
  final bool dark = AppColors.isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final now = clock.value;
    if (!DateUtils.isSameDay(now, day)) return;
    final a = g.angleOf(now);
    final dir = Offset(math.cos(a), math.sin(a));
    // A halo in the card color keeps the hand visible over a red event.
    final halo = Paint()
      ..color = AppColors.surface
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final paint = Paint()
      ..color = AppColors.destructive
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final from = g.center + dir * g.trackInner, to = g.center + dir * g.radius;
    canvas.drawLine(from, to, halo);
    canvas.drawCircle(to, 5.5, halo);
    canvas.drawLine(from, to, paint);
    canvas.drawCircle(to, 4, paint);
  }

  @override
  bool shouldRepaint(covariant _NowPainter old) =>
      old.g != g || old.day != day || old.clock != clock || old.dark != dark;
}

/// The dial sits on an AppContentSurface card.
abstract final class AppDialColors {
  static Color get background => AppColors.surface;
}
