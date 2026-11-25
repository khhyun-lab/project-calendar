import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:today_schedule/repositories/ledger_repository.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/stores/ledger_options_store.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/widgets/ledger_entry_sheet.dart';

import 'life_features_test.dart' show app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'custom ledger category and payment survive native storage and transaction reopening',
    (tester) async {
      final key =
          'aios.qc.ledger.options.${DateTime.now().microsecondsSinceEpoch}';
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}/ledger-custom-${DateTime.now().microsecondsSinceEpoch}.sqlite';
      final repository = LedgerDatabase(pathOverride: path);
      final store = LedgerStore(repository);
      final options = LedgerOptionsStore(key: key);
      try {
        await store.refresh();
        await tester.pumpWidget(
          app(
            Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    child: const Text('기록 추가'),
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
          ),
        );
        await tester.tap(find.text('기록 추가'));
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
        Future<void> add(String row, String name, String screenshot) async {
          await tester.ensureVisible(find.byKey(ValueKey(row)));
          await tester.tap(find.byKey(ValueKey(row)));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const ValueKey('ledger-option-name')),
            name,
          );
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await binding.takeScreenshot(screenshot);
          await tester.tap(find.byKey(const ValueKey('ledger-option-add')));
          await tester.pumpAndSettle();
        }

        await add('ledger-category-expense', '반려동물', 'ledger-create-category');
        await add('ledger-payment', '국민 체크카드', 'ledger-create-payment');
        await tester.ensureVisible(
          find.byKey(const ValueKey('ledger-payment')),
        );
        await binding.takeScreenshot('ledger-custom-options-selected');
        await tester.ensureVisible(find.byKey(const ValueKey('ledger-save')));
        await tester.tap(find.byKey(const ValueKey('ledger-save')));
        await tester.pumpAndSettle();
        final restored = (await repository.readAll()).single;
        expect(restored.category, '반려동물');
        expect(restored.paymentMethod, '국민 체크카드');
        final reopened = LedgerOptionsStore(key: key);
        await reopened.load();
        expect(reopened.categories(LedgerKind.expense), contains('반려동물'));
        expect(reopened.paymentMethods, contains('국민 체크카드'));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await repository.close();
        store.dispose();
        await deleteDatabase(path);
        final prefs = await SharedPreferences.getInstance();
        for (final suffix in ['expense', 'income', 'payments']) {
          await prefs.remove('$key.$suffix');
        }
      }
    },
  );
}
