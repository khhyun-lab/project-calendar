import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../auth/auth_store.dart';
import '../services/reminders.dart';
import '../stores/appearance_store.dart';
import '../stores/ledger_store.dart';
import '../widgets/payment_notification_sheet.dart';
import '../stores/schedule_store.dart';
import '../theme/app_style.dart';
import '../widgets/account_section.dart';
import '../widgets/app_glass.dart';
import '../widgets/calendar_export_sheet.dart';
import '../widgets/calendar_import_sheet.dart';
import 'widget_preview_screen.dart';
import '../pro/pro_gate.dart';
import '../pro/pro_store.dart';

class SettingsScreen extends StatelessWidget {
  final ScheduleStore store;
  final AuthStore? auth;

  /// Present in the app; the 결제 자동 기록 row needs it.
  final LedgerStore? ledger;
  const SettingsScreen({
    super.key,
    required this.store,
    this.auth,
    this.ledger,
  });

  static Future<String> _version() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version} (${info.buildNumber})';
    } catch (_) {
      return '-';
    }
  }

  Widget _section(String? title, List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 60,
            color: AppColors.separator,
          ),
        );
      }
      children.add(rows[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 6),
              child: Text(
                title,
                style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
              ),
            ),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Material(
              color: Colors.transparent,
              child: Column(children: children),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required Color color,
    required String title,
    Widget? trailing,
    VoidCallback? onTap,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 17, color: AppColors.label),
            ),
          ),
          ?trailing,
          if (onTap != null) ...[
            const SizedBox(width: 6),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 15,
              color: AppColors.tertiaryLabel,
            ),
          ],
        ],
      ),
    ),
  );

  static Future<void> _saveReminders(
    BuildContext context,
    ReminderSettings value,
  ) async {
    try {
      await ReminderSettingsStore.instance.save(value);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('알림 설정을 저장하지 못했어요.')));
      }
    }
  }

  Future<void> _toggleReminders(BuildContext context, bool on) async {
    final current = ReminderSettingsStore.instance.settings;
    if (on && !await LocalNotificationSink.instance.requestPermission()) {
      if (!context.mounted) return;
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialog) => CupertinoAlertDialog(
          title: const Text('알림이 꺼져 있어요'),
          content: const Text('설정 > AIOS > 알림에서 허용한 뒤 다시 켜 주세요.'),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(dialog),
              child: const Text('확인'),
            ),
          ],
        ),
      );
      return;
    }
    if (context.mounted) {
      await _saveReminders(context, current.copyWith(enabled: on));
    }
  }

  Future<void> _pickLead(
    BuildContext context, {
    required String title,
    required List<int?> choices,
    required int? selected,
    required ReminderSettings Function(int?) apply,
  }) async {
    final picked = await showCupertinoModalPopup<(int?,)>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(title),
        actions: [
          for (final m in choices)
            CupertinoActionSheetAction(
              isDefaultAction: m == selected,
              onPressed: () => Navigator.pop(sheet, (m,)),
              child: Text(ReminderSettings.leadLabel(m)),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('취소'),
        ),
      ),
    );
    if (picked != null && context.mounted) {
      await _saveReminders(context, apply(picked.$1));
    }
  }

  Future<void> _pickAppearance(BuildContext context) async {
    final store = AppearanceStore.instance;
    final picked = await showCupertinoModalPopup<ThemeMode>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('화면 모드'),
        actions: [
          for (final m in ThemeMode.values)
            CupertinoActionSheetAction(
              isDefaultAction: m == store.mode,
              onPressed: () => Navigator.pop(sheet, m),
              child: Text(AppearanceStore.label(m)),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('취소'),
        ),
      ),
    );
    if (picked != null) await store.save(picked);
  }

  Widget _value(String text) => Text(
    text,
    style: TextStyle(fontSize: 17, color: AppColors.secondaryLabel),
  );

  Widget _reminderSection(BuildContext context) {
    final s = ReminderSettingsStore.instance.settings;
    return _section('알림', [
      _row(
        icon: CupertinoIcons.bell_fill,
        color: const Color(0xFFFF9500),
        title: '일정 알림',
        trailing: CupertinoSwitch(
          key: const ValueKey('reminders-enabled'),
          value: s.enabled,
          onChanged: (on) => _toggleReminders(context, on),
        ),
      ),
      if (s.enabled) ...[
        _row(
          icon: CupertinoIcons.calendar,
          color: AppColors.accent,
          title: '일정',
          trailing: _value(ReminderSettings.leadLabel(s.eventLead)),
          onTap: () => _pickLead(
            context,
            title: '일정 시작 전 알림',
            choices: ReminderSettings.eventChoices,
            selected: s.eventLead,
            apply: (m) => s.copyWith(eventLead: () => m),
          ),
        ),
        _row(
          icon: CupertinoIcons.briefcase_fill,
          color: const Color(0xFF34A853),
          title: '근무',
          trailing: _value(ReminderSettings.leadLabel(s.shiftLead)),
          onTap: () => _pickLead(
            context,
            title: '근무 시작 전 알림',
            choices: ReminderSettings.shiftChoices,
            selected: s.shiftLead,
            apply: (m) => s.copyWith(shiftLead: () => m),
          ),
        ),
        _row(
          icon: CupertinoIcons.sun_max_fill,
          color: const Color(0xFFAF52DE),
          title: '종일 일정 · 당일 오전 9시',
          trailing: CupertinoSwitch(
            value: s.allDay,
            onChanged: (on) => _saveReminders(context, s.copyWith(allDay: on)),
          ),
        ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => AppBackdrop(
    child: Scaffold(
      backgroundColor: AppColors.groupedBackground,
      appBar: AppBar(
        title: const Text(
          '설정',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ListenableBuilder(
            listenable: ProStore.instance,
            builder: (context, _) => _section(null, [
              _row(
                icon: CupertinoIcons.star_fill,
                color: const Color(0xFFFFB800),
                title: '평생 이용권',
                trailing: Text(
                  ProStore.instance.purchased ? '이용 중' : '',
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.secondaryLabel,
                  ),
                ),
                onTap: () => ProScreen.show(context),
              ),
            ]),
          ),
          _section(null, [
            _row(
              icon: CupertinoIcons.calendar,
              color: AppColors.destructive,
              title: '기기 캘린더에서 가져오기',
              onTap: () => CalendarImportSheet.show(context, store),
            ),
            _row(
              icon: CupertinoIcons.calendar_badge_plus,
              color: const Color(0xFFFF9500),
              title: '기기 캘린더로 내보내기',
              onTap: () async {
                if (await ProGate.ensure(context, ProFeature.calendarExport) &&
                    context.mounted) {
                  await CalendarExportSheet.show(context, store);
                }
              },
            ),
            _row(
              icon: CupertinoIcons.square_grid_2x2,
              color: const Color(0xFF5856D6),
              title: '홈 화면 위젯',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => WidgetPreviewScreen(store: store),
                ),
              ),
            ),
          ]),
          if (ledger case final ledger?)
            _section('가계부', [
              _row(
                icon: CupertinoIcons.bolt_fill,
                color: const Color(0xFF34C759),
                title: '결제 자동 기록',
                trailing: ListenableBuilder(
                  listenable: ledger,
                  builder: (context, _) => ledger.inbox.isEmpty
                      ? const SizedBox.shrink()
                      : _value('확인 ${ledger.inbox.length}건'),
                ),
                onTap: () => PaymentNotificationSheet.show(
                  context,
                  ledger,
                  schedules: store.schedules,
                ),
              ),
            ]),
          ListenableBuilder(
            listenable: AppearanceStore.instance,
            builder: (context, _) => _section('화면', [
              _row(
                icon: CupertinoIcons.circle_lefthalf_fill,
                color: const Color(0xFF636366),
                title: '화면 모드',
                trailing: _value(
                  AppearanceStore.label(AppearanceStore.instance.mode),
                ),
                onTap: () => _pickAppearance(context),
              ),
            ]),
          ),
          AnimatedBuilder(
            animation: ReminderSettingsStore.instance,
            builder: (context, _) => _reminderSection(context),
          ),
          _section('계정', [AccountSection(auth: auth ?? AuthStore.instance)]),
          _section(null, [
            _row(
              icon: CupertinoIcons.info,
              color: const Color(0xFF8E8E93),
              title: '버전',
              trailing: FutureBuilder<String>(
                future: _version(),
                builder: (context, snapshot) => Text(
                  snapshot.data ?? '',
                  style: TextStyle(
                    fontSize: 17,
                    color: AppColors.secondaryLabel,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ]),
        ],
      ),
    ),
  );
}
