import 'package:flutter/material.dart';

import '../../models/schedule.dart';
import '../../widgets/time_input.dart';
import 'life_plan.dart';
import '../../theme/app_style.dart';
import 'life_plan_store.dart';

class LifePlanSheet extends StatefulWidget {
  const LifePlanSheet({
    super.key,
    required this.day,
    required this.events,
    required this.store,
  });
  final DateTime day;
  final List<Schedule> events;
  final LifePlanStore store;
  static Future<FreeWindow?> show(
    BuildContext context,
    DateTime day,
    List<Schedule> events,
    LifePlanStore store,
  ) => showModalBottomSheet<FreeWindow>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => LifePlanSheet(day: day, events: events, store: store),
  );
  @override
  State<LifePlanSheet> createState() => _LifePlanSheetState();
}

class _LifePlanSheetState extends State<LifePlanSheet> {
  late bool enabled = widget.store.settings.enabled;
  late int before = widget.store.settings.commuteBefore,
      after = widget.store.settings.commuteAfter,
      sleep = widget.store.settings.sleepMinutes,
      from = widget.store.settings.availableFrom,
      until = widget.store.settings.availableUntil;
  bool saving = false;
  bool fromValid = true, untilValid = true;
  String? error;
  LifePlanSettings get value => LifePlanSettings(
    enabled: enabled,
    commuteBefore: before,
    commuteAfter: after,
    sleepMinutes: sleep,
    availableFrom: from,
    availableUntil: until,
  );
  Widget minutes(
    String label,
    int minutes,
    int max,
    ValueChanged<int> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$label · ${minutes ~/ 60 > 0 ? '${minutes ~/ 60}시간 ' : ''}${minutes % 60}분',
      ),
      Slider(
        value: minutes.toDouble(),
        min: 0,
        max: max.toDouble(),
        divisions: max ~/ 15,
        label: '$minutes분',
        onChanged: saving ? null : (v) => setState(() => change(v.round())),
      ),
    ],
  );
  String clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final preview = LifePlanner.forDay(widget.day, widget.events, value);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '근무에 맞춘 생활 계획',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '이동과 야간 근무 후 수면 시간을 원형 하루에 함께 표시해요. 원래 일정은 바뀌지 않아요.',
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: Color(0xFF636873),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('생활 계획 표시'),
              value: enabled,
              onChanged: saving ? null : (v) => setState(() => enabled = v),
            ),
            minutes('출근 이동', before, 180, (v) => before = v),
            minutes('퇴근 이동', after, 180, (v) => after = v),
            minutes('야간 근무 후 수면', sleep, 720, (v) => sleep = v),
            const Text(
              '약속 가능한 시간대를 찾을 범위',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TimeInput(
                    fieldWidth: ((MediaQuery.sizeOf(context).width - 112) / 4)
                        .clamp(28.0, 58.0),
                    initialTime: TimeOfDay(hour: from ~/ 60, minute: from % 60),
                    onChanged: (v) {
                      setState(() => fromValid = v != null);
                      if (v != null) {
                        setState(() => from = v.hour * 60 + v.minute);
                      }
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('–'),
                ),
                Expanded(
                  child: TimeInput(
                    fieldWidth: ((MediaQuery.sizeOf(context).width - 112) / 4)
                        .clamp(28.0, 58.0),
                    initialTime: TimeOfDay(
                      hour: until ~/ 60,
                      minute: until % 60,
                    ),
                    onChanged: (v) {
                      setState(() => untilValid = v != null);
                      if (v != null) {
                        setState(() => until = v.hour * 60 + v.minute);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '${widget.day.month}월 ${widget.day.day}일 미리보기',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              enabled
                  ? '생활 구간 ${preview.blocks.length}개 · 1시간 이상 여유 구간 ${preview.free.length}개'
                  : '생활 계획이 꺼져 있어요.',
            ),
            if (preview.conflicts > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '기존 일정과 겹치는 생활 구간 ${preview.conflicts}개가 있어요. 저장 전에 확인해 주세요.',
                  style: const TextStyle(color: Color(0xFFB95C24)),
                ),
              ),
            if (enabled) ...[
              const SizedBox(height: 12),
              const Text(
                '1시간 이상 여유 있는 시간',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              if (preview.free.isEmpty)
                const Text('설정한 범위에 1시간 이상 여유 구간이 없어요.'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final slot in preview.free)
                    ActionChip(
                      key: ValueKey(
                        'life-free-${slot.start.millisecondsSinceEpoch}',
                      ),
                      onPressed: () => Navigator.pop(context, slot),
                      label: Text(
                        '${clock(slot.start)}–${clock(slot.end)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
              for (final block in preview.blocks)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${block.title} · ${clock(block.startTime)}–${clock(block.effectiveEndTime)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF68707A),
                    ),
                  ),
                ),
            ],
            if (error != null)
              Text(
                error!,
                style: const TextStyle(color: AppColors.destructive),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!fromValid || !untilValid) {
                        setState(() => error = '입력한 시각을 확인해 주세요.');
                        return;
                      }
                      if (until <= from) {
                        setState(() => error = '종료 시간을 시작 시간보다 늦게 선택해 주세요.');
                        return;
                      }
                      setState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await widget.store.save(value);
                        if (context.mounted) Navigator.pop(context);
                      } catch (_) {
                        if (mounted) {
                          setState(() {
                            saving = false;
                            error = '설정을 저장하지 못했어요. 다시 시도해 주세요.';
                          });
                        }
                      }
                    },
              child: Text(saving ? '저장 중…' : '확인하고 적용'),
            ),
          ],
        ),
      ),
    );
  }
}
