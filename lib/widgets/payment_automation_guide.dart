import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/native_glass_tabs.dart';
import '../theme/app_style.dart';

/// How the card company reaches the user. Both can be set up; the app keeps
/// one record when the same purchase arrives both ways.
enum PaymentChannel { sms, app }

/// Step-by-step setup for an iPhone Shortcuts automation that hands each
/// card message to AIOS. Each step shows a small picture of what to tap.
class PaymentAutomationGuide extends StatefulWidget {
  const PaymentAutomationGuide({super.key});

  @override
  State<PaymentAutomationGuide> createState() => _PaymentAutomationGuideState();
}

class _PaymentAutomationGuideState extends State<PaymentAutomationGuide> {
  PaymentChannel _channel = PaymentChannel.sms;
  String? _error;

  Future<void> _openShortcuts() async {
    try {
      final opened = await NativeGlassTabs.channel.invokeMethod<bool>(
        'openShortcuts',
      );
      if (opened == false && mounted) {
        setState(() => _error = '단축어 앱을 열지 못했어요. 앱 보관함에서 단축어를 찾아 주세요.');
      }
    } on PlatformException {
      if (mounted) setState(() => _error = '단축어 앱을 열지 못했어요.');
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'iPhone에서 단축어 앱을 열어 주세요.');
    }
  }

  List<_Step> get _steps => switch (_channel) {
    PaymentChannel.sms => [
      _Step('단축어 앱 아래의 ‘자동화’ 탭에서 오른쪽 위 ＋를 누르세요.', _Mock.tabs()),
      _Step(
        '‘메시지’를 고르고 ‘메시지에 포함’에 Web발신이라고 적으세요. ‘즉시 실행’을 고른 뒤 다음을 누르세요.',
        _Mock.rows([('메시지에 포함', 'Web발신'), ('', '◉ 즉시 실행')]),
      ),
      _Step(
        '‘새로운 빈 자동화’ → ‘동작 추가’에서 AIOS를 검색해 ‘결제 자동 기록’을 고르세요.',
        _Mock.action(),
      ),
      _Step('파란 글씨 ‘문자·알림 내용’을 눌러 ‘단축어 입력’을 넣고 완료를 누르세요.', _Mock.input()),
    ],
    PaymentChannel.app => [
      _Step('단축어 앱 아래의 ‘자동화’ 탭에서 오른쪽 위 ＋를 누르세요.', _Mock.tabs()),
      _Step(
        '‘알림’을 고르고 카드사·은행 앱을 선택하세요. ‘즉시 실행’을 고른 뒤 다음을 누르세요.',
        _Mock.rows([('앱', '신한 SOL페이 외 1개'), ('', '◉ 즉시 실행')]),
      ),
      _Step(
        '‘새로운 빈 자동화’ → ‘동작 추가’에서 AIOS를 검색해 ‘결제 자동 기록’을 고르세요.',
        _Mock.action(),
      ),
      _Step('파란 글씨 ‘문자·알림 내용’을 눌러 ‘단축어 입력’을 넣고 완료를 누르세요.', _Mock.input()),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '결제 알림을 어떻게 받나요?',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.label,
          ),
        ),
        const SizedBox(height: 10),
        CupertinoSlidingSegmentedControl<PaymentChannel>(
          key: const ValueKey('payment-guide-channel'),
          groupValue: _channel,
          thumbColor: AppColors.isDark ? const Color(0xFF636366) : Colors.white,
          backgroundColor: AppColors.fill,
          onValueChanged: (value) {
            if (value != null) setState(() => _channel = value);
          },
          children: const {
            PaymentChannel.sms: Padding(
              key: ValueKey('payment-guide-sms'),
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('문자로 받아요', style: TextStyle(fontSize: 14)),
            ),
            PaymentChannel.app: Padding(
              key: ValueKey('payment-guide-app'),
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('앱 알림으로 받아요', style: TextStyle(fontSize: 14)),
            ),
          },
        ),
        const SizedBox(height: 8),
        Text(
          switch (_channel) {
            PaymentChannel.sms =>
              '카드 승인 문자는 앞에 [Web발신]이 붙어요. 결제와 관계없는 문자는 AIOS가 알아서 넘겨요.',
            PaymentChannel.app =>
              '앱 알림 자동화는 iOS 버전에 따라 없을 수 있어요. 없으면 문자로 설정하거나 사용내역 캡처로 넣어 주세요.',
          },
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: AppColors.secondaryLabel,
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.label,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.surface,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        steps[i].text,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: AppColors.label,
                        ),
                      ),
                      const SizedBox(height: 8),
                      steps[i].picture,
                    ],
                  ),
                ),
              ],
            ),
          ),
        Text(
          '문자와 앱 알림을 둘 다 받으면 둘 다 설정해도 돼요. 같은 결제는 한 번만 기록해요.',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: AppColors.secondaryLabel,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            key: const ValueKey('payment-open-shortcuts'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
            ),
            onPressed: _openShortcuts,
            icon: const Icon(CupertinoIcons.arrow_up_right_square, size: 18),
            label: const Text('단축어 앱 열기'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(fontSize: 12, color: AppColors.destructive),
          ),
        ],
      ],
    );
  }
}

class _Step {
  const _Step(this.text, this.picture);
  final String text;
  final Widget picture;
}

/// Small drawings of the Shortcuts screens, so the user knows what to look for.
abstract final class _Mock {
  static Widget _frame(Widget child) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.separator),
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: child,
  );

  static Widget _row(Widget child) => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.small),
    ),
    child: child,
  );

  static Widget tabs() => _frame(
    Row(
      children: [
        for (final (label, on) in [
          ('단축어', false),
          ('자동화', true),
          ('갤러리', false),
        ])
          Expanded(
            child: Column(
              children: [
                Icon(
                  on
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                  size: 16,
                  color: on ? AppColors.accent : AppColors.tertiaryLabel,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                    color: on ? AppColors.accent : AppColors.secondaryLabel,
                  ),
                ),
              ],
            ),
          ),
        Icon(CupertinoIcons.plus, size: 18, color: AppColors.accent),
        const SizedBox(width: 4),
      ],
    ),
  );

  static Widget rows(List<(String, String)> items) => _frame(
    Column(
      children: [
        for (final (i, (name, value)) in items.indexed) ...[
          if (i > 0) const SizedBox(height: 6),
          _row(
            Row(
              children: [
                Text(
                  name,
                  style: TextStyle(fontSize: 13, color: AppColors.label),
                ),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );

  static Widget action() => _frame(
    Column(
      children: [
        _row(
          Row(
            children: [
              Icon(
                CupertinoIcons.search,
                size: 15,
                color: AppColors.tertiaryLabel,
              ),
              const SizedBox(width: 6),
              Text(
                'AIOS',
                style: TextStyle(fontSize: 13, color: AppColors.label),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _row(
          Row(
            children: [
              Icon(
                CupertinoIcons.creditcard,
                size: 16,
                color: AppColors.accent,
              ),
              const SizedBox(width: 8),
              Text(
                '결제 자동 기록',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.label,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  static Widget input() => _frame(
    _row(
      Row(
        children: [
          Icon(CupertinoIcons.creditcard, size: 16, color: AppColors.accent),
          const SizedBox(width: 8),
          Text(
            '결제 자동 기록',
            style: TextStyle(fontSize: 13, color: AppColors.label),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '단축어 입력',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.accent,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
