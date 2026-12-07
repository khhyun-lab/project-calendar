import '../../pro/pro_gate.dart';
import '../../pro/pro_store.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../models/ledger_entry.dart';
import '../../models/shift_type.dart';
import '../../stores/ledger_store.dart';
import '../../stores/schedule_store.dart';
import '../../stores/shift_type_store.dart';
import '../../theme/app_style.dart';
import 'work_models.dart';
import 'work_store.dart';

final _won = NumberFormat.decimalPattern('ko_KR');
String _money(int v) => '${_won.format(v)}원';
String _hours(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h시간' : '$h시간 $m분';
}

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];
String _day(DateTime d) =>
    '${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';
String _days(double v) =>
    v == v.roundToDouble() ? '${v.toInt()}일' : '${v.toStringAsFixed(1)}일';

enum WorkTab { pay, leave, swaps }

/// 근무 정산: estimated pay, annual leave and shift swap notes.
class WorkScreen extends StatefulWidget {
  const WorkScreen({
    super.key,
    required this.store,
    this.ledger,
    this.work,
    this.types,
    this.initialMonth,
    this.initialTab = WorkTab.pay,
    this.today,
  });
  final ScheduleStore store;
  final LedgerStore? ledger;
  final WorkStore? work;
  final ShiftTypeStore? types;
  final DateTime? initialMonth;
  final WorkTab initialTab;
  final DateTime? today;

