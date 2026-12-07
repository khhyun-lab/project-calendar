import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_style.dart';
import 'pro_services.dart';
import 'pro_store.dart';

/// Opens a paid feature, or offers an ad or the lifetime pass first.
abstract final class ProGate {
  /// True when the feature may run now. Once-per-ad features are spent with
  /// [ProStore.consume] after they finish.
  static Future<bool> ensure(BuildContext context, ProFeature feature) async {
    final store = ProStore.instance;
    if (store.canUse(feature)) return true;
    await store.load();
    if (store.canUse(feature)) return true;
    if (!context.mounted) return false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _LockSheet(feature: feature),
    );
    return ok == true;
  }
}

class _LockSheet extends StatefulWidget {
  const _LockSheet({required this.feature});
  final ProFeature feature;

  @override
  State<_LockSheet> createState() => _LockSheetState();
}

class _LockSheetState extends State<_LockSheet> {
  bool _watching = false;
  String? _note;

  Future<void> _watch() async {
    setState(() {
      _watching = true;
      _note = null;
    });
    final outcome = await RewardedAds.instance.show();
    if (!mounted) return;
    if (outcome == AdOutcome.skipped) {
      setState(() {
        _watching = false;
        _note = '광고를 끝까지 보면 쓸 수 있어요.';
      });
      return;
    }
    // No ad to show is not the user's fault: let them through.
    await ProStore.instance.grant(widget.feature);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _openPass() async {
    await ProScreen.show(context);
    if (mounted && ProStore.instance.canUse(widget.feature)) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ProStore.instance;
    final f = widget.feature;
    final adOffered =
        f.reward != AdReward.none && RewardedAds.instance.available;
    final left = store.adsLeftToday;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(CupertinoIcons.lock_fill, size: 28, color: AppColors.accent),
            const SizedBox(height: 12),
            Text(
              f.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.label,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '평생 이용권으로 제한 없이 쓸 수 있어요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppColors.secondaryLabel),
            ),
            const SizedBox(height: 20),
            if (adOffered) ...[
              FilledButton.icon(
                key: const ValueKey('pro-watch-ad'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                ),
                onPressed: _watching || left == 0 ? null : _watch,
                icon: _watching
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(CupertinoIcons.play_rectangle, size: 18),
                label: Text(
                  f.reward == AdReward.day ? '광고 보고 24시간 사용' : '광고 보고 1회 사용',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                left == 0 ? '오늘은 광고를 모두 봤어요' : '오늘 $left번 더 볼 수 있어요',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton(
              key: const ValueKey('pro-open-pass'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: _watching ? null : _openPass,
              child: const Text('평생 이용권 보기'),
            ),
            if (_note != null) ...[
              const SizedBox(height: 10),
              Text(
                _note!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.destructive),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The lifetime pass: what it opens, the price, buy and restore.
class ProScreen extends StatefulWidget {
  const ProScreen({super.key});

  static Future<void> show(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const ProScreen()));

  static const benefits = [
    '근무표 사진 입력 무제한',
    '근무 반복 1년 · 종료일 지정',
    '급여 계산',
    '생활 계획',
    '결제 자동 기록',
    '사용내역 캡처로 넣기',
    '위젯 표시 방식 고르기',
    '기기 캘린더로 내보내기',
    '광고 없이 사용',
  ];

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  final _store = ProStore.instance;
  String? _price;
  bool _loadingPrice = true, _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _store.addListener(_refresh);
    _loadPrice();
  }

  @override
  void dispose() {
    _store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPrice() async {
    final price = await PurchaseService.instance.price();
    if (mounted) {
      setState(() {
        _price = price;
        _loadingPrice = false;
      });
    }
  }

  Future<void> _run(Future<bool> Function() action, String failed) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final ok = await action();
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context);
        return;
      }
      setState(() => _message = failed);
    } catch (_) {
      if (mounted) {
        setState(() => _message = '스토어에 연결하지 못했어요. 잠시 뒤 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final purchased = _store.purchased;
    final openBuild = !_store.purchasesReady;
    return Scaffold(
      backgroundColor: AppColors.groupedBackground,
      appBar: AppBar(title: const Text('평생 이용권')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Text(
              'AIOS 평생 이용권',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.label,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '한 번 결제하면 계속 써요.',
              style: TextStyle(fontSize: 15, color: AppColors.secondaryLabel),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Column(
                children: [
                  for (final b in ProScreen.benefits)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.checkmark_alt,
                            size: 18,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              b,
                              style: TextStyle(
                                fontSize: 15,
                                color: AppColors.label,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (purchased)
              _status('평생 이용권을 쓰고 있어요')
            else if (openBuild)
              _status('지금 버전에서는 모든 기능이 열려 있어요')
            else ...[
              FilledButton(
                key: const ValueKey('pro-buy'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                ),
                onPressed: _busy || _price == null
                    ? null
                    : () => _run(
                        () => PurchaseService.instance.buy(_store),
                        '결제가 완료되지 않았어요.',
                      ),
                child: _busy || _loadingPrice
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _price == null ? '지금은 결제할 수 없어요' : '$_price 결제',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const ValueKey('pro-restore'),
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => PurchaseService.instance.restore(_store),
                        '복원할 구매 내역이 없어요.',
                      ),
                child: const Text('구매 복원'),
              ),
            ],
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.destructive),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _status(String text) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(
        CupertinoIcons.checkmark_seal_fill,
        size: 20,
        color: AppColors.accent,
      ),
      const SizedBox(width: 8),
      Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.label,
        ),
      ),
    ],
  );
}
