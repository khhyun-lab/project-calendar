import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'dart:async';

import '../stores/schedule_store.dart';
import '../widgets/app_glass.dart';
import '../services/widget_service.dart';
import '../widgets/home_widget_views.dart';
import '../theme/app_style.dart';
import '../widgets/time_input.dart';

class WidgetPreviewScreen extends StatefulWidget {
  final ScheduleStore store;

  const WidgetPreviewScreen({super.key, required this.store});

  @override
  State<WidgetPreviewScreen> createState() => _WidgetPreviewScreenState();
}

class _WidgetPreviewScreenState extends State<WidgetPreviewScreen> {
  bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  int _selectedTab = 0; // 0: 4x2, 1: 4x4, 2: 4x6
  TimeOfDay _customTime = TimeOfDay.now();
  bool _useCustomTime = false;
  bool _isSyncing = false;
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

  Future<void> _syncToHomeWidget() async {
    setState(() => _isSyncing = true);

    final success = await WidgetService.syncAllWidgets(
      store: widget.store,
      customTime: _useCustomTime ? _customTime : null,
    );

    if (!mounted) return;

    setState(() => _isSyncing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? '위젯을 새로고침했어요' : '위젯을 새로고침하지 못했어요'),
        backgroundColor: success
            ? const Color(0xFF007AFF)
            : const Color(0xFFD70015),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final allSchedules = widget.store.schedules;
    final displayTime = _useCustomTime ? _customTime : TimeOfDay.now();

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
            // 1. 위젯 종류 세그먼트 버튼
            SegmentedButton<int>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 44),
              ),
              segments: [
                for (final (i, label) in ['4×2', '4×4', '4×6'].indexed)
                  ButtonSegment(value: i, label: Text(label, maxLines: 1)),
              ],
              selected: {_selectedTab},
              onSelectionChanged: (set) {
                setState(() => _selectedTab = set.first);
              },
            ),

            const SizedBox(height: 20),
            // 3. Widget layout preview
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
                  child: _selectedTab == 0
                      ? TwoDayWidgetView(
                          now: DateTime.now(),
                          schedules: allSchedules,
                        )
                      : (_selectedTab == 1
                            ? DayCircularWidgetView(
                                targetDay: now,
                                schedules: allSchedules,
                                displayTime: displayTime,
                              )
                            : CombinedWidgetView(
                                targetMonth: now,
                                targetDay: now,
                                schedules: allSchedules,
                                displayTime: displayTime,
                              )),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // 4. 4x4 및 4x6용 "원형 일정 시간 설정" 컨트롤 (요구사항 4번)
            if (_selectedTab != 0 && !_isIOS) ...[
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppColors.separator),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            CupertinoIcons.clock,
                            size: 18,
                            color: Color(0xFF007AFF),
                          ),
                          SizedBox(width: 8),
                          Text(
                            '미리보기 시각',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('직접 지정'),
                        subtitle: Text(
                          _useCustomTime
                              ? '지정된 시간: ${_customTime.format(context)}'
                              : '지금',
                        ),
                        value: _useCustomTime,
                        onChanged: (val) {
                          setState(() => _useCustomTime = val);
                        },
                      ),
                      if (_useCustomTime) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Text(
                              '기준 시간: ',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(width: 10),
                            TimeInput(
                              initialTime: _customTime,
                              onChanged: (t) {
                                if (t != null) setState(() => _customTime = t);
                              },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // 5. [홈 화면 위젯 즉시 동기화] 액션 버튼
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(CupertinoIcons.arrow_clockwise),
                label: Text(
                  _isSyncing ? '새로고침 중…' : '위젯 새로고침',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: _isSyncing ? null : _syncToHomeWidget,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
