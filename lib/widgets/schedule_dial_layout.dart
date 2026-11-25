import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/schedule.dart';

class ScheduleDialSector {
  const ScheduleDialSector(
    this.innerRadius,
    this.outerRadius,
    this.startAngle,
    this.sweepAngle,
    this.color,
    this.schedule,
  );
  final double innerRadius;
  final double outerRadius;
  final double startAngle;
  final double sweepAngle;
  final Color color;
  final Schedule schedule;

  bool contains(Offset point, Offset center, {double margin = 0}) {
    final vector = point - center;
    if (vector.distance < innerRadius + margin ||
        vector.distance > outerRadius - margin) {
      return false;
    }
    final angle =
        (math.atan2(vector.dy, vector.dx) - startAngle) % (2 * math.pi);
    return sweepAngle >= 2 * math.pi - 0.0001 || angle <= sweepAngle;
  }
}

class ScheduleDialTime {
  const ScheduleDialTime(
    this.text,
    this.bounds,
    this.style,
    this.description, {
    this.scheduleId,
  });
  final String text;
  final Rect bounds;
  final TextStyle style;
  final String description;
  final String? scheduleId;
}

class ScheduleDialLayout {
  const ScheduleDialLayout(
    this.center,
    this.radius,
    this.sectors,
    this.times,
    this.contents, {
    this.separateRings = false,
  });
  final Offset center;
  final double radius;
  final List<ScheduleDialSector> sectors;
  final List<ScheduleDialTime> times;
  final List<ScheduleDialTime> contents;
  final bool separateRings;

