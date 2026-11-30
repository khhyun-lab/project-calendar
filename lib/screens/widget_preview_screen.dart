import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

import '../services/widget_service.dart';
import '../stores/schedule_store.dart';
import '../theme/app_style.dart';
import '../widgets/app_glass.dart';
import '../widgets/home_widget_views.dart';

class WidgetPreviewScreen extends StatefulWidget {
  final ScheduleStore store;

  const WidgetPreviewScreen({super.key, required this.store});

  @override
  State<WidgetPreviewScreen> createState() => _WidgetPreviewScreenState();
}

class _WidgetPreviewScreenState extends State<WidgetPreviewScreen> {
  static const _sizes = ['4×2', '4×4', '4×6'];
  static const _androidProviders = [
    WidgetService.androidWidgetProvider4x2,
    WidgetService.androidWidgetProvider4x4,
    WidgetService.androidWidgetProvider4x6,
  ];

  bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  int _selectedTab = 0;
  bool _adding = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refresh);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_refresh);
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _addToHomeScreen() async {
    // iOS has no API for an app to place a widget; show where to tap.
    if (_isIOS) return _showIOSSteps();
    setState(() => _adding = true);
    var ok = false;
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() == true) {
        await WidgetService.syncAllWidgets(store: widget.store);
        await HomeWidget.requestPinWidget(
          androidName: _androidProviders[_selectedTab],
        );
        ok = true;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _adding = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('홈 화면을 길게 눌러 위젯에서 AIOS를 추가해 주세요')),
      );
    }
  }

  Future<void> _showIOSSteps() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${_sizes[_selectedTab]} 위젯 추가',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.label,
              ),
            ),
            const SizedBox(height: 16),
            for (final (i, step) in [
              '홈 화면 빈 곳을 길게 누르기',
              '왼쪽 위 ‘편집’ → ‘위젯 추가’',
              'AIOS 검색 → ${_sizes[_selectedTab]} 고르기',
            ].indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        step,
                        style: TextStyle(fontSize: 15, color: AppColors.label),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            FilledButton(
              key: const ValueKey('widget-add-ok'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('확인'),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final schedules = widget.store.schedules;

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
            SegmentedButton<int>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 44),
              ),
              segments: [
                for (final (i, label) in _sizes.indexed)
                  ButtonSegment(value: i, label: Text(label, maxLines: 1)),
              ],
              selected: {_selectedTab},
              onSelectionChanged: (set) {
                setState(() => _selectedTab = set.first);
              },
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
                  child: switch (_selectedTab) {
                    0 => TwoDayWidgetView(now: now, schedules: schedules),
                    1 => DayCircularWidgetView(
                      targetDay: now,
                      schedules: schedules,
                      displayTime: TimeOfDay.fromDateTime(now),
                    ),
                    _ => CombinedWidgetView(
                      targetMonth: now,
                      targetDay: now,
                      schedules: schedules,
                      displayTime: TimeOfDay.fromDateTime(now),
                    ),
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('widget-add'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _adding
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(CupertinoIcons.add),
                label: const Text(
                  '홈 화면에 추가',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: _adding ? null : _addToHomeScreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
