import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/main.dart';
import 'package:today_schedule/screens/settings_screen.dart';
import 'package:today_schedule/stores/appearance_store.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/theme/app_style.dart';

class _Swatch extends StatelessWidget {
  const _Swatch();
  // Depends on nothing inherited: only the global tokens.
  @override
  Widget build(BuildContext context) =>
      Text('x', style: TextStyle(color: AppColors.label));
}

void main() {
  tearDown(() => AppColors.isDark = false);

  testWidgets('tokens follow the system setting without a restart', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.data(Brightness.light),
        darkTheme: AppTheme.data(Brightness.dark),
        builder: (context, child) => AppTheme(child: child!),
        home: const Scaffold(body: _Swatch()),
      ),
    );
    Color? color() => tester.widget<Text>(find.text('x')).style?.color;
    expect(color(), const Color(0xFF1C1C1E));

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(AppColors.isDark, isTrue);
    expect(color(), const Color(0xFFFFFFFF));
    expect(
      Theme.of(tester.element(find.text('x'))).brightness,
      Brightness.dark,
    );

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(color(), const Color(0xFF1C1C1E));
  });

  testWidgets('설정의 화면 모드가 시스템 설정보다 우선해요', (tester) async {
    SharedPreferences.setMockInitialValues({'calendar_import_prompted': true});
    addTearDown(() => AppearanceStore.instance.mode = ThemeMode.system);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = ScheduleStore();
    await tester.pumpWidget(TodayScheduleApp(scheduleStore: store));
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(builder: (_) => SettingsScreen(store: store)),
    );
    await tester.pumpAndSettle();
    expect(find.text('시스템 설정'), findsOneWidget);

    await tester.tap(find.text('화면 모드'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다크'));
    await tester.pumpAndSettle();
    expect(AppColors.isDark, isTrue);
    expect(
      Theme.of(tester.element(find.text('화면 모드'))).brightness,
      Brightness.dark,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('aios.appearance.v1'), 'dark');

    // A fresh launch restores the choice.
    final restored = AppearanceStore();
    await restored.load();
    expect(restored.mode, ThemeMode.dark);

    await tester.tap(find.text('화면 모드'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시스템 설정').last);
    await tester.pumpAndSettle();
    expect(AppColors.isDark, isFalse);
  });
}
