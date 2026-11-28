import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_style.dart';

class LedgerOptionPicker extends StatefulWidget {
  const LedgerOptionPicker({
    super.key,
    required this.title,
    required this.values,
    required this.selected,
    required this.onAdd,
  });
  final String title, selected;
  final List<String> values;
  final Future<String> Function(String) onAdd;
  static Future<String?> show(
    BuildContext context, {
    required String title,
    required List<String> values,
    required String selected,
    required Future<String> Function(String) onAdd,
  }) => showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.fill,
    builder: (_) => LedgerOptionPicker(
      title: title,
      values: values,
      selected: selected,
      onAdd: onAdd,
    ),
  );
  @override
  State<LedgerOptionPicker> createState() => _LedgerOptionPickerState();
}

class _LedgerOptionPickerState extends State<LedgerOptionPicker> {
  final name = TextEditingController();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> add() async {
    if (saving) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = '이름을 입력해 주세요.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final value = await widget.onAdd(name.text);
      if (mounted) Navigator.pop(context, value);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = '항목을 저장하지 못했어요. 다시 시도해 주세요.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: (MediaQuery.sizeOf(context).height * .65).clamp(200, 560),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${widget.title} 만들기',
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('ledger-option-name'),
                      controller: name,
                      maxLength: 40,
                      textInputAction: TextInputAction.done,
                      enabled: !saving,
                      decoration: InputDecoration(
                        hintText: '새 ${widget.title} 이름',
                        errorText: error,
                        filled: true,
                        fillColor: AppColors.elevated,
                      ),
                      onSubmitted: (_) => add(),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      key: const ValueKey('ledger-option-add'),
                      onPressed: saving ? null : add,
                      child: Text(saving ? '추가 중…' : '추가하고 사용'),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '저장된 항목',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.secondaryLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: widget.values.length,
              itemBuilder: (context, index) {
                final value = widget.values[index];
                return ListTile(
                  title: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  trailing: widget.selected == value
                      ? Icon(
                          CupertinoIcons.checkmark_alt,
                          color: AppColors.accent,
                        )
                      : null,
                  enabled: !saving,
                  onTap: () => Navigator.pop(context, value),
                );
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    ),
  );
}
