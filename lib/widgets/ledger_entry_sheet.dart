import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ledger_entry.dart';
import '../stores/ledger_store.dart';
import '../models/schedule.dart';
import '../stores/ledger_options_store.dart';
import 'ledger_option_picker.dart';

class LedgerEntrySheet extends StatefulWidget {
  const LedgerEntrySheet({
    super.key,
    required this.store,
    required this.day,
    this.entry,
    this.initialEntry,
    this.inboxId,
    this.reviewMessage,
    this.schedules = const [],
    this.options,
  });
  final LedgerStore store;
  final LedgerOptionsStore? options;
  final DateTime day;
  final LedgerEntry? entry;
  final LedgerEntry? initialEntry;
  final String? inboxId, reviewMessage;
  final List<Schedule> schedules;
  static Future<bool?> show(
    BuildContext context, {
    required LedgerStore store,
    required DateTime day,
    LedgerEntry? entry,
    LedgerEntry? initialEntry,
    String? inboxId,
    String? reviewMessage,
    List<Schedule> schedules = const [],
    LedgerOptionsStore? options,
  }) => showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: const Color(0xFFF5F5F7),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (_) => LedgerEntrySheet(
      store: store,
      day: day,
      entry: entry,
      initialEntry: initialEntry,
      inboxId: inboxId,
      reviewMessage: reviewMessage,
      schedules: schedules,
      options: options,
    ),
  );
  @override
  State<LedgerEntrySheet> createState() => _LedgerEntrySheetState();
}

