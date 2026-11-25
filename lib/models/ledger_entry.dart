import 'package:intl/intl.dart';

enum LedgerKind { expense, income }

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.kind,
    required this.amount,
    required this.title,
    required this.date,
    required this.category,
    this.paymentMethod = '카드',
    this.note = '',
    this.source = 'manual',
    this.scheduleId,
    this.scheduleTitle,
  });
  final String id;
  final LedgerKind kind;
  final int amount;
  final String title;
  final DateTime date;
  final String category;
  final String paymentMethod;
  final String note;
  final String source;
  final String? scheduleId, scheduleTitle;

  static const expenseCategories = [
    '식비',
    '카페',
    '교통',
    '쇼핑',
    '생활',
    '주거',
    '건강',
    '문화',
    '기타',
  ];
  static const incomeCategories = ['급여', '용돈', '부수입', '환급', '기타'];
  static List<String> categories(LedgerKind kind) =>
      kind == LedgerKind.expense ? expenseCategories : incomeCategories;
  static final _number = NumberFormat.decimalPattern('ko_KR');
  static String money(int value) => '${_number.format(value)}원';

  void validate() {
    if (id.isEmpty ||
        title.trim().isEmpty ||
        amount <= 0 ||
        amount > 999999999999 ||
        category.trim().isEmpty ||
        category.trim().length > 40 ||
        paymentMethod.trim().isEmpty ||
        paymentMethod.trim().length > 40) {
      throw ArgumentError('올바른 가계부 내역을 입력해 주세요.');
    }
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'amount': amount,
    'title': title.trim(),
    'date_ms': date.millisecondsSinceEpoch,
    'category': category.trim(),
    'payment_method': paymentMethod.trim(),
    'note': note.trim(),
    'source': source,
    'schedule_id': scheduleId,
    'schedule_title': scheduleTitle,
  };

  factory LedgerEntry.fromMap(Map<String, Object?> map) {
    final entry = LedgerEntry(
      id: map['id'] as String,
      kind: LedgerKind.values.byName(map['kind'] as String),
      amount: map['amount'] as int,
      title: map['title'] as String,
      date: DateTime.fromMillisecondsSinceEpoch(map['date_ms'] as int),
      category: map['category'] as String,
      paymentMethod: map['payment_method'] as String,
      note: map['note'] as String,
      source: map['source'] as String,
      scheduleId: map['schedule_id'] as String?,
      scheduleTitle: map['schedule_title'] as String?,
    );
    entry.validate();
    return entry;
  }
}
