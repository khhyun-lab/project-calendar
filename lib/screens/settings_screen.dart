import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../auth/auth_store.dart';
import '../stores/schedule_store.dart';
import '../theme/app_style.dart';
import '../widgets/account_section.dart';
import '../widgets/app_glass.dart';
import '../widgets/calendar_import_sheet.dart';
import 'widget_preview_screen.dart';

class SettingsScreen extends StatelessWidget {
  final ScheduleStore store;
  final AuthStore? auth;
  const SettingsScreen({super.key, required this.store, this.auth});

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
          const Divider(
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
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.secondaryLabel,
                ),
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
              style: const TextStyle(fontSize: 17, color: AppColors.label),
            ),
          ),
          ?trailing,
          if (onTap != null) ...[
            const SizedBox(width: 6),
            const Icon(
              CupertinoIcons.chevron_forward,
              size: 15,
              color: AppColors.tertiaryLabel,
            ),
          ],
        ],
      ),
    ),
  );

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
          _section(null, [
            _row(
              icon: CupertinoIcons.calendar,
              color: AppColors.destructive,
              title: '기기 캘린더에서 가져오기',
              onTap: () => CalendarImportSheet.show(context, store),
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
                  style: const TextStyle(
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
