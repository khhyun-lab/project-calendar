import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../features/event_repeat/event_repeat.dart';
import '../models/schedule.dart';
import '../models/schedule_color.dart';
import '../models/shift_type.dart';
import '../theme/app_style.dart';
import 'schedule_color_palette.dart';
import 'schedule_color_picker.dart';

/// What the editor produced for an event.
class ScheduleEdit {
  const ScheduleEdit(this.schedule, {this.repeat, this.following = false});
  final Schedule schedule;

  /// New events only: also create the repeats.
  final RepeatRule? repeat;

  /// Editing a repeat: apply to this and the following occurrences.
  final bool following;
}

class ScheduleEditorSheet extends StatefulWidget {
  const ScheduleEditorSheet({
    super.key,
    required this.day,
    this.schedule,
    this.initialStart,
    this.initialEnd,
    this.shiftTypeMode = false,
    this.initialOff = false,
    this.onDelete,
    this.onDeleteFollowing,
    this.initialLeaveDays = 0,
  });
  final DateTime day;
  final Schedule? schedule;
  final DateTime? initialStart, initialEnd;
  final bool shiftTypeMode, initialOff;

  /// Called after the user confirms deletion. Shown only when non-null.
  final VoidCallback? onDelete;

  /// For a repeating event: delete it and the later occurrences.
  final VoidCallback? onDeleteFollowing;

  /// Shift types only: annual leave used per day.
  final double initialLeaveDays;

  static Future<T?> _present<T>(BuildContext context, Widget sheet) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppColors.groupedBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        builder: (_) => sheet,
      );

  static Future<ShiftType?> showShiftType(
    BuildContext context, {
    ShiftType? type,
    VoidCallback? onDelete,
  }) {
    final now = DateTime.now();
    final start = type?.startTime ?? const TimeOfDay(hour: 9, minute: 0);
    final end = type?.endTime ?? const TimeOfDay(hour: 18, minute: 0);
    final begin = DateTime(
      now.year,
      now.month,
      now.day,
      start.hour,
      start.minute,
    );
    final finish = DateTime(
      now.year,
      now.month,
      now.day + (type?.isNextDay == true ? 1 : 0),
      end.hour,
      end.minute,
    );
    return _present<ShiftType>(
      context,
      ScheduleEditorSheet(
        day: now,
        shiftTypeMode: true,
        initialOff: type?.isOff ?? false,
        initialLeaveDays: type?.leaveDays ?? 0,
        onDelete: onDelete,
        initialStart: begin,
        initialEnd: finish,
        schedule: type == null
            ? null
            : Schedule(
                id: type.id,
                title: type.name,
                displayText: type.displayText,
                startTime: begin,
                endTime: finish,
                colorIndex: type.colorIndex,
                customColorValue: type.customColorValue,
                isShift: true,
                shiftTypeId: type.id,
              ),
      ),
    );
  }

  static Future<Schedule?> show(
    BuildContext context, {
    required DateTime day,
    Schedule? schedule,
    DateTime? initialStart,
    DateTime? initialEnd,
    VoidCallback? onDelete,
  }) => edit(
    context,
    day: day,
    schedule: schedule,
    initialStart: initialStart,
    initialEnd: initialEnd,
    onDelete: onDelete,
  ).then((r) => r?.schedule);

  static Future<ScheduleEdit?> edit(
    BuildContext context, {
    required DateTime day,
    Schedule? schedule,
    DateTime? initialStart,
    DateTime? initialEnd,
    VoidCallback? onDelete,
    VoidCallback? onDeleteFollowing,
  }) => _present<ScheduleEdit>(
    context,
    ScheduleEditorSheet(
      day: day,
      schedule: schedule,
      initialStart: initialStart,
      initialEnd: initialEnd,
      onDelete: onDelete,
      onDeleteFollowing: onDeleteFollowing,
    ),
  );

  @override
  State<ScheduleEditorSheet> createState() => _ScheduleEditorSheetState();
}

