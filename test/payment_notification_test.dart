import 'package:flutter_test/flutter_test.dart';
import 'package:today_schedule/models/payment_notification.dart';
import 'package:today_schedule/models/ledger_entry.dart';

void main() {
  final received = DateTime(2026, 10, 31, 18);
  PaymentNotificationDraft parse(String text, {DateTime? at}) =>
      PaymentNotificationParser.parse(text, receivedAt: at ?? received);

  for (final header in [
    'KB국민카드 1234승인',
    '삼성카드 1234 승인',
    '현대카드 체크 승인',
    '신한카드 1234승인',
    '이름없는카드 9876승인',
  ]) {
    test(
      'representative multiline format separates amount, date and merchant: $header',
      () {
        final result = parse(
          '[Web발신]\n$header\n홍*동님\n12,500원 일시불\n10/31 17:34\n오늘식당\n누적 400,000원\n잔액 300,000원',
        );
        expect(result.amount, 12500);
        expect(result.title, '오늘식당');
        expect(result.date, DateTime(2026, 10, 31, 17, 34));
        expect(result.kind, LedgerKind.expense);
      },
    );
  }
  test('bank outgoing/deposit alerts keep balance separate and suggest the correct direction', () {
    final out = parse('토스뱅크\n출금 30,000원\n가맹점: 오늘상점\n잔액 400,000원');
    expect(out.amount, 30000);
    expect(out.title, '오늘상점');
    expect(out.paymentMethod, '계좌이체');
    expect(out.kind, LedgerKind.expense);
    final incoming = parse('은행 알림\n입금 3,500,000원\n잔액 4,000,000원');
    expect(incoming.amount, 3500000);
    expect(incoming.kind, LedgerKind.income);
  });
  for (final text in ['₩12,500\n오늘가게', 'KRW 12500\n오늘가게', '12,500원\n오늘가게']) {
    test(
      'won currency spelling is accepted: $text',
      () => expect(parse(text).amount, 12500),
    );
  }
  for (final text in [
    '승인취소 12,500원\n오늘식당',
    '환불 12,500원',
    '승인거절 12,500원',
    '카드대금 출금 100,000원',
    '결제예정 100,000원',
    '청구금액 100,000원',
    '해외승인 USD 10.00 / 13,000원',
    '최대 10,000원 캐시백 혜택',
    '승인 10,000원 / 결제 20,000원',
    '누적 100,000원\n잔액 300,000원',
    '- 12,500원',
    '0원 승인',
    '1000000000000원 승인',
    '금액 없는 알림',
  ]) {
    test(
      'uncertain, informational or reversed amount is never silently prefilled: $text',
      () {
        final result = parse(text);
        expect(result.amount, isNull);
        expect(result.warnings, isNotEmpty);
      },
    );
  }
  test('dates crossing New Year use the closest year and invalid dates remain reviewable', () {
    final yearEnd = parse(
      '12/31 23:59\n1,000원\n편의점',
      at: DateTime(2027, 1, 1, 0, 1),
    );
    expect(yearEnd.date, DateTime(2026, 12, 31, 23, 59));
    final invalid = parse('02/31 12:00\n1,000원\n편의점');
    expect(invalid.date, received);
    expect(invalid.warnings.join(), contains('날짜 형식'));
  });
  test('multiple possible merchant lines are left blank rather than guessing a person name', () {
    final result = parse('승인 12,500원\n김테스트\n알수없는가맹점');
    expect(result.amount, 12500);
    expect(result.title, isEmpty);
    expect(result.warnings.join(), contains('사용처'));
    expect(result.asEntry('draft').source, 'notification');
  });
}
