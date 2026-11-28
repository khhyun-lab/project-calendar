import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
