import '../features/life_plan/life_plan.dart';
import '../features/life_plan/life_plan_store.dart';
import '../models/ledger_entry.dart';
import '../models/schedule.dart';
import '../models/shift_type.dart';
import '../stores/ledger_options_store.dart';
import '../stores/ledger_store.dart';
import '../stores/schedule_store.dart';
import '../stores/shift_type_store.dart';
import 'cloud_sync.dart';
import 'supabase_remote.dart';
import '../features/work/work_models.dart';
import '../features/work/work_store.dart';

String _utc(DateTime t) => t.toUtc().toIso8601String();
DateTime _time(Object? v) => DateTime.parse(v as String).toLocal();
int? _int(Object? v) => (v as num?)?.toInt();

SyncRow scheduleRow(Schedule s) {
  final n = s.normalized;
  return {
    'id': n.id,
    'title': n.title,
    'display_text': n.displayText,
    'start_time': _utc(n.startTime),
    'end_time': _utc(n.endTime),
    'color_index': n.colorIndex,
    'custom_color_value': n.customColorValue,
    'is_shift': n.isShift,
    'shift_type_id': n.shiftTypeId,
  };
}

Schedule? scheduleFromRow(SyncRow r) {
  try {
    final s = Schedule(
      id: r['id'] as String,
      title: r['title'] as String,
      displayText: r['display_text'] as String?,
      startTime: _time(r['start_time']),
      endTime: _time(r['end_time']),
      colorIndex: _int(r['color_index']) ?? 0,
      customColorValue: _int(r['custom_color_value']),
      isShift: r['is_shift'] == true,
      shiftTypeId: r['shift_type_id'] as String?,
    );
    return _uploadable(s) ? s : null;
  } catch (_) {
    return null;
  }
}

/// Mirrors the server's check constraints.
bool _uploadable(Schedule s) {
  final n = s.normalized;
  return n.id.isNotEmpty &&
      n.title.trim().isNotEmpty &&
      n.endTime.isAfter(n.startTime);
}

class ScheduleCollection implements SyncCollection {
  ScheduleCollection(this.store);
  final ScheduleStore store;
  @override
  String get name => 'schedules';

  @override
  Future<LocalSnapshot> readLocal() async {
    await store.saved;
    final rows = <String, SyncRow>{};
    final skipped = <String>{};
    for (final s in store.schedules) {
      if (_uploadable(s)) {
        rows[s.id] = scheduleRow(s);
      } else {
        skipped.add(s.id);
      }
    }
    return LocalSnapshot(rows, unsyncable: skipped);
  }

  @override
  SyncRow? normalizeRemote(SyncRow row) {
    final s = scheduleFromRow(row);
    return s == null ? null : scheduleRow(s);
  }

  @override
  Future<void> apply(
    Map<String, SyncRow?> changes,
    Map<String, String?> expected,
  ) async {
    store.applyRemote(
      {
        for (final e in changes.entries)
          e.key: e.value == null ? null : scheduleFromRow(e.value!),
      },
      (id, current) =>
          (current == null ? null : canonicalJson(scheduleRow(current))) ==
          expected[id],
    );
    await store.saved;
  }
}

SyncRow ledgerRow(LedgerEntry e) => {
  'id': e.id,
  'kind': e.kind.name,
  'amount': e.amount,
  'title': e.title.trim(),
  'date': _utc(e.date),
  'category': e.category.trim(),
  'payment_method': e.paymentMethod.trim(),
  'note': e.note.trim(),
  'source': e.source,
  'schedule_id': e.scheduleId,
  'schedule_title': e.scheduleTitle,
};

LedgerEntry? ledgerFromRow(SyncRow r) {
  try {
    final e = LedgerEntry(
      id: r['id'] as String,
      kind: LedgerKind.values.byName(r['kind'] as String),
      amount: _int(r['amount'])!,
      title: r['title'] as String,
      date: _time(r['date']),
      category: r['category'] as String,
      paymentMethod: r['payment_method'] as String,
      note: (r['note'] as String?) ?? '',
      source: (r['source'] as String?) ?? 'manual',
      scheduleId: r['schedule_id'] as String?,
      scheduleTitle: r['schedule_title'] as String?,
    );
    e.validate();
    return e;
  } catch (_) {
    return null;
  }
}

class LedgerCollection implements SyncCollection {
  LedgerCollection(this.store);
  final LedgerStore store;
  @override
  String get name => 'ledger_entries';

  @override
  Future<LocalSnapshot> readLocal() async => LocalSnapshot({
    for (final e in await store.repository.readAll()) e.id: ledgerRow(e),
  });

