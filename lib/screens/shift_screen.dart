import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_style.dart';

import '../widgets/app_glass.dart';

import '../models/schedule.dart';
import '../models/shift_type.dart';
import '../stores/schedule_store.dart';
import '../widgets/schedule_editor_sheet.dart';
import '../stores/shift_type_store.dart';
import '../features/shift_photo/shift_photo_screen.dart';
import '../features/shift_repeat/shift_repeat_sheet.dart';
import '../features/shift_share/shift_share.dart';
import '../features/work/work_screen.dart';
import '../stores/ledger_store.dart';

class ShiftScreen extends StatefulWidget {
  final ScheduleStore store;

  const ShiftScreen({super.key, required this.store, this.types, this.ledger});
  final ShiftTypeStore? types;

  /// For adding the estimated pay as income.
  final LedgerStore? ledger;

  @override
  State<ShiftScreen> createState() => _ShiftScreenState();
}

class _ShiftScreenState extends State<ShiftScreen> {
  DateTime _currentMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );

  // 사용자가 정의한 근무 형태 목록 (자유롭게 추가/수정/삭제 가능)
  late List<ShiftType> _shiftTypes;

  // 현재 선택된 스탬프 근무 (선택 후 달력 날짜 탭 시 즉시 칠해짐)
  ShiftType? _selectedStampType;
  bool _isEraserMode = false;
  bool _multiSelect = false;
  final Set<DateTime> _selectedDays = {};

  @override
  void initState() {
    super.initState();
    _shiftTypes = List.from(_typeStore.types);
    widget.store.addListener(_refresh);
    _typeStore.addListener(_typesChanged);
  }

  ShiftTypeStore get _typeStore => widget.types ?? ShiftTypeStore.instance;

  /// Presets can change underneath us when another device syncs.
  void _typesChanged() {
    if (!mounted) return;
    setState(() {
      _shiftTypes = List.from(_typeStore.types);
      final stamp = _selectedStampType;
      if (stamp != null) {
        _selectedStampType = _shiftTypes
            .where((t) => t.id == stamp.id)
            .firstOrNull;
      }
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_refresh);
    _typeStore.removeListener(_typesChanged);
    super.dispose();
  }

  void _changeMonth(int delta) {
    setState(() {
      _currentMonth = DateTime(
        _currentMonth.year,
        _currentMonth.month + delta,
        1,
      );
    });
  }

  int get _daysInMonth {
    final nextMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    return nextMonth.subtract(const Duration(days: 1)).day;
  }

  // 특정 일자의 근무 스케줄 찾기
  Schedule? _getShiftForDay(DateTime day) {
    final schedules = widget.store.getSchedulesForDay(day);
    for (final s in schedules) {
      if (s.isShift && DateUtils.isSameDay(s.startTime, day)) return s;
    }
    return null;
  }

  // 날짜 탭 시 스탬프 찍기 또는 수정
  void _onDayTapped(DateTime day) {
    if (_multiSelect) {
      setState(() {
        if (!_selectedDays.add(day)) _selectedDays.remove(day);
      });
      return;
    }
    final existingShift = _getShiftForDay(day);

    if (_isEraserMode) {
      if (existingShift != null) {
        _changeShifts([day], '${day.month}월 ${day.day}일 근무를 지웠어요', () {
          widget.store.deleteSchedule(existingShift.id);
        });
      }
      return;
    }

    if (_selectedStampType != null) {
      _applySingleShift(day, _selectedStampType!);
      return;
    }

    // 선택된 스탬프가 없으면 빠른 선택 팝업 표시
    _showDayShiftPicker(day, existingShift);
  }

  void _applySingleShift(DateTime day, ShiftType type) {
    _changeShifts([day], '${day.month}월 ${day.day}일 ${type.name}', () {
      widget.store.replaceShiftsForDays([type.scheduleOn(day)]);
    });
  }

  /// Applies a shift edit and offers one-step undo for the touched days.
  void _changeShifts(
    Iterable<DateTime> days,
    String message,
    VoidCallback change,
  ) {
    final touched = days.toList();
    final before = widget.store.shiftsStartingOn(touched);
    change();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        // Snackbars with an action stay until dismissed unless told otherwise.
        persist: false,
        action: SnackBarAction(
          label: '실행 취소',
          onPressed: () => widget.store.restoreShifts(touched, before),
        ),
      ),
    );
  }

  void _toggleMultiSelect() {
    setState(() {
      _multiSelect = !_multiSelect;
      _selectedDays.clear();
      _isEraserMode = false;
    });
  }

  void _applySelectedDays() {
    final type = _selectedStampType;
    if (type == null || _selectedDays.isEmpty) return;
    final days = _selectedDays.toList();
    _changeShifts(days, '${days.length}일에 ${type.name} 입력', () {
      widget.store.replaceShiftsForDays([
        for (final day in days) type.scheduleOn(day),
      ]);
    });
    setState(() {
      _selectedDays.clear();
      _multiSelect = false;
    });
  }

  // 날짜 탭 시 근무 선택 바텀시트
  void _showDayShiftPicker(DateTime day, Schedule? current) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${day.month}월 ${day.day}일',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.label,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ..._shiftTypes.map((type) {
                    return ActionChip(
                      avatar: CircleAvatar(
                        backgroundColor: type.color,
                        radius: 6,
                      ),
                      label: Text(type.name),
                      onPressed: () {
                        _applySingleShift(day, type);
                        Navigator.pop(ctx);
                      },
                    );
                  }),
                  if (current != null)
                    ActionChip(
                      label: Text(
                        '지우기',
                        style: TextStyle(color: AppColors.destructive),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _changeShifts(
                          [day],
                          '${day.month}월 ${day.day}일 근무를 지웠어요',
                          () {
                            widget.store.deleteSchedule(current.id);
                          },
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  // 등록된 근무 목록 전체 관리 (기본 주간/야간/당직/OFF 포함 수정 및 삭제)
  void _showShiftTypeManageSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '근무 종류',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: AppColors.label,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(CupertinoIcons.add, size: 16),
                        label: const Text('추가'),
                        onPressed: () async {
                          Navigator.pop(sheetCtx);
                          await _editShiftTypeDialog();
                          if (mounted) _showShiftTypeManageSheet();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_shiftTypes.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          '근무 종류가 없어요.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.secondaryLabel),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _shiftTypes.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, idx) {
                          final type = _shiftTypes[idx];
                          final timeStr = type.isOff
                              ? '휴무'
                              : '${_hm(type.startTime)} – ${_hm(type.endTime)}${type.isNextDay ? ' (다음 날)' : ''}';

                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: type.color,
                              radius: 12,
                              child: Text(
                                type.name.isNotEmpty ? type.name[0] : '',
                                style: TextStyle(
                                  color: _ink(type.color),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            title: Text(
                              type.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                color: AppColors.label,
                              ),
                            ),
                            subtitle: Text(
                              timeStr,
                              style: TextStyle(
                                fontSize: 15,
                                color: AppColors.secondaryLabel,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(
                                    CupertinoIcons.pencil,
                                    size: 20,
                                    color: AppColors.secondaryLabel,
                                  ),
                                  tooltip: '수정',
                                  onPressed: () async {
                                    Navigator.pop(sheetCtx);
                                    await _editShiftTypeDialog(type: type);
                                    if (mounted) _showShiftTypeManageSheet();
                                  },
                                ),
                                IconButton(
                                  icon: Icon(
                                    CupertinoIcons.trash,
                                    size: 19,
                                    color: AppColors.destructive,
                                  ),
                                  tooltip: '삭제',
                                  onPressed: () async {
                                    if (!await _confirmRemoveType(type)) return;
                                    _removeType(type.id);
                                    setSheetState(() {});
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _persistTypes() async {
    try {
      await (widget.types ?? ShiftTypeStore.instance).save(_shiftTypes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('근무 설정을 저장하지 못했어요. 다시 시도해 주세요.')),
        );
      }
    }
  }

  Future<bool> _confirmRemoveType(ShiftType type) async =>
      await showCupertinoDialog<bool>(
        context: context,
        builder: (dialog) => CupertinoAlertDialog(
          title: Text('\'${type.name}\' 근무를 삭제할까요?'),
          content: const Text('이미 입력한 근무는 달력에 남아 있어요.'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('취소'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('삭제'),
            ),
          ],
        ),
      ) ==
      true;

  void _removeType(String id) {
    setState(() {
      _shiftTypes.removeWhere((t) => t.id == id);
      if (_selectedStampType?.id == id) _selectedStampType = null;
    });
    _persistTypes();
  }

  Future<void> _editShiftTypeDialog({ShiftType? type}) async {
    final updated = await ScheduleEditorSheet.showShiftType(
      context,
      type: type,
      onDelete: type == null ? null : () => _removeType(type.id),
    );
    if (!mounted || updated == null) return;
    setState(() {
      final index = _shiftTypes.indexWhere((t) => t.id == updated.id);
      if (index < 0) {
        _shiftTypes.add(updated);
      } else {
        _shiftTypes[index] = updated;
      }
      if (_selectedStampType?.id == updated.id) _selectedStampType = updated;
    });
    await _persistTypes();
    if (!mounted) return;
    if (type != null) {
      // Name, note and color follow the type everywhere. New hours apply from
      // today so past records keep the hours that were actually worked.
      final today = DateUtils.dateOnly(DateTime.now());
      final changed = widget.store.schedules
          .where((s) => s.isShift && s.shiftTypeId == updated.id)
          .map((s) {
            final day = DateUtils.dateOnly(s.startTime);
            final fresh = updated.scheduleOn(day);
            final retime = !day.isBefore(today);
            return Schedule(
              id: s.id,
              title: updated.name,
              displayText: updated.displayText,
              startTime: retime ? fresh.startTime : s.startTime,
              endTime: retime ? fresh.endTime : s.effectiveEndTime,
              colorIndex: updated.colorIndex,
              customColorValue: updated.customColorValue,
              isShift: true,
              shiftTypeId: s.shiftTypeId,
            );
          })
          .toList();
      if (changed.isNotEmpty) widget.store.saveMultipleSchedules(changed);
    }
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    bool destructive = false,
  }) {
    final color = destructive ? AppColors.destructive : AppColors.label;
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
  }

  Future<void> _openWork(WorkTab tab) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => WorkScreen(
        store: widget.store,
        ledger: widget.ledger,
        types: _typeStore,
        initialMonth: _currentMonth,
        initialTab: tab,
      ),
    ),
  );

  Future<void> _showRotationDialog() async {
    final shifts = await ShiftRepeatSheet.show(
      context,
      _currentMonth,
      _shiftTypes,
    );
    if (!mounted || shifts == null || shifts.isEmpty) return;
    widget.store.replaceShiftsForDays(shifts);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('근무 ${shifts.length}일을 입력했어요')));
  }

  // 해당 월 전체 삭제
  void _clearMonth() {
    final start = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final end = DateTime(_currentMonth.year, _currentMonth.month + 1, 0);

    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('이번 달 근무 삭제'),
        content: Text('${_currentMonth.month}월 근무를 모두 지울까요? 일반 일정은 그대로예요.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              final days = [
                for (
                  var d = start;
                  !d.isAfter(end);
                  d = DateTime(d.year, d.month, d.day + 1)
                )
                  d,
              ];
              _changeShifts(days, '${_currentMonth.month}월 근무를 지웠어요', () {
                widget.store.clearShiftsInRange(start, end);
              });
            },
            child: const Text('삭제'),
          ),
        ],
      ),
    );
  }

  static String _hm(TimeOfDay? t) => t == null
      ? ''
      : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Color _ink(Color color) =>
      color.computeLuminance() > 0.45 ? const Color(0xFF17202A) : Colors.white;

  Widget _dayCell(DateTime day, int column) {
    final shift = _getShiftForDay(day);
    final today = DateUtils.isSameDay(day, DateTime.now());
    final selected = _multiSelect && _selectedDays.contains(day);
    return InkWell(
      key: ValueKey('shift-day-${day.day}'),
      borderRadius: BorderRadius.circular(AppRadius.small),
      onTap: () => _onDayTapped(day),
      child: Semantics(
        selected: selected,
        label: '${day.month}월 ${day.day}일',
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accentSoft
                : shift?.color.withValues(alpha: 0.12) ??
                      (today
                          ? AppColors.accentSoft
                          : AppColors.isDark
                          ? AppColors.surface
                          : Colors.white.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(AppRadius.small),
            border: Border.all(
              color: selected || today
                  ? AppColors.accent
                  : shift?.color.withValues(alpha: 0.28) ?? AppColors.separator,
              width: selected
                  ? 2
                  : today
                  ? 1.5
                  : 0.7,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final date = FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                    color: column == 0
                        ? AppColors.destructive
                        : column == 6
                        ? AppColors.accent
                        : AppColors.label,
                  ),
                ),
              );
              final badge = shift == null
                  ? const SizedBox.shrink()
                  : Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: shift.color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          shift.title,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _ink(shift.color),
                          ),
                        ),
                      ),
                    );
              if (constraints.maxHeight < 40) {
                return Row(
                  children: [
                    Expanded(child: date),
                    if (shift != null) ...[
                      const SizedBox(width: 2),
                      Expanded(flex: 2, child: badge),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  Flexible(child: date),
                  Expanded(flex: 2, child: Center(child: badge)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firstWeekday =
        DateTime(_currentMonth.year, _currentMonth.month, 1).weekday % 7;
    final rows = (firstWeekday + _daysInMonth + 6) ~/ 7;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            IconButton(
              tooltip: '근무표 이전 달',
              icon: const Icon(CupertinoIcons.chevron_back, size: 20),
              onPressed: () => _changeMonth(-1),
            ),
            Expanded(
              child: Text(
                '${_currentMonth.year}년 ${_currentMonth.month}월',
                maxLines: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: '근무표 다음 달',
              icon: const Icon(CupertinoIcons.chevron_forward, size: 20),
              onPressed: () => _changeMonth(1),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '근무표 공유',
            icon: const Icon(CupertinoIcons.share, size: 20),
            onPressed: () => ShiftShareSheet.show(
              context,
              _currentMonth,
              widget.store.schedules,
            ),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('shift-more'),
            tooltip: '더보기',
            icon: const Icon(CupertinoIcons.ellipsis_circle, size: 22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            onSelected: (value) => switch (value) {
              'work' => _openWork(WorkTab.pay),
              'leave' => _openWork(WorkTab.leave),
              'swaps' => _openWork(WorkTab.swaps),
              'repeat' => _showRotationDialog(),
              _ => _clearMonth(),
            },
            itemBuilder: (_) => [
              _menuItem('work', CupertinoIcons.money_dollar_circle, '급여 계산'),
              _menuItem('leave', CupertinoIcons.sun_max, '연차'),
              _menuItem('swaps', CupertinoIcons.arrow_2_squarepath, '근무 교환 기록'),
              const PopupMenuDivider(),
              _menuItem('repeat', CupertinoIcons.repeat, '근무 반복'),
              _menuItem(
                'clear',
                CupertinoIcons.trash,
                '이번 달 근무 삭제',
                destructive: true,
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(CupertinoIcons.camera, size: 17),
                    label: const Text(
                      '사진으로 입력',
                      style: TextStyle(fontSize: 14),
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ShiftPhotoScreen(
                          store: widget.store,
                          month: _currentMonth,
                          types: _shiftTypes,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  key: const ValueKey('shift-multi-select'),
                  onPressed: _toggleMultiSelect,
                  icon: Icon(
                    _multiSelect
                        ? CupertinoIcons.xmark
                        : CupertinoIcons.checkmark_circle,
                    size: 17,
                  ),
                  label: Text(
                    _multiSelect ? '선택 취소' : '여러 날 선택',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Text(
                      ['일', '월', '화', '수', '목', '금', '토'][col],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: col == 0
                            ? AppColors.destructive
                            : col == 6
                            ? AppColors.accent
                            : AppColors.secondaryLabel,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              key: const ValueKey('shift-month-grid'),
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              child: Column(
                children: [
                  for (var row = 0; row < rows; row++)
                    Expanded(
                      child: Row(
                        children: [
                          for (var col = 0; col < 7; col++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child:
                                    row * 7 + col - firstWeekday + 1 < 1 ||
                                        row * 7 + col - firstWeekday + 1 >
                                            _daysInMonth
                                    ? const SizedBox.shrink()
                                    : _dayCell(
                                        DateTime(
                                          _currentMonth.year,
                                          _currentMonth.month,
                                          row * 7 + col - firstWeekday + 1,
                                        ),
                                        col,
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 8),
            child: AppGlass(
              radius: AppRadius.sheet,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _multiSelect
                              ? '${_selectedDays.length}일 선택됨'
                              : _selectedStampType != null
                              ? '누르는 날짜에 ${_selectedStampType!.name} 입력'
                              : _isEraserMode
                              ? '누르는 날짜의 근무를 지워요'
                              : '근무를 고르고 날짜를 누르세요',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        onPressed: _showShiftTypeManageSheet,
                        icon: const Icon(
                          CupertinoIcons.slider_horizontal_3,
                          size: 15,
                        ),
                        label: const Text(
                          '근무 종류',
                          style: TextStyle(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                if (!_multiSelect)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      showCheckmark: false,
                                      visualDensity: VisualDensity.compact,
                                      selected: _isEraserMode,
                                      label: const Text('지우개'),
                                      onSelected: (v) => setState(() {
                                        _isEraserMode = v;
                                        if (v) _selectedStampType = null;
                                      }),
                                    ),
                                  ),
                                for (final type in _shiftTypes)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: InkWell(
                                      onLongPress: () =>
                                          _editShiftTypeDialog(type: type),
                                      child: ChoiceChip(
                                        key: ValueKey('shift-stamp-${type.id}'),
                                        showCheckmark: false,
                                        visualDensity: VisualDensity.compact,
                                        selected:
                                            !_isEraserMode &&
                                            _selectedStampType?.id == type.id,
                                        backgroundColor: type.color.withValues(
                                          alpha: 0.12,
                                        ),
                                        selectedColor: type.color,
                                        avatar: CircleAvatar(
                                          radius: 5,
                                          backgroundColor: type.color,
                                        ),
                                        label: Text(
                                          type.name,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                !_isEraserMode &&
                                                    _selectedStampType?.id ==
                                                        type.id
                                                ? _ink(type.color)
                                                : AppColors.label,
                                          ),
                                        ),
                                        onSelected: (v) => setState(() {
                                          _isEraserMode = false;
                                          _selectedStampType = v ? type : null;
                                        }),
                                      ),
                                    ),
                                  ),
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: const Icon(
                                    CupertinoIcons.add,
                                    size: 15,
                                  ),
                                  label: const Text('추가'),
                                  onPressed: () => _editShiftTypeDialog(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_multiSelect) ...[
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const ValueKey('shift-apply-selected'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            onPressed:
                                _selectedDays.isEmpty ||
                                    _selectedStampType == null
                                ? null
                                : _applySelectedDays,
                            child: Text(
                              '${_selectedDays.length}일 적용',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
