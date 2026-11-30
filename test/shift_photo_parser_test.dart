import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/features/shift_photo/shift_photo_parser.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/stores/schedule_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  RosterWord word(
    String text,
    double x,
    double y, {
    double confidence = 0.98,
  }) => RosterWord(text, x, y, 0.03, 0.025, confidence);
  final name = word('김민지', 0.02, 0.2);
  final words = [
    word('1', 0.2, 0.1),
    word('2', 0.4, 0.1),
    word('3', 0.6, 0.1),
    name,
    word('D', 0.2, 0.2),
    word('N', 0.4, 0.2),
    word('OFF', 0.6, 0.2),
    word('이서연', 0.02, 0.3),
    word('E', 0.2, 0.3),
    word('D', 0.4, 0.3),
    word('N', 0.6, 0.3),
  ];
  test('missing date columns are only crop proposals until OCR verifies them; February rejects overflow days', () {
    final sparse = [
      word('1', 0.2, 0.1),
      word('5', 0.6, 0.1),
      word('6', 0.7, 0.1),
      word('7', 0.8, 0.1),
    ];
    final suggested = ShiftPhotoParser.proposedColumns(sparse);
    expect(suggested.map((w) => w.text), ['1', '2', '3', '4', '5', '6', '7']);
    expect(suggested.every((w) => w.confidence == 0), isTrue);
    expect(
      ShiftPhotoParser.parse(
        [...sparse, name],
        name,
        DateTime(2026, 11),
      ).map((c) => c.day),
      [1, 5, 6, 7],
    );
    expect(
      () => ShiftPhotoParser.schedule(
        DateTime(2026, 2),
        30,
        ShiftType.initialTypes.first,
      ),
      throwsArgumentError,
    );
  });
  test('the saved name finds its row despite OCR slips, masks and spacing', () {
    final roster = [
      word('이름', 0.02, 0.1),
      word('김민지', 0.02, 0.2),
      word('김민수', 0.02, 0.3),
      word('이', 0.02, 0.4),
      word('서연', 0.06, 0.4),
      word('박*희', 0.02, 0.5),
      word('2024017', 0.02, 0.6),
      word('D', 0.2, 0.2),
    ];
    RosterWord? find(String q) => ShiftPhotoParser.findPerson(roster, q);
    expect(find('김민지')!.cy, closeTo(0.2125, 1e-9));
    // One wrong letter still picks the closest, not the other 김민.
    expect(find('김민시')!.text, '김민지');
    expect(find('김민수')!.text, '김민수');
    expect(find('이서연')!.cy, closeTo(0.4125, 1e-9)); // split in two
    expect(find('박영희')!.text, '박*희'); // masked letter
    expect(find('2024017')!.text, '2024017'); // employee number
    expect(find('최하늘'), isNull);
    expect(find('김'), isNull);
  });

  test('only selected employee row maps to observed calendar columns', () {
    final result = ShiftPhotoParser.parse(words, name, DateTime(2026, 11));
    expect(result.map((c) => c.day), [1, 2, 3]);
    expect(result.map((c) => c.code), ['D', 'N', 'OFF']);
    expect(result.every((c) => !c.uncertain), isTrue);
  });
  test('low confidence, multiple marks and empty cells are flagged instead of guessing OFF', () {
    final changed = [
      ...words.where((w) => !['D', 'N', 'OFF'].contains(w.text) || w.cy > 0.3),
      word('N', 0.4, 0.2, confidence: 0.2),
      word('D', 0.6, 0.2),
      word('E', 0.61, 0.2),
    ];
    final result = ShiftPhotoParser.parse(changed, name, DateTime(2026, 11));
    expect(result.every((c) => c.uncertain), isTrue);
    expect(result.map((c) => c.code), ['?', 'N', '?']);
    expect(ShiftPhotoParser.parse([name], name, DateTime(2026, 11)), isEmpty);
  });
  test(
    'unseen days are not invented and overnight shifts retain correct end date',
    () {
      final result = ShiftPhotoParser.parse(
        [word('28', 0.2, 0.1), word('30', 0.6, 0.1), name, word('N', 0.2, 0.2)],
        name,
        DateTime(2026, 11),
      );
      expect(result.map((c) => c.day), [28, 30]);
      final shift = ShiftPhotoParser.schedule(
        DateTime(2026, 12),
        31,
        ShiftType.initialTypes.firstWhere((t) => t.id == 'night'),
      );
      expect(shift.effectiveEndTime, DateTime(2027, 1, 1, 9));
    },
  );
  test('import replaces only shifts starting on reviewed dates and preserves ordinary and incoming overnight events', () {
    final previous = Schedule(
      id: 'previous',
      title: '야간',
      isShift: true,
      startTime: DateTime(2026, 11, 6, 22),
      endTime: DateTime(2026, 11, 7, 7),
    );
    final ordinary = Schedule(
      id: 'meeting',
      title: '약속',
      startTime: DateTime(2026, 11, 7, 17),
      endTime: DateTime(2026, 11, 7, 18),
    );
    final old = Schedule(
      id: 'custom-shift',
      title: '근무',
      isShift: true,
      startTime: DateTime(2026, 11, 7, 9),
      endTime: DateTime(2026, 11, 7, 16),
    );
    final store = ScheduleStore(initialSchedules: [previous, ordinary, old]);
    store.replaceShiftsForDays([
      ShiftPhotoParser.schedule(
        DateTime(2026, 11),
        7,
        ShiftType.initialTypes.first,
      ),
    ]);
    expect(store.schedules.map((s) => s.id), [
      'previous',
      'meeting',
      'shift_2026_11_7',
    ]);
    store.dispose();
  });
}
