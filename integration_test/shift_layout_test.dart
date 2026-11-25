import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/shift_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/stores/shift_type_store.dart';
import 'package:today_schedule/widgets/app_glass.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'shift month fits six weeks and shared calendar editor saves custom palette on iOS',
    (tester) async {
      final now = DateTime.now();
      var month = DateTime(now.year, now.month);
      var steps = 0;
      while ((month.weekday % 7 +
                  DateTime(month.year, month.month + 1, 0).day +
                  6) ~/
              7 !=
          6) {
        month = DateTime(month.year, month.month + 1);
        steps++;
      }
      final days = DateTime(month.year, month.month + 1, 0).day;
      final key = 'aios.qc.shift.${DateTime.now().microsecondsSinceEpoch}';
      final types = ShiftTypeStore(key: key);
      final store = ScheduleStore(
        initialSchedules: [
          for (var day = 1; day <= days; day++)
            Schedule(
              id: 'shift-$day',
              title: day % 3 == 0
                  ? 'OFF'
                  : day.isEven
                  ? '야간'
                  : '주간',
              isShift: true,
              shiftTypeId: day.isEven ? 'night' : 'day',
              startTime: DateTime(month.year, month.month, day, 9),
              endTime: DateTime(month.year, month.month, day, 18),
              customColorValue: day % 3 == 0
                  ? 0xFF8A98AD
                  : day.isEven
                  ? 0xFF8374BC
                  : 0xFF247C83,
            ),
        ],
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: const Locale('ko', 'KR'),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('ko', 'KR')],
            theme: ThemeData(
              useMaterial3: true,
              platform: TargetPlatform.iOS,
              fontFamily: '.SF Pro Text',
              scaffoldBackgroundColor: Colors.transparent,
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF007AFF),
              ),
            ),
            builder: (context, child) => AppBackdrop(child: child!),
            home: Scaffold(
              appBar: AppBar(title: const Text('AIOS')),
              body: ShiftScreen(store: store, types: types),
              bottomNavigationBar: const SafeArea(child: SizedBox(height: 72)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < steps; i++) {
          await tester.tap(find.byTooltip('근무표 다음 달'));
          await tester.pumpAndSettle();
        }
        expect(
          find.byKey(ValueKey('shift-day-$days')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await binding.takeScreenshot('shift-six-week-month');
        await tester.tap(find.byKey(const ValueKey('shift-multi-select')));
        await tester.tap(find.byKey(const ValueKey('shift-day-1')));
        await tester.tap(find.byKey(const ValueKey('shift-day-2')));
        await tester.tap(find.byKey(const ValueKey('shift-stamp-night')));
        await tester.pumpAndSettle();
        await binding.takeScreenshot('shift-multiple-days');
        await tester.tap(find.byKey(const ValueKey('shift-apply-selected')));
        await tester.pumpAndSettle();
        expect(
          store.schedules
              .where((s) => s.startTime.day <= 2)
              .every((s) => s.shiftTypeId == 'night'),
          isTrue,
        );
        await tester.tap(find.byTooltip('근무 반복'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('repeat-type-day')));
        await tester.tap(find.byKey(const ValueKey('repeat-type-night')));
        await tester.ensureVisible(
          find.byKey(const ValueKey('repeat-cycle-mode')),
        );
        await tester.tap(find.byKey(const ValueKey('repeat-cycle-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('직접 지정한 일수마다 반복').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const ValueKey('repeat-save')));
        await binding.takeScreenshot('shift-repeat-custom-cycle');
        await tester.tap(find.byKey(const ValueKey('repeat-save')));
        await tester.pumpAndSettle();
        expect(
          store.schedules.where((s) => s.startTime.day == 1).first.shiftTypeId,
          'day',
        );
        await tester.tap(find.text('근무 종류'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('수정').first);
        await tester.pumpAndSettle();
        await binding.takeScreenshot('shift-shared-calendar-editor');
        await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
        await tester.tap(find.byKey(const ValueKey('custom-color')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('palette-hex')),
          '247C83',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('이 색상 사용'));
        await binding.takeScreenshot('shift-custom-color-palette');
        await tester.tap(find.text('이 색상 사용'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
        await tester.tap(find.byKey(const ValueKey('schedule-save')));
        await tester.pumpAndSettle();
        final restored = ShiftTypeStore(key: key);
        await restored.load();
        expect(restored.types.first.customColorValue, 0xFF247C83);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        store.dispose();
        await (await SharedPreferences.getInstance()).remove(key);
      }
    },
  );
}
