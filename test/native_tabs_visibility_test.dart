import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/services/native_glass_tabs.dart';
import 'package:today_schedule/stores/appearance_store.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/theme/app_style.dart';

void main() {
  testWidgets(
    'switching to dark on a pushed page keeps the native tab bar after closing it',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final visible = <bool>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativeGlassTabs.channel, (call) async {
        switch (call.method) {
          case 'isAvailable':
            return true;
          case 'show':
            visible.add((call.arguments as Map)['visible'] as bool);
            return true;
          case 'setVisible':
            visible.add(call.arguments as bool);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(NativeGlassTabs.channel, null);
        NativeGlassTabs.detach();
        AppearanceStore.instance.mode = ThemeMode.system;
        AppColors.isDark = false;
      });
      SharedPreferences.setMockInitialValues({
        'calendar_import_prompted': true,
      });
      await tester.pumpWidget(TodayScheduleApp(scheduleStore: ScheduleStore()));
      await tester.pumpAndSettle();
      final skip = find.byKey(const ValueKey('onboarding-skip'));
      if (skip.evaluate().isNotEmpty) {
        await tester.tap(skip);
        await tester.pumpAndSettle();
      }
      expect(visible.last, isTrue);

      // Settings is pushed on top, so the bar hides.
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pumpAndSettle();
      expect(visible.last, isFalse);

      // Changing the mode rebuilds MaterialApp while that page is open.
      await AppearanceStore.instance.save(ThemeMode.dark);
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(visible.last, isTrue);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
