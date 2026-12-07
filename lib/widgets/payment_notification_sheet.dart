import '../pro/pro_gate.dart';
import '../pro/pro_store.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'payment_automation_guide.dart';
import '../features/statement_import/statement_import_screen.dart';

import '../models/payment_notification.dart';
import '../stores/ledger_store.dart';
import '../models/schedule.dart';
import 'ledger_entry_sheet.dart';
import '../theme/app_style.dart';

class PaymentNotificationSheet extends StatefulWidget {
  const PaymentNotificationSheet({
    super.key,
    required this.store,
    this.schedules = const [],
  });
  final LedgerStore store;
  final List<Schedule> schedules;
  static Future<void> show(
    BuildContext context,
    LedgerStore store, {
    List<Schedule> schedules = const [],
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.fill,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) =>
        PaymentNotificationSheet(store: store, schedules: schedules),
  );
  @override
  State<PaymentNotificationSheet> createState() =>
      _PaymentNotificationSheetState();
}

class _PaymentNotificationSheetState extends State<PaymentNotificationSheet> {
  final _text = TextEditingController();
  String? _error, _notice;
  bool _reviewing = false;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _review({PaymentNotification? notification}) async {
    if (_reviewing) return;
    final text = notification?.body ?? _text.text.trim();
    if (text.isEmpty || text.length > 5000) {
      setState(() => _error = '알림 문구를 5,000자 이내로 입력해 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _reviewing = true;
      _error = null;
    });
    final parsed = PaymentNotificationParser.parse(
      text,
      receivedAt: notification?.receivedAt ?? DateTime.now(),
    );
    final id = notification == null
        ? 'notification:${DateTime.now().microsecondsSinceEpoch}'
        : 'notification:${notification.id}';
    final saved = await LedgerEntrySheet.show(
      context,
      store: widget.store,
      schedules: widget.schedules,
      day: parsed.date,
      initialEntry: parsed.asEntry(id),
      inboxId: notification?.id,
      reviewMessage: [
        if (notification?.reviewReason?.isNotEmpty == true)
          notification!.reviewReason!,
        '분석한 금액·날짜·사용처를 확인한 뒤 저장해 주세요.',
        ...parsed.warnings,
      ].join('\n'),
    );
    if (!mounted) return;
    setState(() {
      _reviewing = false;
      if (saved == true && notification == null) _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '결제 자동 기록',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '알림 가져오기 닫기',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(CupertinoIcons.xmark, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '카드 결제 문자나 앱 알림이 오면 자동으로 적어 둘게요. 같은 결제가 문자와 앱 알림으로 둘 다 와도 한 번만 기록해요. 확인이 필요한 것만 여기 남아요.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.secondaryLabel,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  key: const ValueKey('payment-statement-import'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                  ),
                  onPressed: widget.store.saving
                      ? null
                      : () async {
                          if (!await ProGate.ensure(
                                context,
                                ProFeature.statementImport,
                              ) ||
                              !context.mounted) {
                            return;
                          }
                          final count = await StatementImportScreen.show(
                            context,
                            widget.store,
                          );
                          if (count != null && mounted) {
                            setState(() => _notice = '$count건을 가계부에 넣었어요.');
                          }
                        },
                  icon: const Icon(CupertinoIcons.photo_on_rectangle, size: 18),
                  label: const Text('사용내역 캡처로 한꺼번에 넣기'),
                ),
              ),
              if (_notice != null) ...[
                const SizedBox(height: 8),
                Text(
                  _notice!,
                  key: const ValueKey('payment-notice'),
                  style: TextStyle(fontSize: 13, color: AppColors.accent),
                ),
              ],
              if (widget.store.inbox.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text(
                  '확인이 필요한 알림 ${widget.store.inbox.length}개',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                for (final item in widget.store.inbox)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: widget.store.saving
                                  ? null
                                  : () => _review(notification: item),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.sourceApp.isEmpty
                                        ? '결제 알림'
                                        : item.sourceApp,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.secondaryLabel,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    item.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '분석하고 확인',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '이 알림 무시',
                            onPressed: widget.store.saving
                                ? null
                                : () async {
                                    final ok = await widget.store
                                        .dismissNotification(item.id);
                                    if (mounted && !ok) {
                                      setState(
                                        () => _error = '처리하지 못했어요. 다시 시도해 주세요.',
                                      );
                                    }
                                  },
                            icon: Icon(
                              CupertinoIcons.xmark,
                              size: 15,
                              color: AppColors.tertiaryLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
                const SizedBox(height: 12),
                ExpansionTile(
                  key: const ValueKey('payment-guide'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  initiallyExpanded: widget.store.inbox.isEmpty,
                  title: const Text(
                    '자동 기록 설정하기',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  children: [
                    if (ProStore.instance.canUse(ProFeature.paymentAutomation))
                      const PaymentAutomationGuide()
                    else
                      ListTile(
                        key: const ValueKey('payment-guide-locked'),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          CupertinoIcons.lock_fill,
                          color: AppColors.accent,
                        ),
                        title: const Text('평생 이용권으로 쓸 수 있어요'),
                        trailing: const Icon(CupertinoIcons.chevron_forward),
                        onTap: () async {
                          await ProGate.ensure(
                            context,
                            ProFeature.paymentAutomation,
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                  ],
                ),
              ],
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                key: const ValueKey('payment-manual-expand'),
                title: const Text('문자·알림 붙여넣기', style: TextStyle(fontSize: 15)),
                children: [
                  TextField(
                    key: const ValueKey('payment-notification-text'),
                    controller: _text,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 5000,
                    decoration: InputDecoration(
                      hintText: '알림 문구를 여기에 붙여넣으세요',
                      helperText: '분석은 기기 안에서 처리돼요.',
                      counterText: '',
                      errorText: _error,
                      filled: true,
                      fillColor: AppColors.elevated,
                      contentPadding: const EdgeInsets.all(18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      key: const ValueKey('payment-notification-parse'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed:
                          _reviewing ||
                              widget.store.loading ||
                              widget.store.saving
                          ? null
                          : () => _review(),
                      child: const Text('분석해서 입력'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