  @override
  SyncRow? normalizeRemote(SyncRow row) {
    final e = ledgerFromRow(row);
    return e == null ? null : ledgerRow(e);
  }

  @override
  Future<void> apply(
    Map<String, SyncRow?> changes,
    Map<String, String?> expected,
  ) async {
    final current = {for (final e in await store.repository.readAll()) e.id: e};
    final save = <LedgerEntry>[];
    final delete = <String>[];
    for (final MapEntry(:key, :value) in changes.entries) {
      final now = current[key];
      final nowC = now == null ? null : canonicalJson(ledgerRow(now));
      if (nowC != expected[key]) continue;
      if (value == null) {
        delete.add(key);
      } else if (ledgerFromRow(value) case final entry?) {
        save.add(entry);
      }
    }
    await store.applyRemote(save: save, delete: delete);
  }
}

/// Settings that follow the account: life plan, shift presets and custom
/// ledger options. Stored as one server row with a column per id.
class PreferencesCollection implements SyncCollection {
  PreferencesCollection({
    LifePlanStore? lifePlan,
    ShiftTypeStore? shiftTypes,
    LedgerOptionsStore? ledgerOptions,
    WorkStore? work,
  }) : lifePlan = lifePlan ?? LifePlanStore.instance,
       shiftTypes = shiftTypes ?? ShiftTypeStore.instance,
       ledgerOptions = ledgerOptions ?? LedgerOptionsStore.instance,
       work = work ?? WorkStore.instance;
  final LifePlanStore lifePlan;
  final ShiftTypeStore shiftTypes;
  final LedgerOptionsStore ledgerOptions;
  final WorkStore work;

  @override
  String get name => SupabaseCloudRemote.preferences;

  Map<String, Object?> _values() => {
    'life_plan': lifePlan.settings.toJson(),
    'shift_types': [for (final t in shiftTypes.types) t.toJson()],
    'ledger_options': ledgerOptions.toJson(),
    'pay_settings': work.pay.toJson(),
    'leave_settings': work.leave.toJson(),
    'shift_swaps': work.swapsJson,
  };

  @override
  Future<LocalSnapshot> readLocal() async {
    await ledgerOptions.load();
    return LocalSnapshot({
      for (final e in _values().entries) e.key: {'id': e.key, 'value': e.value},
    });
  }

  @override
  SyncRow? normalizeRemote(SyncRow row) {
    try {
      final value = row['value'];
      final Object normalized = switch (row['id']) {
        'life_plan' => LifePlanSettings.fromJson(
          Map<String, dynamic>.from(value as Map),
        ).toJson(),
        'shift_types' => [
          for (final item in value as List)
            ShiftType.fromJson(Map<String, dynamic>.from(item as Map)).toJson(),
        ],
        'ledger_options' => LedgerOptionsStore.normalize(value as Map),
        'pay_settings' => PaySettings.fromJson(value as Map).toJson(),
        'leave_settings' => LeaveSettings.fromJson(value as Map).toJson(),
        'shift_swaps' => [
          for (final s in WorkStore.swapsFromJson(value as List)) s.toJson(),
        ],
        _ => throw const FormatException(),
      };
      return {'id': row['id'], 'value': normalized};
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> apply(
    Map<String, SyncRow?> changes,
    Map<String, String?> expected,
  ) async {
    final current = _values();
    for (final MapEntry(:key, :value) in changes.entries) {
      // Settings always exist on the device; a missing server value is ignored.
      if (value == null) continue;
      final nowC = canonicalJson({'id': key, 'value': current[key]});
      if (nowC != expected[key]) continue;
      final v = value['value'];
      switch (key) {
        case 'life_plan':
          await lifePlan.save(
            LifePlanSettings.fromJson(Map<String, dynamic>.from(v as Map)),
          );
        case 'shift_types':
          await shiftTypes.save([
            for (final item in v as List)
              ShiftType.fromJson(Map<String, dynamic>.from(item as Map)),
          ]);
        case 'ledger_options':
          await ledgerOptions.replace(v as Map);
        case 'pay_settings':
          await work.savePay(PaySettings.fromJson(v as Map), fromCloud: true);
        case 'leave_settings':
          await work.saveLeave(
            LeaveSettings.fromJson(v as Map),
            fromCloud: true,
          );
        case 'shift_swaps':
          await work.saveSwaps(
            WorkStore.swapsFromJson(v as List),
            fromCloud: true,
          );
      }
    }
  }
}
