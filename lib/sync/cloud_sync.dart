import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

typedef SyncRow = Map<String, Object?>;

/// Bumped by stores whenever the user changes data on this device.
/// Changes applied from the server do not bump it.
class LocalChanges extends ChangeNotifier {
  LocalChanges._();
  static final instance = LocalChanges._();
  void bump() => notifyListeners();
}

/// JSON with object keys sorted, so equal records compare equal as strings.
String canonicalJson(Object? value) => jsonEncode(_sorted(value));
Object? _sorted(Object? value) => switch (value) {
  Map() => {
    for (final key in value.keys.map((k) => '$k').toList()..sort())
      key: _sorted(value[key]),
  },
  List() => [for (final item in value) _sorted(item)],
  _ => value,
};

class LocalSnapshot {
  const LocalSnapshot(this.rows, {this.unsyncable = const {}});

  /// Records in server row form (without user_id), keyed by id.
  final Map<String, SyncRow> rows;

  /// Ids that exist locally but cannot be uploaded (e.g. invalid data).
  /// They are left alone on both sides.
  final Set<String> unsyncable;
}

/// One kind of record kept in step with a server table.
abstract class SyncCollection {
  String get name;
  Future<LocalSnapshot> readLocal();

  /// A server row in the same form [readLocal] produces, or null if this
  /// app version cannot use it.
  SyncRow? normalizeRemote(SyncRow row);

  /// Writes [changes] (null deletes). A record is only replaced while it still
  /// matches [expected] (canonical JSON, null = absent), so edits made during a
  /// sync are kept and uploaded next time.
  Future<void> apply(
    Map<String, SyncRow?> changes,
    Map<String, String?> expected,
  );
}

abstract class CloudRemote {
  /// Record ids the server cannot store yet (e.g. a column added by a newer
  /// migration that has not been run). They stay on the device.
  Future<Set<String>> unsupportedIds(String collection);
  Future<List<SyncRow>> fetch(String collection);
  Future<void> upsert(String collection, String userId, List<SyncRow> rows);
  Future<void> delete(String collection, String userId, List<String> ids);
}

/// What the device and server agreed on at the last successful sync.
abstract class SyncStateStore {
  Future<String?> owner();
  Future<void> setOwner(String? userId);
  Future<Map<String, String>> base(String collection);
  Future<void> writeBase(String collection, Map<String, String> base);
  Future<void> clear();
}

class MergePlan {
  const MergePlan(this.push, this.local, this.base);
  final Map<String, SyncRow?> push;
  final Map<String, SyncRow?> local;
  final Map<String, String> base;
}

/// Three-way merge against the last synced state. A side that did not change
/// a record takes the other side's version. When both changed it, an edit
/// beats a deletion and otherwise this device wins.
MergePlan mergeRecords({
  required Map<String, String> base,
  required Map<String, SyncRow> local,
  required Map<String, SyncRow> remote,
}) {
  final push = <String, SyncRow?>{};
  final apply = <String, SyncRow?>{};
  final nextBase = <String, String>{};
  for (final id in {...base.keys, ...local.keys, ...remote.keys}) {
    final b = base[id];
    final l = local[id];
    final r = remote[id];
    final lc = l == null ? null : canonicalJson(l);
    final rc = r == null ? null : canonicalJson(r);
    final SyncRow? result;
    if (lc == rc) {
      result = l;
    } else if (lc == b) {
      result = r;
    } else if (rc == b) {
      result = l;
    } else {
      result = l ?? r;
    }
    final resultC = result == null ? null : canonicalJson(result);
    if (resultC != rc) push[id] = result;
    if (resultC != lc) apply[id] = result;
    if (resultC != null) nextBase[id] = resultC;
  }
  return MergePlan(push, apply, nextBase);
}

class CloudSyncEngine {
  CloudSyncEngine({
    required this.remote,
    required this.state,
    required this.collections,
  });
  final CloudRemote remote;
  final SyncStateStore state;
  final List<SyncCollection> collections;

  static const _upsertChunk = 500;
  static const _deleteChunk = 100;

