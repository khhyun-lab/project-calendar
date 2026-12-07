import '../pro/pro_gate.dart';
import '../pro/pro_store.dart';

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/widget_service.dart';
import '../stores/schedule_store.dart';
import '../stores/widget_settings_store.dart';
import '../theme/app_style.dart';
import '../widgets/app_glass.dart';
import '../widgets/home_widget_views.dart';

/// Pick what each widget size shows. Changes reach the home screen at once.
class WidgetPreviewScreen extends StatefulWidget {
  final ScheduleStore store;
  final WidgetSettingsStore? settings;

  const WidgetPreviewScreen({super.key, required this.store, this.settings});

  @override
  State<WidgetPreviewScreen> createState() => _WidgetPreviewScreenState();
}

class _WidgetPreviewScreenState extends State<WidgetPreviewScreen> {
  late final _settings = widget.settings ?? WidgetSettingsStore.instance;
  WidgetSize _size = WidgetSize.medium;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refresh);
    _settings.addListener(_refresh);
    _settings.load();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_refresh);
    _settings.removeListener(_refresh);
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _apply(WidgetSettings next) async {
    if (!await ProGate.ensure(context, ProFeature.widgetStyle)) return;
    await _settings.save(next);
    await ProStore.instance.consume(ProFeature.widgetStyle);
    unawaited(
      WidgetService.syncAllWidgets(store: widget.store)
          .catchError((Object _) => false),
    );
  }

  Widget _group(String title, List<Widget> rows) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            child: Column(
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 0.5,
                      thickness: 0.5,
                      indent: 16,
                      color: AppColors.separator,
                    ),
                  row,
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _option({
    Key? key,
    required String title,
    Widget? trailing,
    VoidCallback? onTap,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 16, color: AppColors.label),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _settings.value;
    final current = s.layout(_size);

    return AppBackdrop(
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            '홈 화면 위젯',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            SegmentedButton<WidgetSize>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 44),
              ),
              segments: [
                for (final size in WidgetSize.values)
                  ButtonSegment(
                    value: size,
                    label: Text(size.label, maxLines: 1),
                  ),
              ],
              selected: {_size},
              onSelectionChanged: (set) => setState(() => _size = set.first),
            ),
            const SizedBox(height: 20),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: HomeWidgetView(
                    key: const ValueKey('widget-preview'),
                    size: _size,
                    settings: s,
                    now: DateTime.now(),
                    schedules: widget.store.schedules,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _group('${_size.label} 표시', [
              for (final layout in _size.layouts)
                _option(
                  key: ValueKey('widget-layout-${layout.name}'),
                  title: layout.label,
                  trailing: layout == current
                      ? Icon(
                          CupertinoIcons.checkmark_alt,
                          size: 20,
                          color: AppColors.accent,
                        )
                      : null,
                  onTap: layout == current
                      ? null
                      : () => _apply(s.copyWith(size: _size, layout: layout)),
                ),
            ]),
            _group('모든 위젯', [
              _option(
                title: '끝난 일정 숨기기',
                trailing: CupertinoSwitch(
                  key: const ValueKey('widget-hide-finished'),
                  value: s.hideFinished,
                  onChanged: (on) => _apply(s.copyWith(hideFinished: on)),
                ),
              ),
              _option(
                title: '근무 표시',
                trailing: CupertinoSwitch(
                  key: const ValueKey('widget-show-shifts'),
                  value: s.showShifts,
                  onChanged: (on) => _apply(s.copyWith(showShifts: on)),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
