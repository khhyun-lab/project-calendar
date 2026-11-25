import '../../models/ledger_entry.dart';

class SpendingGroup {
  SpendingGroup(this.id, this.title);
  final String id;
  final String title;
  final List<LedgerEntry> entries = [];
  int get total => entries.fold(0, (sum, entry) => sum + entry.amount);
}

class EventSpendingReport {
  EventSpendingReport(List<LedgerEntry> entries, DateTime month) {
    final byId = <String, SpendingGroup>{};
    for (final entry in entries) {
      if (entry.kind != LedgerKind.expense) continue;
      if (entry.date.year == month.year && entry.date.month == month.month) {
        if (entry.scheduleId == null) {
          unlinked += entry.amount;
          continue;
        }
        linked += entry.amount;
        byId
            .putIfAbsent(
              entry.scheduleId!,
              () => SpendingGroup(
                entry.scheduleId!,
                entry.scheduleTitle ?? '연결된 일정',
              ),
            )
            .entries
            .add(entry);
      }
      final previous = DateTime(month.year, month.month - 1);
      if (entry.scheduleId != null &&
          entry.date.year == previous.year &&
          entry.date.month == previous.month) {
        previousLinked += entry.amount;
      }
    }
    groups = byId.values.toList()..sort((a, b) => b.total.compareTo(a.total));
  }
  int linked = 0, unlinked = 0, previousLinked = 0;
  late final List<SpendingGroup> groups;
}
