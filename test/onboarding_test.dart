import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/screens/onboarding_screen.dart';
import 'package:today_schedule/services/reminders.dart';
import 'package:today_schedule/stores/schedule_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReminderSettingsStore.instance.settings = const ReminderSettings();
  });
  tearDown(
    () => ReminderSettingsStore.instance.settings = const ReminderSettings(),
  );

  Future<OnboardingResult?> run(
    WidgetTester tester,
    Future<void> Function() steps, {
    bool grant = true,
  }) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    OnboardingResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      OnboardingScreen(requestPermission: () async => grant),
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await steps();
    expect(tester.takeException(), isNull);
    return result;
  }

  Future<void> primary(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('onboarding-primary')));
    await tester.pumpAndSettle();
  }

  testWidgets('shift worker turns reminders on and imports', (tester) async {
    final result = await run(tester, () async {
      await primary(tester);
      await tester.tap(find.byKey(const ValueKey('onboarding-shift-yes')));
      await tester.pumpAndSettle();
      expect(find.text('야간'), findsOneWidget);
      expect(find.text('18:00–다음 날 09:00'), findsOneWidget);
      await primary(tester);
      expect(find.text('알림 켜기'), findsOneWidget);
      await primary(tester);
      expect(ReminderSettingsStore.instance.settings.enabled, isTrue);
      await primary(tester); // 가져오기
    });
    expect(result?.shiftWorker, isTrue);
    expect(result?.importCalendar, isTrue);
  });

  testWidgets('declined permission and later leave things off', (tester) async {
    final result = await run(tester, grant: false, () async {
      await primary(tester);
      await primary(tester);
      await primary(tester); // 알림 켜기, denied
      expect(ReminderSettingsStore.instance.settings.enabled, isFalse);
      await tester.tap(find.byKey(const ValueKey('onboarding-later')));
      await tester.pumpAndSettle();
    });
    expect(result?.shiftWorker, isFalse);
    expect(result?.importCalendar, isFalse);
  });

  testWidgets('first launch shows the guide once, shift workers land on 근무표', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = ScheduleStore();
    await tester.pumpWidget(TodayScheduleApp(scheduleStore: store));
    await tester.pumpAndSettle();
    await primary(tester);
    await tester.tap(find.byKey(const ValueKey('onboarding-shift-yes')));
    await tester.pumpAndSettle();
    await primary(tester);
    await tester.tap(find.byKey(const ValueKey('onboarding-later')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-later')));
    await tester.pumpAndSettle();
    expect(find.text('사진으로 입력'), findsOneWidget, reason: '근무표 tab');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(TodayScheduleApp(scheduleStore: store));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-skip')), findsNothing);
  });

  testWidgets('people who used the app before do not see it', (tester) async {
    SharedPreferences.setMockInitialValues({'calendar_import_prompted': true});
    await tester.pumpWidget(TodayScheduleApp(scheduleStore: ScheduleStore()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-skip')), findsNothing);
  });
}
