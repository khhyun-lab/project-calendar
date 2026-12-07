import Foundation
import AppIntents
import SQLite3
import CryptoKit

// Runs in App Intents without starting Flutter or opening the app.
@available(iOS 16.0, *)
struct ImportPaymentNotificationIntent: AppIntent {
  static var title: LocalizedStringResource = "결제 자동 기록"
  static var description = IntentDescription("카드 승인 문자나 은행·카드사 앱 알림에서 명확한 원화 결제를 즉시 저장합니다. 문자와 앱 알림으로 같은 결제가 두 번 와도 한 번만 기록하고, 불확실한 문구와 취소·환불은 확인 대기로 남깁니다.")
  static var openAppWhenRun = false
  @Parameter(title: "문자·알림 내용") var notificationText: String
  @Parameter(title: "보낸 곳", default: "결제 알림") var sourceApp: String
  @Parameter(title: "알림 식별자 (선택)", default: "") var notificationIdentifier: String
  @Parameter(title: "알림 수신 시각 (선택)") var receivedAt: Date?

  func perform() async throws -> some IntentResult {
    let body = notificationText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty, body.utf16.count <= 5000, sourceApp.utf16.count <= 80,
          notificationIdentifier.utf16.count <= 500 else { throw PaymentImportError.invalidInput }
    // Part of the lifetime pass. Flutter keeps this flag current.
    guard UserDefaults.standard.bool(forKey: "flutter.aios.pro.v1") else { return .result() }
    try PaymentAutomationDatabase.receive(body: body, source: sourceApp,
      identifier: notificationIdentifier, receivedAt: receivedAt)
    return .result()
  }
}

@available(iOS 16.0, *)
struct AIOSPaymentShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(intent: ImportPaymentNotificationIntent(),
      phrases: ["\(.applicationName)에 결제 자동 기록", "\(.applicationName) 결제 기록"],
      shortTitle: "결제 자동 기록", systemImageName: "creditcard")
  }
}

private enum PaymentImportError: LocalizedError {
  case invalidInput, saveFailed
  var errorDescription: String? {
    switch self {
    case .invalidInput: return "알림 문구는 비어 있지 않은 5,000자 이내의 텍스트로 전달해 주세요."
    case .saveFailed: return "기록하지 못했어요. AIOS 앱에서 다시 시도해 주세요."
    }
  }
}

struct AutomaticPayment {
  let amount: Int64
  let title: String
  let date: Date
  let paymentMethod: String
}

