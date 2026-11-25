import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/payment_notification.dart';
import 'package:today_schedule/repositories/ledger_repository.dart';

class FakeLedgerRepository implements LedgerRepository {
  FakeLedgerRepository([Iterable<LedgerEntry> initial = const []])
    : rows = initial.toList();
  final List<LedgerEntry> rows;
  bool fail = false;
  @override
  Future<List<LedgerEntry>> readAll() async {
    if (fail) throw StateError('disk unavailable');
    return [...rows];
  }

  @override
  Future<void> save(LedgerEntry entry) async {
    if (fail) throw StateError('disk unavailable');
    rows.removeWhere((old) => old.id == entry.id);
    rows.add(entry);
  }

  @override
  Future<void> delete(String id) async {
    if (fail) throw StateError('disk unavailable');
    rows.removeWhere((entry) => entry.id == id);
  }

  final List<PaymentNotification> inbox = [];
  @override
  Future<List<PaymentNotification>> readInbox() async => [...inbox];
  @override
  Future<void> saveReviewedNotification(
    LedgerEntry entry,
    String inboxId,
  ) async {
    if (!inbox.any((row) => row.id == inboxId)) {
      throw StateError('already processed');
    }
    await save(entry);
    inbox.removeWhere((row) => row.id == inboxId);
  }

  @override
  Future<void> dismissNotification(String inboxId) async {
    if (fail) throw StateError('disk unavailable');
    inbox.removeWhere((row) => row.id == inboxId);
  }

  @override
  Future<void> close() async {}
}
