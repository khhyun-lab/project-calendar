import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/native_glass_tabs.dart';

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
  String? _error;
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
                '한 번 연결하면 결제 알림이 자동으로 기록돼요. 확인이 필요한 것만 여기 남아요.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.secondaryLabel,
                ),
              ),
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    key: const ValueKey('payment-shortcut-install'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      try {
                        await NativeGlassTabs.channel.invokeMethod(
                          'sharePaymentShortcut',
                        );
                      } on PlatformException {
                        if (mounted) {
                          setState(
                            () => _error = '설치 파일을 열지 못했어요. 다시 시도해 주세요.',
                          );
                        }
                      } on MissingPluginException {
                        if (mounted) {
                          setState(() => _error = 'iPhone 앱에서 설치 파일을 열어 주세요.');
                        }
                      }
                    },
                    icon: const Icon(
                      CupertinoIcons.arrow_down_to_line,
                      size: 18,
                    ),
                    label: const Text('단축어 설치 파일 열기'),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '파일을 단축어에 추가한 뒤 사용할 금융 앱과 알림 자동화를 한 번 설정해 주세요. 은행 알림을 직접 입력할 필요는 없어요.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: AppColors.secondaryLabel,
                  ),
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
              const SizedBox(height: 22),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                key: const ValueKey('payment-manual-expand'),
                title: const Text('알림 문구 붙여넣기', style: TextStyle(fontSize: 14)),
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
              const SizedBox(height: 16),
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  title: const Text(
                    '은행·카드사 알림 연결하기',
                    style: TextStyle(fontSize: 15),
                  ),
                  children: [
                    Text(
                      '1. 위 설치 파일을 단축어에 추가하세요. 공유 화면에서 단축어로 열거나 파일에 저장한 뒤 여세요.\n\n'
                      '2. 단축어 편집 → 자동화 → 알림에서 사용할 은행·카드사 앱을 선택하고, 승인·결제 등 관련 알림으로 필터링하세요. 제목·부제·본문 중 결제 정보가 담긴 내용을 단축어 입력에 연결하세요.\n\n'
                      '3. AIOS의 ‘결제 알림 자동 기록’ 동작에 알림 입력이 연결되어 있는지 확인하고 자동화를 활성화하세요. 기기에서 허용하는 경우 사용자 확인 없이 실행하도록 설정하세요. 이 설정은 금융 앱마다 처음 한 번 필요해요.\n\n'
                      '알림 식별자를 연결한다면 거래마다 달라지는 고유 값만 사용하세요. 카드번호나 앱 이름 같은 고정 값은 넣지 마세요. 가능하면 원래 수신 시각도 연결하세요.\n\n'
                      '이후 명확한 원화 결제는 앱을 열지 않아도 즉시 저장돼요. 취소·환불·외화·불명확한 알림과 중복 가능성이 있는 문구는 확인 대기로 남아요. 날짜가 없으면 알림 수신일 기준으로 기록해요.\n\n'
                      'iOS 27의 알림 자동화와 알림 본문 공개가 필요해요. 실물 카드 결제도 선택한 금융 앱이 알림을 보내면 전달할 수 있지만, 모든 금융사 형식이 자동 저장되는 것은 아니에요. 알림 식별자나 원래 수신 시각을 제공할 수 있으면 연결해 주세요. 이전 iOS나 연결하지 않은 알림은 아래의 직접 입력을 사용할 수 있어요.',

                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppColors.secondaryLabel,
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
