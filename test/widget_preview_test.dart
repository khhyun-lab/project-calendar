import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/widget_preview_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/widget_settings_store.dart';
import 'package:today_schedule/widgets/home_widget_views.dart';

void main() {
  test('settings round trip and ignore layouts a size cannot show', () {
    const s = WidgetSettings();
    final next = s
        .copyWith(size: WidgetSize.large, layout: WidgetLayout.today)
        .copyWith(hideFinished: false, showShifts: false);
    final back = WidgetSettings.fromJson(
      jsonDecode(jsonEncode(next.toJson())) as Map<String, dynamic>,
    );
    expect(back.large, WidgetLayout.today);
    expect(back.medium, WidgetLayout.twoDay);
    expect(back.hideFinished, isFalse);
    expect(back.showShifts, isFalse);
    expect(
      WidgetSettings.fromJson({'medium': 'dial'}).medium,
      WidgetLayout.twoDay,
    );
  });

  testWidgets('choosing a layout and options changes the preview and saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // iOS skips the Android image rendering.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({});
    final saved = <String, Object?>{};
    const channel = MethodChannel('home_widget');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'saveWidgetData') {
        final args = call.arguments as Map;
        saved[args['id'] as String] = args['data'];
      }
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final store = ScheduleStore(
      initialSchedules: [
        Schedule(
          id: 'work',
          title: '주간 근무',
          isShift: true,
          startTime: day.add(const Duration(hours: 23, minutes: 58)),
          endTime: day.add(const Duration(hours: 23, minutes: 59)),
        ),
      ],
    );
    final settings = WidgetSettingsStore.instance;
    await tester.pumpWidget(
      MaterialApp(
        home: WidgetPreviewScreen(store: store, settings: settings),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TwoDayWidgetView), findsOneWidget);
    expect(find.text('주간 근무'), findsOneWidget);
    // 4×2 offers no bare dial.
    expect(find.byKey(const ValueKey('widget-layout-dial')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('widget-layout-today')));
    await tester.pumpAndSettle();
    expect(find.byType(TodayWidgetView), findsOneWidget);
    expect(settings.value.medium, WidgetLayout.today);

    await tester.tap(find.byKey(const ValueKey('widget-show-shifts')));
    await tester.pumpAndSettle();
    expect(find.text('주간 근무'), findsNothing);

    await tester.tap(find.text('4×4'));
    await tester.pumpAndSettle();
    expect(find.byType(DayCircularWidgetView), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('widget-layout-dialList')));
    await tester.pumpAndSettle();
    expect(find.byType(DialListWidgetView), findsOneWidget);

    final restored = WidgetSettingsStore();
    await restored.load();
    expect(restored.value.large, WidgetLayout.dialList);
    expect(restored.value.showShifts, isFalse);
    // The iPhone widget gets the same choices.
    final config = jsonDecode(saved['widget_config_v1']! as String) as Map;
    expect(config['medium'], 'today');
    expect(jsonDecode(saved['widget_events_v2']! as String), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('every size and layout fits a busy day', (tester) async {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final schedules = [
      for (var h = 0; h < 22; h += 2)
        Schedule(
          id: 'e$h',
          title: '꽤 긴 일정 이름 $h시 회의와 이동',
          startTime: day.add(Duration(hours: h)),
          endTime: day.add(Duration(hours: h + 1)),
        ),
    ];
    for (final size in WidgetSize.values) {
      for (final layout in size.layouts) {
        for (final hide in [true, false]) {
          final settings = const WidgetSettings()
              .copyWith(size: size, layout: layout)
              .copyWith(hideFinished: hide);
          await tester.pumpWidget(
            MaterialApp(
              home: Center(
                child: HomeWidgetView(
                  size: size,
                  settings: settings,
                  now: now,
                  schedules: schedules,
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: '$size $layout');
        }
      }
    }
  });
}
