import '../../models/ledger_entry.dart';
import '../shift_photo/shift_photo_parser.dart' show RosterWord;

/// One payment read from a card or bank app's history screenshot.
class StatementItem {
  StatementItem({
    required this.amount,
    required this.title,
    required this.date,
    required this.kind,
    this.dateGuessed = false,
    this.cancelled = false,
    this.duplicate = false,
  });
  int amount;
  String title;
  DateTime date;
  final LedgerKind kind;

  /// No date was readable near this row, so it took the screenshot's last
  /// date header or today.
  final bool dateGuessed;
  final bool cancelled;

  /// Already in the ledger: same amount on the same day.
  bool duplicate;

  /// Only rows we are sure about start ticked.
  bool get suggested => !cancelled && !duplicate && title.isNotEmpty;
}

/// Reads card app history screens such as
///
///     11.30 (월)
///     스타벅스강남            12,300원
///     12:34 일시불            승인
///
/// or rows that carry their own date ("11.29 GS25역삼점 8,500원"). Lines are
/// rebuilt from the recognised words by their vertical position.
abstract final class StatementParser {
  static final _money = RegExp(
    r'([+\-−]?)\s*(?:₩\s*)?((?:\d{1,3}(?:,\d{3})+|\d+))\s*원',
  );
  static final _wonPrefix = RegExp(
    r'([+\-−]?)\s*₩\s*((?:\d{1,3}(?:,\d{3})+|\d+))',
  );
  static final _fullDate = RegExp(
    r'(?<!\d)(?:(20\d{2})\s*[./-]\s*)?(\d{1,2})\s*[./]\s*(\d{1,2})(?![\d,])',
  );
  static final _koreanDate = RegExp(
    r'(?:(20\d{2})\s*년\s*)?(\d{1,2})\s*월\s*(\d{1,2})\s*일',
  );
  static final _dayOnly = RegExp(
    r'(?<!\d)(\d{1,2})\s*일\s*\(?[월화수목금토일](?:요일)?\)?',
  );
  static final _time = RegExp(r'(?<!\d)([01]?\d|2[0-3]):([0-5]\d)(?!\d)');
  static final _notAPayment = RegExp(
    r'잔액|누적|합계|총\s*(?:이용|사용|결제)|이용\s*금액\s*합|결제\s*예정|청구|한도|포인트|적립|캐시백|혜택|이번\s*달|월\s*사용|할인\s*금액',
  );
  static final _cancel = RegExp(r'취소|환불|거절|승인\s*불가');
  static final _noise = RegExp(
    r'^(?:일시불|할부|\d+\s*개월|승인|결제|완료|사용|국내|해외|체크|신용|카드|이용|내역|상세|더보기|>|›|\||·|•|-|원)$',
  );

  static List<StatementItem> parse(
    List<RosterWord> words, {
    required DateTime today,
    List<LedgerEntry> existing = const [],
  }) {
    final lines = _lines(words);
    final items = <StatementItem>[];
    DateTime? header;
    final used = <int>{};
    for (var i = 0; i < lines.length; i++) {
      final text = lines[i];
      final date = _date(text, today);
      final amount = _amount(text);
      if (amount == null) {
        if (date != null && _merchant(text).isEmpty) header = date;
        continue;
      }
      if (_notAPayment.hasMatch(text)) continue;
      final (sign, value) = amount;
      if (value <= 0 || value > 999999999999) continue;

      // Merchant: same line first, else the closest line above that is not
      // a date header, another payment, or metadata.
      var title = _merchant(text);
      if (title.isEmpty) {
        for (var j = i - 1; j >= 0 && j >= i - 2; j--) {
          if (used.contains(j) || _amount(lines[j]) != null) break;
          final above = _merchant(lines[j]);
          if (above.isNotEmpty && !_notAPayment.hasMatch(lines[j])) {
            title = above;
            used.add(j);
            break;
          }
        }
      }
      // Time and cancellation notes usually sit on the line just below.
      final below = i + 1 < lines.length && _amount(lines[i + 1]) == null
          ? lines[i + 1]
          : '';
      if (below.isNotEmpty && title.isEmpty) {
        final next = _merchant(below);
        if (next.isNotEmpty) {
          title = next;
          used.add(i + 1);
        }
      }
      var day = date ?? header;
      final guessed = day == null;
      day ??= DateTime(today.year, today.month, today.day);
      final time = _time.firstMatch(text) ?? _time.firstMatch(below);
      final when = DateTime(
        day.year,
        day.month,
        day.day,
        time == null ? 12 : int.parse(time.group(1)!),
        time == null ? 0 : int.parse(time.group(2)!),
      );
      final kind = sign == '+' ? LedgerKind.income : LedgerKind.expense;
      items.add(
        StatementItem(
          amount: value,
          title: title.length > 80 ? title.substring(0, 80) : title,
          date: when,
          kind: kind,
          dateGuessed: guessed,
          cancelled: _cancel.hasMatch(text) || _cancel.hasMatch(below),
          duplicate: existing.any(
            (e) =>
                e.kind == kind &&
                e.amount == value &&
                e.date.year == when.year &&
                e.date.month == when.month &&
                e.date.day == when.day,
          ),
        ),
      );
    }
    return items;
  }