  /// [beforeApply]/[afterApply] bracket local writes so the caller can tell
  /// server-originated changes from the user's own.
  Future<void> run(
    String userId, {
    void Function()? beforeApply,
    void Function()? afterApply,
  }) async {
    final owner = await state.owner();
    for (final c in collections) {
      final snapshot = await c.readLocal();
      final remoteRows = <String, SyncRow>{};
      final skip = {
        ...snapshot.unsyncable,
        ...await remote.unsupportedIds(c.name),
      };
      for (final raw in await remote.fetch(c.name)) {
        final id = raw['id'];
        if (id is! String) continue;
        final row = c.normalizeRemote(raw);
        if (row == null) {
          skip.add(id);
        } else {
          remoteRows[id] = row;
        }
      }
      remoteRows.removeWhere((id, _) => skip.contains(id));
      final local = Map.of(snapshot.rows)
        ..removeWhere((id, _) => skip.contains(id));

      final Map<String, String> base;
      if (owner == userId) {
        base = Map.of(await state.base(c.name))
          ..removeWhere((id, _) => skip.contains(id));
      } else if (owner == null) {
        // First sign-in on this device: keep everything, but where both
        // sides have the same record the account's copy wins.
        base = {
          for (final e in local.entries)
            if (remoteRows.containsKey(e.key)) e.key: canonicalJson(e.value),
        };
      } else {
        // Another account's data is on the device: show this account's data.
        base = {for (final e in local.entries) e.key: canonicalJson(e.value)};
      }

      final plan = mergeRecords(base: base, local: local, remote: remoteRows);
      final upserts = [
        for (final e in plan.push.entries)
          if (e.value != null) e.value!,
      ];
      final deletes = [
        for (final e in plan.push.entries)
          if (e.value == null) e.key,
      ];
      for (var i = 0; i < upserts.length; i += _upsertChunk) {
        await remote.upsert(
          c.name,
          userId,
          upserts.sublist(i, (i + _upsertChunk).clamp(0, upserts.length)),
        );
      }
      for (var i = 0; i < deletes.length; i += _deleteChunk) {
        await remote.delete(
          c.name,
          userId,
          deletes.sublist(i, (i + _deleteChunk).clamp(0, deletes.length)),
        );
      }
      if (plan.local.isNotEmpty) {
        beforeApply?.call();
        try {
          await c.apply(plan.local, {
            for (final id in plan.local.keys)
              id: local[id] == null ? null : canonicalJson(local[id]),
          });
        } finally {
          afterApply?.call();
        }
      }
      await state.writeBase(c.name, plan.base);
    }
    if (owner != userId) await state.setOwner(userId);
  }
}

enum SyncStatus { signedOut, syncing, synced, failed }

/// Runs [CloudSyncEngine] while a user is signed in: after sign-in, shortly
/// after local edits, and when the app returns to the foreground.
class CloudSync extends ChangeNotifier {
  CloudSync({
    required this.engine,
    required this.userId,
    this.debounce = const Duration(seconds: 2),
    this.describeError = _defaultError,
  }) {
    userId.addListener(_userChanged);
    LocalChanges.instance.addListener(_localChanged);
    _userChanged();
  }

  /// Set by the screen that owns the stores, for settings UI.
  static CloudSync? current;

  final CloudSyncEngine engine;
  final ValueListenable<String?> userId;
  final Duration debounce;
  final String Function(Object error) describeError;

  SyncStatus status = SyncStatus.signedOut;
  DateTime? lastSynced;
  String? error;

  Timer? _timer;
  Future<void>? _running;
  bool _again = false;
  int _applying = 0;
  String? _lastUser;
  bool _disposed = false;

  static String _defaultError(Object error) => '동기화하지 못했어요. 잠시 후 다시 시도해요.';

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _userChanged() {
    final id = userId.value;
    if (id == _lastUser) return;
    _lastUser = id;
    if (id == null) {
      _timer?.cancel();
      status = SyncStatus.signedOut;
      error = null;
      _changed();
    } else {
      unawaited(syncNow());
    }
  }

  void _localChanged() {
    if (_applying > 0 || userId.value == null) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(syncNow()));
  }

  /// Starts a sync, or queues one more pass if one is already running.
  Future<void> syncNow() {
    if (userId.value == null || _disposed) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      final id = userId.value;
      if (id == null || _disposed) return;
      status = SyncStatus.syncing;
      _changed();
      try {
        await engine.run(
          id,
          beforeApply: () => _applying++,
          afterApply: () => _applying--,
        );
        if (userId.value != id) continue;
        status = SyncStatus.synced;
        lastSynced = DateTime.now();
        error = null;
      } catch (e) {
        if (userId.value != id) continue;
        debugPrint('Cloud sync failed: $e');
        status = SyncStatus.failed;
        error = describeError(e);
      }
      _changed();
    } while (_again && !_disposed);
  }

  /// Best effort upload before signing out; never blocks sign-out for long.
  Future<void> flush({Duration timeout = const Duration(seconds: 6)}) async {
    _timer?.cancel();
    try {
      await syncNow().timeout(timeout);
    } catch (_) {}
  }

  /// After the account is deleted the device no longer belongs to anyone.
  Future<void> forgetAccount() async {
    _timer?.cancel();
    try {
      await _running;
    } catch (_) {}
    await engine.state.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    userId.removeListener(_userChanged);
    LocalChanges.instance.removeListener(_localChanged);
    if (identical(current, this)) current = null;
    super.dispose();
  }
}