  factory ScheduleDialLayout.forDay({
    required DateTime day,
    required List<Schedule> schedules,
    required Size size,
    String? fontFamily,
    TextScaler textScaler = TextScaler.noScaling,
    double outerPadding = 44,
    bool separateRings = false,
    bool showBoundaryTimes = true,
  }) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day + 1);
    final center = Offset(size.width / 2, size.height / 2);
    final scale = textScaler.scale(1).clamp(1.0, 1.2);
    final radius = math.max(0.0, size.shortestSide / 2 - outerPadding * scale);
    final visible = <(Schedule, DateTime, DateTime)>[];
    for (final item in schedules) {
      final start = item.startTime.isBefore(dayStart)
          ? dayStart
          : item.startTime;
      final end = item.effectiveEndTime.isAfter(dayEnd)
          ? dayEnd
          : item.effectiveEndTime;
      if (end.isAfter(start)) visible.add((item, start, end));
    }
    // An event keeps one radial lane for its entire duration. Splitting at
    // every boundary makes its shape jump whenever another event starts.
    visible.sort((a, b) {
      final order = a.$2.compareTo(b.$2);
      if (order != 0) return order;
      final duration = b.$3.compareTo(a.$3);
      return duration != 0 ? duration : a.$1.id.compareTo(b.$1.id);
    });
    final groups = <List<(Schedule, DateTime, DateTime)>>[];
    DateTime? groupEnd;
    for (final item in visible) {
      if (!separateRings && (groupEnd == null || !item.$2.isBefore(groupEnd))) {
        groups.add([]);
        groupEnd = item.$3;
      } else if (groupEnd == null || item.$3.isAfter(groupEnd)) {
        groupEnd = item.$3;
      }
      if (groups.isEmpty) groups.add([]);
      groups.last.add(item);
    }
    final sectors = <ScheduleDialSector>[];
    for (final group in groups) {
      final laneEnds = <DateTime>[];
      final lanes = <int>[];
      for (final item in group) {
        var lane = separateRings
            ? -1
            : laneEnds.indexWhere((end) => !end.isAfter(item.$2));
        if (lane < 0) {
          lane = laneEnds.length;
          laneEnds.add(item.$3);
        } else {
          laneEnds[lane] = item.$3;
        }
        lanes.add(lane);
      }
      for (var i = 0; i < group.length; i++) {
        final item = group[i];
        final count = laneEnds.length;
        final lane = count - 1 - lanes[i];
        final hole = separateRings ? radius * .28 : 0.0;
        final available = radius - hole;
        final gap = count > 1
            ? math.min(separateRings ? 3.0 : 2.0, available / count * .16)
            : 0.0;
        final inner =
            hole + available * lane / count + (lane > 0 ? gap / 2 : 0);
        final outer =
            hole +
            available * (lane + 1) / count -
            (lane < count - 1 ? gap / 2 : 0);
        final angle =
            -math.pi / 2 +
            item.$2.difference(dayStart).inMicroseconds /
                dayEnd.difference(dayStart).inMicroseconds *
                2 *
                math.pi;
        final sweep =
            item.$3.difference(item.$2).inMicroseconds /
            dayEnd.difference(dayStart).inMicroseconds *
            2 *
            math.pi;
        sectors.add(
          ScheduleDialSector(
            inner,
            outer,
            angle,
            sweep,
            Color.lerp(item.$1.color, Colors.white, .18)!,
            item.$1,
          ),
        );
      }
    }
    final times = <ScheduleDialTime>[];
    final contents = <ScheduleDialTime>[];
    final labelled = <String>{};
    final priority = [...sectors]
      ..sort(
        (a, b) =>
            (b.sweepAngle *
                    (b.outerRadius * b.outerRadius -
                        b.innerRadius * b.innerRadius))
                .compareTo(
                  a.sweepAngle *
                      (a.outerRadius * a.outerRadius -
                          a.innerRadius * a.innerRadius),
                ),
      );
    String clock(DateTime time) =>
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    // Boundary times sit outside the disk. Shared boundaries are labelled once.
    final boundaryTimes = <DateTime>{};
    for (final sector
        in showBoundaryTimes ? priority : <ScheduleDialSector>[]) {
      final item = sector.schedule;
      final clippedStart = item.startTime.isBefore(dayStart)
          ? dayStart
          : item.startTime;
      final clippedEnd = item.effectiveEndTime.isAfter(dayEnd)
          ? dayEnd
          : item.effectiveEndTime;
      for (final time in [clippedStart, clippedEnd]) {
        if (times.length >= 8 || boundaryTimes.contains(time)) continue;
        if ((time == dayStart || time == dayEnd) &&
            (boundaryTimes.contains(dayStart) ||
                boundaryTimes.contains(dayEnd))) {
          continue;
        }
        // Midnight occupies the same point as 24:00; keep one clear label there.
        final angle =
            -math.pi / 2 +
            time.difference(dayStart).inMicroseconds /
                dayEnd.difference(dayStart).inMicroseconds *
                2 *
                math.pi;
        final text = time == dayEnd ? '24:00' : clock(time);
        final style = TextStyle(
          fontFamily: fontFamily,
          fontSize: 11 * scale,
          height: 1.15,
          color: const Color(0xFF757B86),
          fontFeatures: const [FontFeature.tabularFigures()],
        );
        final measure = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        final width = measure.width + 4;
        final height = measure.height + 2;
        measure.dispose();
        final distance =
            radius + math.sqrt(width * width + height * height) / 2 + 5;
        final position =
            center + Offset(math.cos(angle), math.sin(angle)) * distance;
        Rect? bounds;
        final tangent = Offset(-math.sin(angle), math.cos(angle));
        for (final shift in [0.0, 4.0, -4.0, 8.0, -8.0]) {
          final candidate = Rect.fromCenter(
            center: position + tangent * shift,
            width: width,
            height: height,
          );
          if (!(Offset.zero & size).contains(candidate.topLeft) ||
              !(Offset.zero & size).contains(candidate.bottomRight) ||
              times.any(
                (other) => other.bounds.inflate(5).overlaps(candidate),
              )) {
            continue;
          }
          bounds = candidate;
          break;
        }
        if (bounds == null) continue;
        times.add(ScheduleDialTime(text, bounds, style, text));
        boundaryTimes.add(time);
      }
    }
    for (final sector in priority) {
      if (labelled.contains(sector.schedule.id)) continue;
      final item = sector.schedule;
      final text = item.displayText?.trim() ?? '';
      if (text.isEmpty) continue;
      const dark = Color(0xFF101318);
      final luminance = sector.color.computeLuminance();
      final foreground =
          (luminance + 0.05) / (dark.computeLuminance() + 0.05) >=
              1.05 / (luminance + 0.05)
          ? dark
          : Colors.white;
      final style = TextStyle(
        fontFamily: fontFamily,
        fontSize: 12 * scale,
        height: 1.2,
        fontWeight: FontWeight.w500,
        color: foreground,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      final measure = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: radius * 0.9);
      final width = measure.width + 6;
      final height = measure.height + 4;
      measure.dispose();
      final middle = sector.startAngle + sector.sweepAngle / 2;
      final radii = sector.innerRadius == 0
          ? [
              sector.outerRadius * 0.60,
              sector.outerRadius * 0.70,
              sector.outerRadius * 0.48,
              sector.outerRadius * 0.82,
              sector.outerRadius * 0.35,
            ]
          : [(sector.innerRadius + sector.outerRadius) / 2];
      Rect? bounds;
      for (final distance in radii) {
        final position =
            center + Offset(math.cos(middle), math.sin(middle)) * distance;
        final candidate = Rect.fromCenter(
          center: position,
          width: width,
          height: height,
        );
        final points = [
          candidate.topLeft,
          candidate.topCenter,
          candidate.topRight,
          candidate.centerLeft,
          candidate.center,
          candidate.centerRight,
          candidate.bottomLeft,
          candidate.bottomCenter,
          candidate.bottomRight,
        ];
        if (points.every(
              // A short event can be narrower than a word. Keep its note
              // centered on the event angle without squeezing the typography.
              (point) =>
                  (point - center).distance >= sector.innerRadius + 3 &&
                  (point - center).distance <= sector.outerRadius - 3 &&
                  (sector.innerRadius == 0 && sector.outerRadius == radius ||
                      sector.contains(point, center, margin: 3)),
            ) &&
            !contents.any(
              (other) => other.bounds.inflate(5).overlaps(candidate),
            )) {
          bounds = candidate;
          break;
        }
      }
      if (bounds == null) continue;
      contents.add(
        ScheduleDialTime(
          text,
          bounds,
          style,
          '${item.title}, $text',
          scheduleId: item.id,
        ),
      );
      labelled.add(item.id);
    }
    return ScheduleDialLayout(
      center,
      radius,
      sectors,
      times,
      contents,
      separateRings: separateRings,
    );
  }
}
