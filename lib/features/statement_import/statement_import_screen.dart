import '../../pro/pro_store.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../models/ledger_entry.dart';
import '../../stores/ledger_store.dart';
import '../../theme/app_style.dart';
import '../shift_photo/shift_photo_parser.dart' show RosterWord;
import 'statement_parser.dart';

/// Pick a screenshot of a card or bank app's history and add every payment
/// on it at once. Rows already in the ledger start unticked.
class StatementImportScreen extends StatefulWidget {
  const StatementImportScreen({
    super.key,
    required this.store,
    this.readPhoto,
    this.today,
  });
  final LedgerStore store;

  /// Tests hand in recognised words instead of opening the photo picker.
  final Future<Map<Object?, Object?>?> Function()? readPhoto;
  final DateTime? today;

  static Future<int?> show(BuildContext context, LedgerStore store) =>
      Navigator.of(context).push<int>(
        MaterialPageRoute(builder: (_) => StatementImportScreen(store: store)),
      );

  @override
  State<StatementImportScreen> createState() => _StatementImportScreenState();
}

class _StatementImportScreenState extends State<StatementImportScreen> {
  static const channel = MethodChannel('aios/shift_photo');
  List<StatementItem>? _items;
  final Set<StatementItem> _chosen = {};
  bool _loading = false, _saving = false;
  String? _error;

  Future<void> _pick() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = widget.readPhoto != null
          ? await widget.readPhoto!()
          : await channel.invokeMapMethod<Object?, Object?>('pickAndRecognize');
      if (result == null || !mounted) return;
      final words = (result['words'] as List)
          .map((item) => RosterWord.fromMap(item as Map<Object?, Object?>))
          .toList();
      final items = StatementParser.parse(
        words,
        today: widget.today ?? DateTime.now(),
        existing: widget.store.entries,
      );
      setState(() {
        _items = items;
        _chosen
          ..clear()
          ..addAll(items.where((i) => i.suggested));
        if (items.isEmpty) {
          _error = '결제 내역을 찾지 못했어요. 금액과 가게 이름이 보이는 사용내역 화면을 골라 주세요.';
        }
      });
    } on PlatformException {
      if (mounted) setState(() => _error = '사진을 읽지 못했어요. 다른 캡처로 다시 시도해 주세요.');
    } on MissingPluginException {
      if (mounted) setState(() => _error = '캡처 인식은 iPhone에서 지원해요.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit(StatementItem item) async {
    final edited = await showDialog<(String, int?)>(
      context: context,
      builder: (_) => _EditDialog(title: item.title, amount: item.amount),
    );
    if (edited == null || !mounted) return;
    final (title, value) = edited;
    setState(() {
      if (title.isNotEmpty) item.title = title;
      if (value != null && value > 0) item.amount = value;
      if (item.title.isNotEmpty) _chosen.add(item);
    });
  }

  Future<void> _save() async {
    final chosen = _items!.where(_chosen.contains).toList();
    if (chosen.isEmpty) return;
    setState(() => _saving = true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var saved = 0;
    for (final (i, item) in chosen.indexed) {
      final ok = await widget.store.save(
        LedgerEntry(
          id: 'statement:$stamp:$i',
          kind: item.kind,
          amount: item.amount,
          title: item.title,
          date: item.date,
          category: '기타',
          source: 'statement',
        ),
      );
      if (ok) saved++;
    }
    if (saved > 0) await ProStore.instance.consume(ProFeature.statementImport);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved == chosen.length) {
      Navigator.pop(context, saved);
    } else {
      setState(
        () => _error = '${chosen.length - saved}건을 저장하지 못했어요. 다시 시도해 주세요.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: AppColors.groupedBackground,
      appBar: AppBar(title: const Text('사용내역 캡처로 넣기')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: items == null || items.isEmpty
                  ? _intro()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        Text(
                          '${items.length}건을 찾았어요. 이미 있는 내역과 취소된 결제는 빼 뒀어요. 눌러서 고칠 수 있어요.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: AppColors.secondaryLabel,
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final (i, item) in items.indexed) _row(i, item),
                        if (_error != null) _errorText(),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  if (items != null && items.isNotEmpty) ...[
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey('statement-pick-again'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: _loading || _saving ? null : _pick,
                        child: const Text('다른 캡처'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const ValueKey('statement-action'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _loading || _saving
                          ? null
                          : items == null || items.isEmpty
                          ? _pick
                          : _chosen.isEmpty
                          ? null
                          : _save,
                      child: _loading || _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              items == null || items.isEmpty
                                  ? '캡처 고르기'
                                  : '${_chosen.length}건 저장',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _intro() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Icon(
        CupertinoIcons.photo_on_rectangle,
        size: 40,
        color: AppColors.accent,
      ),
      const SizedBox(height: 16),
      const Text(
        '카드사나 은행 앱의 사용내역 화면을 캡처해서 골라 주세요',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '자동 기록이 놓친 결제를 한꺼번에 넣을 때 좋아요. 여러 장이면 한 장씩 차례로 넣으면 되고, 이미 들어간 결제는 자동으로 빠져요. 사진은 기기 안에서만 읽어요.',
        style: TextStyle(
          fontSize: 14,
          height: 1.55,
          color: AppColors.secondaryLabel,
        ),
      ),
      if (_error != null) ...[const SizedBox(height: 16), _errorText()],
    ],
  );

  Widget _errorText() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      _error!,
      style: TextStyle(fontSize: 13, color: AppColors.destructive),
    ),
  );

  Widget _row(int index, StatementItem item) {
    final chosen = _chosen.contains(item);
    final note = [
      if (item.duplicate) '이미 있음',
      if (item.cancelled) '취소',
      if (item.dateGuessed) '날짜 확인',
      if (item.title.isEmpty) '사용처를 적어 주세요',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          key: ValueKey('statement-item-$index'),
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () => _edit(item),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
            child: Row(
              children: [
                Checkbox(
                  key: ValueKey('statement-check-$index'),
                  value: chosen,
                  onChanged: item.title.isEmpty
                      ? null
                      : (on) => setState(
                          () => on == true
                              ? _chosen.add(item)
                              : _chosen.remove(item),
                        ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title.isEmpty ? '사용처 없음' : item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: item.title.isEmpty
                              ? AppColors.tertiaryLabel
                              : AppColors.label,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          DateFormat('M월 d일 (E)', 'ko_KR').format(item.date),
                          if (note.isNotEmpty) note,
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: item.duplicate || item.cancelled
                              ? AppColors.destructive
                              : AppColors.secondaryLabel,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${item.kind == LedgerKind.income ? '+' : ''}${LedgerEntry.money(item.amount)}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: chosen ? AppColors.label : AppColors.tertiaryLabel,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.title, required this.amount});
  final String title;
  final int amount;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _title = TextEditingController(text: widget.title);
  late final _amount = TextEditingController(text: '${widget.amount}');

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('내역 고치기'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('statement-edit-title'),
          controller: _title,
          autofocus: widget.title.isEmpty,
          decoration: const InputDecoration(labelText: '사용처'),
        ),
        TextField(
          key: const ValueKey('statement-edit-amount'),
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: '금액', suffixText: '원'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      TextButton(
        key: const ValueKey('statement-edit-done'),
        onPressed: () => Navigator.pop(context, (
          _title.text.trim(),
          int.tryParse(_amount.text),
        )),
        child: const Text('완료'),
      ),
    ],
  );
}
