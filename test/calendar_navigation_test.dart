import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:today_schedule/models/schedule.dart';
import 'package:today_schedule/screens/calendar_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';
import 'package:today_schedule/widgets/app_glass.dart';

void main() {
  testWidgets('swiping months refreshes the visible month and year header', (
    tester,
  ) async {
    final store = ScheduleStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AppBackdrop(child: CalendarScreen(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    var month = DateTime(DateTime.now().year, DateTime.now().month, 1);
    expect(find.text('${month.year}년 ${month.month}월'), findsOneWidget);

    await tester.drag(
      find.byType(TableCalendar<Schedule>),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    month = DateTime(month.year, month.month + 1, 1);
    expect(find.text('${month.year}년 ${month.month}월'), findsOneWidget);

    // Navigate to December, then swipe across the year boundary both ways.
    while (month.month != 12) {
      await tester.tap(find.byIcon(CupertinoIcons.chevron_forward).first);
      await tester.pumpAndSettle();
      month = DateTime(month.year, month.month + 1, 1);
    }
    await tester.drag(
      find.byType(TableCalendar<Schedule>),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('${month.year + 1}년 1월'), findsOneWidget);
    await tester.drag(
      find.byType(TableCalendar<Schedule>),
      const Offset(500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('${month.year}년 12월'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
