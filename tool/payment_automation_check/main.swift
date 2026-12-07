// Runs the iOS automatic payment code on the Mac:
//   tool/check_payment_automation.sh
import Foundation
import SQLite3

var failures = 0
func check(_ ok: Bool, _ name: String) {
  print((ok ? "ok   " : "FAIL ") + name)
  if !ok { failures += 1 }
}

let calendar = Calendar(identifier: .gregorian)
let now = calendar.date(bySettingHour: 12, minute: 35, second: 0, of: Date().addingTimeInterval(-86400))!

// Message dates follow `now`, so the 7 day receive window always holds.
let md = "\(calendar.component(.month, from: now))/\(calendar.component(.day, from: now))"

// MARK: parser

let samples: [(String, String, Int64?, String?)] = [
  ("신한 문자", "[Web발신]\n신한카드(1234)승인\n홍*동\n12,300원(일시불)\n\(md) 12:34\n스타벅스강남\n누적1,234,560원", 12300, "스타벅스강남"),
  ("국민 문자", "[Web발신]\nKB국민카드1*2*승인\n홍*동님\n8,500원 일시불\n\(md) 12:30\nGS25역삼점\n누적523,000원", 8500, "GS25역삼점"),
  ("앱 알림 가맹점 표기", "신한카드 승인\n12,300원 일시불\n가맹점: 스타벅스 강남점", 12300, "스타벅스 강남점"),
  ("체크카드 앱 알림", "카카오뱅크 체크카드 결제\n4,800원\n사용처: 메가커피 선릉", 4800, "메가커피 선릉"),
  ("체크카드 문자", "[Web발신]\nKB국민체크(1234)\n홍*동님\n\(md) 12:34\n4,800원\n메가커피선릉 사용", 4800, "메가커피선릉"),
  ("취소는 저장 안 함", "[Web발신]\n신한카드(1234)승인취소\n홍*동\n12,300원\n\(md) 12:40\n스타벅스강남", nil, nil),
  ("해외 결제는 확인", "[Web발신]\n삼성카드 해외승인\nUSD 12.00\nAMAZON", nil, nil),
  ("광고는 저장 안 함", "결제하면 최대 5,000원 캐시백 이벤트!", nil, nil),
]
for (name, text, amount, title) in samples {
  let parsed = AutomaticPaymentParser.parse(text, receivedAt: now)
  check(parsed?.amount == amount && parsed?.title == title,
        "\(name) → \(parsed.map { "\($0.amount) \($0.title)" } ?? "확인 대기")")
}

// MARK: SMS + app push for one purchase

let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aios-payment-\(UUID().uuidString)")
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: dir) }

func rows(_ path: String, _ sql: String) -> [[String]] {
  var db: OpaquePointer?
  sqlite3_open(path, &db)
  defer { sqlite3_close(db) }
  var stmt: OpaquePointer?
  sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
  defer { sqlite3_finalize(stmt) }
  var out = [[String]]()
  while sqlite3_step(stmt) == SQLITE_ROW {
    out.append((0..<sqlite3_column_count(stmt)).map { i in
      sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" })
  }
  return out
}
func fresh(_ name: String) -> String { dir.appendingPathComponent(name + ".sqlite").path }
func receive(_ path: String, _ body: String, _ source: String, _ id: String, minute: Int) {
  let at = calendar.date(byAdding: .minute, value: minute, to: now)!
  try! PaymentAutomationDatabase.receive(body: body, source: source, identifier: id,
    receivedAt: at, path: path)
}
let sms = samples[0].1
let push = samples[2].1
let pushNoDate = "신한카드 승인\n12,300원 일시불\n가맹점: 스타벅스 강남점"

do {
  let db = fresh("twin")
  receive(db, sms, "결제 알림", "sms-1", minute: 0)
  receive(db, push, "신한 SOL페이", "push-1", minute: 0)
  let entries = rows(db, "SELECT amount, title FROM ledger_entries")
  check(entries.count == 1, "문자+앱 알림 같은 결제 → 1건 (\(entries.count)건)")
  check(entries.first?[1] == "스타벅스 강남점", "더 자세한 이름으로 남김 → \(entries.first?[1] ?? "-")")
  check(rows(db, "SELECT id FROM payment_inbox WHERE status = 'pending'").isEmpty, "확인 대기에 남지 않음")
}
do {
  let db = fresh("twin-reverse")
  receive(db, pushNoDate, "신한 SOL페이", "push-1", minute: 0)
  receive(db, sms, "결제 알림", "sms-1", minute: 1)
  check(rows(db, "SELECT id FROM ledger_entries").count == 1, "앱 알림이 먼저 와도 1건")
}
do {
  let db = fresh("double")
  receive(db, sms, "결제 알림", "sms-1", minute: 0)
  receive(db, sms.replacingOccurrences(of: "12:34", with: "12:36"), "결제 알림", "sms-2", minute: 2)
  check(rows(db, "SELECT id FROM ledger_entries").count == 1, "같은 경로로 같은 금액 두 번 → 1건 저장")
  check(rows(db, "SELECT id FROM payment_inbox WHERE status = 'pending'").count == 1, "두 번째는 확인 대기")
}
do {
  let db = fresh("apart")
  receive(db, sms, "결제 알림", "sms-1", minute: 0)
  receive(db, push.replacingOccurrences(of: "12,300", with: "12,300"), "신한 SOL페이", "push-1", minute: 30)
  check(rows(db, "SELECT id FROM ledger_entries").count == 2, "30분 뒤 같은 금액은 다른 결제 → 2건")
}
do {
  let db = fresh("retry")
  receive(db, sms, "결제 알림", "sms-1", minute: 0)
  receive(db, sms, "결제 알림", "sms-1", minute: 0)
  check(rows(db, "SELECT id FROM payment_inbox").count == 1, "같은 알림 재전송은 무시")
}

do {
  let db = fresh("noise")
  receive(db, "[Web발신]\n(광고) 이번 주말 전 품목 30% 할인! 10,000원 쿠폰\n무료수신거부 080-000-0000", "결제 알림", "ad", minute: 0)
  receive(db, "[Web발신]\n인증번호 [123456]를 입력해 주세요", "결제 알림", "otp", minute: 0)
  receive(db, "[Web발신]\n신한카드(1234)승인취소\n홍*동\n12,300원\n\(md) 12:40\n스타벅스강남", "결제 알림", "cancel", minute: 0)
  check(rows(db, "SELECT id FROM payment_inbox WHERE status = 'ignored'").count == 2, "광고·인증번호 문자는 조용히 무시")
  check(rows(db, "SELECT id FROM payment_inbox WHERE status = 'pending'").count == 1, "승인취소는 확인 대기로 알려 줌")
  check(rows(db, "SELECT id FROM ledger_entries").isEmpty, "아무것도 저장 안 함")
}

print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
