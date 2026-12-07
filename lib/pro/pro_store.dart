import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What one rewarded ad gives for a feature.
enum AdReward {
  /// One use, spent when the action completes.
  once,

  /// Unlimited use for 24 hours.
  day,

  /// Not offered for ads.
  none,
}

/// Features of the lifetime pass. Everything else in the app is free.
enum ProFeature {
  shiftPhoto('근무표 사진 입력', AdReward.once),
  longRepeat('근무 반복 6개월 이상', AdReward.once),
  pay('급여 계산', AdReward.day),
  lifePlan('생활 계획', AdReward.day),
  paymentAutomation('결제 자동 기록', AdReward.none),
  statementImport('사용내역 캡처로 넣기', AdReward.once),
  widgetStyle('위젯 표시 방식', AdReward.once),
  calendarExport('기기 캘린더로 내보내기', AdReward.once);

  const ProFeature(this.label, this.reward);
  final String label;
  final AdReward reward;
}

/// Lifetime pass state, ad credits and 24 hour passes.
class ProStore extends ChangeNotifier {
  ProStore({
    this.key = 'aios.pro.state.v1',
    this.purchasesReady = true,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static ProStore instance = ProStore(
    purchasesReady:
        const String.fromEnvironment('REVENUECAT_IOS_KEY').isNotEmpty ||
        const bool.fromEnvironment('PRO_PREVIEW_LOCKED'),
  );

  /// Read by the iPhone payment automation, which runs without Flutter.
  static const unlockedKey = 'aios.pro.v1';
  static const dailyAdLimit = 5;

  final String key;

  /// Builds without a store key (TestFlight before the pass goes on sale)
  /// open everything, since nobody could buy it.
  final bool purchasesReady;
  final DateTime Function() _clock;

  bool _purchased = false;
  final Map<ProFeature, int> _credits = {};
  final Map<ProFeature, DateTime> _passes = {};
  bool _photoTrialUsed = false;
  String _adDay = '';
  int _adsToday = 0;
  Future<void>? _loading;

  bool get isPro => _purchased || !purchasesReady;
  bool get purchased => _purchased;

  String get _today {
    final now = _clock();
    return '${now.year}-${now.month}-${now.day}';
  }

  int get adsLeftToday =>
      dailyAdLimit - (_adDay == _today ? _adsToday : 0).clamp(0, dailyAdLimit);

  /// The first photo import is free.
  bool trialAvailable(ProFeature f) =>
      f == ProFeature.shiftPhoto && !_photoTrialUsed;

  int credits(ProFeature f) => _credits[f] ?? 0;

  DateTime? passUntil(ProFeature f) {
    final until = _passes[f];
    return until != null && until.isAfter(_clock()) ? until : null;
  }

  bool canUse(ProFeature f) =>
      isPro || trialAvailable(f) || credits(f) > 0 || passUntil(f) != null;

  Future<void> load() => _loading ??= () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw != null) {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        _purchased = json['purchased'] == true;
        _photoTrialUsed = json['photoTrialUsed'] == true;
        _adDay = json['adDay'] as String? ?? '';
        _adsToday = json['adsToday'] as int? ?? 0;
        for (final f in ProFeature.values) {
          final c = (json['credits'] as Map?)?[f.name];
          if (c is int && c > 0) _credits[f] = c;
          final p = (json['passes'] as Map?)?[f.name];
          if (p is int) _passes[f] = DateTime.fromMillisecondsSinceEpoch(p);
        }
      }
      notifyListeners();
      await prefs.setBool(unlockedKey, isPro);
    } catch (_) {}
  }();

  Future<void> _save() async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode({
          'purchased': _purchased,
          'photoTrialUsed': _photoTrialUsed,
          'adDay': _adDay,
          'adsToday': _adsToday,
          'credits': {for (final e in _credits.entries) e.key.name: e.value},
          'passes': {
            for (final e in _passes.entries)
              e.key.name: e.value.millisecondsSinceEpoch,
          },
        }),
      );
      await prefs.setBool(unlockedKey, isPro);
    } catch (_) {}
  }

  Future<void> setPurchased(bool value) async {
    if (_purchased == value) return;
    _purchased = value;
    await _save();
  }

  /// Call once the feature has done its job (saved, exported, applied).
  Future<void> consume(ProFeature f) async {
    if (isPro || f.reward == AdReward.day) return;
    if (trialAvailable(f)) {
      _photoTrialUsed = true;
    } else if (credits(f) > 0) {
      _credits[f] = credits(f) - 1;
    } else {
      return;
    }
    await _save();
  }

  /// After a rewarded ad: one use, or 24 hours.
  Future<void> grant(ProFeature f) async {
    if (_adDay != _today) {
      _adDay = _today;
      _adsToday = 0;
    }
    _adsToday++;
    switch (f.reward) {
      case AdReward.once:
        _credits[f] = credits(f) + 1;
      case AdReward.day:
        _passes[f] = _clock().add(const Duration(hours: 24));
      case AdReward.none:
        return;
    }
    await _save();
  }
}
