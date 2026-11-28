import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:today_schedule/features/shift_share/shift_share.dart';
import 'package:today_schedule/models/schedule.dart';

void main() {
  final month = DateTime(2030, 6);
  DateTime d(int day, int h) => DateTime(2030, 6, day, h);
  final shifts = [
    Schedule(
      id: '1',
      title: '주간',
      isShift: true,
      startTime: d(3, 9),
      endTime: d(3, 18),
    ),
    Schedule(
      id: '2',
      title: '야간',
      isShift: true,
      startTime: d(4, 18),
      endTime: d(5, 9),
      colorIndex: 3,
    ),
    Schedule(
      id: '3',
      title: 'OFF',
      isShift: true,
      startTime: d(5, 0),
      endTime: DateTime(2030, 6, 5, 23, 59),
      colorIndex: 5,
    ),
    Schedule(
      id: '4',
      title: '당직',
      isShift: true,
      startTime: d(6, 9),
      endTime: d(7, 9),
      displayText: 'D',
    ),
    Schedule(id: 'x', title: '회의', startTime: d(3, 10), endTime: d(3, 11)),
    Schedule(
      id: 'y',
      title: '주간',
      isShift: true,
      startTime: DateTime(2030, 7, 1, 9),
      endTime: DateTime(2030, 7, 1, 18),
    ),
  ];

  test('text lists this month\'s shifts with overnight ends', () {
    expect(shiftShareText(month, shifts), '''2030년 6월 근무표
3(월) 주간 09:00–18:00
4(화) 야간 18:00–다음 날 09:00
5(수) OFF
6(목) 당직 09:00–다음 날 09:00''');
    expect(shiftShareText(DateTime(2030, 8), shifts), endsWith('등록된 근무가 없어요.'));
  });

  testWidgets('the sheet previews the month and shares text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <ShareParams>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ShiftShareSheet.show(
                context,
                month,
                shifts,
                share: (p) async => sent.add(p),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('2030년 6월 근무'), findsOneWidget);
    expect(find.text('D'), findsOneWidget, reason: 'short label when set');
    expect(find.text('야간 1일'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('share-text')));
    await tester.pumpAndSettle();
    expect(sent.single.text, startsWith('2030년 6월 근무표'));
  });
}
