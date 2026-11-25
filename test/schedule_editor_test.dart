import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/widgets/schedule_editor_sheet.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    ValueChanged<Schedule?> onSave, {
    Schedule? schedule,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                onSave(
                  await ScheduleEditorSheet.show(
                    context,
                    day: DateTime(2030, 6, 1),
                    schedule: schedule,
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'custom palette color survives save, edit and overnight normalization',
    (tester) async {
      Schedule? saved;
      await open(tester, (value) => saved = value);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-title')),
        '색상 테스트',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
      await tester.tap(find.byKey(const ValueKey('custom-color')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('palette-hex')),
        '247C83',
      );
      await tester.ensureVisible(find.text('이 색상 사용'));
      await tester.ensureVisible(find.text('이 색상 사용'));
      await tester.tap(find.text('이 색상 사용'));
      await tester.pumpAndSettle();
      expect(find.text('#247C83'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.customColorValue, 0xFF247C83);
      expect(saved!.color, const Color(0xFF247C83));
      await open(tester, (value) => saved = value, schedule: saved);
      expect(find.text('#247C83'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.customColorValue, 0xFF247C83);
      final overnight = Schedule(
        id: 'night-color',
        title: '야간',
        customColorValue: saved!.customColorValue,
        startTime: DateTime(2030, 6, 1, 21),
        endTime: DateTime(2030, 6, 1, 7),
      );
      expect(overnight.normalized.color, const Color(0xFF247C83));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancel leaves the previous color intact and a preset clears custom color',
    (tester) async {
      Schedule? saved;
      final custom = Schedule(
        id: 'custom',
        title: '회의',
        customColorValue: 0xFF247C83,
        startTime: DateTime(2030, 6, 1, 9),
        endTime: DateTime(2030, 6, 1, 10),
      );
      await open(tester, (value) => saved = value, schedule: custom);
      await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
      await tester.tap(find.byKey(const ValueKey('custom-color')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('palette-hex')),
        'FFFFFF',
      );
      await tester.tap(find.byTooltip('팔레트 닫기'));
      await tester.pumpAndSettle();
      expect(find.text('#247C83'), findsOneWidget);
      await tester.tap(find.byTooltip('초록'));
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.customColorValue, isNull);
      expect(saved!.colorIndex, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preset spacing is symmetric and palette gestures update the selected color',
    (tester) async {
      Schedule? saved;
      await open(tester, (value) => saved = value);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-title')),
        '팔레트',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('custom-color')));
      final centers = [
        '파랑',
        '초록',
        '빨강',
        '보라',
        '주황',
        '회색',
      ].map((name) => tester.getCenter(find.byTooltip(name))).toList();
      final gap = centers[1].dx - centers[0].dx;
      for (var i = 1; i < centers.length; i++) {
        expect(centers[i].dy, centers[0].dy);
        expect(centers[i].dx - centers[i - 1].dx, closeTo(gap, 0.01));
      }
      final row = tester.getRect(find.byKey(const ValueKey('custom-color')));
      expect(
        (centers.first.dx + centers.last.dx) / 2,
        closeTo(row.center.dx, 0.01),
      );
      await tester.tap(find.byKey(const ValueKey('custom-color')));
      await tester.pumpAndSettle();
      final square = tester.getRect(
        find.byKey(const ValueKey('palette-surface')),
      );
      await tester.tapAt(
        Offset(
          square.left + square.width * 0.7,
          square.top + square.height * 0.3,
        ),
      );
      await tester.pumpAndSettle();
      final before = tester
          .widget<TextField>(find.byKey(const ValueKey('palette-hex')))
          .controller!
          .text;
      await tester.drag(
        find.byKey(const ValueKey('palette-hue')),
        const Offset(60, 0),
      );
      await tester.pumpAndSettle();
      final after = tester
          .widget<TextField>(find.byKey(const ValueKey('palette-hex')))
          .controller!
          .text;
      expect(after, isNot(before));
      await tester.ensureVisible(find.text('이 색상 사용'));
      await tester.tap(find.text('이 색상 사용'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.color.toARGB32(), 0xFF000000 | int.parse(after, radix: 16));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('title is required; chart content is optional', (tester) async {
    Schedule? saved;
    await open(tester, (value) => saved = value);
    await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();
    expect(find.text('제목을 입력해 주세요'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('schedule-title')), '회의');
    await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();
    expect(saved!.title, '회의');
    expect(saved!.displayText, isNull);
    expect(saved!.startTime, DateTime(2030, 6, 1, 9));
    expect(saved!.endTime, DateTime(2030, 6, 1, 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'editing preserves overnight dates and shift metadata; note can be removed',
    (tester) async {
      Schedule? saved;
      final night = Schedule(
        id: 'night',
        title: '야간 근무',
        displayText: '야간',
        startTime: DateTime(2030, 6, 1, 21),
        endTime: DateTime(2030, 6, 2, 7),
        isShift: true,
        shiftTypeId: 'n',
        colorIndex: 3,
      );
      await open(tester, (value) => saved = value, schedule: night);
      expect(find.text('6월 2일'), findsOneWidget);
      expect(find.textContaining('다음 날'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-display')),
        '  휴식  ',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.displayText, '휴식');
      expect(saved!.id, 'night');
      expect(saved!.isShift, isTrue);
      expect(saved!.shiftTypeId, 'n');
      expect(saved!.endTime, night.endTime);
      await open(tester, (value) => saved = value, schedule: saved);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-display')),
        '   ',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.displayText, isNull);
    },
  );

  testWidgets(
    'time wheel updates end time and its date; compact keyboard layout stays usable',
    (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Schedule? saved;
      await open(tester, (value) => saved = value);
      await tester.tap(find.byKey(const ValueKey('schedule-end')));
      await tester.pumpAndSettle();
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2026, 1, 1, 7));
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();
      expect(find.text('6월 2일'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-title')),
        '야간',
      );
      await tester.enterText(
        find.byKey(const ValueKey('schedule-display')),
        '근무',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.ensureVisible(find.byKey(const ValueKey('schedule-save')));
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();
      expect(saved!.endTime, DateTime(2030, 6, 2, 7));
      expect(saved!.displayText, '근무');
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
    },
  );
}