  /// Words on the same visual line, left to right.
  static List<String> _lines(List<RosterWord> words) {
    final sorted = [...words]..sort((a, b) => a.cy.compareTo(b.cy));
    final rows = <List<RosterWord>>[];
    for (final word in sorted) {
      final row = rows.isEmpty ? null : rows.last;
      if (row != null) {
        final center =
            row.map((w) => w.cy).reduce((a, b) => a + b) / row.length;
        final height = row.map((w) => w.height).reduce((a, b) => a > b ? a : b);
        if ((word.cy - center).abs() < height * 0.55) {
          row.add(word);
          continue;
        }
      }
      rows.add([word]);
    }
    return [
      for (final row in rows)
        (row..sort((a, b) => a.x.compareTo(b.x))).map((w) => w.text).join(' '),
    ];
  }

  static (String, int)? _amount(String text) {
    final match = _money.firstMatch(text) ?? _wonPrefix.firstMatch(text);
    if (match == null) return null;
    final value = int.tryParse(match.group(2)!.replaceAll(',', ''));
    if (value == null) return null;
    return (match.group(1) == '+' ? '+' : '-', value);
  }

  static DateTime? _date(String text, DateTime today) {
    int? year, month, day;
    if (_koreanDate.firstMatch(text) case final m?) {
      year = int.tryParse(m.group(1) ?? '');
      month = int.parse(m.group(2)!);
      day = int.parse(m.group(3)!);
    } else if (_fullDate.firstMatch(text) case final m?) {
      year = int.tryParse(m.group(1) ?? '');
      month = int.parse(m.group(2)!);
      day = int.parse(m.group(3)!);
    } else if (_dayOnly.firstMatch(text) case final m?) {
      day = int.parse(m.group(1)!);
      month = today.month;
      // "30일 월요일" seen on Dec 2 belongs to November.
      if (day > today.day + 1) month -= 1;
    }
    if (month == null || day == null || month < 1 || month > 12) {
      if (month == 0 && day != null) {
        return _valid(today.year - 1, 12, day);
      }
      return null;
    }
    if (year != null) return _valid(year, month, day);
    // No year: the most recent such date that is not in the future.
    final thisYear = _valid(today.year, month, day);
    if (thisYear == null) return null;
    return thisYear.isAfter(today.add(const Duration(days: 1)))
        ? _valid(today.year - 1, month, day)
        : thisYear;
  }

  static DateTime? _valid(int year, int month, int day) {
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  static String _merchant(String text) {
    var rest = text
        .replaceAll(_money, ' ')
        .replaceAll(_wonPrefix, ' ')
        .replaceAll(_koreanDate, ' ')
        .replaceAll(_fullDate, ' ')
        .replaceAll(_dayOnly, ' ')
        .replaceAll(_time, ' ')
        .replaceAll(RegExp(r'\(\s*[월화수목금토일]\s*\)'), ' ')
        .replaceAll(RegExp(r'[0-9*]{4}'), ' ');
    final kept = rest
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && !_noise.hasMatch(w))
        .join(' ')
        .trim();
    rest = kept.replaceAll(RegExp(r'^[|·•\-:,]+|[|·•\-:,]+$'), '').trim();
    // Needs a letter; a lone "(월)" or "12" is not a merchant.
    return RegExp(r'[가-힣A-Za-z]').hasMatch(rest) ? rest : '';
  }
}
