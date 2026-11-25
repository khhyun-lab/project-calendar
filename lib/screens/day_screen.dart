import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

import '../widgets/app_glass.dart';

import '../stores/schedule_store.dart';
import '../stores/day_view_store.dart';
import '../widgets/circular_schedule.dart';
import '../features/life_plan/life_plan.dart';
import '../features/life_plan/life_plan_store.dart';
import '../features/life_plan/life_plan_sheet.dart';
import '../widgets/schedule_editor_sheet.dart';
import '../widgets/schedule_list.dart';
import '../theme/app_style.dart';

class DayScreen extends StatefulWidget {
  final ScheduleStore store;

  const DayScreen({
    super.key,
    required this.store,
    this.viewStore,
    this.active = true,
  });
  final DayViewStore? viewStore;

  /// False while another tab is showing; the clock stops to save battery.
  final bool active;

  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> with WidgetsBindingObserver {
  final _clock = ValueNotifier<DateTime>(DateTime.now());
  Timer? _clockTimer;
  DateTime _selectedDay = DateTime.now();
  DateTime _today = DateUtils.dateOnly(DateTime.now());
  bool _foreground = true;
  late final DayViewStore _views = widget.viewStore ?? DayViewStore.instance;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refresh);
    LifePlanStore.instance.addListener(_refresh);
    _views.addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
    _startClock();
  }

  void _startClock() {
    _clockTimer?.cancel();
    _clockTimer = null;
    _clock.value = DateTime.now();
    if (!widget.active || !_foreground) return;
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      _clock.value = now;
      _followMidnight(now);
    });
  }

  /// If the user was looking at today when the date changed, follow it.
  void _followMidnight(DateTime now) {
    if (DateUtils.isSameDay(_today, now)) return;
    final wasToday = DateUtils.isSameDay(_selectedDay, _today);
    setState(() {
      _today = DateUtils.dateOnly(now);
      if (wasToday) _selectedDay = now;
    });
  }

  @override
  void didUpdateWidget(DayScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _startClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      final now = DateTime.now();
      if (!DateUtils.isSameDay(_today, now)) {
        // Reopened on a later day: start from the new today.
        setState(() {
          _today = DateUtils.dateOnly(now);
          _selectedDay = now;
        });
      }
    }
    _startClock();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _clock.dispose();
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_refresh);
    LifePlanStore.instance.removeListener(_refresh);
    _views.removeListener(_refresh);
    super.dispose();
  }

  void _changeDay(int days) {
    setState(() {
      _selectedDay = DateTime(
        _selectedDay.year,
        _selectedDay.month,
        _selectedDay.day + days,
      );
    });
  }

  String _formatTime(DateTime date) {
    return '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _showLifePlan() async {
    final slot = await LifePlanSheet.show(
      context,
      _selectedDay,
      widget.store.schedules,
      LifePlanStore.instance,
    );
    if (!mounted || slot == null) return;
    final result = await ScheduleEditorSheet.show(
      context,
      day: slot.start,
      initialStart: slot.start,
      initialEnd: slot.start.add(const Duration(hours: 1)),
    );
    if (result != null && mounted) widget.store.saveSchedule(result);
  }

  Future<void> _setView(DayScheduleView view) async {
    try {
      await _views.save(view);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('보기 방식을 저장하지 못했어요')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rangeStart = DateTime(
      _selectedDay.year,
      _selectedDay.month,
      _selectedDay.day,
    );

    final rangeEnd = DateTime(
      _selectedDay.year,
      _selectedDay.month,
      _selectedDay.day + 1,
    );

    final schedules = widget.store.getSchedulesForDay(_selectedDay);
    final life = LifePlanStore.instance;
    final plan = LifePlanner.forDay(
      _selectedDay,
      widget.store.schedules,
      life.settings,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: [
            Row(
              children: [
                Expanded(
                  child: ValueListenableBuilder<DateTime>(
                    valueListenable: _clock,
                    builder: (context, now, _) => Text(
                      DateUtils.isSameDay(now, _selectedDay)
                          ? '오늘 · ${_formatTime(now)}'
                          : '${_selectedDay.year}년',
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.secondaryLabel,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                if (!DateUtils.isSameDay(_selectedDay, DateTime.now()))
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    onPressed: () =>
                        setState(() => _selectedDay = DateTime.now()),
                    child: const Text('오늘', style: TextStyle(fontSize: 17)),
                  ),
                IconButton(
                  tooltip: '이전 날짜',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    CupertinoIcons.chevron_back,
                    size: 20,
                    color: AppColors.accent,
                  ),
                  onPressed: () => _changeDay(-1),
                ),
                IconButton(
                  tooltip: '다음 날짜',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    CupertinoIcons.chevron_forward,
                    size: 20,
                    color: AppColors.accent,
                  ),
                  onPressed: () => _changeDay(1),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      Text(
                        '${_selectedDay.month}월 ${_selectedDay.day}일',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: AppColors.label,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${const ['월', '화', '수', '목', '금', '토', '일'][_selectedDay.weekday - 1]}요일',
                          style: const TextStyle(
                            fontSize: 17,
                            color: AppColors.secondaryLabel,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('life-plan-settings'),
                  tooltip: '생활 계획',
                  onPressed: _showLifePlan,
                  icon: Icon(
                    life.settings.enabled
                        ? CupertinoIcons.moon_zzz_fill
                        : CupertinoIcons.moon_zzz,
                    size: 21,
                    color: AppColors.accent,
                  ),
                ),
                PopupMenuButton<DayScheduleView>(
                  key: const ValueKey('day-view-mode'),
                  tooltip: '보기 방식',
                  onSelected: _setView,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(
                      key: const ValueKey('day-view-rings-option'),
                      value: DayScheduleView.rings,
                      checked: _views.view == DayScheduleView.rings,
                      child: const Text('원형'),
                    ),
                    CheckedPopupMenuItem(
                      key: const ValueKey('day-view-timeline-option'),
                      value: DayScheduleView.timeline,
                      checked: _views.view == DayScheduleView.timeline,
                      child: const Text('시간표'),
                    ),
                  ],
                  icon: const Icon(
                    CupertinoIcons.ellipsis_circle,
                    size: 22,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppContentSurface(
              child: CircularSchedule(
                clock: _clock,
                view: _views.view,
                rangeStart: rangeStart,
                rangeEnd: rangeEnd,
                schedules: [
                  ...schedules.where((s) => !LifePlanner.isOff(s)),
                  ...plan.blocks,
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Text(
                  '일정',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${schedules.length}',
                  style: const TextStyle(
                    fontSize: 17,
                    color: AppColors.secondaryLabel,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '일정 추가',
                  icon: const Icon(
                    CupertinoIcons.add,
                    size: 24,
                    color: AppColors.accent,
                  ),
                  onPressed: () =>
                      editSchedule(context, widget.store, day: _selectedDay),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (schedules.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  '일정 없음',
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.tertiaryLabel,
                  ),
                ),
              )
            else
              ScheduleList(
                schedules: schedules,
                day: _selectedDay,
                store: widget.store,
                keyPrefix: 'day-agenda',
              ),
          ],
        ),
      ),
    );
  }
}