  @override
  State<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends State<WorkScreen> {
  late WorkTab _tab = widget.initialTab;
  late DateTime _month = DateTime(
    (widget.initialMonth ?? DateTime.now()).year,
    (widget.initialMonth ?? DateTime.now()).month,
  );

  WorkStore get _work => widget.work ?? WorkStore.instance;
  ShiftTypeStore get _types => widget.types ?? ShiftTypeStore.instance;
  DateTime get _today => widget.today ?? DateTime.now();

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

  Widget _row(
    String title,
    String value, {
    VoidCallback? onTap,
    Key? key,
    Color? valueColor,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 17, color: AppColors.label),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              color: valueColor ?? AppColors.secondaryLabel,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 6),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 14,
              color: AppColors.tertiaryLabel,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
    ),
  );

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 1.4,
        color: AppColors.secondaryLabel,
      ),
    ),
  );

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(text)),
    );

  // ── 급여 ─────────────────────────────────────────────────────────

  Widget _monthBar() => Row(
    children: [
      IconButton(
        tooltip: '이전 달',
        icon: const Icon(CupertinoIcons.chevron_back, size: 20),
        onPressed: () =>
            setState(() => _month = DateTime(_month.year, _month.month - 1)),
      ),
      Expanded(
        child: Text(
          '${_month.year}년 ${_month.month}월',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppColors.label,
          ),
        ),
      ),
      IconButton(
        tooltip: '다음 달',
        icon: const Icon(CupertinoIcons.chevron_forward, size: 20),
        onPressed: () =>
            setState(() => _month = DateTime(_month.year, _month.month + 1)),
      ),
    ],
  );

  Future<void> _addToLedger(PayEstimate e) async {
    final ledger = widget.ledger;
    if (ledger == null) return;
    final p = _work.pay;
    final paidMonth = DateTime(
      _month.year,
      _month.month + (p.paidNextMonth ? 1 : 0),
    );
    final lastDay = DateTime(paidMonth.year, paidMonth.month + 1, 0).day;
    final id = 'pay_${_month.year}_${_month.month}';
    if (ledger.loading) await ledger.refresh();
    if (!mounted) return;
    if (ledger.entries.any((x) => x.id == id)) {
      final replace = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialog) => CupertinoAlertDialog(
          title: Text('${_month.month}월 급여가 이미 가계부에 있어요'),
          content: const Text('새로 계산한 금액으로 바꿀까요?'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('취소'),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('바꾸기'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    final ok = await ledger.save(
      LedgerEntry(
        id: id,
        kind: LedgerKind.income,
        amount: e.total,
        title: '${_month.month}월 급여 (예상)',
        date: DateTime(
          paidMonth.year,
          paidMonth.month,
          p.payday.clamp(1, lastDay),
        ),
        category: '급여',
        paymentMethod: '계좌이체',
        source: 'pay_estimate',
      ),
    );
    if (mounted) {
      _snack(ok ? '가계부에 ${_money(e.total)}을 넣었어요' : '가계부에 넣지 못했어요');
    }
  }

  List<Widget> _payLocked() => [
    const SizedBox(height: 24),
    Icon(CupertinoIcons.lock_fill, size: 28, color: AppColors.accent),
    const SizedBox(height: 10),
    Text(
      '급여 계산은 평생 이용권 기능이에요',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 16, color: AppColors.label),
    ),
    const SizedBox(height: 16),
    Center(
      child: FilledButton(
        key: const ValueKey('pay-unlock'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
        ),
        onPressed: () => ProGate.ensure(context, ProFeature.pay),
        child: const Text('열기'),
      ),
    ),
  ];

  List<Widget> _payTab() {
    if (!ProStore.instance.canUse(ProFeature.pay)) return _payLocked();
    final p = _work.pay;
    final e = estimatePay(_month, widget.store.schedules, _types.types, p);
    return [
      _monthBar(),
      if (!p.configured) ...[
        const SizedBox(height: 8),
        _group([
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(
                  '시급, 월급이나 연봉을 입력하면\n이 달 근무로 예상 급여를 계산해요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: AppColors.secondaryLabel,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const ValueKey('pay-setup'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                  ),
                  onPressed: _editPay,
                  child: const Text('급여 설정'),
                ),
              ],
            ),
          ),
        ]),
      ] else ...[
        const SizedBox(height: 8),
        Center(
          child: Text(
            _money(e.total),
            key: const ValueKey('pay-total'),
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              color: AppColors.label,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            '세전 예상 · 근무 ${e.shifts}번 · ${_hours(e.workedMinutes)}',
            style: TextStyle(fontSize: 15, color: AppColors.secondaryLabel),
          ),
        ),
        _label('내역'),
        _group([
          if (p.basis == PayBasis.monthly) _row('월급', _money(e.base)),
          if (p.basis == PayBasis.annual) _row('연봉 ÷ 12', _money(e.base)),
          if (p.basis == PayBasis.hourly && p.amount > 0)
            _row(
              '근무 ${_hours(e.workedMinutes)} × ${_won.format(p.amount)}',
              _money(e.hourly),
            ),
          if (p.night.active)
            _row(
              _premiumLabel('야간', p.night, e.nightMinutes, e.nightShifts),
              _money(e.night),
            ),
          if (p.weekend.active)
            _row(
              _premiumLabel('주말', p.weekend, e.weekendMinutes, e.weekendShifts),
              _money(e.weekend),
            ),
          if (p.allowances.isNotEmpty) _row('근무 수당', _money(e.allowances)),
        ]),
        if (widget.ledger != null) ...[
          const SizedBox(height: 16),
          _group([
            InkWell(
              key: const ValueKey('pay-to-ledger'),
              onTap: e.total > 0 ? () => _addToLedger(e) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Text(
                  '가계부에 수입으로 넣기',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, color: AppColors.accent),
                ),
              ),
            ),
          ]),
        ],
        _label('설정'),
        _group([
          _row('급여 설정', '', onTap: _editPay, key: const ValueKey('pay-edit')),
        ]),
        _note(
          '야간은 ${p.nightStart}시–${p.nightEnd}시, 휴게시간은 ${p.breakMinutes == null ? '근무 4시간에 30분, 8시간에 1시간' : '근무마다 ${p.breakMinutes}분'}을 빼고 계산해요. '
          '${p.basis == PayBasis.hourly ? '' : '가산 기준 시급은 ${_won.format(p.hourlyRate.round())}원이에요. '}'
          '연장·주휴·공휴일 수당과 세금은 넣지 않아서 실제 급여명세서와 다를 수 있어요.',
        ),
      ],
    ];
  }

  static String _premiumLabel(
    String name,
    Premium premium,
    int minutes,
    int shifts,
  ) => switch (premium.mode) {
    PremiumMode.rate => '$name 가산 ${premium.value}% · ${_hours(minutes)}',
    PremiumMode.perHour =>
      '$name 수당 ${_hours(minutes)} × ${_won.format(premium.value)}',
    PremiumMode.perShift => '$name 수당 $shifts번 × ${_won.format(premium.value)}',
    PremiumMode.none => name,
  };

  Future<void> _editPay() async {
    final updated = await Navigator.of(context).push<PaySettings>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PaySettingsScreen(
          initial: _work.pay,
          types: [
            for (final t in _types.types)
              if (!t.isOff) t,
          ],
        ),
      ),
    );
    if (updated == null) return;
    try {
      await _work.savePay(updated);
    } catch (_) {
      if (mounted) _snack('급여 설정을 저장하지 못했어요.');
    }
  }

  // ── 연차 ─────────────────────────────────────────────────────────

  Future<void> _pickLeaveTotal() async {
    final current = _work.leave;
    var value = current.totalDays;
    final picked = await showCupertinoModalPopup<double>(
      context: context,
      builder: (popup) => Container(
        height: 300 + MediaQuery.paddingOf(popup).bottom,
        color: CupertinoColors.systemBackground.resolveFrom(popup),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.pop(popup),
                    child: const Text('취소'),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(popup, value),
                    child: const Text(
                      '완료',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoPicker(
                  itemExtent: 36,
                  scrollController: FixedExtentScrollController(
                    initialItem: (current.totalDays * 2).round(),
                  ),
                  onSelectedItemChanged: (i) => value = i / 2,
                  children: [
                    for (var i = 0; i <= 60 * 2; i++)
                      Center(child: Text(_days(i / 2))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    await _work.saveLeave(
      LeaveSettings(totalDays: picked, startMonth: current.startMonth),
    );
  }

  Future<void> _pickLeaveMonth() async {
    final current = _work.leave;
    final picked = await showCupertinoModalPopup<int>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('연차가 새로 생기는 달'),
        actions: [
          for (var m = 1; m <= 12; m++)
            CupertinoActionSheetAction(
              isDefaultAction: m == current.startMonth,
              onPressed: () => Navigator.pop(sheet, m),
              child: Text('$m월'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('취소'),
        ),
      ),
    );
    if (picked == null) return;
    await _work.saveLeave(
      LeaveSettings(totalDays: current.totalDays, startMonth: picked),
    );
  }

  List<Widget> _leaveTab() {
    final u = leaveUsage(
      _today,
      widget.store.schedules,
      _types.types,
      _work.leave,
    );
    final last = u.end.subtract(const Duration(days: 1));
    final hasLeaveType = _types.types.any((t) => t.leaveDays > 0);
    final ratio = u.total <= 0 ? 0.0 : (u.used / u.total).clamp(0.0, 1.0);
    return [
      const SizedBox(height: 12),
      Center(
        child: Text(
          '남은 연차 ${_days(u.remaining)}',
          key: const ValueKey('leave-remaining'),
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: u.remaining < 0 ? AppColors.destructive : AppColors.label,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Center(
        child: Text(
          '${_days(u.total)} 중 ${_days(u.used)} 사용 · '
          '${u.start.year}.${u.start.month}.${u.start.day}–${last.year}.${last.month}.${last.day}',
          style: TextStyle(fontSize: 15, color: AppColors.secondaryLabel),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: AppColors.fill,
            color: AppColors.accent,
          ),
        ),
      ),
      if (!hasLeaveType)
        _note(
          '근무 종류 중 쉬는 날 근무(예: 연차)를 열어 "연차 차감"을 1일이나 반차로 바꾸면, '
          '그 근무를 넣은 날이 여기서 계산돼요.',
        ),
      _label('사용한 날'),
      if (u.days.isEmpty)
        _group([_row('아직 없어요', '')])
      else
        _group([
          for (final (s, amount) in u.days)
            _row('${_day(s.startTime)} ${s.title}', _days(amount)),
        ]),
      _label('설정'),
      _group([
        _row(
          '올해 연차',
          _days(_work.leave.totalDays),
          onTap: _pickLeaveTotal,
          key: const ValueKey('leave-total'),
        ),
        _row('새로 생기는 달', '${_work.leave.startMonth}월', onTap: _pickLeaveMonth),
      ]),
    ];
  }

  // ── 근무 교환 ──────────────────────────────────────────────────────

  Future<void> _addSwap() async {
    final result = await Navigator.of(context).push<(ShiftSwap, ShiftType?)>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SwapEditorScreen(
          store: widget.store,
          types: _types.types,
          today: _today,
        ),
      ),
    );
    if (result == null) return;
    final (swap, apply) = result;
    try {
      await _work.addSwap(swap);
      if (apply != null) {
        widget.store.replaceShiftsForDays([apply.scheduleOn(swap.date)]);
      }
    } catch (_) {
      if (mounted) _snack('기록을 저장하지 못했어요.');
    }
  }

  List<Widget> _swapTab() => [
    const SizedBox(height: 12),
    _group([
      InkWell(
        key: const ValueKey('swap-add'),
        onTap: _addSwap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Text(
            '근무 교환 추가',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, color: AppColors.accent),
          ),
        ),
      ),
    ]),
    if (_work.swaps.isEmpty)
      _note('누구와 어떤 근무를 바꿨는지 적어 두면, 나중에 돌려받을 근무를 잊지 않아요.')
    else ...[
      _label('기록'),
      _group([
        for (final s in _work.swaps)
          Dismissible(
            key: ValueKey('swap-${s.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              color: AppColors.destructive,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              child: const Text(
                '삭제',
                style: TextStyle(color: Colors.white, fontSize: 17),
              ),
            ),
            onDismissed: (_) => _work.removeSwap(s.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_day(s.date)}  ${s.before.isEmpty ? '-' : s.before} → ${s.after}',
                          style: TextStyle(
                            fontSize: 17,
                            color: AppColors.label,
                          ),
                        ),
                        if (s.partner.isNotEmpty || s.note.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                if (s.partner.isNotEmpty) s.partner,
                                if (s.note.isNotEmpty) s.note,
                              ].join(' · '),
                              style: TextStyle(
                                fontSize: 15,
                                color: AppColors.secondaryLabel,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ]),
      _note('왼쪽으로 밀면 기록을 지워요. 근무표는 바뀌지 않아요.'),
    ],
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.groupedBackground,
    appBar: AppBar(
      title: const Text(
        '근무 정산',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    body: ListenableBuilder(
      listenable: Listenable.merge([
        widget.store,
        _work,
        _types,
        ProStore.instance,
      ]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          CupertinoSlidingSegmentedControl<WorkTab>(
            groupValue: _tab,
            onValueChanged: (t) => setState(() => _tab = t ?? _tab),
            children: const {
              WorkTab.pay: Text('급여'),
              WorkTab.leave: Text('연차'),
              WorkTab.swaps: Text('근무 교환'),
            },
          ),
          const SizedBox(height: 8),
          ...switch (_tab) {
            WorkTab.pay => _payTab(),
            WorkTab.leave => _leaveTab(),
            WorkTab.swaps => _swapTab(),
          },
        ],
      ),
    ),
  );
}

class _Digits extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = _won.format(
      int.parse(digits.substring(0, digits.length.clamp(0, 12))),
    );
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

int _parse(String text) =>
    int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

class PaySettingsScreen extends StatefulWidget {
  const PaySettingsScreen({
    super.key,
    required this.initial,
    required this.types,
  });
  final PaySettings initial;
  final List<ShiftType> types;

  @override
  State<PaySettingsScreen> createState() => _PaySettingsScreenState();
}

class _PaySettingsScreenState extends State<PaySettingsScreen> {
  late PayBasis _basis = widget.initial.basis;
  late final _amount = TextEditingController(text: _fmt(widget.initial.amount));
  late final _hours = TextEditingController(
    text: '${widget.initial.monthlyHours}',
  );
  late final _ordinary = TextEditingController(
    text: _fmt(widget.initial.ordinaryHourly ?? 0),
  );
  late PremiumMode _nightMode = widget.initial.night.mode;
  late final _nightValue = TextEditingController(
    text: _fmt(widget.initial.night.value),
  );
  late int _nightStart = widget.initial.nightStart;
  late int _nightEnd = widget.initial.nightEnd;
  late PremiumMode _weekendMode = widget.initial.weekend.mode;
  late final _weekendValue = TextEditingController(
    text: _fmt(widget.initial.weekend.value),
  );
  late bool _customBreak = widget.initial.breakMinutes != null;
  late final _break = TextEditingController(
    text: '${widget.initial.breakMinutes ?? 60}',
  );
  late final _payday = TextEditingController(text: '${widget.initial.payday}');
  late final _allow = {
    for (final t in widget.types)
      t.id: TextEditingController(
        text: _fmt(widget.initial.allowances[t.id] ?? 0),
      ),
  };
  late bool _nextMonth = widget.initial.paidNextMonth;

  static String _fmt(int v) => v == 0 ? '' : _won.format(v);

  @override
  void dispose() {
    for (final c in [
      _amount,
      _hours,
      _ordinary,
      _nightValue,
      _weekendValue,
      _break,
      _payday,
      ..._allow.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  PaySettings get _value {
    final ordinary = _parse(_ordinary.text);
    return PaySettings(
      basis: _basis,
      amount: _parse(_amount.text),
      ordinaryHourly: ordinary > 0 ? ordinary : null,
      monthlyHours: _parse(_hours.text).clamp(1, 744),
      night: Premium(_nightMode, _parse(_nightValue.text)),
      nightStart: _nightStart,
      nightEnd: _nightEnd,
      weekend: Premium(_weekendMode, _parse(_weekendValue.text)),
      breakMinutes: _customBreak ? _parse(_break.text).clamp(0, 720) : null,
      allowances: {
        for (final e in _allow.entries)
          if (_parse(e.value.text) > 0) e.key: _parse(e.value.text),
      },
      payday: _parse(_payday.text).clamp(1, 31),
      paidNextMonth: _nextMonth,
    );
  }

  void _save() => Navigator.pop(context, _value);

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

  Widget _money(
    String label,
    TextEditingController c,
    Key key, {
    String unit = '원',
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 17, color: AppColors.label),
          ),
        ),
        SizedBox(
          width: 150,
          child: TextField(
            key: key,
            controller: c,
            textAlign: TextAlign.right,
            keyboardType: TextInputType.number,
            inputFormatters: [_Digits()],
            onChanged: (_) => setState(() {}),
            style: TextStyle(fontSize: 17, color: AppColors.label),
            decoration: InputDecoration(
              hintText: hint ?? '0',
              hintStyle: TextStyle(color: AppColors.tertiaryLabel),
              border: InputBorder.none,
              suffixText: unit,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _segments<T extends Object>(
    Key key,
    Map<T, String> options,
    T value,
    ValueChanged<T> onChanged,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<T>(
        key: key,
        groupValue: value,
        thumbColor: AppColors.isDark ? const Color(0xFF636366) : Colors.white,
        backgroundColor: AppColors.fill,
        children: {
          for (final e in options.entries)
            e.key: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                e.value,
                style: TextStyle(fontSize: 14, color: AppColors.label),
              ),
            ),
        },
        onValueChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      ),
    ),
  );

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 17, color: AppColors.label),
              ),
            ),
            CupertinoSwitch(value: value, onChanged: onChanged),
          ],
        ),
      );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
    ),
  );

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 1.4,
        color: AppColors.secondaryLabel,
      ),
    ),
  );

  Widget _hourRow(String label, int hour, Key key, ValueChanged<int> set) =>
      InkWell(
        key: key,
        onTap: () async {
          final picked = await _pickHour(label, hour);
          if (picked != null) setState(() => set(picked));
        },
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
                '${hour.toString().padLeft(2, '0')}:00',
                style: TextStyle(fontSize: 17, color: AppColors.accent),
              ),
            ],
          ),
        ),
      );

  Future<int?> _pickHour(String title, int initial) {
    var hour = initial;
    return showCupertinoModalPopup<int>(
      context: context,
      builder: (sheet) => Container(
        height: 300,
        color: AppColors.surface,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: const Text('취소'),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(sheet, hour),
                    child: const Text('완료'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoPicker(
                  itemExtent: 36,
                  scrollController: FixedExtentScrollController(
                    initialItem: initial,
                  ),
                  onSelectedItemChanged: (i) => hour = i,
                  children: [
                    for (var h = 0; h < 24; h++)
                      Center(
                        child: Text(
                          '${h.toString().padLeft(2, '0')}:00',
                          style: TextStyle(color: AppColors.label),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Rows for a night or weekend extra.
  List<Widget> _premium(
    String prefix,
    PremiumMode mode,
    TextEditingController value,
    ValueChanged<PremiumMode> setMode,
  ) => [
    _segments<PremiumMode>(
      ValueKey('pay-$prefix-mode'),
      {for (final m in PremiumMode.values) m: m.label},
      mode,
      (m) {
        if (m == mode) return;
        setMode(m);
        // A percentage and an amount in won don't carry over.
        value.text = m == PremiumMode.rate ? '50' : '';
      },
    ),
    if (mode != PremiumMode.none)
      _money(
        switch (mode) {
          PremiumMode.rate => '시급의',
          PremiumMode.perHour => '1시간마다',
          _ => '근무 1번마다',
        },
        value,
        ValueKey('pay-$prefix-value'),
        unit: mode == PremiumMode.rate ? '% 더' : '원',
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final current = _value;
    final salaried = _basis != PayBasis.hourly;
    return Scaffold(
      backgroundColor: AppColors.groupedBackground,
      appBar: AppBar(
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        leadingWidth: 72,
        title: const Text(
          '급여 설정',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: [
          CupertinoButton(
            key: const ValueKey('pay-save'),
            onPressed: _save,
            child: const Text(
              '저장',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _label('기본 급여 (세전)'),
          _group([
            _segments<PayBasis>(
              const ValueKey('pay-basis'),
              {for (final b in PayBasis.values) b: b.label},
              _basis,
              (b) => _basis = b,
            ),
            _money(_basis.label, _amount, const ValueKey('pay-wage')),
            if (salaried) ...[
              _money('월 근로시간', _hours, const ValueKey('pay-hours'), unit: '시간'),
              _money(
                '통상시급',
                _ordinary,
                const ValueKey('pay-ordinary'),
                hint: '자동 ${_won.format(current.derivedHourly.round())}',
              ),
            ],
          ]),
          if (salaried)
            _note(
              '${_basis == PayBasis.annual ? '연봉은 12로 나눠 한 달 급여로 계산해요. ' : ''}'
              '통상시급은 야간·주말 가산율에 쓰여요. 비워 두면 한 달 급여를 월 근로시간(보통 209시간)으로 나눠요.',
            ),
          _label('야간 근무'),
          _group([
            ..._premium(
              'night',
              _nightMode,
              _nightValue,
              (m) => _nightMode = m,
            ),
            if (_nightMode != PremiumMode.none) ...[
              _hourRow(
                '야간 시작',
                _nightStart,
                const ValueKey('pay-night-start'),
                (h) => _nightStart = h,
              ),
              _hourRow(
                '야간 끝',
                _nightEnd,
                const ValueKey('pay-night-end'),
                (h) => _nightEnd = h,
              ),
            ],
          ]),
          _note('법정 기준은 22시–6시, 시급의 50%를 더 줘요.'),
          _label('주말 근무 (토·일에 시작하는 근무)'),
          _group(
            _premium(
              'weekend',
              _weekendMode,
              _weekendValue,
              (m) => _weekendMode = m,
            ),
          ),
          _label('휴게시간 (급여에서 빼는 시간)'),
          _group([
            _segments<bool>(
              const ValueKey('pay-break-mode'),
              const {false: '법정 기준', true: '직접 입력'},
              _customBreak,
              (v) => _customBreak = v,
            ),
            if (_customBreak)
              _money(
                '근무 1번마다',
                _break,
                const ValueKey('pay-break-minutes'),
                unit: '분',
              ),
          ]),
          if (!_customBreak) _note('4시간 이상 근무하면 30분, 8시간 이상이면 1시간을 빼요.'),
          if (widget.types.isNotEmpty) ...[
            _label('근무별 수당 (1번마다)'),
            _group([
              for (final t in widget.types)
                _money(t.name, _allow[t.id]!, ValueKey('pay-allow-${t.id}')),
            ]),
          ],
          _label('지급일'),
          _group([
            _money('매월', _payday, const ValueKey('pay-day'), unit: '일'),
            _switch(
              '다음 달에 받아요',
              _nextMonth,
              (v) => setState(() => _nextMonth = v),
            ),
          ]),
        ],
      ),
    );
  }
}

class SwapEditorScreen extends StatefulWidget {
  const SwapEditorScreen({
    super.key,
    required this.store,
    required this.types,
    required this.today,
  });
  final ScheduleStore store;
  final List<ShiftType> types;
  final DateTime today;

  @override
  State<SwapEditorScreen> createState() => _SwapEditorScreenState();
}

class _SwapEditorScreenState extends State<SwapEditorScreen> {
  late DateTime _date = DateUtils.dateOnly(widget.today);
  ShiftType? _after;
  bool _apply = true;
  final _partner = TextEditingController();
  final _note = TextEditingController();

  String get _before {
    for (final s in widget.store.schedules) {
      if (s.isShift && DateUtils.isSameDay(s.startTime, _date)) return s.title;
    }
    return '';
  }

  @override
  void dispose() {
    _partner.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    var value = _date;
    final picked = await showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (popup) => Container(
        height: 300 + MediaQuery.paddingOf(popup).bottom,
        color: CupertinoColors.systemBackground.resolveFrom(popup),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.pop(popup),
                    child: const Text('취소'),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(popup, value),
                    child: const Text(
                      '완료',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  dateOrder: DatePickerDateOrder.ymd,
                  initialDateTime: _date,
                  onDateTimeChanged: (d) => value = d,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _date = DateUtils.dateOnly(picked));
  }

  void _save() {
    final after = _after;
    if (after == null) return;
    Navigator.pop(context, (
      ShiftSwap(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        date: _date,
        before: _before,
        after: after.name,
        partner: _partner.text.trim(),
        note: _note.text.trim(),
      ),
      _apply ? after : null,
    ));
  }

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

  Widget _field(TextEditingController c, String hint, Key key) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: TextField(
      key: key,
      controller: c,
      maxLength: hint == '메모' ? 200 : 40,
      style: TextStyle(fontSize: 17, color: AppColors.label),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        border: InputBorder.none,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.groupedBackground,
    appBar: AppBar(
      leading: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      leadingWidth: 72,
      title: const Text(
        '근무 교환',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      actions: [
        CupertinoButton(
          key: const ValueKey('swap-save'),
          onPressed: _after == null ? null : _save,
          child: const Text(
            '저장',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
    body: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _group([
          InkWell(
            key: const ValueKey('swap-date'),
            onTap: _pickDate,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '날짜',
                      style: TextStyle(fontSize: 17, color: AppColors.label),
                    ),
                  ),
                  Text(
                    '${_date.year}년 ${_day(_date)}',
                    style: TextStyle(
                      fontSize: 17,
                      color: AppColors.secondaryLabel,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '원래 근무',
                    style: TextStyle(fontSize: 17, color: AppColors.label),
                  ),
                ),
                Text(
                  _before.isEmpty ? '없음' : _before,
                  style: TextStyle(
                    fontSize: 17,
                    color: AppColors.secondaryLabel,
                  ),
                ),
              ],
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            '바뀐 근무',
            style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in widget.types)
              ChoiceChip(
                key: ValueKey('swap-after-${t.id}'),
                label: Text(t.name),
                selected: _after?.id == t.id,
                onSelected: (_) => setState(() => _after = t),
                avatar: CircleAvatar(backgroundColor: t.color, radius: 5),
              ),
          ],
        ),
        const SizedBox(height: 24),
        _group([
          _field(_partner, '바꾼 사람', const ValueKey('swap-partner')),
          _field(_note, '메모', const ValueKey('swap-note')),
        ]),
        const SizedBox(height: 24),
        _group([
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '근무표에도 반영',
                    style: TextStyle(fontSize: 17, color: AppColors.label),
                  ),
                ),
                CupertinoSwitch(
                  key: const ValueKey('swap-apply'),
                  value: _apply,
                  onChanged: (v) => setState(() => _apply = v),
                ),
              ],
            ),
          ),
        ]),
      ],
    ),
  );
}
