import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:today_schedule/features/shift_photo/shift_photo_parser.dart';
import 'package:today_schedule/features/statement_import/statement_import_screen.dart';
import 'package:today_schedule/features/statement_import/statement_parser.dart';
import 'package:today_schedule/models/ledger_entry.dart';
import 'package:today_schedule/stores/ledger_store.dart';

import 'helpers/ledger_repository_fake.dart';

/// Lays out screenshot text as recognised words: each line is a list of
/// (text, x) pairs, top to bottom.
List<RosterWord> screen(List<List<(String, double)>> lines) => [
  for (final (row, words) in lines.indexed)
    for (final (text, x) in words)
      for (final (i, part) in text.split(' ').indexed)
        RosterWord(part, x + i * 0.08, 0.05 + row * 0.04, 0.07, 0.022, 0.9),
];

void main() {
  final today = DateTime(2026, 11, 30, 18);

  test(
    'card app list with date headers, time lines, cancellations and totals',
    () {
      final items = StatementParser.parse(
        screen([
          [('5:59', 0.1)],
          [('11.30 (월)', 0.05)],
          [('스타벅스강남', 0.05), ('12,300원', 0.75)],
          [('12:34 일시불', 0.05), ('승인', 0.85)],
          [('GS25역삼점', 0.05), ('8,500원', 0.75)],
          [('12:10 일시불', 0.05), ('승인취소', 0.8)],
          [('11.29 (일)', 0.05)],
          [('쿠팡', 0.05), ('35,000원', 0.75)],
          [('20:01 할부3개월', 0.05), ('승인', 0.85)],
          [('이번 달 이용금액 합계', 0.05), ('55,800원', 0.75)],
        ]),
        today: today,
      );
      expect(items.map((i) => (i.title, i.amount, i.date)), [
        ('스타벅스강남', 12300, DateTime(2026, 11, 30, 12, 34)),
        ('GS25역삼점', 8500, DateTime(2026, 11, 30, 12, 10)),
        ('쿠팡', 35000, DateTime(2026, 11, 29, 20, 1)),
      ]);
      expect(items[1].cancelled, isTrue);
      expect(items.map((i) => i.suggested), [true, false, true]);
    },
  );

  test('bank style day headers, signed amounts and income', () {
    final items = StatementParser.parse(
      screen([
        [('1일 화요일', 0.05)],
        [('메가커피 선릉', 0.05), ('-4,800원', 0.75)],
        [('12:30 | 신한카드', 0.05)],
        [('30일 월요일', 0.05)],
        [('급여', 0.05), ('+2,000,000원', 0.7)],
      ]),
      today: DateTime(2026, 12, 2, 9),
    );
    expect(
      items.map((i) => (i.title, i.amount, i.kind, i.date.month, i.date.day)),
      [
        ('메가커피 선릉', 4800, LedgerKind.expense, 12, 1),
        ('급여', 2000000, LedgerKind.income, 11, 30),
      ],
    );
  });

  test('merchant above the amount, full dates, and existing entries', () {
    final items = StatementParser.parse(
      screen([
        [('2026.11.28', 0.05)],
        [('홍콩반점', 0.05)],
        [('9,000원', 0.75)],
        [('다이소 강남점', 0.05)],
        [('3,000원', 0.75)],
      ]),
      today: today,
      existing: [
        LedgerEntry(
          id: 'a',
          kind: LedgerKind.expense,
          amount: 9000,
          title: '홍콩반점 강남',
          date: DateTime(2026, 11, 28, 19),
          category: '식비',
        ),
      ],
    );
    expect(items.map((i) => (i.title, i.amount)), [
      ('홍콩반점', 9000),
      ('다이소 강남점', 3000),
    ]);
    expect(items.first.duplicate, isTrue);
    expect(items.last.duplicate, isFalse);
    expect(items.last.date.day, 28);
  });

  test('a date in the future means last year', () {
    final items = StatementParser.parse(
      screen([
        [('12.24 (목)', 0.05)],
        [('케이크', 0.05), ('30,000원', 0.75)],
      ]),
      today: today,
    );
    expect(items.single.date.year, 2025);
  });

  testWidgets('pick a screenshot, untick nothing new, fix a name and save', (
    tester,
  ) async {
    await initializeDateFormatting('ko_KR');
    final repository = FakeLedgerRepository([
      LedgerEntry(
        id: 'old',
        kind: LedgerKind.expense,
        amount: 35000,
        title: '쿠팡',
        date: DateTime(2026, 11, 29, 20),
        category: '쇼핑',
      ),
    ]);
    final store = LedgerStore(repository);
    await store.refresh();
    int? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => StatementImportScreen(
                  store: store,
                  today: today,
                  readPhoto: () async => {
                    'words': [
                      for (final w in screen([
                        [('11.30 (월)', 0.05)],
                        [('스타벅스강남', 0.05), ('12,300원', 0.75)],
                        [('11.29 (일)', 0.05)],
                        [('쿠팡', 0.05), ('35,000원', 0.75)],
                        [('8,000원', 0.75)],
                      ]))
                        {
                          'text': w.text,
                          'x': w.x,
                          'y': w.y,
                          'width': w.width,
                          'height': w.height,
                          'confidence': w.confidence,
                        },
                    ],
                  },
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('statement-action')));
    await tester.pumpAndSettle();
    expect(find.text('스타벅스강남'), findsOneWidget);
    expect(find.textContaining('이미 있음'), findsOneWidget);
    expect(find.text('1건 저장'), findsOneWidget);

    // The third row had no merchant; naming it ticks it.
    await tester.tap(find.byKey(const ValueKey('statement-item-2')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('statement-edit-title')),
      '주차',
    );
    await tester.tap(find.byKey(const ValueKey('statement-edit-done')));
    await tester.pumpAndSettle();
    expect(find.text('2건 저장'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('statement-action')));
    await tester.pumpAndSettle();
    expect(result, 2);
    expect(store.entries.map((e) => (e.title, e.amount, e.source)).toSet(), {
      ('쿠팡', 35000, 'manual'),
      ('스타벅스강남', 12300, 'statement'),
      ('주차', 8000, 'statement'),
    });
    expect(tester.takeException(), isNull);
  });
}
