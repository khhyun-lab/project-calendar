import 'package:sqflite/sqflite.dart';

import 'cloud_sync.dart';

class SyncStateDatabase implements SyncStateStore {
  SyncStateDatabase({this.path});
  final String? path;
  Future<Database>? _opening;

  Future<Database> get _db => _opening ??= _open().catchError((Object e) {
    _opening = null;
    throw e;
  });

  Future<Database> _open() async => openDatabase(
    path ?? '${await getDatabasesPath()}/aios_sync.db',
    version: 1,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE base (collection TEXT NOT NULL, id TEXT NOT NULL, '
        'payload TEXT NOT NULL, PRIMARY KEY (collection, id))',
      );
      await db.execute(
        'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
    },
  );

  @override
  Future<String?> owner() async {
    final rows = await (await _db).query(
      'meta',
      where: 'key = ?',
      whereArgs: ['owner'],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  @override
  Future<void> setOwner(String? userId) async {
    final db = await _db;
    if (userId == null) {
      await db.delete('meta', where: 'key = ?', whereArgs: ['owner']);
    } else {
      await db.insert('meta', {
        'key': 'owner',
        'value': userId,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<Map<String, String>> base(String collection) async => {
    for (final row in await (await _db).query(
      'base',
      where: 'collection = ?',
      whereArgs: [collection],
    ))
      row['id'] as String: row['payload'] as String,
  };

  @override
  Future<void> writeBase(String collection, Map<String, String> base) async {
    await (await _db).transaction((txn) async {
      await txn.delete(
        'base',
        where: 'collection = ?',
        whereArgs: [collection],
      );
      final batch = txn.batch();
      for (final e in base.entries) {
        batch.insert('base', {
          'collection': collection,
          'id': e.key,
          'payload': e.value,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> clear() async {
    final db = await _db;
    await db.delete('base');
    await db.delete('meta');
  }
}

/// In-memory version for tests.
class MemorySyncState implements SyncStateStore {
  String? ownerId;
  final Map<String, Map<String, String>> bases = {};
  @override
  Future<String?> owner() async => ownerId;
  @override
  Future<void> setOwner(String? userId) async => ownerId = userId;
  @override
  Future<Map<String, String>> base(String collection) async =>
      Map.of(bases[collection] ?? const {});
  @override
  Future<void> writeBase(String collection, Map<String, String> base) async =>
      bases[collection] = Map.of(base);
  @override
  Future<void> clear() async {
    ownerId = null;
    bases.clear();
  }
}