class _LedgerEntrySheetState extends State<LedgerEntrySheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount, _title, _note;
  late LedgerKind _kind;
  late DateTime _date;
  late String _category, _payment;
  late final String _id;
  bool _saving = false;
  String? _error;
  String? _scheduleId, _scheduleTitle;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry ?? widget.initialEntry;
    _id = entry?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    _amount = TextEditingController(
      text: entry != null && entry.amount > 0
          ? _GroupedDigits.format(entry.amount.toString())
          : '',
    );
    _title = TextEditingController(text: entry?.title ?? '');
    _note = TextEditingController(text: entry?.note ?? '');
    _kind = entry?.kind ?? LedgerKind.expense;
    _date = entry?.date ?? widget.day;
    _category = entry?.category ?? '기타';
    _payment = entry?.paymentMethod ?? '카드';
    _scheduleId = entry?.scheduleId;
    _scheduleTitle = entry?.scheduleTitle;
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final savedEntry = LedgerEntry(
      id: _id,
      kind: _kind,
      amount: int.parse(_amount.text.replaceAll(',', '')),
      title: _title.text.trim(),
      date: _date,
      category: _category,
      paymentMethod: _payment,
      note: _note.text.trim(),
      source: (widget.entry ?? widget.initialEntry)?.source ?? 'manual',
      scheduleId: _scheduleId,
      scheduleTitle: _scheduleTitle,
    );
    final ok = widget.inboxId == null
        ? await widget.store.save(savedEntry)
        : await widget.store.saveReviewedNotification(
            savedEntry,
            widget.inboxId!,
          );

    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error = widget.store.error ?? '다시 시도해 주세요.');
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 내역을 삭제할까요?'),
        content: const Text('삭제한 내역은 복구할 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제', style: TextStyle(color: Color(0xFFE5484D))),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    final ok = await widget.store.delete(widget.entry!.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error = '삭제하지 못했어요. 다시 시도해 주세요.');
    }
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    filled: false,
    contentPadding: const EdgeInsets.symmetric(vertical: 15),
  );

  Future<void> _pickOption(bool category) async {
    final options = widget.options ?? LedgerOptionsStore.instance;
    try {
      await options.load();
      if (!mounted) return;
      final values = <String>{
        if (category)
          ...options.categories(_kind)
        else
          ...options.paymentMethods,
        for (final entry in widget.store.entries)
          if (!category || entry.kind == _kind)
            category ? entry.category : entry.paymentMethod,
        category ? _category : _payment,
      }.toList();
      final selected = await LedgerOptionPicker.show(
        context,
        title: category ? '분류' : '결제 수단',
        values: values,
        selected: category ? _category : _payment,
        onAdd: (value) => options.add(value, kind: category ? _kind : null),
      );
      if (selected != null && mounted) {
        setState(() {
          if (category) {
            _category = selected;
          } else {
            _payment = selected;
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '저장된 항목을 불러오지 못했어요. 다시 시도해 주세요.');
    }
  }

  Widget _optionRow(String title, String value, bool category) => ListTile(
    key: category
        ? ValueKey('ledger-category-${_kind.name}')
        : const ValueKey('ledger-payment'),
    contentPadding: EdgeInsets.zero,
    title: Text(title, style: const TextStyle(fontSize: 15)),
    subtitle: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing: const Icon(
      CupertinoIcons.add_circled,
      size: 22,
      color: Color(0xFF007AFF),
    ),
    enabled: !_saving,
    onTap: () => _pickOption(category),
  );

  Future<void> _pickSchedule() async {
    var query = '';
    final options = [...widget.schedules]
      ..sort((a, b) {
        final aSame = DateUtils.isSameDay(a.startTime, _date);
        final bSame = DateUtils.isSameDay(b.startTime, _date);
        if (aSame != bSame) return aSame ? -1 : 1;
        return b.startTime.compareTo(a.startTime);
      });
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final items = options
              .where((s) => s.title.toLowerCase().contains(query.toLowerCase()))
              .toList();
          return SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.7,
            child: Column(
              children: [
                const Text(
                  '일정에 연결',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: '일정 검색',
                      prefixIcon: Icon(CupertinoIcons.search),
                    ),
                    onChanged: (value) => update(() => query = value),
                  ),
                ),
                ListTile(
                  title: const Text('연결 안 함'),
                  leading: const Icon(CupertinoIcons.clear_circled),
                  onTap: () => Navigator.pop(ctx, ''),
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('연결할 일정이 없어요. 캘린더에서 먼저 추가해 주세요.'),
                  ),
                Expanded(
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, index) {
                      final s = items[index];
                      return ListTile(
                        title: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${s.startTime.year}.${s.startTime.month}.${s.startTime.day}',
                        ),
                        leading: Icon(
                          CupertinoIcons.circle_fill,
                          color: s.color,
                          size: 12,
                        ),
                        trailing: s.id == _scheduleId
                            ? const Icon(CupertinoIcons.checkmark_alt)
                            : null,
                        onTap: () => Navigator.pop(ctx, s.id),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _scheduleId = chosen.isEmpty ? null : chosen;
      _scheduleTitle = chosen.isEmpty
          ? null
          : options.firstWhere((s) => s.id == chosen).title;
    });
  }

  Widget _group(Widget child) => SizedBox(
    width: double.infinity,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD4D5DA),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.initialEntry != null
                            ? '알림 확인'
                            : widget.entry == null
                            ? '새 내역'
                            : '내역 수정',
                        style: const TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: '내역 닫기',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFE8E9ED),
                      ),
                      icon: const Icon(CupertinoIcons.xmark, size: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                CupertinoSlidingSegmentedControl<LedgerKind>(
                  groupValue: _kind,
                  children: const {
                    LedgerKind.expense: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('지출'),
                    ),
                    LedgerKind.income: Text('수입'),
                  },
                  onValueChanged: (value) {
                    if (!_saving && value != null && value != _kind) {
                      setState(() {
                        _kind = value;
                        _category = '기타';
                        _payment = value == LedgerKind.income ? '계좌이체' : '카드';
                      });
                    }
                  },
                ),
                const SizedBox(height: 20),
                if (widget.reviewMessage != null) ...[
                  Text(
                    widget.reviewMessage!,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: Color(0xFF646B77),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _group(
                  Column(
                    children: [
                      TextFormField(
                        key: const ValueKey('ledger-amount'),
                        controller: _amount,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(12),
                          _GroupedDigits(),
                        ],
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                        decoration: _decoration('0').copyWith(
                          suffixText: '원',
                          suffixStyle: const TextStyle(
                            fontSize: 17,
                            color: Color(0xFF737780),
                          ),
                        ),
                        validator: (value) {
                          final amount = int.tryParse(
                            (value ?? '').replaceAll(',', ''),
                          );
                          return amount == null ||
                                  amount <= 0 ||
                                  amount > 999999999999
                              ? '0원보다 큰 금액을 입력해 주세요'
                              : null;
                        },
                      ),
                      const Divider(height: 1, color: Color(0xFFF0F0F3)),
                      TextFormField(
                        key: const ValueKey('ledger-title'),
                        controller: _title,
                        maxLength: 80,
                        textInputAction: TextInputAction.done,
                        decoration: _decoration(
                          _kind == LedgerKind.expense ? '사용처 또는 내역' : '수입 내역',
                        ).copyWith(counterText: ''),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? '내역을 입력해 주세요'
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _group(
                  Column(
                    children: [
                      InkWell(
                        key: const ValueKey('ledger-date'),
                        onTap: _saving
                            ? null
                            : () async {
                                FocusScope.of(context).unfocus();
                                final day = await showDatePicker(
                                  context: context,
                                  initialDate: _date,
                                  firstDate: DateTime(1970),
                                  lastDate: DateTime(2100, 12, 31),
                                );
                                if (day != null && mounted) {
                                  setState(() => _date = day);
                                }
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 17),
                          child: Row(
                            children: [
                              const Text('날짜'),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${_date.year}.${_date.month.toString().padLeft(2, '0')}.${_date.day.toString().padLeft(2, '0')}',
                                      style: const TextStyle(
                                        color: Color(0xFF007AFF),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                CupertinoIcons.chevron_forward,
                                size: 13,
                                color: Color(0xFFA2A5AE),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: Color(0xFFF0F0F3)),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        key: const ValueKey('ledger-schedule-link'),
                        title: const Text(
                          '연결할 일정',
                          style: TextStyle(fontSize: 15),
                        ),
                        subtitle: Text(_scheduleTitle ?? '선택', maxLines: 2),
                        trailing: const Icon(
                          CupertinoIcons.chevron_forward,
                          size: 20,
                        ),
                        onTap: _saving ? null : _pickSchedule,
                      ),
                      const Divider(height: 1, color: Color(0xFFF0F0F3)),
                      _optionRow('분류', _category, true),
                      const Divider(height: 1, color: Color(0xFFF0F0F3)),
                      _optionRow('결제 수단', _payment, false),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _group(
                  TextFormField(
                    key: const ValueKey('ledger-note'),
                    controller: _note,
                    maxLength: 200,
                    minLines: 1,
                    maxLines: 3,
                    decoration: _decoration('메모').copyWith(counterText: ''),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Color(0xFFBF343A)),
                    ),
                  ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    key: const ValueKey('ledger-save'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF007AFF),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(widget.entry == null ? '내역 추가' : '변경사항 저장'),
                  ),
                ),
                if (widget.entry != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton(
                      key: const ValueKey('ledger-delete'),
                      onPressed: _saving ? null : _delete,
                      child: const Text(
                        '내역 삭제',
                        style: TextStyle(color: Color(0xFFBF343A)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Shows 1500000 as 1,500,000 while typing; the cursor stays at the end.
class _GroupedDigits extends TextInputFormatter {
  static String format(String digits) {
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = format(newValue.text.replaceAll(',', ''));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
