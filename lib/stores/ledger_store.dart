import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/ledger_entry.dart';
import '../models/payment_notification.dart';
import '../repositories/ledger_repository.dart';
import '../sync/cloud_sync.dart';

class LedgerStore extends ChangeNotifier {
  LedgerStore(this.repository);
  final LedgerRepository repository;
  List<LedgerEntry> _entries = [];
  List<PaymentNotification> _inbox = [];
  List<PaymentNotification> get inbox => List.unmodifiable(_inbox);
  bool loading = true;
  bool saving = false;
  String? error;
  bool _disposed = false;
  int _revision = 0;
  List<LedgerEntry> get entries => List.unmodifiable(_entries);
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void>? _refreshing;

  Future<void> refresh() {
    if (saving) return Future.value();
    return _refreshing = _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    final revision = ++_revision;
    loading = true;
    _changed();
    try {
      final rows = await repository.readAll();
      final inbox = await repository.readInbox();
      if (_disposed || revision != _revision) return;
      _entries = rows;
      _inbox = inbox;
      error = null;
    } catch (_) {
      if (_disposed || revision != _revision) return;
      error = '내역을 불러오지 못했어요. 다시 시도해 주세요.';
    } finally {
      if (revision == _revision) {
        loading = false;
        _changed();
      }
    }
  }

  List<LedgerEntry> forMonth(DateTime month) =>
      _entries
          .where(
            (entry) =>
                entry.date.year == month.year &&
                entry.date.month == month.month,
          )
          .toList()
        ..sort((a, b) {
          final date = b.date.compareTo(a.date);
          return date == 0 ? b.id.compareTo(a.id) : date;
        });
  int total(DateTime month, LedgerKind kind) =>
      forMonth(month)
          .where((entry) => entry.kind == kind)
          .fold(0, (sum, entry) => sum + entry.amount);

  Future<bool> save(LedgerEntry entry) => _mutate(() async {
    entry.validate();
    await repository.save(entry);
    _entries.removeWhere((old) => old.id == entry.id);
    _entries.add(entry);
  });
  Future<bool> saveReviewedNotification(LedgerEntry entry, String inboxId) =>
      _mutate(() async {
        entry.validate();
        await repository.saveReviewedNotification(entry, inboxId);
        _entries.add(entry);
        _inbox.removeWhere((item) => item.id == inboxId);
      });
  Future<bool> dismissNotification(String inboxId) => _mutate(() async {
    await repository.dismissNotification(inboxId);
    _inbox.removeWhere((item) => item.id == inboxId);
  });
  Future<bool> delete(String id) => _mutate(() async {
    await repository.delete(id);
    _entries.removeWhere((old) => old.id == id);
  });

  Future<bool> _mutate(Future<void> Function() action) async {
    // A background refresh (e.g. on resume) finishes first instead of
    // silently rejecting the user's save.
    if (loading && _refreshing != null) await _refreshing;
    if (saving || loading || _disposed) return false;
    saving = true;
    ++_revision;
    _changed();
    try {
      await action();
      error = null;
      LocalChanges.instance.bump();
      return true;
    } catch (_) {
      error = '저장하지 못했어요. 입력한 내용을 확인하고 다시 시도해 주세요.';
      return false;
    } finally {
      saving = false;
      _changed();
    }
  }

  /// Server changes, written straight to the database.
  Future<void> applyRemote({
    List<LedgerEntry> save = const [],
    List<String> delete = const [],
  }) async {
    if (save.isEmpty && delete.isEmpty) return;
    if (_refreshing != null) await _refreshing;
    for (final entry in save) {
      await repository.save(entry);
    }
    for (final id in delete) {
      await repository.delete(id);
    }
    final ids = {...delete, for (final e in save) e.id};
    _entries = [..._entries.where((e) => !ids.contains(e.id)), ...save];
    ++_revision;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(repository.close().catchError((_) {}));
    super.dispose();
  }
}
