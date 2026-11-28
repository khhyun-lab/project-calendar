import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/calendar_export.dart';
import '../services/calendar_sync_service.dart';
import '../stores/schedule_store.dart';
import '../theme/app_style.dart';
import 'schedule_color_picker.dart';

class CalendarImportSheet extends StatefulWidget {
  final ScheduleStore store;

  const CalendarImportSheet({super.key, required this.store});

  static Future<void> show(BuildContext context, ScheduleStore store) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.groupedBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (_) => CalendarImportSheet(store: store),
    );
  }

  @override
  State<CalendarImportSheet> createState() => _CalendarImportSheetState();
}

class _CalendarImportSheetState extends State<CalendarImportSheet> {
  final CalendarSyncService _syncService = CalendarSyncService();

  bool _isLoading = true;
  bool _importing = false;
  bool _hasPermission = false;
  List<Calendar> _calendars = [];
  final Set<String> _selectedCalendarIds = {};

  /// 0: last month to three months ahead, 1: this calendar year.
  int _rangeOption = 0;
  int _selectedColorIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadCalendars();
  }

  Future<void> _loadCalendars() async {
    setState(() => _isLoading = true);
    final hasPerm = await _syncService.checkAndRequestPermissions();
    final calendars = hasPerm
        ? await _syncService.getDeviceCalendars()
        : <Calendar>[];
    if (!mounted) return;
    setState(() {
      _hasPermission = hasPerm;
      _calendars = calendars;
      _selectedCalendarIds
        ..clear()
        ..addAll(calendars.where((c) => c.id != null).map((c) => c.id!));
      _isLoading = false;
    });
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _importing = true);

    final now = DateTime.now();
    final (startDate, endDate) = _rangeOption == 0
        ? (
            DateTime(now.year, now.month - 1, 1),
            DateTime(now.year, now.month + 4, 1),
          )
        : (DateTime(now.year, 1, 1), DateTime(now.year + 1, 1, 1));

    final count = await _syncService.importEventsFromCalendars(
      calendarIds: _selectedCalendarIds.toList(),
      startDate: startDate,
      endDate: endDate,
      store: widget.store,
      colorIndex: _selectedColorIndex,
      skipEventIds: await CalendarExporter().exportedEventIds(),
    );
    if (!mounted) return;
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(count == 0 ? '가져올 일정이 없어요' : '일정 $count개를 가져왔어요'),
      ),
    );
  }

  Widget _label(String text, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 4, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _group(List<Widget> rows) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Material(
      color: Colors.transparent,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: 16,
                color: AppColors.separator,
              ),
            rows[i],
          ],
        ],
      ),
    ),
  );

  Widget _checkRow({
    required String title,
    String? subtitle,
    required bool checked,
    required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 17, color: AppColors.label),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel,
                    ),
                  ),
              ],
            ),
          ),
          if (checked)
            Icon(
              CupertinoIcons.checkmark_alt,
              size: 20,
              color: AppColors.accent,
            ),
        ],
      ),
    ),
  );

  Widget _body() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (!_hasPermission) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Text(
              '캘린더 접근이 꺼져 있어요',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.label,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '설정 > AIOS > 캘린더에서 허용한 뒤 다시 시도해 주세요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.secondaryLabel),
            ),
            const SizedBox(height: 12),
            CupertinoButton(
              onPressed: _loadCalendars,
              child: const Text('다시 시도'),
            ),
          ],
        ),
      );
    }
    if (_calendars.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text(
            '기기에 캘린더가 없어요',
            style: TextStyle(fontSize: 15, color: AppColors.secondaryLabel),
          ),
        ),
      );
    }
    final allSelected = _selectedCalendarIds.length == _calendars.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(
          '캘린더',
          trailing: CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(0, 28),
            onPressed: () => setState(() {
              _selectedCalendarIds.clear();
              if (!allSelected) {
                _selectedCalendarIds.addAll(
                  _calendars.where((c) => c.id != null).map((c) => c.id!),
                );
              }
            }),
            child: Text(
              allSelected ? '모두 해제' : '모두 선택',
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ),
        _group([
          for (final calendar in _calendars)
            _checkRow(
              title: calendar.name ?? '이름 없음',
              subtitle: calendar.accountName,
              checked: _selectedCalendarIds.contains(calendar.id),
              onTap: () => setState(() {
                final id = calendar.id;
                if (id == null) return;
                if (!_selectedCalendarIds.remove(id)) {
                  _selectedCalendarIds.add(id);
                }
              }),
            ),
        ]),
        const SizedBox(height: 24),
        _label('기간'),
        _group([
          _checkRow(
            title: '지난달부터 3개월 뒤까지',
            checked: _rangeOption == 0,
            onTap: () => setState(() => _rangeOption = 0),
          ),
          _checkRow(
            title: '올해 전체',
            checked: _rangeOption == 1,
            onTap: () => setState(() => _rangeOption = 1),
          ),
        ]),
        const SizedBox(height: 24),
        _label('색상'),
        _group([
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: ScheduleColorPicker(
              evenlySpaced: true,
              selectedIndex: _selectedColorIndex,
              onChanged: (idx) => setState(() => _selectedColorIndex = idx),
            ),
          ),
        ]),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            '같은 기간을 다시 가져오면 원본에서 지운 일정은 여기서도 지워져요.',
            style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final canImport =
        !_isLoading &&
        !_importing &&
        _hasPermission &&
        _selectedCalendarIds.isNotEmpty;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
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
                    '캘린더 가져오기',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label,
                    ),
                  ),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: canImport ? _import : null,
                  child: _importing
                      ? const CupertinoActivityIndicator()
                      : const Text(
                          '가져오기',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: _body(),
            ),
          ),
        ],
      ),
    );
  }
}
