import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'pro_store.dart';

/// The lifetime pass on the App Store / Play Store, through RevenueCat.
class PurchaseService {
  PurchaseService({String? apiKey, this.entitlement = 'pro'})
    : apiKey =
          apiKey ??
          (defaultTargetPlatform == TargetPlatform.android
              ? const String.fromEnvironment('REVENUECAT_ANDROID_KEY')
              : const String.fromEnvironment('REVENUECAT_IOS_KEY'));

  static PurchaseService instance = PurchaseService();

  final String apiKey;
  final String entitlement;
  bool _configured = false;
  Package? _package;

  bool get available => apiKey.isNotEmpty && !kIsWeb;

  Future<bool> _ready() async {
    if (!available) return false;
    if (!_configured) {
      await Purchases.configure(PurchasesConfiguration(apiKey));
      _configured = true;
    }
    return true;
  }

  bool _active(CustomerInfo info) =>
      info.entitlements.active.containsKey(entitlement);

  /// Checks the store and updates [store]. Quietly does nothing offline.
  Future<void> refresh(ProStore store) async {
    try {
      if (!await _ready()) return;
      await store.setPurchased(_active(await Purchases.getCustomerInfo()));
    } catch (_) {}
  }

  /// "₩9,900", or null when the store is not reachable.
  Future<String?> price() async {
    try {
      if (!await _ready()) return null;
      final offering = (await Purchases.getOfferings()).current;
      _package = offering?.lifetime ?? offering?.availablePackages.firstOrNull;
      return _package?.storeProduct.priceString;
    } catch (_) {
      return null;
    }
  }

  /// True when bought; false when cancelled. Throws on store errors.
  Future<bool> buy(ProStore store) async {
    if (_package == null) await price();
    final package = _package;
    if (package == null) throw StateError('store');
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      final ok = _active(result.customerInfo);
      await store.setPurchased(ok);
      return ok;
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) ==
          PurchasesErrorCode.purchaseCancelledError) {
        return false;
      }
      rethrow;
    }
  }

  Future<bool> restore(ProStore store) async {
    if (!await _ready()) throw StateError('store');
    final ok = _active(await Purchases.restorePurchases());
    await store.setPurchased(ok);
    return ok;
  }
}

enum AdOutcome { earned, skipped, unavailable }

/// Rewarded video ads through AdMob.
class RewardedAds {
  RewardedAds({this.fixedUnitId});
  static RewardedAds instance = RewardedAds();

  /// Overrides the configured unit (tests).
  final String? fixedUnitId;
  bool _started = false;

  /// Google's test units in debug; real units come from the build config.
  String? get unitId {
    if (fixedUnitId != null) return fixedUnitId;
    final android = defaultTargetPlatform == TargetPlatform.android;
    const ios = String.fromEnvironment('ADMOB_REWARDED_IOS');
    const and = String.fromEnvironment('ADMOB_REWARDED_ANDROID');
    final configured = android ? and : ios;
    if (configured.isNotEmpty) return configured;
    if (kDebugMode) {
      return android
          ? 'ca-app-pub-3940256099942544/5224354917'
          : 'ca-app-pub-3940256099942544/1712485313';
    }
    return null;
  }

  bool get available => unitId != null && !kIsWeb;

  Future<AdOutcome> show() async {
    final id = unitId;
    if (id == null) return AdOutcome.unavailable;
    try {
      if (!_started) {
        if (defaultTargetPlatform == TargetPlatform.iOS &&
            await AppTrackingTransparency.trackingAuthorizationStatus ==
                TrackingStatus.notDetermined) {
          await AppTrackingTransparency.requestTrackingAuthorization();
        }
        await MobileAds.instance.initialize();
        _started = true;
      }
      final loaded = Completer<RewardedAd?>();
      await RewardedAd.load(
        adUnitId: id,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: loaded.complete,
          onAdFailedToLoad: (_) => loaded.complete(null),
        ),
      );
      final ad = await loaded.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => null,
      );
      if (ad == null) return AdOutcome.unavailable;
      final done = Completer<AdOutcome>();
      var earned = false;
      ad.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          if (!done.isCompleted) {
            done.complete(earned ? AdOutcome.earned : AdOutcome.skipped);
          }
        },
        onAdFailedToShowFullScreenContent: (ad, _) {
          ad.dispose();
          if (!done.isCompleted) done.complete(AdOutcome.unavailable);
        },
      );
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
      return await done.future;
    } catch (_) {
      return AdOutcome.unavailable;
    }
  }
}
