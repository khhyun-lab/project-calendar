import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/payment_notification.dart';
import 'package:today_schedule/stores/ledger_store.dart';

import 'helpers/ledger_repository_fake.dart';

LedgerEntry entry(
  String id,
  int amount,
  DateTime date, {
  LedgerKind kind = LedgerKind.expense,
}) => LedgerEntry(
  id: id,
  kind: kind,
  amount: amount,
  title: '내역 $id',
  date: date,
  category: '기타',
);

void main() {
  test('incoming notifications are not counted; review commits once and keeps failures recoverable', () async {
    final day = DateTime(2026, 10, 31);
    final repository = FakeLedgerRepository();
    repository.inbox.add(
      PaymentNotification(
        id: 'inbox',
        body: '8,750원\n동네식당',
        sourceApp: '카드 알림',
        receivedAt: day,
      ),
    );
    final store = LedgerStore(repository);
    addTearDown(store.dispose);
    await store.refresh();
    expect(store.inbox, hasLength(1));
    expect(store.total(day, LedgerKind.expense), 0);
    final draft = PaymentNotificationParser.parse(
      repository.inbox.single.body,
      receivedAt: day,
    ).asEntry('notification:inbox');
    repository.fail = true;
    expect(await store.saveReviewedNotification(draft, 'inbox'), isFalse);
    expect(store.entries, isEmpty);
    expect(store.inbox, hasLength(1));
    repository.fail = false;
    expect(await store.saveReviewedNotification(draft, 'inbox'), isTrue);
    expect(store.inbox, isEmpty);
    expect(store.total(day, LedgerKind.expense), 8750);
    expect(await store.saveReviewedNotification(draft, 'inbox'), isFalse);
    expect(store.entries, hasLength(1));
  });

  test('month/year isolation and whole-won totals remain exact after edits and deletion', () async {
    final repository = FakeLedgerRepository([
      entry('expense', 12500, DateTime(2030, 12, 31)),
      entry('income', 3000000, DateTime(2030, 12, 1), kind: LedgerKind.income),
      entry('next', 777, DateTime(2031, 1, 1)),
      entry('previous-year', 999, DateTime(2029, 12, 31)),
    ]);
    final store = LedgerStore(repository);
    addTearDown(store.dispose);
    await store.refresh();
    final month = DateTime(2030, 12);
    expect(store.forMonth(month).map((row) => row.id), ['expense', 'income']);
    expect(store.total(month, LedgerKind.expense), 12500);
    expect(store.total(month, LedgerKind.income), 3000000);
    expect(
      await store.save(entry('expense', 123456789012, DateTime(2030, 12, 31))),
      isTrue,
    );
    expect(store.total(month, LedgerKind.expense), 123456789012);
    expect(store.forMonth(month), hasLength(2));
    expect(await store.delete('expense'), isTrue);
    expect(store.total(month, LedgerKind.expense), 0);
    expect(store.total(DateTime(2031, 1), LedgerKind.expense), 777);
  });
  test(
    'write/delete failures preserve existing values and retries work',
    () async {
      final day = DateTime(2030, 6, 1);
      final repository = FakeLedgerRepository([entry('a', 1000, day)]);
      final store = LedgerStore(repository);
      addTearDown(store.dispose);
      await store.refresh();
      repository.fail = true;
      expect(await store.save(entry('a', 3000, day)), isFalse);
      expect(store.entries.single.amount, 1000);
      expect(await store.delete('a'), isFalse);
      expect(store.entries, hasLength(1));
      expect(store.error, isNotNull);
      repository.fail = false;
      expect(await store.save(entry('a', 3000, day)), isTrue);
      expect(store.entries.single.amount, 3000);
      expect(store.error, isNull);
    },
  );
  test(
    'bad amounts and empty titles never reach storage; fields round-trip',
    () async {
      final day = DateTime(2030, 6, 1);
      final repository = FakeLedgerRepository();
      final store = LedgerStore(repository);
      addTearDown(store.dispose);
      await store.refresh();
      for (final amount in [0, -1, 1000000000000]) {
        expect(await store.save(entry('invalid', amount, day)), isFalse);
      }
      expect(repository.rows, isEmpty);
      final good = LedgerEntry(
        id: 'a',
        kind: LedgerKind.expense,
        amount: 12500,
        title: '  점심  ',
        date: day,
        category: '식비',
        note: '메모',
        paymentMethod: '계좌이체',
      );
      final decoded = LedgerEntry.fromMap(good.toMap());
      expect(decoded.title, '점심');
      expect(decoded.note, '메모');
      expect(decoded.paymentMethod, '계좌이체');
      expect(decoded.date, day);
      expect(LedgerEntry.money(123456789), '123,456,789원');
    },
  );
}
