import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_sync.dart';

/// Tables from supabase/migrations. SyncRow level security limits every query to
/// the signed-in user; user_id is still sent and filtered on explicitly.
class SupabaseCloudRemote implements CloudRemote {
  SupabaseCloudRemote(this.client);
  final SupabaseClient client;

  static const preferences = 'preferences';
  static const _prefsTable = 'user_planning_preferences';
  static const _baseColumns = ['life_plan', 'shift_types', 'ledger_options'];

  /// Added by 202611290001_work_settings.sql.
  static const _workColumns = ['pay_settings', 'leave_settings', 'shift_swaps'];
  Set<String>? _missing;

  @override
  Future<Set<String>> unsupportedIds(String collection) async {
    if (collection != preferences) return const {};
    if (_missing case final known?) return known;
    final missing = <String>{};
    for (final column in _workColumns) {
      try {
        await client
            .from(_prefsTable)
            .select(column)
            .limit(1)
            .timeout(_timeout);
      } on PostgrestException catch (e) {
        if (e.code == '42703' || e.code == 'PGRST204' || e.code == 'PGRST100') {
          missing.add(column);
        } else {
          rethrow;
        }
      }
    }
    return _missing = missing;
  }

  List<String> get _prefsColumns => [
    ..._baseColumns,
    for (final c in _workColumns)
      if (!(_missing ?? const {}).contains(c)) c,
  ];
  static const _page = 1000;
  static const _timeout = Duration(seconds: 20);

  @override
  Future<List<SyncRow>> fetch(String collection) async {
    if (collection == preferences) {
      await unsupportedIds(collection);
      final row = await client
          .from(_prefsTable)
          .select(_prefsColumns.join(','))
          .maybeSingle()
          .timeout(_timeout);
      if (row == null) return const [];
      return [
        for (final column in _prefsColumns)
          if (row[column] != null) {'id': column, 'value': row[column]},
      ];
    }
    final rows = <SyncRow>[];
    for (var from = 0; ; from += _page) {
      final page = await client
          .from(collection)
          .select()
          .order('id')
          .range(from, from + _page - 1)
          .timeout(_timeout);
      rows.addAll(page);
      if (page.length < _page) return rows;
    }
  }

  @override
  Future<void> upsert(
    String collection,
    String userId,
    List<SyncRow> rows,
  ) async {
    if (rows.isEmpty) return;
    if (collection == preferences) {
      await client
          .from(_prefsTable)
          .upsert({
            'user_id': userId,
            for (final row in rows) row['id'] as String: row['value'],
          }, onConflict: 'user_id')
          .timeout(_timeout);
      return;
    }
    await client
        .from(collection)
        .upsert([
          for (final row in rows) {...row, 'user_id': userId},
        ], onConflict: 'user_id,id')
        .timeout(_timeout);
  }

  @override
  Future<void> delete(
    String collection,
    String userId,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return;
    if (collection == preferences) {
      await client
          .from(_prefsTable)
          .upsert({
            'user_id': userId,
            for (final id in ids) id: null,
          }, onConflict: 'user_id')
          .timeout(_timeout);
      return;
    }
    await client
        .from(collection)
        .delete()
        .eq('user_id', userId)
        .inFilter('id', ids)
        .timeout(_timeout);
  }

  static String describe(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is HttpException ||
        // package:http's ClientException (connection refused, offline, ...).
        error.runtimeType.toString() == 'ClientException') {
      return '인터넷에 연결되면 자동으로 동기화해요.';
    }
    if (error is PostgrestException) {
      if (error.code == 'PGRST205' || error.code == '42P01') {
        return '서버에 저장 공간이 아직 준비되지 않았어요.';
      }
      if (error.code == '42501' || error.code == 'PGRST301') {
        return '로그인이 만료됐어요. 다시 로그인해 주세요.';
      }
    }
    if (error is AuthException) return '로그인이 만료됐어요. 다시 로그인해 주세요.';
    return '동기화하지 못했어요. 잠시 후 다시 시도해요.';
  }
}
