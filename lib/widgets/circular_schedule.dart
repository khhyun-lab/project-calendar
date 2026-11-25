import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../models/schedule.dart';
import 'day_dial.dart';
import 'schedule_dial_layout.dart';
import 'schedule_overlap_timeline.dart';
import '../stores/day_view_store.dart';

class CircularSchedule extends StatefulWidget {
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final List<Schedule> schedules;
  final ValueListenable<DateTime>? clock;
  final DayScheduleView view;
  const CircularSchedule({
    super.key,
    required this.rangeStart,
    required this.rangeEnd,
    required this.schedules,
    this.clock,
    this.view = DayScheduleView.rings,
  });

  @override
  State<CircularSchedule> createState() => _CircularScheduleState();
}

class _CircularScheduleState extends State<CircularSchedule> {
  String? _selectedId;
  @override
  void didUpdateWidget(covariant CircularSchedule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.rangeStart, widget.rangeStart)) {
      _selectedId = null;
    }
  }

  void select(String? id) =>
      setState(() => _selectedId = _selectedId == id ? null : id);
  String clock(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  String timeRange(Schedule item) {
    final end = item.effectiveEndTime;
    return DateUtils.isSameDay(item.startTime, end)
        ? '${clock(item.startTime)}–${clock(end)}'
        : '${item.startTime.month}.${item.startTime.day} ${clock(item.startTime)}–${end.month}.${end.day} ${clock(end)}';
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      ScheduleDialLayout calculate(double side) => ScheduleDialLayout.forDay(
        day: widget.rangeStart,
        schedules: widget.schedules,
        size: Size.square(side),
        textScaler: MediaQuery.textScalerOf(context),
        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        separateRings: true,
        outerPadding: 6,
        showBoundaryTimes: false,
      );
      final side = constraints.maxWidth;
      final layout = calculate(side);
      final visible = {
        for (final sector in layout.sectors)
          sector.schedule.id: sector.schedule,
      }.values.toList();
      final focused = visible.any((s) => s.id == _selectedId)
          ? _selectedId
          : null;
      if (widget.view == DayScheduleView.timeline) {
        final timeline = ScheduleOverlapTimeline(
          day: widget.rangeStart,
          schedules: visible,
          selectedId: focused,
          onSelect: select,
          timeRange: timeRange,
          clock: widget.clock,
        );
        return constraints.hasBoundedHeight
            ? SingleChildScrollView(child: timeline)
            : timeline;
      }
      final dial = DayDial(
        day: widget.rangeStart,
        schedules: widget.schedules,
        clock: widget.clock,
        selectedId: focused,
        onSelect: select,
      );
      return constraints.hasBoundedHeight
          ? SingleChildScrollView(child: dial)
          : dial;
    },
  );
}
