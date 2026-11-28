import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/features/life_plan/life_plan.dart';
import 'package:today_schedule/features/life_plan/life_plan_store.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/stores/ledger_options_store.dart';
import 'package:today_schedule/stores/ledger_store.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/shift_type_store.dart';
import 'package:today_schedule/sync/app_collections.dart';
import 'package:today_schedule/sync/cloud_sync.dart';
import 'package:today_schedule/sync/sync_state_database.dart';

import 'helpers/ledger_repository_fake.dart';

/// Behaves like PostgREST: rows per user, timestamps come back as +00:00.
class FakeRemote implements CloudRemote {
  final Map<String, Map<String, Map<String, SyncRow>>> tables = {};
  Object? failWith;
  int fetches = 0;
  final List<String> calls = [];

  Map<String, SyncRow> table(String name, [String user = 'u1']) =>
      (tables[user] ??= {})[name] ??= {};

  static Object? _pg(Object? v) {
    if (v is String && RegExp(r'^\d{4}-\d\d-\d\dT.*Z$').hasMatch(v)) {
      final t = DateTime.parse(v).toUtc();
      String two(int n) => n.toString().padLeft(2, '0');
      return '${t.year}-${two(t.month)}-${two(t.day)}T${two(t.hour)}:'
          '${two(t.minute)}:${two(t.second)}+00:00';
    }
    return v;
  }

  String user = 'u1';
  Set<String> unsupported = {};

  @override
  Future<Set<String>> unsupportedIds(String collection) async =>
      collection == 'preferences' ? unsupported : const {};

  @override
  Future<List<SyncRow>> fetch(String collection) async {
    fetches++;
    if (failWith != null) throw failWith!;
    return [
      for (final row in table(collection, user).values)
        {for (final e in row.entries) e.key: _pg(e.value)},
    ];
  }

  @override
  Future<void> upsert(String c, String userId, List<SyncRow> rows) async {
    if (failWith != null) throw failWith!;
    calls.add('upsert $c ${rows.map((r) => r['id']).join(',')}');
    for (final row in rows) {
      table(c, userId)[row['id'] as String] = Map.of(row);
    }
  }

  @override
  Future<void> delete(String c, String userId, List<String> ids) async {
    if (failWith != null) throw failWith!;
    calls.add('delete $c ${ids.join(',')}');
    for (final id in ids) {
      table(c, userId).remove(id);
    }
  }
}

