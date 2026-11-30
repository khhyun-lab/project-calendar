import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:today_schedule/features/shift_photo/shift_photo_screen.dart';
import 'package:today_schedule/models/shift_type.dart';
import 'package:today_schedule/stores/schedule_store.dart';

// 1×1 transparent PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

Map<String, Object> _w(String text, double x, double y) => {
  'text': text,
  'x': x,
  'y': y,
  'width': 0.03,
  'height': 0.025,
  'confidence': 0.98,
};

void main() {
  testWidgets(
    'a saved name picks that row on a roster with several people and is remembered',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('aios/shift_photo'),
        // Re-reads one row cell by cell, like the iPhone does.
        (call) async {
          final args = call.arguments as Map;
          final y = args['centerY'] as double;
          final rows = {
            0.1125: ['1', '2', '3'],
            0.2125: ['D', 'D', 'D'],
            0.3125: ['N', 'OFF', 'N'],
          };
          final row = rows.entries
              .firstWhere((e) => (e.key - y).abs() < 0.01)
              .value;
          return [
            for (final (i, c) in (args['columns'] as List).indexed)
              {
                'text': row[i],
                'x':
                    (((c as Map)['left'] as double) + (c['right'] as double)) /
                    2,
                'y': y,
                'width': 0.002,
                'height': 0.002,
                'confidence': 0.95,
              },
          ];
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('aios/shift_photo'),
          null,
        ),
      );
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            home: ShiftPhotoScreen(
              store: ScheduleStore(),
              month: DateTime(2026, 11),
              types: ShiftType.initialTypes,
              readPhoto: () async => {
                'image': _png,
                'words': [
                  _w('1', 0.2, 0.1),
                  _w('2', 0.4, 0.1),
                  _w('3', 0.6, 0.1),
                  _w('김민지', 0.02, 0.2),
                  _w('D', 0.2, 0.2),
                  _w('D', 0.4, 0.2),
                  _w('D', 0.6, 0.2),
                  // OCR split this name; it is still found.
                  _w('이', 0.02, 0.3),
                  _w('서연', 0.06, 0.3),
                  _w('N', 0.2, 0.3),
                  _w('OFF', 0.4, 0.3),
                  _w('N', 0.6, 0.3),
                ],
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open();
      await tester.enterText(
        find.byKey(const ValueKey('roster-my-name')),
        '이서연',
      );
      await tester.tap(find.byKey(const ValueKey('roster-photo-pick')));
      await tester.pumpAndSettle();
      expect(find.textContaining('이서연'), findsWidgets);
      // Her row: night, off, night — not 김민지's day shifts.
      expect(find.textContaining('이서연 ·'), findsOneWidget);
      expect(find.text('N'), findsNWidgets(2));
      expect(find.text('OFF'), findsWidgets);
      expect(find.text('D'), findsNothing);
      expect(
        (await SharedPreferences.getInstance()).getString(
          'aios.roster.my_name.v1',
        ),
        '이서연',
      );

      // Next time the field is already filled.
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('roster-my-name')))
            .controller!
            .text,
        '이서연',
      );

      // A name not on the photo falls back to choosing by hand.
      await tester.enterText(
        find.byKey(const ValueKey('roster-my-name')),
        '최하늘',
      );
      await tester.tap(find.byKey(const ValueKey('roster-photo-pick')));
      await tester.pumpAndSettle();
      expect(find.textContaining('최하늘'), findsWidgets);
      expect(find.textContaining('찾지 못했어요'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