class _ScheduleEditorSheetState extends State<ScheduleEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _display;

  /// For all-day events [_end] holds the last included day at 00:00.
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late bool _isOff;
  late int _color;
  int? _customColorValue;
  bool _invalidTitle = false;
  RepeatFrequency? _repeat;
  late double _leaveDays = widget.initialLeaveDays;
  late DateTime _repeatUntil;

  bool get _isNew => widget.schedule == null;
  bool get _inSeries =>
      widget.schedule != null && seriesOf(widget.schedule!.id) != null;
  bool get _shiftMode => widget.shiftTypeMode;

  Color get _selectedColor => _customColorValue == null
      ? ScheduleColor.colors[_color.clamp(0, ScheduleColor.colors.length - 1)]
      : Color(_customColorValue!);

  DateTime get _savedStart => _allDay ? DateUtils.dateOnly(_start) : _start;
  DateTime get _savedEnd =>
      _allDay ? DateUtils.dateOnly(_end).add(const Duration(days: 1)) : _end;

  String? get _timeError {
    if (_shiftMode) return null;
    if (_allDay) {
      return DateUtils.dateOnly(_end).isBefore(DateUtils.dateOnly(_start))
          ? '종료일이 시작일보다 빨라요.'
          : _repeatError;
    }
    if (_end.isAtSameMomentAs(_start)) return '시작과 종료 시간이 같아요.';
    if (_end.isBefore(_start)) return '종료 시간이 시작 시간보다 빨라요.';
    return _repeatError;
  }

  String? get _repeatError {
    if (_repeat == null) return null;
    if (_repeatUntil.isBefore(DateUtils.dateOnly(_start))) {
      return '반복 종료일이 시작일보다 빨라요.';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final schedule = widget.schedule;
    _isOff = widget.initialOff;
    _title = TextEditingController(text: schedule?.title ?? '');
    _display = TextEditingController(text: schedule?.displayText ?? '');
    _color = schedule?.colorIndex ?? 0;
    _customColorValue = schedule?.customColorValue;
    _allDay = !_shiftMode && (schedule?.isAllDay ?? false);

    final day = DateUtils.dateOnly(widget.day);
    _start =
        widget.initialStart ??
        schedule?.startTime ??
        day.add(const Duration(hours: 9));
    _end =
        widget.initialEnd ??
        schedule?.effectiveEndTime ??
        _start.add(const Duration(hours: 1));
    if (_allDay) {
      _end = DateUtils.dateOnly(_end).subtract(const Duration(days: 1));
    }
    _repeatUntil = RepeatRule.defaultUntil(_start);
  }

  @override
  void dispose() {
    _title.dispose();
    _display.dispose();
    super.dispose();
  }

  static DateTime _at(DateTime date, int hour, int minute) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  void _setStart(DateTime value) {
    // Moving the start keeps the length, like the system Calendar app.
    final length = _end.difference(_start);
    setState(() {
      _start = value;
      _end = value.add(length);
    });
  }

  void _setEndTime(DateTime picked) {
    // An earlier end on the start day means an overnight event. Shift types
    // have no dates, so an equal time there is a 24-hour duty.
    var value = _at(_shiftMode ? _start : _end, picked.hour, picked.minute);
    final overnight = _shiftMode
        ? !value.isAfter(_start)
        : DateUtils.isSameDay(_end, _start) && value.isBefore(_start);
    if (overnight) value = value.add(const Duration(days: 1));
    setState(() => _end = value);
  }

  void _toggleAllDay(bool value) {
    setState(() {
      _allDay = value;
      if (value) {
        _end = DateUtils.dateOnly(_end);
        if (_end.isBefore(DateUtils.dateOnly(_start))) {
          _end = DateUtils.dateOnly(_start);
        }
      } else {
        _start = _at(_start, 9, 0);
        _end = _at(_end, 10, 0);
      }
    });
  }

  Future<DateTime?> _pick({
    required String title,
    required DateTime initial,
    required CupertinoDatePickerMode mode,
  }) {
    FocusScope.of(context).unfocus();
    var value = initial;
    return showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (popup) => Container(
        height: 300 + MediaQuery.paddingOf(popup).bottom,
        color: CupertinoColors.systemBackground.resolveFrom(popup),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(popup),
                      child: const Text('취소'),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(popup, value),
                      child: const Text(
                        '완료',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: mode,
                  use24hFormat: true,
                  dateOrder: DatePickerDateOrder.ymd,
                  initialDateTime: initial,
                  onDateTimeChanged: (date) => value = date,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate(bool start) async {
    final current = start ? _start : _end;
    final chosen = await _pick(
      title: start ? '시작일' : '종료일',
      initial: DateUtils.dateOnly(current),
      mode: CupertinoDatePickerMode.date,
    );
    if (!mounted || chosen == null) return;
    final value = _at(chosen, current.hour, current.minute);
    if (start) {
      _setStart(value);
    } else {
      setState(() => _end = value);
    }
  }

  Future<void> _pickTime(bool start) async {
    final current = start ? _start : _end;
    final chosen = await _pick(
      title: start ? '시작 시간' : '종료 시간',
      initial: _at(DateTime(2026), current.hour, current.minute),
      mode: CupertinoDatePickerMode.time,
    );
    if (!mounted || chosen == null) return;
    if (start) {
      _setStart(_at(_start, chosen.hour, chosen.minute));
    } else {
      _setEndTime(chosen);
    }
  }

  /// Returns null when cancelled, otherwise whether to include the
  /// following occurrences.
  Future<bool?> _askScope({required bool delete}) =>
      showCupertinoModalPopup<bool>(
        context: context,
        builder: (sheet) => CupertinoActionSheet(
          message: const Text('반복되는 일정이에요.'),
          actions: [
            CupertinoActionSheetAction(
              isDestructiveAction: delete,
              onPressed: () => Navigator.pop(sheet, false),
              child: Text(delete ? '이 일정만 삭제' : '이 일정만 저장'),
            ),
            CupertinoActionSheetAction(
              isDestructiveAction: delete,
              onPressed: () => Navigator.pop(sheet, true),
              child: Text(delete ? '이후 일정 모두 삭제' : '이후 일정 모두 저장'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheet),
            child: const Text('취소'),
          ),
        ),
      );

  Future<void> _confirmDelete() async {
    if (_inSeries && widget.onDeleteFollowing != null) {
      final following = await _askScope(delete: true);
      if (following == null || !mounted) return;
      (following ? widget.onDeleteFollowing! : widget.onDelete!)();
      Navigator.pop(context);
      return;
    }
    final shift = _shiftMode;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(shift ? '근무 종류를 삭제할까요?' : '일정을 삭제할까요?'),
        content: shift ? const Text('이미 입력한 근무는 달력에 남아 있어요.') : null,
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
    );
    if (confirmed != true || !mounted) return;
    widget.onDelete!();
    Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _invalidTitle = true);
      return;
    }
    if (_timeError != null) return;
    final text = _display.text.trim();
    if (_shiftMode) {
      Navigator.pop(
        context,
        ShiftType(
          id:
              widget.schedule?.shiftTypeId ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          name: _title.text.trim(),
          displayText: text.isEmpty ? null : text,
          startTime: _isOff ? null : TimeOfDay.fromDateTime(_start),
          endTime: _isOff ? null : TimeOfDay.fromDateTime(_end),
          isOff: _isOff,
          colorIndex: _color,
          customColorValue: _customColorValue,
          leaveDays: _isOff ? _leaveDays : 0,
        ),
      );
      return;
    }
    final schedule = Schedule(
      id:
          widget.schedule?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title.text.trim(),
      displayText: text.isEmpty ? null : text,
      startTime: _savedStart,
      endTime: _savedEnd,
      colorIndex: _color,
      customColorValue: _customColorValue,
      isShift: widget.schedule?.isShift ?? false,
      shiftTypeId: widget.schedule?.shiftTypeId,
    );
    var following = false;
    if (_inSeries) {
      final scope = await _askScope(delete: false);
      if (scope == null || !mounted) return;
      following = scope;
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      ScheduleEdit(
        schedule,
        repeat: _repeat == null ? null : RepeatRule(_repeat!, _repeatUntil),
        following: following,
      ),
    );
  }

  Future<void> _pickRepeat() async {
    FocusScope.of(context).unfocus();
    final picked = await showCupertinoModalPopup<(RepeatFrequency?,)>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('반복'),
        actions: [
          for (final f in <RepeatFrequency?>[null, ...RepeatFrequency.values])
            CupertinoActionSheetAction(
              isDefaultAction: f == _repeat,
              onPressed: () => Navigator.pop(sheet, (f,)),
              child: Text(f?.label ?? '안 함'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('취소'),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _repeat = picked.$1);
  }

  Future<void> _pickLeave() async {
    final picked = await showCupertinoModalPopup<double>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('연차 차감'),
        message: const Text('이 근무를 넣은 날을 연차로 계산해요.'),
        actions: [
          for (final (v, label) in [
            (0.0, '안 함'),
            (1.0, '1일'),
            (0.5, '반차 0.5일'),
          ])
            CupertinoActionSheetAction(
              isDefaultAction: v == _leaveDays,
              onPressed: () => Navigator.pop(sheet, v),
              child: Text(label),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('취소'),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _leaveDays = picked);
  }

  Future<void> _pickRepeatUntil() async {
    final chosen = await _pick(
      title: '반복 종료',
      initial: _repeatUntil,
      mode: CupertinoDatePickerMode.date,
    );
    if (chosen != null && mounted) {
      setState(() => _repeatUntil = DateUtils.dateOnly(chosen));
    }
  }

  Widget _valueRow(String label, String value, VoidCallback onTap, Key key) =>
      InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 17, color: AppColors.label),
                ),
              ),
              Text(
                value,
                style: TextStyle(fontSize: 17, color: AppColors.secondaryLabel),
              ),
              const SizedBox(width: 6),
              Icon(
                CupertinoIcons.chevron_forward,
                size: 14,
                color: AppColors.tertiaryLabel,
              ),
            ],
          ),
        ),
      );

  Widget _repeatSection() {
    if (_shiftMode) return const SizedBox.shrink();
    if (!_isNew) {
      if (!_inSeries) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text(
          '반복 일정이에요. 저장하거나 삭제할 때 이후 일정에도 적용할지 고를 수 있어요.',
          style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: _group([
        _valueRow(
          '반복',
          _repeat?.label ?? '안 함',
          _pickRepeat,
          const ValueKey('schedule-repeat'),
        ),
        if (_repeat != null)
          _valueRow(
            '반복 종료',
            '${_repeatUntil.year}년 ${_date(_repeatUntil)}',
            _pickRepeatUntil,
            const ValueKey('schedule-repeat-until'),
          ),
      ]),
    );
  }

  // ── building blocks ──────────────────────────────────────────────

  Widget _group(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(
          Divider(
            height: 1,
            thickness: 0.5,
            indent: 16,
            color: AppColors.separator,
          ),
        );
      }
      children.add(rows[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String hint,
    String? error,
    int? maxLength,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: TextField(
      key: key,
      controller: controller,
      maxLength: maxLength,
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
      style: TextStyle(fontSize: 17, color: AppColors.label),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppColors.tertiaryLabel),
        errorText: error,
        counterText: '',
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
      ),
    ),
  );

  Widget _switchRow(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
    Key key,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 17, color: AppColors.label),
          ),
        ),
        CupertinoSwitch(key: key, value: value, onChanged: onChanged),
      ],
    ),
  );

  Widget _chip(
    String text,
    VoidCallback onTap, {
    Key? key,
    bool error = false,
  }) => GestureDetector(
    key: key,
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 17,
          color: error ? AppColors.destructive : AppColors.label,
          decoration: error ? TextDecoration.lineThrough : null,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );

  static String _date(DateTime d) => '${d.month}월 ${d.day}일';
  static String _clock(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Widget _whenRow(bool start) {
    final value = start ? _start : _end;
    final invalid = !start && _timeError != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      child: Row(
        children: [
          Text(
            start ? '시작' : '종료',
            style: TextStyle(fontSize: 17, color: AppColors.label),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_shiftMode && !start && !DateUtils.isSameDay(_start, _end))
                  Text(
                    '다음 날',
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.secondaryLabel,
                    ),
                  ),
                if (!_shiftMode)
                  _chip(
                    _date(value),
                    () => _pickDate(start),
                    key: ValueKey(
                      start ? 'schedule-start-date' : 'schedule-end-date',
                    ),
                    error: invalid,
                  ),
                if (!_allDay)
                  _chip(
                    _clock(value),
                    () => _pickTime(start),
                    key: ValueKey(start ? 'schedule-start' : 'schedule-end'),
                    error: invalid,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
    ),
  );

  Widget _header() {
    final title = _shiftMode
        ? (_isNew ? '새 근무' : '근무 수정')
        : (_isNew ? '새 일정' : '일정 수정');
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.label,
              ),
            ),
          ),
          CupertinoButton(
            key: const ValueKey('schedule-save'),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: _timeError == null ? _save : null,
            child: Text(
              _isNew ? '추가' : '저장',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showTimes = !_shiftMode || !_isOff;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(),
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _group([
                      _field(
                        key: const ValueKey('schedule-title'),
                        controller: _title,
                        hint: _shiftMode ? '근무 이름' : '제목',
                        error: _invalidTitle ? '제목을 입력해 주세요' : null,
                        onChanged: (_) {
                          if (_invalidTitle) {
                            setState(() => _invalidTitle = false);
                          }
                        },
                      ),
                      _field(
                        key: const ValueKey('schedule-display'),
                        controller: _display,
                        hint: '원에 표시할 짧은 문구',
                        maxLength: 40,
                      ),
                    ]),
                    const SizedBox(height: 24),
                    _group([
                      if (_shiftMode)
                        _switchRow(
                          '휴무',
                          _isOff,
                          (v) => setState(() => _isOff = v),
                          const ValueKey('shift-type-off'),
                        )
                      else
                        _switchRow(
                          '종일',
                          _allDay,
                          _toggleAllDay,
                          const ValueKey('schedule-all-day'),
                        ),
                      if (showTimes) _whenRow(true),
                      if (showTimes) _whenRow(false),
                    ]),
                    _repeatSection(),
                    if (_shiftMode && _isOff)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: _group([
                          _valueRow(
                            '연차 차감',
                            switch (_leaveDays) {
                              1 => '1일',
                              0.5 => '반차 0.5일',
                              _ => '안 함',
                            },
                            _pickLeave,
                            const ValueKey('shift-type-leave'),
                          ),
                        ]),
                      ),
                    if (_timeError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Text(
                          _timeError!,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.destructive,
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    _sectionLabel('색상'),
                    _group([
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        child: ScheduleColorPicker(
                          evenlySpaced: true,
                          selectedIndex: _customColorValue == null
                              ? _color
                              : null,
                          onChanged: (index) => setState(() {
                            _color = index;
                            _customColorValue = null;
                          }),
                        ),
                      ),
                      InkWell(
                        key: const ValueKey('custom-color'),
                        onTap: () async {
                          FocusScope.of(context).unfocus();
                          final chosen = await ScheduleColorPalette.show(
                            context,
                            _selectedColor,
                          );
                          if (chosen != null && mounted) {
                            setState(
                              () => _customColorValue = chosen.toARGB32(),
                            );
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '직접 선택',
                                  style: TextStyle(
                                    fontSize: 17,
                                    color: AppColors.label,
                                  ),
                                ),
                              ),
                              Text(
                                '#${_selectedColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: AppColors.secondaryLabel,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: _selectedColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                CupertinoIcons.chevron_forward,
                                size: 14,
                                color: AppColors.tertiaryLabel,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ]),
                    if (widget.onDelete != null) ...[
                      const SizedBox(height: 24),
                      _group([
                        InkWell(
                          key: const ValueKey('schedule-delete'),
                          onTap: _confirmDelete,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            child: Text(
                              _shiftMode ? '근무 종류 삭제' : '일정 삭제',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 17,
                                color: AppColors.destructive,
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
