import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/services/calendar_export.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/calendar_export_sheet.dart';

class FakeGateway implements CalendarGateway {
  final Map<String, Event> events = {};
  final List<Calendar> list = [
    Calendar(id: 'work', name: '회사', isReadOnly: false),
    Calendar(id: 'holidays', name: '공휴일', isReadOnly: true),
  ];
  var _next = 0;
  bool granted = true;
  @override
  Future<bool> permission({bool ask = true}) async => granted;
  @override
  Future<List<Calendar>> calendars() async => list;
  @override
  Future<String?> createCalendar(String name) async {
    list.add(Calendar(id: 'new-$name', name: name, isReadOnly: false));
    return 'new-$name';
  }

  @override
  Future<String?> upsert(Event e) async {
    final id = e.eventId ?? 'ev${_next++}';
    events[id] = e..eventId = id;
    return id;
  }

  @override
  Future<bool> delete(String calendarId, String eventId) async =>
      events.remove(eventId) != null;
  @override
  Future<Location> location() async => getLocation('Asia/Seoul');
}

void main() {
  setUpAll(tzdata.initializeTimeZones);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final now = DateTime(2030, 6, 10);
  Schedule event(String id, DateTime start, {String title = '회의'}) => Schedule(
    id: id,
    title: title,
    startTime: start,
    endTime: start.add(const Duration(hours: 1)),
  );
  final night = Schedule(
    id: 'n',
    title: '야간',
    isShift: true,
    startTime: DateTime(2030, 6, 11, 18),
    endTime: DateTime(2030, 6, 12, 9),
  );
  final off = Schedule(
    id: 'off',
    title: 'OFF',
    isShift: true,
    startTime: DateTime(2030, 6, 13),
    endTime: DateTime(2030, 6, 13, 23, 59),
  );
  final trip = Schedule(
    id: 't',
    title: '여행',
    startTime: DateTime(2030, 6, 20),
    endTime: DateTime(2030, 6, 22),
  );
  const settings = ExportSettings(calendarId: 'work');

  test('adds, then only updates and removes what changed', () async {
    final gw = FakeGateway();
    final exporter = CalendarExporter(gateway: gw);
    final a = event('a', DateTime(2030, 6, 10, 9));
    var r = await exporter.run(
      [
        a,
        night,
        off,
        trip,
        event('imported_x_1_2', DateTime(2030, 6, 10, 12)),
        event('far', DateTime(2030, 12, 1, 9)),
      ],
      settings,
      now: now,
    );
    expect((r.added, r.updated, r.removed), (4, 0, 0));
    final byTitle = {for (final e in gw.events.values) e.title: e};
    expect(byTitle.keys, containsAll(['회의', '야간 근무', 'OFF', '여행']));
    expect(byTitle['야간 근무']!.end!.day, 12);
    expect(byTitle['OFF']!.allDay, isTrue);
    expect(byTitle['여행']!.allDay, isTrue);
    expect(byTitle['여행']!.end!.day, 21, reason: 'last day, not the next');
    expect(byTitle['회의']!.start!.location.name, 'Asia/Seoul');
    expect(byTitle['회의']!.start!.hour, 9);

    r = await exporter.run([a, night, off, trip], settings, now: now);
    expect(r.unchanged, isTrue);
    expect(r.message, '기기 캘린더가 이미 최신이에요');

    final moved = event('a', DateTime(2030, 6, 10, 15), title: '회의 변경');
    r = await exporter.run([moved, night, trip], settings, now: now);
    expect((r.added, r.updated, r.removed), (0, 1, 1));
    expect(gw.events, hasLength(3));
    expect(gw.events.values.map((e) => e.title), contains('회의 변경'));
    expect(r.message, '기기 캘린더에 1개 수정, 1개 삭제했어요');

    // Turning shifts off removes the shift events it made.
    r = await exporter.run(
      [moved, night, trip],
      const ExportSettings(calendarId: 'work', shifts: false),
      now: now,
    );
    expect(r.removed, 1);
    expect(await exporter.exportedEventIds(), hasLength(2));
  });

  testWidgets('the sheet lists writable calendars and exports', (tester) async {
    final gw = FakeGateway();
    final exporter = CalendarExporter(gateway: gw);
    final store = ScheduleStore(
      initialSchedules: [
        event('a', DateTime.now().add(const Duration(days: 1))),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  CalendarExportSheet.show(context, store, exporter: exporter),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('회사'), findsOneWidget);
    expect(find.text('공휴일'), findsNothing, reason: 'read-only');
    await tester.tap(find.byKey(const ValueKey('export-run')));
    await tester.pumpAndSettle();
    expect(gw.list.map((c) => c.name), contains('AIOS'));
    expect(gw.events.values.single.calendarId, 'new-AIOS');
    expect(find.text('기기 캘린더에 1개 추가했어요'), findsOneWidget);
    expect((await exporter.settings()).calendarId, 'new-AIOS');
  });
}
