import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/services/widget_service.dart';
import 'package:today_schedule/stores/schedule_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('home_widget');
  late List<MethodCall> calls;
  late ScheduleStore store;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    calls = [];
    store = ScheduleStore();
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
    store.dispose();
  });
  void mock(Future<Object?> Function(MethodCall) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call);
          return handler(call);
        });
  }

  test('iOS sync initializes the group and requests a native widget reload after writing data', () async {
    mock((call) async => true);
    expect(await WidgetService.syncAllWidgets(store: store), isTrue);
    expect(calls.first.method, 'setAppGroupId');
    expect(calls.last.method, 'updateWidget');
    expect(calls.last.arguments['ios'], WidgetService.iOSWidgetKind);
    expect(calls.where((c) => c.method == 'updateWidget'), hasLength(1));
    final revision = calls.singleWhere(
      (c) =>
          c.method == 'saveWidgetData' &&
          c.arguments['id'] == 'widget_layout_version',
    );
    expect(revision.arguments['data'], 4);
    expect(calls.where((c) => c.method == 'renderFlutterWidget'), isEmpty);
  });

  test(
    'a failed shared-data write is not reported as a successful reload',
    () async {
      mock((call) async {
        if (call.method == 'saveWidgetData') {
          throw PlatformException(code: 'write_failed');
        }
        return true;
      });
      expect(await WidgetService.syncAllWidgets(store: store), isFalse);
      expect(calls.where((c) => c.method == 'updateWidget'), isEmpty);
    },
  );

  test('a rejected native reload is reported as failure', () async {
    mock((call) async => call.method != 'updateWidget');
    expect(await WidgetService.syncAllWidgets(store: store), isFalse);
  });
  test('overnight widget data is clipped to each calendar day, including the next-day dot', () async {
    final now = DateTime.now();
    final seeded = ScheduleStore(
      initialSchedules: [
        Schedule(
          id: 'outgoing',
          title: '야간 출근',
          displayText: '근무',
          customColorValue: 0xFF247C83,
          isShift: true,
          startTime: DateTime(now.year, now.month, now.day, 21),
          endTime: DateTime(now.year, now.month, now.day, 7),
        ),
        Schedule(
          id: 'incoming',
          title: '야간 퇴근',
          startTime: DateTime(now.year, now.month, now.day - 1, 22),
          endTime: DateTime(now.year, now.month, now.day, 6),
        ),
      ],
    );
    addTearDown(seeded.dispose);
    mock((call) async => true);
    expect(await WidgetService.syncAllWidgets(store: seeded), isTrue);
    final data = calls.singleWhere(
      (call) =>
          call.method == 'saveWidgetData' &&
          call.arguments['id'] == 'today_schedules_json',
    );
    final items = (jsonDecode(data.arguments['data'] as String) as List)
        .cast<Map<String, dynamic>>();
    final outgoing = items.singleWhere((item) => item['title'] == '야간 출근');
    final incoming = items.singleWhere((item) => item['title'] == '야간 퇴근');
    expect(outgoing['id'], 'outgoing');
    expect(outgoing['color'], 0xFF247C83);
    expect(incoming['id'], 'incoming');
    expect(outgoing['startMinutes'], 1260);
    expect(outgoing['endMinutes'], 1440);
    expect(outgoing['end'], '07:00');
    expect(incoming['startMinutes'], 0);
    expect(incoming['endMinutes'], 360);
    expect(incoming['start'], '22:00');
    final snapshotCall = calls.singleWhere(
      (call) =>
          call.method == 'saveWidgetData' &&
          call.arguments['id'] == 'widget_events_v2',
    );
    final snapshot = (jsonDecode(
      snapshotCall.arguments['data'] as String,
    ) as List).cast<Map<String, dynamic>>();
    final stored = snapshot.singleWhere((item) => item['id'] == 'outgoing');
    expect(stored['displayText'], '근무');
    expect(
      stored['startEpoch'],
      DateTime(now.year, now.month, now.day, 21).millisecondsSinceEpoch / 1000,
    );
    expect(
      stored['endEpoch'],
      DateTime(now.year, now.month, now.day + 1, 7).millisecondsSinceEpoch /
          1000,
    );
    final monthCall = calls.singleWhere(
      (call) =>
          call.method == 'saveWidgetData' &&
          call.arguments['id'] == 'month_calendar_json',
    );
    final month = jsonDecode(
      monthCall.arguments['data'] as String,
    ) as Map<String, dynamic>;
    expect(month['scheduledDays'], contains(now.day));
    final next = DateTime(now.year, now.month, now.day + 1);
    if (next.month == now.month) expect(month['shiftDays'], contains(next.day));
  });
}
