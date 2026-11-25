import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/features/event_spending/event_spending.dart';
import 'package:today_schedule/models/ledger_entry.dart';

void main() {
  LedgerEntry entry(
    String id,
    DateTime date,
    int amount, {
    String? schedule,
    LedgerKind kind = LedgerKind.expense,
  }) => LedgerEntry(
    id: id,
    date: date,
    amount: amount,
    title: '식사',
    category: '기타',
    kind: kind,
    scheduleId: schedule,
    scheduleTitle: schedule == null ? null : '여행',
  );
  test('links round-trip without changing legacy entries or losing a deleted event title', () {
    final item = entry('1', DateTime(2026, 11, 7), 12000, schedule: 'trip');
    final restored = LedgerEntry.fromMap(item.toMap());
    expect(restored.scheduleId, 'trip');
    expect(restored.scheduleTitle, '여행');
    final legacy = item.toMap()
      ..remove('schedule_id')
      ..remove('schedule_title');
    expect(LedgerEntry.fromMap(legacy).scheduleId, isNull);
  });
  test('monthly spending uses payment dates, excludes income and compares previous year correctly', () {
    final report = EventSpendingReport([
      entry('1', DateTime(2027, 1, 1), 10000, schedule: 'trip'),
      entry('2', DateTime(2027, 1, 2), 20000, schedule: 'trip'),
      entry('3', DateTime(2027, 1, 3), 5000),
      entry('4', DateTime(2026, 12, 31), 7000, schedule: 'trip'),
      entry(
        '5',
        DateTime(2027, 1, 4),
        90000,
        schedule: 'trip',
        kind: LedgerKind.income,
      ),
      entry('6', DateTime(2027, 2, 1), 8000, schedule: 'trip'),
    ], DateTime(2027, 1));
    expect(report.linked, 30000);
    expect(report.unlinked, 5000);
    expect(report.previousLinked, 7000);
    expect(report.groups.single.entries, hasLength(2));
    expect(report.groups.single.total, 30000);
  });
}
