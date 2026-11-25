import 'ledger_entry.dart';

class PaymentNotification {
  const PaymentNotification({
    required this.id,
    required this.body,
    required this.sourceApp,
    required this.receivedAt,
    this.reviewReason,
  });
  final String id, body, sourceApp;
  final String? reviewReason;
  final DateTime receivedAt;
  factory PaymentNotification.fromMap(Map<String, Object?> map) =>
      PaymentNotification(
        id: map['id'] as String,
        reviewReason: map['reason'] as String?,
        body: map['body'] as String,
        sourceApp: map['source_app'] as String,
        receivedAt: DateTime.fromMillisecondsSinceEpoch(
          map['received_ms'] as int,
        ),
      );
}

/// A suggestion, never a committed transaction. All fields remain editable.
class PaymentNotificationDraft {
  const PaymentNotificationDraft({
    required this.amount,
    required this.title,
    required this.date,
    required this.paymentMethod,
    required this.kind,
    required this.warnings,
  });
  final int? amount;
  final LedgerKind kind;
  final String title;
  final DateTime date;
  final String paymentMethod;
  final List<String> warnings;
  LedgerEntry asEntry(String id) => LedgerEntry(
    id: id,
    kind: kind,
    amount: amount ?? 0,
    title: title,
    date: date,
    category: '기타',
    paymentMethod: paymentMethod,
    source: 'notification',
  );
}

