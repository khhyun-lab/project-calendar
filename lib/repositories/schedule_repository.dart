import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/schedule.dart';

abstract class ScheduleRepository {
  Future<List<Schedule>> readAll();
  Future<void> replaceAll(List<Schedule> schedules);
}

/// One atomic snapshot preserves edits, shift metadata and custom colors together.
class ScheduleDatabase implements ScheduleRepository {
  ScheduleDatabase({this.path});
  final String? path;
  Future<Database>? _database;
  Future<Database> get database =>
      _database ??= _open().catchError((Object error) {
        _database = null;
        throw error;
      });
  Future<Database> _open() async => openDatabase(
    path ?? '${await getDatabasesPath()}/aios_schedules.db',
    version: 1,
    onCreate: (db, _) => db.execute(
      'CREATE TABLE schedules (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    ),
  );

  @override
  Future<List<Schedule>> readAll() async {
    final rows = await (await database).query('schedules');
    return rows.map((row) {
      final item = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      return Schedule(
        id: row['id'] as String,
        title: item['title'] as String,
        displayText: item['displayText'] as String?,
        startTime: DateTime.parse(item['startTime'] as String),
        endTime: DateTime.parse(item['endTime'] as String),
        colorIndex: item['colorIndex'] as int,
        customColorValue: item['customColorValue'] as int?,
        isShift: item['isShift'] as bool,
        shiftTypeId: item['shiftTypeId'] as String?,
      ).normalized;
    }).toList();
  }

  @override
  Future<void> replaceAll(List<Schedule> schedules) async {
    await (await database).transaction((txn) async {
      await txn.delete('schedules');
      final batch = txn.batch();
      for (final item in schedules) {
        batch.insert('schedules', {
          'id': item.id,
          'payload': jsonEncode({
            'title': item.title,
            'displayText': item.displayText,
            'startTime': item.startTime.toIso8601String(),
            'endTime': item.effectiveEndTime.toIso8601String(),
            'colorIndex': item.colorIndex,
            'customColorValue': item.customColorValue,
            'isShift': item.isShift,
            'shiftTypeId': item.shiftTypeId,
          }),
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> close() async {
    if (_database != null) await (await database).close();
    _database = null;
  }
}
