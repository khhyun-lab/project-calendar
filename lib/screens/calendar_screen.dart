import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../models/schedule.dart';
import '../stores/schedule_store.dart';
import '../theme/app_style.dart';
import '../widgets/app_glass.dart';
import '../widgets/schedule_list.dart';

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

class CalendarScreen extends StatefulWidget {
  final ScheduleStore store;

  const CalendarScreen({super.key, required this.store});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with WidgetsBindingObserver {
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  DateTime _today = DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_refresh);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final now = DateTime.now();
    if (DateUtils.isSameDay(_today, now)) return;
    // The app stayed in memory past midnight: move to the new day.
    setState(() {
      _today = DateUtils.dateOnly(now);
      _selectedDay = now;
      _focusedDay = now;
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  List<Schedule> _schedulesFor(DateTime day) =>
      widget.store.getSchedulesForDay(day);

  void _moveMonth(int delta) => setState(() {
    _focusedDay = DateTime(_focusedDay.year, _focusedDay.month + delta, 1);
  });

  Future<void> _edit({Schedule? schedule}) => editSchedule(
    context,
    widget.store,
    day: _selectedDay,
    schedule: schedule,
  );

  Widget _dayNumber(
    DateTime day, {
    Color? fill,
    Color? color,
    FontWeight weight = FontWeight.w400,
  }) {
    final weekend = day.weekday == DateTime.sunday;
    return Center(
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: fill == null
            ? null
            : BoxDecoration(color: fill, shape: BoxShape.circle),
        child: Text(
          '${day.day}',
          style: TextStyle(
            fontSize: 16,
            fontWeight: weight,
            color: color ?? (weekend ? AppColors.destructive : AppColors.label),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
    child: Row(
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${_focusedDay.year}년 ${_focusedDay.month}월',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.label,
                letterSpacing: -0.4,
              ),
            ),
          ),
        ),
        const Spacer(),
        CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          onPressed: () {
            final now = DateTime.now();
            setState(() {
              _selectedDay = now;
              _focusedDay = now;
            });
          },
          child: const Text('오늘', style: TextStyle(fontSize: 17)),
        ),
        IconButton(
          tooltip: '이전 달',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            CupertinoIcons.chevron_back,
            size: 20,
            color: AppColors.accent,
          ),
          onPressed: () => _moveMonth(-1),
        ),
        IconButton(
          tooltip: '다음 달',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            CupertinoIcons.chevron_forward,
            size: 20,
            color: AppColors.accent,
          ),
          onPressed: () => _moveMonth(1),
        ),
      ],
    ),
  );

  Widget _calendar() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: AppContentSurface(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
      radius: AppRadius.card,
      child: TableCalendar<Schedule>(
        firstDay: DateTime(2020, 1, 1),
        lastDay: DateTime(2035, 12, 31),
        focusedDay: _focusedDay,
        calendarFormat: CalendarFormat.month,
        headerVisible: false,
        availableCalendarFormats: const {CalendarFormat.month: 'Month'},
        eventLoader: _schedulesFor,
        rowHeight: 46,
        daysOfWeekHeight: 22,
        selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
        onDaySelected: (selectedDay, focusedDay) => setState(() {
          _selectedDay = selectedDay;
          _focusedDay = focusedDay;
        }),
        onPageChanged: (focusedDay) => setState(() => _focusedDay = focusedDay),
        calendarBuilders: CalendarBuilders<Schedule>(
          dowBuilder: (context, day) => Center(
            child: Text(
              _weekdays[day.weekday - 1],
              style: TextStyle(
                fontSize: 12,
                color: day.weekday == DateTime.sunday
                    ? AppColors.destructive
                    : AppColors.secondaryLabel,
              ),
            ),
          ),
          selectedBuilder: (context, day, _) => _dayNumber(
            day,
            fill: isSameDay(day, DateTime.now())
                ? AppColors.destructive
                : AppColors.label,
            // Selected-day fill is the label colour, which is white in dark mode.
            color: AppColors.isDark && !isSameDay(day, DateTime.now())
                ? Colors.black
                : Colors.white,
            weight: FontWeight.w600,
          ),
          todayBuilder: (context, day, _) => _dayNumber(
            day,
            color: AppColors.destructive,
            weight: FontWeight.w600,
          ),
          defaultBuilder: (context, day, _) => _dayNumber(day),
          outsideBuilder: (context, day, _) =>
              _dayNumber(day, color: AppColors.tertiaryLabel),
          markerBuilder: (context, day, events) {
            if (events.isEmpty) return null;
            return Positioned(
              bottom: 3,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in events.take(3))
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: s.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final selected = _schedulesFor(_selectedDay);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _calendar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selectedDay.month}월 ${_selectedDay.day}일 '
                      '${_weekdays[_selectedDay.weekday - 1]}요일',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.secondaryLabel,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '일정 추가',
                    icon: Icon(
                      CupertinoIcons.add,
                      color: AppColors.accent,
                      size: 24,
                    ),
                    onPressed: () => _edit(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: selected.isEmpty
                  ? Padding(
                      padding: EdgeInsets.only(top: 28),
                      child: Text(
                        '일정 없음',
                        style: TextStyle(
                          fontSize: 15,
                          color: AppColors.tertiaryLabel,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                      child: ScheduleList(
                        schedules: selected,
                        day: _selectedDay,
                        store: widget.store,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
