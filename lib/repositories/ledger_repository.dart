import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/ledger_entry.dart';
import '../models/payment_notification.dart';

abstract class LedgerRepository {
  Future<List<LedgerEntry>> readAll();
  Future<void> save(LedgerEntry entry);
  Future<void> delete(String id);
  Future<List<PaymentNotification>> readInbox();
  Future<void> saveReviewedNotification(LedgerEntry entry, String inboxId);
  Future<void> dismissNotification(String inboxId);
  Future<void> close();
}

/// Shared with the iOS App Intent. Amounts are whole KRW, never floating point.
class LedgerDatabase implements LedgerRepository {
  LedgerDatabase({this.pathOverride});
  final String? pathOverride;
  Future<Database>? _opening;
  static const schema = '''CREATE TABLE IF NOT EXISTS ledger_entries (
    id TEXT PRIMARY KEY NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN ('expense','income')),
    amount INTEGER NOT NULL CHECK(amount > 0 AND amount <= 999999999999),
    title TEXT NOT NULL, date_ms INTEGER NOT NULL, category TEXT NOT NULL,
    payment_method TEXT NOT NULL, note TEXT NOT NULL DEFAULT '',
    source TEXT NOT NULL DEFAULT 'manual'
  )''';

  static const inboxSchema = '''CREATE TABLE IF NOT EXISTS payment_inbox (
    id TEXT PRIMARY KEY NOT NULL, body TEXT NOT NULL, source_app TEXT NOT NULL,
    received_ms INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending', fingerprint TEXT, reason TEXT,
    channel TEXT
  )''';

  Future<Database> _open() async {
    String path;
    if (pathOverride != null) {
      path = pathOverride!;
    } else {
      final support = await getApplicationSupportDirectory();
      final directory = await Directory('${support.path}/AIOS')
          .create(recursive: true);
      path = '${directory.path}/ledger.sqlite';
    }
    return openDatabase(
      path,
      version: 1,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA busy_timeout = 5000');
      },
      onCreate: (db, _) async => db.execute(schema),
      onOpen: (db) async {
        await db.execute(schema);
        final columns = (await db.rawQuery('PRAGMA table_info(ledger_entries)'))
            .map((row) => row['name'])
            .toSet();
        if (!columns.contains('schedule_id')) {
          await db.execute(
            'ALTER TABLE ledger_entries ADD COLUMN schedule_id TEXT',
          );
        }
        if (!columns.contains('schedule_title')) {
          await db.execute(
            'ALTER TABLE ledger_entries ADD COLUMN schedule_title TEXT',
          );
        }
        await db.execute(inboxSchema);
        // The iOS automation adds these too; whichever opens first wins.
        final inboxColumns = (await db.rawQuery(
          'PRAGMA table_info(payment_inbox)',
        )).map((row) => row['name']).toSet();
        for (final column in ['fingerprint', 'reason', 'channel']) {
          if (!inboxColumns.contains(column)) {
            await db.execute(
              'ALTER TABLE payment_inbox ADD COLUMN $column TEXT',
            );
          }
        }
        await db.execute(
          'CREATE INDEX IF NOT EXISTS ledger_date ON ledger_entries(date_ms)',
        );
      },
    );
  }

  Future<Database> get _db => _opening ??= _open().catchError((Object error) {
    _opening = null;
    throw error;
  });

  @override
  Future<List<LedgerEntry>> readAll() async => (await (await _db).query(
    'ledger_entries',
    orderBy: 'date_ms DESC, id DESC',
  )).map(LedgerEntry.fromMap).toList();
  @override
  Future<void> save(LedgerEntry entry) async {
    entry.validate();
    await (await _db).insert(
      'ledger_entries',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String id) async =>
      (await _db).delete('ledger_entries', where: 'id = ?', whereArgs: [id]);
  @override
  Future<List<PaymentNotification>> readInbox() async =>
      (await (await _db).query(
        'payment_inbox',
        where: "status = 'pending'",
        orderBy: 'received_ms DESC',
      )).map(PaymentNotification.fromMap).toList();
  @override
  Future<void> saveReviewedNotification(
    LedgerEntry entry,
    String inboxId,
  ) async {
    entry.validate();
    await (await _db).transaction((tx) async {
      final pending = await tx.query(
        'payment_inbox',
        columns: ['id'],
        where: "id = ? AND status = 'pending'",
        whereArgs: [inboxId],
      );
      if (pending.isEmpty) throw StateError('이미 처리한 알림이에요.');
      await tx.insert(
        'ledger_entries',
        entry.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      await tx.update(
        'payment_inbox',
        {'status': 'saved', 'body': ''},
        where: 'id = ?',
        whereArgs: [inboxId],
      );
    });
  }

  @override
  Future<void> dismissNotification(String inboxId) async => (await _db).update(
    'payment_inbox',
    {'status': 'dismissed', 'body': ''},
    where: 'id = ?',
    whereArgs: [inboxId],
  );
  @override
  Future<void> close() async {
    final opening = _opening;
    if (opening == null) return;
    await (await opening).close();
    _opening = null;
  }
}
