import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/repositories/schedule_repository.dart';
import 'package:today_schedule/stores/schedule_store.dart';

class MemorySchedules implements ScheduleRepository {
  List<Schedule> items = [];
  bool fail = false;
  final writes = <List<String>>[];
  @override
  Future<List<Schedule>> readAll() async {
    if (fail) throw StateError('read failed');
    return [...items];
  }

  @override
  Future<void> replaceAll(List<Schedule> values) async {
    await Future<void>.delayed(Duration.zero);
    if (fail) throw StateError('disk full');
    items = [...values];
    writes.add(values.map((s) => s.id).toList());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shift = Schedule(
    id: 'night',
    title: '야간 근무',
    displayText: '근무',
    startTime: DateTime(2026, 11, 7, 22),
    endTime: DateTime(2026, 11, 7, 7),
    customColorValue: 0xFF247C83,
    isShift: true,
    shiftTypeId: 'night-shift',
  );
  test(
    'queued edits persist in order and deletion survives restoring a new store',
    () async {
      final repository = MemorySchedules();
      final store = ScheduleStore(repository: repository);
      addTearDown(store.dispose);
      store.saveSchedule(shift);
      store.saveSchedule(
        Schedule(
          id: 'second',
          title: '진료',
          startTime: DateTime(2026, 11, 7, 9),
          endTime: DateTime(2026, 11, 7, 10),
        ),
      );
      store.deleteSchedule('second');
      await store.saved;
      expect(repository.writes, [
        ['night'],
        ['night', 'second'],
        ['night'],
      ]);
      final reopened = ScheduleStore(repository: repository);
      addTearDown(reopened.dispose);
      await reopened.load();
      final restored = reopened.schedules.single;
      expect(restored.displayText, '근무');
      expect(restored.effectiveEndTime, DateTime(2026, 11, 8, 7));
      expect(restored.customColorValue, 0xFF247C83);
      expect(restored.shiftTypeId, 'night-shift');
      expect(restored.isShift, isTrue);
    },
  );
  test('failed loading never overwrites data; saving reports failure and recovers on retry', () async {
    final repository = MemorySchedules()
      ..items = [shift]
      ..fail = true;
    final store = ScheduleStore(repository: repository);
    addTearDown(store.dispose);
    await expectLater(store.load(), throwsStateError);
    expect(repository.items.single, shift);
    expect(repository.writes, isEmpty);
    repository.fail = false;
    await store.load();
    repository.fail = true;
    store.deleteSchedule('night');
    await store.saved;
    expect(store.persistenceError, isNotNull);
    expect(repository.items.single, shift);
    repository.fail = false;
    store.saveSchedule(shift);
    await store.saved;
    expect(store.persistenceError, isNull);
    expect(repository.items.single.id, 'night');
  });
}