/// Automatic recording deliberately accepts fewer formats than the editable
/// Dart suggestion parser. Unknown formats go to the inbox, never a guessed sum.
enum AutomaticPaymentParser {
  static func matches(_ pattern: String, _ text: String) -> [NSTextCheckingResult] {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
  }
  static func has(_ pattern: String, _ text: String) -> Bool { !matches(pattern, text).isEmpty }
  static func replace(_ pattern: String, _ text: String, with value: String = " ") -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
    return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: value)
  }
  static func group(_ match: NSTextCheckingResult, _ index: Int, _ text: String) -> String? {
    let range = match.range(at: index)
    return range.location == NSNotFound ? nil : (text as NSString).substring(with: range)
  }
  static let money = #"(?<![\d.,\-−])(?:(?:₩|KRW)\s*((?:\d{1,3}(?:,\d{3})+|\d+))(?![\d.,])(?:\s*원)?|((?:\d{1,3}(?:,\d{3})+|\d+))(?![\d.,])\s*원)"#
  static let datePattern = #"(?<!\d)(?:(20\d{2})[./-])?(\d{1,2})[./-](\d{1,2})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?(?!\d)"#

  /// Message automations hand over every matching text. Ones that are not
  /// about a payment at all (ads, chats, verification codes) are dropped
  /// instead of piling up for review.
  static func looksLikePayment(_ text: String) -> Bool {
    has(#"승인|결제|사용|출금|이체"#, text) && !matches(money, text).isEmpty
      && !has(#"\(광고\)|무료\s*(?:수신)?거부|수신\s*거부|인증\s*번호"#, text)
  }

  static func parse(_ raw: String, receivedAt: Date) -> AutomaticPayment? {
    let text = raw.replacingOccurrences(of: "\r\n", with: "\n")
    guard !has(#"취소|환불|거절|실패|미승인|승인불가|예정|청구|카드\s*대금|자동이체|\b(?:USD|JPY|EUR|CNY|GBP)\b|\$|달러|유로|외화|해외|캐시백|이벤트|혜택|인증|가승인|결제하면|결제\s*시"#, text),
          has(#"승인|결제|체크\s*사용|사용금액|출금|\s사용(?:\n|$)"#, text) else { return nil }
    // Transfers between accounts and card-bill withdrawals aren't purchases.
    if has(#"출금|이체"#, text) && !has(#"(?:가맹점|사용처)\s*[:：]"#, text) { return nil }
    let amounts = matches(money, text).filter { match in
      let before = (text as NSString).substring(to: match.range.location)
      let line = before.components(separatedBy: "\n").last ?? ""
      return !has(#"잔액|누적|한도|예정|가용|실적|총액|합계|월간|월별|[-−]\s*$"#, String(line.suffix(18)))
    }
    guard amounts.count == 1,
          let rawAmount = group(amounts[0], 1, text) ?? group(amounts[0], 2, text),
          let amount = Int64(rawAmount.replacingOccurrences(of: ",", with: "")),
          amount > 0, amount <= 999_999_999_999 else { return nil }

    var date = receivedAt
    let calendar = Calendar(identifier: .gregorian)
    let dates = matches(datePattern, text)
    guard dates.count <= 1 else { return nil }
    if let match = dates.first {
      guard let month = group(match, 2, text).flatMap(Int.init),
            let day = group(match, 3, text).flatMap(Int.init) else { return nil }
      let year = group(match, 1, text).flatMap(Int.init)
      let hour = group(match, 4, text).flatMap(Int.init) ?? 0
      let minute = group(match, 5, text).flatMap(Int.init) ?? 0
      let second = group(match, 6, text).flatMap(Int.init) ?? 0
      let currentYear = calendar.component(.year, from: receivedAt)
      let years = year.map { [$0] } ?? [currentYear - 1, currentYear, currentYear + 1]
      let candidates = years.compactMap { y -> Date? in
        let parts = DateComponents(year: y, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let candidate = calendar.date(from: parts) else { return nil }
        let roundtrip = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: candidate)
        guard roundtrip.year == y, roundtrip.month == month, roundtrip.day == day,
              roundtrip.hour == hour, roundtrip.minute == minute, roundtrip.second == second else { return nil }
        return candidate
      }.sorted { abs($0.timeIntervalSince(receivedAt)) < abs($1.timeIntervalSince(receivedAt)) }
      guard let nearest = candidates.first,
            nearest.timeIntervalSince(receivedAt) <= 3600,
            nearest.timeIntervalSince(receivedAt) >= -48 * 3600 else { return nil }
      date = nearest
    }

    let explicit = matches(#"(?:가맹점|사용처|거래처)\s*[:：]\s*([^\n]+)"#, text)
    var names = [String]()
    if explicit.count == 1, let value = group(explicit[0], 1, text) { names = [value] }
    else if explicit.count > 1 { return nil }
    else {
      // A single-line receipt may put the merchant after an explicit payment
      // term. Only accept that delimited suffix, not arbitrary trailing text.
      let amountEnd = amounts[0].range.location + amounts[0].range.length
      let sameLineTail = (text as NSString).substring(from: amountEnd).components(separatedBy: "\n").first ?? ""
      if let term = matches(#"(?:일시불|할부\s*\d+\s*개월|\d+\s*개월\s*할부)\s*[:：]?\s*(.+)"#, sameLineTail).first,
         let suffix = group(term, 1, sameLineTail) {
        let stripped = replace(#"(?:누적|잔액|한도|승인번호).*$"#, suffix, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        // "12,300원(일시불)" leaves only ")" behind; that is not a merchant.
        if has(#"[가-힣A-Za-z]"#, stripped) && !has(#"[0-9*]{3}|\d+\s*원|님|\d{1,2}:\d{2}"#, stripped) {
          names = [stripped]
        }
      }
      for original in text.components(separatedBy: "\n") {
        let line = original.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty || line.hasPrefix("[") || has(#"잔액|누적|한도|실적|청구|사용가능|계좌|출금|입금|예금주|카드.{0,20}(?:승인|[0-9*]{3})|[(\[]\s*[0-9*]{3,4}\s*[)\]]"#, line) { continue }
        if has(#"^(?:KB국민|국민|신한|삼성|현대|롯데|우리|하나|NH농협|농협|BC|비씨|IBK|기업|카카오|케이뱅크|토스)?\s*(?:카드|은행|뱅크|페이)(?:\s*알림)?$"#, line) { continue }
        var name = replace(money, line)
        name = replace(datePattern, name)
        name = replace(#"\d{1,2}:\d{2}(?::\d{2})?"#, name)
        name = replace(#"일시불|\d+\s*개월|할부|국내|승인|체크|결제\s*완료|결제|사용금액|금액\s*[:：]?|\s사용$"#, name)
        name = replace(#"\S{1,12}님|[가-힣*]{2,6}\s*(?:고객|회원)"#, name)
        name = replace(#"\s+"#, name).trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || has(#"^[\d\s*#()\-]+$|^[가-힣*]{1,8}\*+[가-힣*]*$"#, name) { continue }
        if !names.contains(name) { names.append(name) }
      }
    }
    guard names.count == 1 else { return nil }
    let title = names[0].trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, title.count <= 80,
          !has(#"\d+\s*원|잔액|누적|\d{2}:\d{2}|https?://|\*{2}|승인번호|가맹점번호"#, title) else { return nil }
    return AutomaticPayment(amount: amount, title: title, date: date,
      paymentMethod: has(#"출금|이체|계좌"#, text) ? "계좌이체" : "카드")
  }
}

enum PaymentAutomationDatabase {
  /// A card purchase often arrives twice: as an SMS and as the card app's
  /// push. Same amount within this window from a different channel is one
  /// purchase.
  static let twinWindowMs: Int64 = 5 * 60 * 1000

  /// "sms" for carrier messages, otherwise the sending app.
  static func channel(body: String, source: String) -> String {
    if AutomaticPaymentParser.has(#"Web\s*발신|국외\s*발신|국제\s*발신"#, body)
        || AutomaticPaymentParser.has(#"^(?:문자|메시지|SMS|MMS)$"#, source.trimmingCharacters(in: .whitespaces)) {
      return "sms"
    }
    return "app:" + source.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Keeps whichever merchant name says more, when one contains the other
  /// ("스타벅스강남" vs "스타벅스 강남점"); otherwise the first stays.
  static func betterTitle(_ existing: String, _ incoming: String) -> String {
    let a = existing.replacingOccurrences(of: " ", with: "")
    let b = incoming.replacingOccurrences(of: " ", with: "")
    guard a != b, a.contains(b) || b.contains(a) else { return existing }
    return b.count > a.count ? incoming : existing
  }

  static func receive(body: String, source: String, identifier: String, receivedAt: Date?,
                      path: String? = nil) throws {
    let file: String
    if let path { file = path } else {
      let support = try FileManager.default.url(for: .applicationSupportDirectory,
        in: .userDomainMask, appropriateFor: nil, create: true)
      let directory = support.appendingPathComponent("AIOS", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      file = directory.appendingPathComponent("ledger.sqlite").path
    }
    var database: OpaquePointer?
    guard sqlite3_open_v2(file, &database,
      SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
      if database != nil { sqlite3_close(database) }
      throw PaymentImportError.saveFailed
    }
    defer { sqlite3_close(database) }
    sqlite3_busy_timeout(database, 5000)
    func execute(_ sql: String) throws {
      guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else { throw PaymentImportError.saveFailed }
    }
    try execute("BEGIN IMMEDIATE")
    var committed = false
    defer { if !committed { try? execute("ROLLBACK") } }
    try execute("""
      CREATE TABLE IF NOT EXISTS ledger_entries (
        id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL CHECK(kind IN ('expense','income')),
        amount INTEGER NOT NULL CHECK(amount > 0 AND amount <= 999999999999),
        title TEXT NOT NULL, date_ms INTEGER NOT NULL, category TEXT NOT NULL,
        payment_method TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', source TEXT NOT NULL DEFAULT 'manual'
      )
      """)
    try execute("""
      CREATE TABLE IF NOT EXISTS payment_inbox (
        id TEXT PRIMARY KEY NOT NULL, body TEXT NOT NULL, source_app TEXT NOT NULL,
        received_ms INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'pending',
        fingerprint TEXT, reason TEXT
      )
      """)
    var columns = [String]()
    var info: OpaquePointer?
    guard sqlite3_prepare_v2(database, "PRAGMA table_info(payment_inbox)", -1, &info, nil) == SQLITE_OK else { throw PaymentImportError.saveFailed }
    while sqlite3_step(info) == SQLITE_ROW {
      if let pointer = sqlite3_column_text(info, 1) { columns.append(String(cString: pointer)) }
    }
    sqlite3_finalize(info)
    if !columns.contains("fingerprint") { try execute("ALTER TABLE payment_inbox ADD COLUMN fingerprint TEXT") }
    if !columns.contains("reason") { try execute("ALTER TABLE payment_inbox ADD COLUMN reason TEXT") }
    if !columns.contains("channel") { try execute("ALTER TABLE payment_inbox ADD COLUMN channel TEXT") }
    try execute("CREATE INDEX IF NOT EXISTS payment_fingerprint ON payment_inbox(fingerprint, received_ms)")
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    func statement(_ sql: String, _ values: [String]) throws -> OpaquePointer {
      var pointer: OpaquePointer?
      guard sqlite3_prepare_v2(database, sql, -1, &pointer, nil) == SQLITE_OK, let pointer else { throw PaymentImportError.saveFailed }
      for (index, value) in values.enumerated() {
        let code = value.withCString { sqlite3_bind_text(pointer, Int32(index + 1), $0, -1, transient) }
        if code != SQLITE_OK { sqlite3_finalize(pointer); throw PaymentImportError.saveFailed }
      }
      return pointer
    }
    func digest(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
    let cleanSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalized = AutomaticPaymentParser.replace(#"\s+"#, body).trimmingCharacters(in: .whitespacesAndNewlines)
    let fingerprint = digest(normalized)
    let received = receivedAt ?? Date()
    guard abs(received.timeIntervalSinceNow) < 7 * 24 * 3600 else { throw PaymentImportError.invalidInput }
    let ms = Int64(received.timeIntervalSince1970 * 1000)
    let key = identifier.isEmpty ? receivedAt.map { "received:\(Int64($0.timeIntervalSince1970 * 1000)):\(fingerprint)" } : identifier
    let id = key.map { digest(cleanSource + "\n" + $0) } ?? UUID().uuidString
    let exists = try statement("SELECT id FROM payment_inbox WHERE id = ?", [id])
    let known = sqlite3_step(exists) == SQLITE_ROW
    sqlite3_finalize(exists)
    if known { try execute("COMMIT"); committed = true; return }

    let parsed = AutomaticPaymentParser.parse(body, receivedAt: received)
    let channel = Self.channel(body: body, source: cleanSource)
    func record(_ status: String, _ reason: String, keepBody: Bool) throws {
      let receipt = try statement("INSERT INTO payment_inbox (id,body,source_app,received_ms,status,fingerprint,reason,channel) VALUES (?,?,?,?,?,?,?,?)",
        [id, keepBody ? body : "", cleanSource.isEmpty ? "결제 알림" : cleanSource, String(ms), status, fingerprint, reason, channel])
      let ok = sqlite3_step(receipt) == SQLITE_DONE
      sqlite3_finalize(receipt)
      guard ok else { throw PaymentImportError.saveFailed }
    }
    // A repeated unkeyed text could be a retry OR another real payment. Keep
    // the second event for review instead of adding or discarding it blindly.
    let repeatWindow: Int64 = AutomaticPaymentParser.matches(AutomaticPaymentParser.datePattern, body).isEmpty ? 90000 : 48 * 3600 * 1000
    let repeated = try statement("SELECT id FROM payment_inbox WHERE fingerprint = ? AND received_ms BETWEEN ? AND ? LIMIT 1",
      [fingerprint, String(ms - repeatWindow), String(ms + repeatWindow)])
    var duplicateCandidate = sqlite3_step(repeated) == SQLITE_ROW
    sqlite3_finalize(repeated)
    if let payment = parsed, !duplicateCandidate {
      // The same purchase can arrive by SMS and by the card app, each naming
      // the merchant a little differently. Same amount, close in time, from
      // a different channel: one purchase. From the same channel it may be a
      // real second payment, so it waits for review instead.
      let dateMs = Int64(payment.date.timeIntervalSince1970 * 1000)
      let near = try statement("""
        SELECT e.id, e.title, e.source, p.channel FROM ledger_entries e
        LEFT JOIN payment_inbox p ON e.id = 'notification:' || p.id
        WHERE e.kind = 'expense' AND e.amount = ? AND e.date_ms BETWEEN ? AND ?
        ORDER BY ABS(e.date_ms - ?) LIMIT 5
        """, [String(payment.amount), String(dateMs - twinWindowMs), String(dateMs + twinWindowMs), String(dateMs)])
      var twin: (id: String, title: String)?
      while sqlite3_step(near) == SQLITE_ROW {
        let entryId = sqlite3_column_text(near, 0).map { String(cString: $0) } ?? ""
        let title = sqlite3_column_text(near, 1).map { String(cString: $0) } ?? ""
        let entrySource = sqlite3_column_text(near, 2).map { String(cString: $0) } ?? ""
        let entryChannel = sqlite3_column_text(near, 3).map { String(cString: $0) }
        if twin == nil, entrySource == "notification_auto", let entryChannel, entryChannel != channel {
          twin = (entryId, title)
        } else {
          duplicateCandidate = true
        }
      }
      sqlite3_finalize(near)
      if let twin, !duplicateCandidate {
        let title = betterTitle(twin.title, payment.title)
        if title != twin.title {
          let rename = try statement("UPDATE ledger_entries SET title = ? WHERE id = ?", [title, twin.id])
          let ok = sqlite3_step(rename) == SQLITE_DONE
          sqlite3_finalize(rename)
          guard ok else { throw PaymentImportError.saveFailed }
        }
        try record("merged", "", keepBody: false)
        try execute("COMMIT")
        committed = true
        return
      }
    }
    if parsed == nil && !AutomaticPaymentParser.looksLikePayment(body) {
      try record("ignored", "", keepBody: false)
      try execute("COMMIT")
      committed = true
      return
    }
    let autoSave = parsed != nil && !duplicateCandidate
    let status = autoSave ? "auto_saved" : "pending"
    let reason = duplicateCandidate ? "같은 금액이 방금 기록됐어요. 두 번 결제한 게 맞는지 확인해 주세요." : "금액·사용처·거래 상태를 확정하지 못했어요. 내용을 확인해 주세요."
    try record(status, autoSave ? "" : reason, keepBody: !autoSave)
    if let payment = parsed, autoSave {
      let insert = try statement("INSERT INTO ledger_entries (id,kind,amount,title,date_ms,category,payment_method,note,source) VALUES (?,'expense',?,?,?,'기타',?,'','notification_auto')",
        ["notification:\(id)", String(payment.amount), payment.title, String(Int64(payment.date.timeIntervalSince1970 * 1000)), payment.paymentMethod])
      let saved = sqlite3_step(insert) == SQLITE_DONE
      sqlite3_finalize(insert)
      guard saved else { throw PaymentImportError.saveFailed }
    }
    try execute("COMMIT")
    committed = true
  }
}
