import '../pro/pro_store.dart';

import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/calendar_export.dart';
import '../stores/schedule_store.dart';
import '../theme/app_style.dart';

/// Copies AIOS shifts and events into a device calendar (Apple, Google, ...).
class CalendarExportSheet extends StatefulWidget {
  const CalendarExportSheet({super.key, required this.store, this.exporter});
  final ScheduleStore store;
  final CalendarExporter? exporter;

  static const newCalendarName = 'AIOS';

  static Future<void> show(
    BuildContext context,
    ScheduleStore store, {
    CalendarExporter? exporter,
  }) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.groupedBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
    ),
    builder: (_) => CalendarExportSheet(store: store, exporter: exporter),
  );

  @override
  State<CalendarExportSheet> createState() => _CalendarExportSheetState();
}

class _CalendarExportSheetState extends State<CalendarExportSheet> {
  late final CalendarExporter _exporter = widget.exporter ?? CalendarExporter();
  bool _loading = true, _permission = false, _working = false;
  List<Calendar> _calendars = [];
  ExportSettings _settings = const ExportSettings();

  /// null with [_createNew] means "make an AIOS calendar".
  String? _calendarId;
  bool _createNew = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final settings = await _exporter.settings();
    final permission = await _exporter.gateway.permission();
    final calendars = permission
        ? (await _exporter.gateway.calendars())
              .where((c) => c.isReadOnly != true && c.id != null)
              .toList()
        : <Calendar>[];
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _permission = permission;
      _calendars = calendars;
      final saved = calendars.any((c) => c.id == settings.calendarId)
          ? settings.calendarId
          : null;
      final aios = calendars
          .where((c) => c.name == CalendarExportSheet.newCalendarName)
          .firstOrNull
          ?.id;
      _calendarId = saved ?? aios;
      _createNew = _calendarId == null;
      _loading = false;
    });
  }

  Future<void> _export() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _working = true);
    try {
      var id = _calendarId;
      if (_createNew || id == null) {
        id = await _exporter.gateway.createCalendar(
          CalendarExportSheet.newCalendarName,
        );
        if (id == null) throw StateError('calendar');
      }
      final settings = ExportSettings(
        calendarId: id,
        shifts: _settings.shifts,
        events: _settings.events,
        months: _settings.months,
        auto: _settings.auto,
      );
      await _exporter.saveSettings(settings);
      await widget.store.saved;
      final result = await _exporter.run(widget.store.schedules, settings);
      await ProStore.instance.consume(ProFeature.calendarExport);
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(result.message),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _working = false);
      messenger.showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('내보내지 못했어요. 캘린더 권한과 저장 공간을 확인해 주세요.'),
        ),
      );
    }
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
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

  Widget _check(String title, bool checked, VoidCallback onTap, {Key? key}) =>
      InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 17, color: AppColors.label),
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

  Widget _switch(String title, bool value, ValueChanged<bool> onChanged) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 17, color: AppColors.label),
              ),
            ),
            CupertinoSwitch(value: value, onChanged: onChanged),
          ],
        ),
      );

  ExportSettings _with({bool? shifts, bool? events, int? months, bool? auto}) =>
      ExportSettings(
        calendarId: _settings.calendarId,
        shifts: shifts ?? _settings.shifts,
        events: events ?? _settings.events,
        months: months ?? _settings.months,
        auto: auto ?? _settings.auto,
      );

  Widget _body() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (!_permission) {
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
              '설정 > AIOS > 캘린더에서 전체 접근을 허용한 뒤 다시 시도해 주세요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.secondaryLabel),
            ),
            CupertinoButton(onPressed: _load, child: const Text('다시 시도')),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label('내보낼 캘린더'),
        _group([
          if (!_calendars.any(
            (c) => c.name == CalendarExportSheet.newCalendarName,
          ))
            _check(
              '새 캘린더 "${CalendarExportSheet.newCalendarName}" 만들기',
              _createNew,
              () => setState(() {
                _createNew = true;
                _calendarId = null;
              }),
              key: const ValueKey('export-new-calendar'),
            ),
          for (final c in _calendars)
            _check(
              c.accountName == null || c.accountName!.isEmpty
                  ? c.name ?? '이름 없음'
                  : '${c.name} · ${c.accountName}',
              !_createNew && _calendarId == c.id,
              () => setState(() {
                _createNew = false;
                _calendarId = c.id;
              }),
            ),
        ]),
        _label('내보낼 일정'),
        _group([
          _switch(
            '근무',
            _settings.shifts,
            (v) => setState(() => _settings = _with(shifts: v)),
          ),
          _switch(
            '일정',
            _settings.events,
            (v) => setState(() => _settings = _with(events: v)),
          ),
        ]),
        _label('기간'),
        _group([
          for (final m in ExportSettings.monthChoices)
            _check(
              m == 12 ? '이번 달부터 1년' : '이번 달부터 $m개월',
              _settings.months == m,
              () => setState(() => _settings = _with(months: m)),
            ),
        ]),
        const SizedBox(height: 24),
        _group([
          _switch(
            '바뀌면 자동으로 반영',
            _settings.auto,
            (v) => setState(() => _settings = _with(auto: v)),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'AIOS가 만든 일정만 고치거나 지워요. 기기 캘린더에서 직접 바꾼 내용은 다음 내보내기 때 AIOS 내용으로 바뀌어요. '
            '기기 캘린더에서 가져오기를 해도 AIOS가 내보낸 일정은 다시 가져오지 않아요.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.secondaryLabel,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final can =
        !_loading &&
        !_working &&
        _permission &&
        (_settings.shifts || _settings.events) &&
        (_createNew || _calendarId != null);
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
                    '캘린더로 내보내기',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label,
                    ),
                  ),
                ),
                CupertinoButton(
                  key: const ValueKey('export-run'),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: can ? _export : null,
                  child: _working
                      ? const CupertinoActivityIndicator()
                      : const Text(
                          '내보내기',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: _body(),
            ),
          ),
        ],
      ),
    );
  }
}