final day = DateTime(2030, 3, 4);
Schedule sched(String id, {String title = '회의', int hour = 9}) => Schedule(
  id: id,
  title: title,
  startTime: day.add(Duration(hours: hour)),
  endTime: day.add(Duration(hours: hour + 1)),
);
LedgerEntry spend(String id, {int amount = 5000}) => LedgerEntry(
  id: id,
  kind: LedgerKind.expense,
  amount: amount,
  title: '점심',
  date: day.add(const Duration(hours: 12)),
  category: '식비',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('mergeRecords', () {
    SyncRow r(String v) => {'id': 'a', 'v': v};
    final base = {'a': canonicalJson(r('base'))};

    test('takes the side that changed', () {
      final p1 = mergeRecords(
        base: base,
        local: {'a': r('mine')},
        remote: {'a': r('base')},
      );
      expect(p1.push, {'a': r('mine')});
      expect(p1.local, isEmpty);
      final p2 = mergeRecords(
        base: base,
        local: {'a': r('base')},
        remote: {'a': r('theirs')},
      );
      expect(p2.push, isEmpty);
      expect(p2.local, {'a': r('theirs')});
    });

    test('deletions travel both ways', () {
      final p1 = mergeRecords(base: base, local: {}, remote: {'a': r('base')});
      expect(p1.push, {'a': null});
      expect(p1.base, isEmpty);
      final p2 = mergeRecords(base: base, local: {'a': r('base')}, remote: {});
      expect(p2.local, {'a': null});
    });

    test('conflicts: an edit beats a delete, otherwise this device wins', () {
      final p1 = mergeRecords(
        base: base,
        local: {},
        remote: {'a': r('theirs')},
      );
      expect(p1.local, {'a': r('theirs')});
      expect(p1.push, isEmpty);
      final p2 = mergeRecords(base: base, local: {'a': r('mine')}, remote: {});
      expect(p2.push, {'a': r('mine')});
      final p3 = mergeRecords(
        base: base,
        local: {'a': r('mine')},
        remote: {'a': r('theirs')},
      );
      expect(p3.push, {'a': r('mine')});
      expect(p3.base['a'], canonicalJson(r('mine')));
    });

    test('key order does not count as a change', () {
      final p = mergeRecords(
        base: const {},
        local: {
          'a': {'x': 1, 'y': 2},
        },
        remote: {
          'a': {'y': 2, 'x': 1},
        },
      );
      expect(p.push, isEmpty);
      expect(p.local, isEmpty);
    });
  });

  test('rows survive the round trip through the server unchanged', () {
    final allDay = Schedule(
      id: 'd',
      title: '휴가',
      startTime: day,
      endTime: day.add(const Duration(days: 1)),
      customColorValue: 0xFF34A853,
    );
    final back = FakeRemote._pg(scheduleRow(allDay)['start_time']);
    expect(back, endsWith('+00:00'));
    final row = {
      ...scheduleRow(allDay),
      'start_time': back,
      'end_time': FakeRemote._pg(scheduleRow(allDay)['end_time']),
    };
    final s = scheduleFromRow(row)!;
    expect(s.startTime, day);
    expect(s.startTime.isUtc, isFalse);
    expect(s.isAllDay, isTrue);
    expect(canonicalJson(scheduleRow(s)), canonicalJson(scheduleRow(allDay)));
    final e = ledgerFromRow({
      ...ledgerRow(spend('l')),
      'date': FakeRemote._pg(ledgerRow(spend('l'))['date']),
    })!;
    expect(e.date, spend('l').date);
    expect(ledgerFromRow({...ledgerRow(spend('x')), 'amount': 0}), isNull);
  });

  group('engine', () {
    late FakeRemote remote;
    late MemorySyncState state;
    late ScheduleStore schedules;
    late FakeLedgerRepository ledgerRepo;
    late LedgerStore ledger;
    late CloudSyncEngine engine;

    setUp(() async {
      remote = FakeRemote();
      state = MemorySyncState();
      schedules = ScheduleStore();
      ledgerRepo = FakeLedgerRepository();
      ledger = LedgerStore(ledgerRepo);
      await ledger.refresh();
      engine = CloudSyncEngine(
        remote: remote,
        state: state,
        collections: [ScheduleCollection(schedules), LedgerCollection(ledger)],
      );
    });

    Set<String> ids() => schedules.schedules.map((s) => s.id).toSet();

    test(
      'first sign-in uploads local data and downloads the account',
      () async {
        schedules.saveSchedule(sched('local'));
        schedules.saveSchedule(sched('both', title: '기기'));
        await ledger.save(spend('l1'));
        remote.table('schedules')['both'] = scheduleRow(
          sched('both', title: '계정'),
        );
        remote.table('schedules')['remote'] = scheduleRow(sched('remote'));

        await engine.run('u1');

        expect(ids(), {'local', 'both', 'remote'});
        expect(
          schedules.schedules.singleWhere((s) => s.id == 'both').title,
          '계정',
          reason: 'the account copy wins when both have the record',
        );
        expect(
          remote.table('schedules').keys,
          containsAll(['local', 'both', 'remote']),
        );
        expect(remote.table('ledger_entries').keys, ['l1']);
        expect(state.ownerId, 'u1');

        // Nothing changed: a second pass sends nothing.
        remote.calls.clear();
        await engine.run('u1');
        expect(remote.calls, isEmpty);
      },
    );

    test('later edits and deletes flow in both directions', () async {
      schedules.saveSchedule(sched('a'));
      schedules.saveSchedule(sched('b'));
      await ledger.save(spend('l1'));
      await engine.run('u1');

      // This device deletes a and edits the ledger; another device edits b
      // and adds c.
      schedules.deleteSchedule('a');
      await ledger.save(spend('l1', amount: 9000));
      remote.table('schedules')['b'] = scheduleRow(sched('b', title: '수정됨'));
      remote.table('schedules')['c'] = scheduleRow(sched('c'));
      await engine.run('u1');

      expect(ids(), {'b', 'c'});
      expect(schedules.schedules.singleWhere((s) => s.id == 'b').title, '수정됨');
      expect(remote.table('schedules').keys.toSet(), {'b', 'c'});
      expect(remote.table('ledger_entries')['l1']!['amount'], 9000);

      // Deleted on the other device.
      remote.table('ledger_entries').remove('l1');
      remote.table('schedules').remove('c');
      await engine.run('u1');
      expect(ids(), {'b'});
      expect(ledger.entries, isEmpty);
      expect(ledgerRepo.rows, isEmpty);
    });

    test('another account on the same device sees only its own data', () async {
      schedules.saveSchedule(sched('mine'));
      await engine.run('u1');

      remote.user = 'u2';
      remote.table('schedules', 'u2')['theirs'] = scheduleRow(sched('theirs'));
      await engine.run('u2');

      expect(ids(), {'theirs'});
      expect(remote.table('schedules', 'u1').keys, [
        'mine',
      ], reason: 'u1 data stays on the server');
      expect(remote.table('schedules', 'u2').keys, ['theirs']);
      expect(state.ownerId, 'u2');
    });

    test('a server row this version cannot read is left alone', () async {
      schedules.saveSchedule(sched('a'));
      await engine.run('u1');
      remote.table('schedules')['a'] = {
        ...scheduleRow(sched('a')),
        'start_time': 'garbage',
      };
      await engine.run('u1');
      expect(ids(), {'a'});
      expect(remote.table('schedules')['a']!['start_time'], 'garbage');
    });

    test('an edit made while the sync is running is kept', () async {
      schedules.saveSchedule(sched('a'));
      await engine.run('u1');
      remote.table('schedules')['a'] = scheduleRow(sched('a', title: '서버'));
      final collection = _EditingDuringApply(ScheduleCollection(schedules), () {
        schedules.saveSchedule(sched('a', title: '방금 수정'));
      });
      await CloudSyncEngine(
        remote: remote,
        state: state,
        collections: [collection],
      ).run('u1');
      expect(schedules.schedules.single.title, '방금 수정');
      await engine.run('u1');
      expect(remote.table('schedules')['a']!['title'], '방금 수정');
    });

    test(
      'a failed upload leaves the last synced state, so it retries',
      () async {
        schedules.saveSchedule(sched('a'));
        await engine.run('u1');
        schedules.saveSchedule(sched('b'));
        remote.failWith = Exception('offline');
        await expectLater(engine.run('u1'), throwsException);
        remote.failWith = null;
        await engine.run('u1');
        expect(remote.table('schedules').keys.toSet(), {'a', 'b'});
      },
    );
  });

  test('settings follow the account', () async {
    final remote = FakeRemote();
    final life = LifePlanStore(storageKey: 'test.life');
    final types = ShiftTypeStore(key: 'test.types');
    final options = LedgerOptionsStore(key: 'test.options');
    final engine = CloudSyncEngine(
      remote: remote,
      state: MemorySyncState(),
      collections: [
        PreferencesCollection(
          lifePlan: life,
          shiftTypes: types,
          ledgerOptions: options,
        ),
      ],
    );
    final custom = const ShiftType(id: 'x', name: '오후', colorIndex: 2);
    remote.table('preferences')
      ..['shift_types'] = {
        'id': 'shift_types',
        'value': [custom.toJson()],
      }
      ..['ledger_options'] = {
        'id': 'ledger_options',
        'value': {
          'expense': ['반려동물'],
          'income': [],
          'payments': ['페이'],
        },
      };
    var notified = 0;
    types.addListener(() => notified++);

    await engine.run('u1');

    expect(types.types.single.name, '오후');
    expect(notified, 1);
    expect(options.categories(LedgerKind.expense), contains('반려동물'));
    expect(options.paymentMethods, contains('페이'));
    expect(
      remote.table('preferences')['life_plan']!['value'],
      const LifePlanSettings().toJson(),
    );

    await life.save(const LifePlanSettings(enabled: true, sleepMinutes: 480));
    await engine.run('u1');
    expect(
      remote.table('preferences')['life_plan']!['value'],
      containsPair('sleepMinutes', 480),
    );
  });

  group('CloudSync', () {
    test('syncs on sign-in and shortly after local edits', () async {
      final remote = FakeRemote();
      final store = ScheduleStore();
      final user = ValueNotifier<String?>(null);
      final cloud = CloudSync(
        engine: CloudSyncEngine(
          remote: remote,
          state: MemorySyncState(),
          collections: [ScheduleCollection(store)],
        ),
        userId: user,
        debounce: const Duration(milliseconds: 20),
      );
      addTearDown(cloud.dispose);
      expect(cloud.status, SyncStatus.signedOut);

      store.saveSchedule(sched('before-login'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(remote.fetches, 0, reason: 'nothing is sent while signed out');

      user.value = 'u1';
      await cloud.syncNow();
      expect(cloud.status, SyncStatus.synced);
      expect(remote.table('schedules').keys, ['before-login']);

      // Data arriving from the server must not schedule another sync.
      remote.table('schedules')['other'] = scheduleRow(sched('other'));
      final before = remote.fetches;
      await cloud.syncNow();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(remote.fetches, before + 1);
      expect(store.schedules.map((s) => s.id), contains('other'));

      store.saveSchedule(sched('edit'));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await cloud.syncNow();
      expect(remote.table('schedules').keys, contains('edit'));
    });

    test('reports failures and recovers', () async {
      final remote = FakeRemote()..failWith = Exception('offline');
      final user = ValueNotifier<String?>('u1');
      final cloud = CloudSync(
        engine: CloudSyncEngine(
          remote: remote,
          state: MemorySyncState(),
          collections: [ScheduleCollection(ScheduleStore())],
        ),
        userId: user,
        describeError: (_) => '오프라인',
      );
      addTearDown(cloud.dispose);
      await cloud.syncNow();
      expect(cloud.status, SyncStatus.failed);
      expect(cloud.error, '오프라인');
      remote.failWith = null;
      await cloud.syncNow();
      expect(cloud.status, SyncStatus.synced);
      expect(cloud.error, isNull);
      user.value = null;
      expect(cloud.status, SyncStatus.signedOut);
    });
  });
}

class _EditingDuringApply implements SyncCollection {
  _EditingDuringApply(this.inner, this.edit);
  final SyncCollection inner;
  final void Function() edit;
  @override
  String get name => inner.name;
  @override
  Future<LocalSnapshot> readLocal() => inner.readLocal();
  @override
  SyncRow? normalizeRemote(SyncRow row) => inner.normalizeRemote(row);
  @override
  Future<void> apply(
    Map<String, SyncRow?> changes,
    Map<String, String?> expected,
  ) {
    edit();
    return inner.apply(changes, expected);
  }
}
