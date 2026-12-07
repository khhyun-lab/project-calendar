import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/pro/pro_gate.dart';
import 'package:today_schedule/pro/pro_services.dart';
import 'package:today_schedule/pro/pro_store.dart';

class _FakeAds extends RewardedAds {
  _FakeAds(this.outcome) : super(fixedUnitId: 'test');
  AdOutcome outcome;
  int shown = 0;
  @override
  Future<AdOutcome> show() async {
    shown++;
    return outcome;
  }
}

void main() {
  late ProStore original;
  late RewardedAds originalAds;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    original = ProStore.instance;
    originalAds = RewardedAds.instance;
  });
  tearDown(() {
    ProStore.instance = original;
    RewardedAds.instance = originalAds;
  });

  test('builds without a store key open everything', () {
    final store = ProStore(purchasesReady: false);
    for (final f in ProFeature.values) {
      expect(store.canUse(f), isTrue);
    }
  });

  test('trial, ad credits, 24 hour passes and the daily limit', () async {
    var now = DateTime(2026, 12, 8, 9);
    final store = ProStore(key: 'pro-a', clock: () => now);
    await store.load();
    // The first photo import is free, once.
    expect(store.canUse(ProFeature.shiftPhoto), isTrue);
    await store.consume(ProFeature.shiftPhoto);
    expect(store.canUse(ProFeature.shiftPhoto), isFalse);
    await store.grant(ProFeature.shiftPhoto);
    expect(store.canUse(ProFeature.shiftPhoto), isTrue);
    await store.consume(ProFeature.shiftPhoto);
    expect(store.canUse(ProFeature.shiftPhoto), isFalse);

    expect(store.canUse(ProFeature.pay), isFalse);
    await store.grant(ProFeature.pay);
    expect(store.canUse(ProFeature.pay), isTrue);
    await store.consume(ProFeature.pay); // passes are not spent
    now = now.add(const Duration(hours: 23));
    expect(store.canUse(ProFeature.pay), isTrue);
    now = now.add(const Duration(hours: 2));
    expect(store.canUse(ProFeature.pay), isFalse);
    expect(store.canUse(ProFeature.paymentAutomation), isFalse);

    // Day changed: the counter resets.
    expect(store.adsLeftToday, ProStore.dailyAdLimit);
    for (var i = 0; i < ProStore.dailyAdLimit; i++) {
      await store.grant(ProFeature.widgetStyle);
    }
    expect(store.adsLeftToday, 0);

    final restored = ProStore(key: 'pro-a', clock: () => now);
    await restored.load();
    expect(restored.credits(ProFeature.widgetStyle), ProStore.dailyAdLimit);
    expect(restored.trialAvailable(ProFeature.shiftPhoto), isFalse);
    expect(restored.adsLeftToday, 0);

    await restored.setPurchased(true);
    expect(restored.canUse(ProFeature.paymentAutomation), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(ProStore.unlockedKey), isTrue);
  });

  Future<bool?> open(WidgetTester tester, ProFeature f) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await ProGate.ensure(context, f),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('a watched ad opens the feature once', (tester) async {
    final store = ProStore(key: 'pro-b');
    ProStore.instance = store;
    final ads = _FakeAds(AdOutcome.skipped);
    RewardedAds.instance = ads;
    await open(tester, ProFeature.statementImport);
    expect(find.text('사용내역 캡처로 넣기'), findsOneWidget);
    expect(find.text('오늘 5번 더 볼 수 있어요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pro-watch-ad')));
    await tester.pumpAndSettle();
    expect(find.text('광고를 끝까지 보면 쓸 수 있어요.'), findsOneWidget);
    expect(store.canUse(ProFeature.statementImport), isFalse);

    ads.outcome = AdOutcome.earned;
    await tester.tap(find.byKey(const ValueKey('pro-watch-ad')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pro-watch-ad')), findsNothing);
    expect(store.credits(ProFeature.statementImport), 1);
  });

  testWidgets('no ad to show still lets the user through', (tester) async {
    final store = ProStore(key: 'pro-c');
    ProStore.instance = store;
    RewardedAds.instance = _FakeAds(AdOutcome.unavailable);
    await open(tester, ProFeature.lifePlan);
    expect(find.text('광고 보고 24시간 사용'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pro-watch-ad')));
    await tester.pumpAndSettle();
    expect(store.passUntil(ProFeature.lifePlan), isNotNull);
  });

  testWidgets('payment automation offers only the pass', (tester) async {
    ProStore.instance = ProStore(key: 'pro-d');
    RewardedAds.instance = _FakeAds(AdOutcome.earned);
    await open(tester, ProFeature.paymentAutomation);
    expect(find.byKey(const ValueKey('pro-watch-ad')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pro-open-pass')));
    await tester.pumpAndSettle();
    expect(find.text('AIOS 평생 이용권'), findsOneWidget);
    expect(find.text('결제 자동 기록'), findsWidgets);
    // No RevenueCat key in tests: the store cannot sell.
    expect(find.text('지금은 결제할 수 없어요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