class PaymentNotificationParser {
  static PaymentNotificationDraft parse(
    String text, {
    required DateTime receivedAt,
  }) {
    final warnings = <String>[];
    final body = text.replaceAll('\r\n', '\n').trim();
    final foreign = RegExp(
      r'\b(?:USD|JPY|EUR|CNY|GBP)\b|\$|달러|유로|엔화|외화|해외',
      caseSensitive: false,
    ).hasMatch(body);
    final reversed = RegExp(r'취소|환불|거절|실패|승인불가').hasMatch(body);
    final billing = RegExp(r'결제예정|결제 예정|청구|카드대금|카드 대금|자동이체').hasMatch(body);
    if (foreign) warnings.add('외화·해외 알림은 원화 확정 금액을 직접 입력해 주세요.');
    if (reversed) warnings.add('취소·환불·거절 알림이에요. 새 지출로 저장하기 전에 기존 내역을 확인해 주세요.');
    if (billing) warnings.add('청구·이체 알림일 수 있어요. 카드 사용 내역과 중복되지 않는지 확인해 주세요.');
    final monetary = RegExp(
      r'(?<![\d.,-])(?:(?:₩|KRW)\s*((?:\d{1,3}(?:,\d{3})+|\d+))(?![\d.,])|((?:\d{1,3}(?:,\d{3})+|\d+))(?![\d.,])\s*원)',
      caseSensitive: false,
    );
    final promotional = RegExp(r'캐시백|이벤트|혜택|최대\s*\d|인증번호|확인코드|결제하면|결제\s*시')
        .hasMatch(body);
    if (promotional) warnings.add('안내·광고 문구일 수 있어요. 실제 사용 내역인지 확인해 주세요.');
    final matches = monetary.allMatches(body).where((match) {
      final prefix = body.substring(0, match.start).split('\n').last;
      final recent = prefix.length > 18
          ? prefix.substring(prefix.length - 18)
          : prefix;
      return !RegExp(r'잔액|누적|한도|예정|가용|실적|총액|합계|월간|월별|[-−]\s*$')
          .hasMatch(recent);
    }).toList();
    int? amount;
    if (!foreign &&
        !reversed &&
        !billing &&
        !promotional &&
        matches.length == 1) {
      final value = int.tryParse(
        (matches.single.group(1) ?? matches.single.group(2))!.replaceAll(
          ',',
          '',
        ),
      );
      if (value != null && value > 0 && value <= 999999999999) amount = value;
    }
    if (amount == null) warnings.add('사용 금액을 확정하지 못했어요. 금액을 직접 확인해 주세요.');

    var date = receivedAt;
    final dateMatch = RegExp(
      r'(?:(20\d{2})[./-])?(\d{1,2})[./-](\d{1,2})(?:\s+(\d{1,2}):(\d{2}))?',
    ).firstMatch(body);
    if (dateMatch != null) {
      final year = int.tryParse(dateMatch.group(1) ?? '');
      final month = int.parse(dateMatch.group(2)!);
      final day = int.parse(dateMatch.group(3)!);
      final hour = int.tryParse(dateMatch.group(4) ?? '') ?? 0;
      final minute = int.tryParse(dateMatch.group(5) ?? '') ?? 0;
      final candidates =
          [
                for (final y
                    in year == null
                        ? [
                            receivedAt.year - 1,
                            receivedAt.year,
                            receivedAt.year + 1,
                          ]
                        : [year])
                  DateTime(y, month, day, hour, minute),
              ]
              .where(
                (d) =>
                    d.month == month &&
                    d.day == day &&
                    d.hour == hour &&
                    d.minute == minute,
              )
              .toList()
            ..sort(
              (a, b) => a
                  .difference(receivedAt)
                  .abs()
                  .compareTo(b.difference(receivedAt).abs()),
            );
      if (candidates.isNotEmpty) {
        date = candidates.first;
      } else {
        warnings.add('날짜 형식을 확인해 주세요. 수신 날짜로 채웠어요.');
      }
    } else {
      warnings.add('알림에 결제 날짜가 없어 수신 날짜로 채웠어요.');
    }

    final issuer = RegExp(
      r'(?:KB국민|국민|신한|삼성|현대|롯데|우리|하나|NH농협|농협|BC|비씨|IBK|기업|카카오|케이뱅크|토스)(?:\s*(?:은행|카드|뱅크|페이))?',
      caseSensitive: false,
    );
    final explicit = RegExp(r'(?:가맹점|사용처|거래처)\s*[:：]\s*([^\n]+)')
        .firstMatch(body);
    final candidates = <String>[];
    if (explicit != null) candidates.add(explicit.group(1)!.trim());
    for (var line in body.split('\n')) {
      line = line.trim();
      if (line.isEmpty ||
          line.startsWith('[') ||
          RegExp(r'카드.{0,20}(?:승인|[0-9*]{3})').hasMatch(line) ||
          RegExp(r'잔액|누적|한도|실적|결제예정|청구|사용가능|계좌|출금|입금|예금주').hasMatch(line) ||
          (issuer.hasMatch(line) &&
              RegExp(r'카드|은행|승인|\d{3,}|뱅크|페이').hasMatch(line))) {
        continue;
      }
      line = line
          .replaceAll(monetary, ' ')
          .replaceAll(RegExp(r'(?:(?:20\d{2})[./-])?\d{1,2}[./-]\d{1,2}'), ' ')
          .replaceAll(RegExp(r'\d{1,2}:\d{2}(?::\d{2})?'), ' ')
          .replaceAll(RegExp(r'일시불|\d+\s*개월|할부|국내|승인|체크|결제|사용|금액\s*[:：]?'), ' ')
          .replaceAll(RegExp(r'\S{1,12}님|[가-힣*]{2,6}\s*(?:고객|회원)'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (line.isEmpty ||
          RegExp(r'^[\d\s*#()\-]+$').hasMatch(line) ||
          RegExp(r'^[가-힣*]{1,8}\*+[가-힣*]*$').hasMatch(line)) {
        continue;
      }
      if (!candidates.contains(line)) candidates.add(line);
    }
    var title =
        explicit?.group(1)?.trim() ??
        (candidates.length == 1 ? candidates.single : '');
    if (title.length > 80) title = '';
    if (title.isEmpty) warnings.add('사용처를 확정하지 못했어요. 내역을 직접 입력해 주세요.');
    return PaymentNotificationDraft(
      amount: amount,
      kind: body.contains('입금') && !body.contains('출금') && !body.contains('승인')
          ? LedgerKind.income
          : LedgerKind.expense,
      title: title,
      date: date,
      paymentMethod: RegExp(r'출금|입금|이체|계좌').hasMatch(body) ? '계좌이체' : '카드',
      warnings: warnings,
    );
  }
}
