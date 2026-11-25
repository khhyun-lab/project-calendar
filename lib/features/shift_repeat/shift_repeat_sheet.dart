import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/schedule.dart';
import '../../models/shift_type.dart';
import '../../theme/app_style.dart';
import 'shift_repeat_plan.dart';

class ShiftRepeatSheet extends StatefulWidget {
  const ShiftRepeatSheet({super.key, required this.month, required this.types});
  final DateTime month;
  final List<ShiftType> types;
  static Future<List<Schedule>?> show(
    BuildContext context,
    DateTime month,
    List<ShiftType> types,
  ) => showModalBottomSheet<List<Schedule>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ShiftRepeatSheet(month: month, types: types),
  );
  @override
  State<ShiftRepeatSheet> createState() => _ShiftRepeatSheetState();
}

class _ShiftRepeatSheetState extends State<ShiftRepeatSheet> {
  late DateTime start = widget.month;
  late DateTime customEnd = ShiftRepeatPlan.endAfterMonths(start, 2);
  int months = 2;
  bool customCycle = false;
  final interval = TextEditingController(text: '7');
  final pattern = <ShiftType>[];
  String? error;
  DateTime get end =>
      months == 0 ? customEnd : ShiftRepeatPlan.endAfterMonths(start, months);
  int? get cycle => customCycle ? int.tryParse(interval.text) : null;
  String date(DateTime value) => '${value.year}.${value.month}.${value.day}';
  @override
  void dispose() {
    interval.dispose();
    super.dispose();
  }

  Future<void> pick(bool first) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: first
          ? start
          : (customEnd.isBefore(start) ? start : customEnd),
      firstDate: first ? DateTime(2020) : start,
      lastDate: first
          ? DateTime(2100)
          : DateTime(start.year + 3, start.month, start.day),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (first) {
        start = picked;
        if (customEnd.isBefore(start) ||
            customEnd.isAfter(
              DateTime(start.year + 3, start.month, start.day),
            )) {
          customEnd = ShiftRepeatPlan.endAfterMonths(start, 2);
        }
      } else {
        customEnd = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '근무 반복',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const ValueKey('repeat-start'),
            onPressed: () => pick(true),
            icon: const Icon(CupertinoIcons.calendar, size: 18),
            label: Text('시작일 · ${date(start)}'),
          ),
          const SizedBox(height: 12),
          const Text('등록 기간', style: TextStyle(fontWeight: FontWeight.w600)),
          DropdownButtonFormField<int>(
            key: const ValueKey('repeat-duration'),
            initialValue: months,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: 1, child: Text('1달 반복')),
              DropdownMenuItem(value: 2, child: Text('2달 반복')),
              DropdownMenuItem(value: 3, child: Text('3달 반복')),
              DropdownMenuItem(value: 6, child: Text('6달 반복')),
              DropdownMenuItem(value: 12, child: Text('1년 반복')),
              DropdownMenuItem(value: 0, child: Text('직접 지정')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => months = v);
            },
          ),
          if (months == 0)
            OutlinedButton.icon(
              key: const ValueKey('repeat-end'),
              onPressed: () => pick(false),
              icon: const Icon(CupertinoIcons.calendar, size: 18),
              label: Text('종료일 · ${date(customEnd)}'),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '반복할 근무 순서',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: pattern.isEmpty
                    ? null
                    : () => setState(pattern.clear),
                child: const Text('비우기'),
              ),
            ],
          ),
          if (pattern.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                '아래 근무를 순서대로 누르세요. 예: 주간 → 야간 → OFF',
                style: TextStyle(fontSize: 13, color: Color(0xFF68707A)),
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (var i = 0; i < pattern.length; i++)
                  InputChip(
                    label: Text('${i + 1}. ${pattern[i].name}'),
                    backgroundColor: pattern[i].color.withValues(alpha: .12),
                    onDeleted: () => setState(() => pattern.removeAt(i)),
                  ),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final type in widget.types)
                ActionChip(
                  key: ValueKey('repeat-type-${type.id}'),
                  avatar: CircleAvatar(radius: 5, backgroundColor: type.color),
                  label: Text(type.name),
                  onPressed: () => setState(() => pattern.add(type)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('반복 주기', style: TextStyle(fontWeight: FontWeight.w600)),
          DropdownButtonFormField<bool>(
            key: const ValueKey('repeat-cycle-mode'),
            initialValue: customCycle,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: false, child: Text('근무 순서대로 연속 반복')),
              DropdownMenuItem(value: true, child: Text('직접 지정한 일수마다 반복')),
            ],
            onChanged: (v) {
              if (v != null) {
                setState(() {
                  customCycle = v;
                  error = null;
                });
              }
            },
          ),
          if (customCycle) ...[
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('repeat-cycle-days'),
              controller: interval,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              onChanged: (_) => setState(() => error = null),
              decoration: const InputDecoration(
                labelText: '반복 간격',
                suffixText: '일마다',
                helperText: '예: 7일마다 · 근무 순서 뒤 남는 날짜는 변경하지 않아요.',
                helperMaxLines: 3,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            '${date(start)} – ${date(end)}',
            style: const TextStyle(fontSize: 13, color: Color(0xFF68707A)),
          ),
          const SizedBox(height: 6),
          const Text(
            '해당 날짜의 근무만 바뀌고 일반 일정은 그대로예요.',
            style: TextStyle(fontSize: 12, color: Color(0xFF68707A)),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                error!,
                style: const TextStyle(color: AppColors.destructive),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            key: const ValueKey('repeat-save'),
            onPressed: pattern.isEmpty
                ? null
                : () {
                    if (pattern.length > 366) {
                      setState(() => error = '근무 순서는 최대 366개까지 설정할 수 있어요.');
                      return;
                    }
                    if (customCycle &&
                        (cycle == null ||
                            cycle! < pattern.length ||
                            cycle! > 366)) {
                      setState(
                        () => error =
                            '반복 간격은 근무 ${pattern.length}개 이상, 366일 이하로 입력해 주세요.',
                      );
                      return;
                    }
                    final shifts = ShiftRepeatPlan.generate(
                      start: start,
                      end: end,
                      pattern: pattern,
                      intervalDays: cycle,
                    );
                    Navigator.pop(context, shifts);
                  },
            child: const Text('반복 입력'),
          ),
        ],
      ),
    ),
  );
}
