import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/features/life_plan/life_plan.dart';
import 'package:today_schedule/features/life_plan/life_plan_store.dart';
import 'package:today_schedule/models/schedule.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const settings = LifePlanSettings(enabled: true);
  final night = Schedule(
    id: 'night',
    title: '야간',
    isShift: true,
    shiftTypeId: 'night',
    startTime: DateTime(2026, 12, 31, 22),
    endTime: DateTime(2027, 1, 1, 7),
  );
  test('night recovery crosses year boundary and free windows exclude commuting and sleep', () {
    final result = LifePlanner.forDay(DateTime(2027, 1, 1), [night], settings);
    expect(result.blocks.map((s) => s.title), ['퇴근 이동', '근무 후 수면']);
    expect(result.blocks.last.startTime, DateTime(2027, 1, 1, 7, 30));
    expect(result.blocks.last.endTime, DateTime(2027, 1, 1, 14, 30));
    expect(result.free.single.start, DateTime(2027, 1, 1, 14, 30));
    expect(result.free.single.end, DateTime(2027, 1, 1, 23));
    expect(result.conflicts, 0);
    expect(night.endTime, DateTime(2027, 1, 1, 7));
  });
  test('overlapping appointments merge as occupied time and report recovery conflicts', () {
    final appointment = Schedule(
      id: 'appointment',
      title: '진료',
      startTime: DateTime(2027, 1, 1, 9),
      endTime: DateTime(2027, 1, 1, 10),
    );
    final later = Schedule(
      id: 'later',
      title: '약속',
      startTime: DateTime(2027, 1, 1, 15),
      endTime: DateTime(2027, 1, 1, 17),
    );
    final result = LifePlanner.forDay(DateTime(2027, 1, 1), [
      night,
      appointment,
      later,
    ], settings);
    expect(result.conflicts, 1);
    // The 30 minute gap isn't suggested as a one-hour slot.
    expect(result.free.single.start, DateTime(2027, 1, 1, 17));
  });
  test('OFF and disabled planning never reserve recovery; shifted work recalculates without duplicates', () {
    final off = Schedule(
      id: 'off',
      title: 'OFF',
      isShift: true,
      shiftTypeId: 'off',
      startTime: DateTime(2027, 1, 1),
      endTime: DateTime(2027, 1, 1, 23, 59),
    );
    final freeDay = LifePlanner.forDay(DateTime(2027, 1, 1), [off], settings);
    expect(freeDay.blocks, isEmpty);
    expect(freeDay.free.single.minutes, 900);
    expect(
      LifePlanner.forDay(DateTime(2027, 1, 1), [
        night,
      ], const LifePlanSettings()).blocks,
      isEmpty,
    );
    final changed = Schedule(
      id: 'night',
      title: '야간',
      isShift: true,
      startTime: DateTime(2026, 12, 31, 22),
      endTime: DateTime(2027, 1, 1, 8),
    );
    final result = LifePlanner.forDay(DateTime(2027, 1, 1), [
      changed,
    ], settings);
    expect(result.blocks.last.endTime, DateTime(2027, 1, 1, 15, 30));
    expect(
      result.blocks.map((s) => s.id).toSet(),
      hasLength(result.blocks.length),
    );
  });
  test(
    'preferences persist and malformed clock limits stay representable',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = LifePlanStore();
      await store.save(settings);
      final reopened = LifePlanStore();
      await reopened.load();
      expect(reopened.settings.enabled, isTrue);
      expect(reopened.settings.sleepMinutes, 420);
      expect(
        LifePlanSettings.fromJson({'availableFrom': 1380, 'availableUntil': 0})
            .availableUntil,
        1439,
      );
      store.dispose();
      reopened.dispose();
    },
  );
}
