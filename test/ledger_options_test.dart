import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/stores/ledger_options_store.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/widgets/ledger_entry_sheet.dart';

import 'helpers/ledger_repository_fake.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('custom expense, income and payment options persist separately and duplicate names reuse existing option', () async {
    final options = LedgerOptionsStore(key: 'options-test');
    await options.load();
    await options.add('  반려동물  ', kind: LedgerKind.expense);
    await options.add('반려동물', kind: LedgerKind.expense);
    await options.add('원고료', kind: LedgerKind.income);
    await options.add('국민 체크카드');
    final restored = LedgerOptionsStore(key: 'options-test');
    await restored.load();
    expect(
      restored.categories(LedgerKind.expense).where((s) => s == '반려동물'),
      hasLength(1),
    );
    expect(restored.categories(LedgerKind.income), contains('원고료'));
    expect(restored.categories(LedgerKind.income), isNot(contains('반려동물')));
    expect(restored.paymentMethods, contains('국민 체크카드'));
    expect(await restored.add('카드'), '카드');
    expect(() => restored.add('  '), throwsArgumentError);
    final entry = LedgerEntry(
      id: 'a',
      kind: LedgerKind.expense,
      amount: 1234,
      title: '고양이 사료',
      date: DateTime(2026, 11, 8),
      category: '반려동물',
      paymentMethod: '국민 체크카드',
    );
    final decoded = LedgerEntry.fromMap(entry.toMap());
    expect(decoded.category, '반려동물');
    expect(decoded.paymentMethod, '국민 체크카드');
    expect(
      () => LedgerEntry(
        id: 'b',
        kind: LedgerKind.expense,
        amount: 10,
        title: 'x',
        date: DateTime(2026),
        category: '  ',
      ).validate(),
      throwsArgumentError,
    );
  });
  testWidgets(
    'create category and payment from compact editor, save and reuse after reopening',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = LedgerStore(FakeLedgerRepository());
      addTearDown(store.dispose);
      await store.refresh();
      final options = LedgerOptionsStore(key: 'editor-options');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                child: const Text('열기'),
                onPressed: () => LedgerEntrySheet.show(
                  context,
                  store: store,
                  day: DateTime.now(),
                  options: options,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ledger-amount')),
        '25000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ledger-title')),
        '고양이 사료',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      Future<void> addOption(String key, String name) async {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ledger-option-add')));
        await tester.pumpAndSettle();
        expect(find.text('이름을 입력해 주세요.'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('ledger-option-name')),
          name,
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('ledger-option-add')),
        );
        await tester.tap(find.byKey(const ValueKey('ledger-option-add')));
        await tester.pumpAndSettle();
      }

      await addOption('ledger-category-expense', '반려동물');
      await addOption('ledger-payment', '국민 체크카드');
      await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
      await tester.tap(find.byKey(const ValueKey('ledger-save')));
      await tester.pumpAndSettle();
      expect(store.entries.single.category, '반려동물');
      expect(store.entries.single.paymentMethod, '국민 체크카드');
      final restored = LedgerOptionsStore(key: 'editor-options');
      await restored.load();
      expect(restored.categories(LedgerKind.expense), contains('반려동물'));
      expect(restored.paymentMethods, contains('국민 체크카드'));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('ledger-category-expense')),
      );
      await tester.tap(find.byKey(const ValueKey('ledger-category-expense')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('반려동물').hitTestable(),
        180,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('반려동물'));
      await tester.pumpAndSettle();
      expect(find.text('분류 만들기'), findsNothing);
      expect(find.text('반려동물'), findsOneWidget);
      expect(store.entries, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}
