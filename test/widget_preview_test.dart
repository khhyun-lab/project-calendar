import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/screens/widget_preview_screen.dart';
import 'package:today_schedule/stores/schedule_store.dart';

void main() {
  testWidgets('iOS add button shows the three steps for the chosen size', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final store = ScheduleStore(initialSchedules: const []);
    await tester.pumpWidget(
      MaterialApp(home: WidgetPreviewScreen(store: store)),
    );
    await tester.pump();
    expect(find.text('위젯 새로고침'), findsNothing);
    await tester.tap(find.text('4×4'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('widget-add')));
    await tester.pumpAndSettle();
    expect(find.text('4×4 위젯 추가'), findsOneWidget);
    expect(find.text('AIOS 검색 → 4×4 고르기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('widget-add-ok')));
    await tester.pumpAndSettle();
    expect(find.text('4×4 위젯 추가'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    debugDefaultTargetPlatformOverride = null;
  });
}
