import WidgetKit
import SwiftUI

// MARK: - Models

struct ScheduleItem: Identifiable, Decodable {
    var scheduleId: String? = nil
    var id: String {
        scheduleId ?? "\(title ?? "")-\(start ?? "")-\(end ?? "")-\(startMinutes ?? 0)-\(endMinutes ?? 0)"
    }
    enum CodingKeys: String, CodingKey {
        case scheduleId = "id"
        case title, displayText, start, end, startMinutes, endMinutes, color, isShift
    }
    var displayText: String? = nil
    let title: String?
    let start: String?
    let end: String?
    let startMinutes: Int?
    let endMinutes: Int?
    let color: Int?
    let isShift: Bool?
}

struct MonthCalendarData: Decodable {
    let year: Int
    let month: Int
    let daysInMonth: Int
    let firstWeekday: Int
    let todayDay: Int
    let scheduledDays: [Int]
    let shiftDays: [Int]

    static var placeholder: MonthCalendarData {
        let now = Date()
        let cal = Calendar.current
        let year = cal.component(.year, from: now)
        let month = cal.component(.month, from: now)
        let day = cal.component(.day, from: now)
        return MonthCalendarData(
            year: year,
            month: month,
            daysInMonth: cal.range(of: .day, in: .month, for: now)?.count ?? 30,
            firstWeekday: (cal.component(.weekday, from: cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? now) - 1),
            todayDay: day,
            scheduledDays: [day],
            shiftDays: []
        )
    }
}

extension Color {
    init(argb: Int) {
        let a = Double((argb >> 24) & 0xFF) / 255.0
        let r = Double((argb >> 16) & 0xFF) / 255.0
        let g = Double((argb >> 8) & 0xFF) / 255.0
        let b = Double(argb & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a > 0 ? a : 1.0)
    }
}

/// What each size shows, chosen in the app (설정 > 홈 화면 위젯).
struct WidgetConfig: Decodable {
    var medium = "twoDay"
    var large = "dial"
    var extraLarge = "dialList"
    var hideFinished = true

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        medium = (try? c.decode(String.self, forKey: .medium)) ?? medium
        large = (try? c.decode(String.self, forKey: .large)) ?? large
        extraLarge = (try? c.decode(String.self, forKey: .extraLarge)) ?? extraLarge
        hideFinished = (try? c.decode(Bool.self, forKey: .hideFinished)) ?? hideFinished
    }
    enum CodingKeys: String, CodingKey { case medium, large, extraLarge, hideFinished }

    static func stored() -> WidgetConfig {
        guard let text = UserDefaults(suiteName: "group.com.today_schedule")?.string(forKey: "widget_config_v1"),
              let data = text.data(using: .utf8),
              let config = try? JSONDecoder().decode(WidgetConfig.self, from: data) else { return WidgetConfig() }
        return config
    }
}

// MARK: - Timeline Provider

// Persisted by Flutter using absolute timestamps; no cached "today" or clock.
struct StoredWidgetEvent: Decodable {
    let id: String
    let title: String
    let displayText: String?
    let startEpoch: Double
    let endEpoch: Double
    let color: Int
    let isShift: Bool
}

struct WidgetSnapshotBuilder {
    var calendar = Calendar.current

    var config = WidgetConfig()

    func entry(at date: Date, events: [StoredWidgetEvent]) -> SimpleEntry {
        let day = calendar.startOfDay(for: date)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day)!
        func clock(_ date: Date) -> String {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
        func minutes(_ date: Date) -> Int {
            if date <= day { return 0 }
            if date >= nextDay { return 1440 }
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
        let valid = events.filter { $0.endEpoch > $0.startEpoch }
        let today = valid.filter {
            $0.startEpoch < nextDay.timeIntervalSince1970 && $0.endEpoch > day.timeIntervalSince1970
        }.sorted { $0.startEpoch == $1.startEpoch ? $0.id < $1.id : $0.startEpoch < $1.startEpoch }
        let schedules = today.map { event in
            ScheduleItem(scheduleId: event.id, displayText: event.displayText,
                title: event.title,
                start: clock(Date(timeIntervalSince1970: event.startEpoch)),
                end: clock(Date(timeIntervalSince1970: event.endEpoch)),
                startMinutes: minutes(Date(timeIntervalSince1970: event.startEpoch)),
                endMinutes: minutes(Date(timeIntervalSince1970: event.endEpoch)),
                color: event.color, isShift: event.isShift)
        }
        // Tomorrow: what starts then, plus all-day items covering it. A night
        // shift that began today is already in today's list.
        let dayAfter = calendar.date(byAdding: .day, value: 1, to: nextDay)!
        let tomorrowStart = nextDay.timeIntervalSince1970, tomorrowEnd = dayAfter.timeIntervalSince1970
        let tomorrow = valid.filter {
            ($0.startEpoch >= tomorrowStart && $0.startEpoch < tomorrowEnd)
                || ($0.startEpoch <= tomorrowStart && $0.endEpoch >= tomorrowEnd)
        }.sorted { $0.startEpoch == $1.startEpoch ? $0.id < $1.id : $0.startEpoch < $1.startEpoch }
            .map { event in
                ScheduleItem(scheduleId: event.id, displayText: event.displayText, title: event.title,
                    start: clock(Date(timeIntervalSince1970: event.startEpoch)),
                    end: clock(Date(timeIntervalSince1970: event.endEpoch)),
                    startMinutes: event.startEpoch <= tomorrowStart ? 0 : Int((event.startEpoch - tomorrowStart) / 60),
                    endMinutes: event.endEpoch >= tomorrowEnd ? 1440 : Int((event.endEpoch - tomorrowStart) / 60),
                    color: event.color, isShift: event.isShift)
            }
        let short = DateFormatter()
        short.calendar = calendar
        short.timeZone = calendar.timeZone
        short.locale = Locale(identifier: "ko_KR")
        short.dateFormat = "d일 (E)"
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let count = calendar.range(of: .day, in: .month, for: date)!.count
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        var scheduledDays: [Int] = [], shiftDays: [Int] = []
        for index in 0..<count {
            let start = calendar.date(byAdding: .day, value: index, to: first)!
            let end = calendar.date(byAdding: .day, value: 1, to: start)!
            let items = valid.filter { $0.startEpoch < end.timeIntervalSince1970 && $0.endEpoch > start.timeIntervalSince1970 }
            if !items.isEmpty { scheduledDays.append(index + 1) }
            if items.contains(where: { $0.isShift }) { shiftDays.append(index + 1) }
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 EEEE"
        return SimpleEntry(date: date, config: config, dateText: formatter.string(from: date),
            currentTimeText: clock(date), currentTimeMinutes: minutes(date),
            scheduleCount: schedules.count, schedules: schedules,
            tomorrow: tomorrow, todayLabel: short.string(from: day),
            tomorrowLabel: short.string(from: nextDay),
            monthData: MonthCalendarData(year: year, month: month, daysInMonth: count,
                firstWeekday: calendar.component(.weekday, from: first) - 1,
                todayDay: calendar.component(.day, from: date),
                scheduledDays: scheduledDays, shiftDays: shiftDays))
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        let cal = Calendar.current
        let day = cal.startOfDay(for: Date())
        let events = [("진료", 9, 12, 0xFF247C83), ("오후 근무", 14, 18, 0xFF5383CF), ("주간 근무", 33, 42, 0xFF5383CF)].enumerated().map { index, item in
            StoredWidgetEvent(id: "sample-\(index)", title: item.0, displayText: item.0,
                startEpoch: cal.date(byAdding: .hour, value: item.1, to: day)!.timeIntervalSince1970,
                endEpoch: cal.date(byAdding: .hour, value: item.2, to: day)!.timeIntervalSince1970,
                color: item.3, isShift: false)
        }
        return WidgetSnapshotBuilder().entry(at: Date(), events: events)
    }

    func storedEvents() -> [StoredWidgetEvent] {
        guard let text = UserDefaults(suiteName: "group.com.today_schedule")?.string(forKey: "widget_events_v2"),
              let data = text.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([StoredWidgetEvent].self, from: data)) ?? []
    }

    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> ()) {
        completion(context.isPreview ? placeholder(in: context) : WidgetSnapshotBuilder(config: .stored()).entry(at: Date(), events: storedEvents()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> ()) {
        let now = Date()
        let end = now.addingTimeInterval(12 * 3600)
        let events = storedEvents()
        // Precompute future entries: dates, remaining events and the hand progress
        // even when the app stays closed. Reload timing remains controlled by iOS.
        var instants: Set<Date> = [now]
        let quarter = floor(now.timeIntervalSince1970 / 900) * 900
        for index in 1...48 { instants.insert(Date(timeIntervalSince1970: quarter + Double(index) * 900)) }
        for event in events {
            for epoch in [event.startEpoch, event.endEpoch] {
                let date = Date(timeIntervalSince1970: epoch)
                if date > now && date < end { instants.insert(date) }
            }
        }
        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        if nextDay < end { instants.insert(nextDay) }
        let builder = WidgetSnapshotBuilder(config: .stored())
        let entries = instants.sorted().map { builder.entry(at: $0, events: events) }
        completion(Timeline(entries: entries, policy: .after(entries.last!.date)))
    }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
    let config: WidgetConfig
    let dateText: String
    let currentTimeText: String
    let currentTimeMinutes: Int
    let scheduleCount: Int
    let schedules: [ScheduleItem]
    let tomorrow: [ScheduleItem]
    let todayLabel: String
    let tomorrowLabel: String
    let monthData: MonthCalendarData
}

// MARK: - Arc Shape for 24-Hour Circular Dial

struct DialArcShape: Shape {
    let startMinutes: Int
    let endMinutes: Int
    let strokeWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = (min(rect.width, rect.height) - strokeWidth) / 2

        // 24시간: 0분 = 상단 (-90도)
        let startDeg = -90.0 + (Double(startMinutes) / 1440.0) * 360.0
        var endDeg = -90.0 + (Double(endMinutes) / 1440.0) * 360.0
        if endDeg <= startDeg {
            endDeg += 360.0
        }

        path.addArc(
            center: center,
            radius: radius,
            startAngle: Angle(degrees: startDeg),
            endAngle: Angle(degrees: endDeg),
            clockwise: false
        )
        return path
    }
}

// MARK: - Native Liquid Glass Widget Views

struct TodayScheduleWidgetEntryView : View {
    var entry: Provider.Entry
    @Environment(\.widgetFamily) var family

    private var layout: String {
        if #available(iOS 27.0, *), family == .systemExtraLargePortrait { return entry.config.extraLarge }
        return family == .systemLarge ? entry.config.large : entry.config.medium
    }

    var body: some View {
        Group {
            switch layout {
            case "today": NativeTodayView(entry: entry)
            case "dial" where family != .systemMedium: NativeLargeCircularDialView(entry: entry)
            case "dialList" where family == .systemMedium || family == .systemLarge:
                NativeDialListView(entry: entry)
            case "dialList": NativeDayAgendaView(entry: entry)
            default: NativeTwoDayView(entry: entry)
            }
        }
        // The month widget opens the calendar tab; the day widgets open 하루.
        // Every size is about the day now, so all open 하루.
        .widgetURL(URL(string: "aios://day"))
    }
}

// =============================================================================
// 1. 4x2: 오늘 | 내일
// =============================================================================
struct NativeTwoDayView: View {
    let entry: SimpleEntry
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NativeDayColumn(title: "오늘", label: entry.todayLabel,
                items: entry.todayItems,
                empty: entry.scheduleCount == 0 ? "일정 없음" : "남은 일정 없음",
                now: entry.currentTimeMinutes)
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 0.5)
            NativeDayColumn(title: "내일", label: entry.tomorrowLabel,
                items: entry.tomorrow, empty: "일정 없음", now: nil)
        }
        .padding(14)
    }
}

struct NativeDayColumn: View {
    let title: String
    let label: String
    let items: [ScheduleItem]
    let empty: String
    /// Minutes into today for the today column; nil for tomorrow.
    let now: Int?
    @Environment(\.widgetRenderingMode) private var renderingMode

    private func time(_ item: ScheduleItem) -> String {
        if item.startMinutes == 0 && item.endMinutes == 1440 && item.start == item.end { return "종일" }
        let range = "\(item.start ?? "")–\(item.end ?? "")"
        if let now, (item.startMinutes ?? 0) <= now, (item.endMinutes ?? 0) > now { return "진행 중 · ~\(item.end ?? "")" }
        return range
    }

    /// Wide spaces split the list into two columns.
    var columns = 1

    private func row(_ item: ScheduleItem) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(argb: item.color ?? 0xFF247C83))
                .frame(width: 3, height: 24)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title ?? "일정").font(.system(size: 12, weight: .semibold))
                Text(time(item)).font(.system(size: 10)).monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .opacity(now.map { (item.endMinutes ?? 0) <= $0 ? 0.45 : 1 } ?? 1)
    }

    var body: some View {
        GeometryReader { geometry in
            let fit = max(1, Int((geometry.size.height - 22) / 32))
            let capacity = fit * columns
            let shown = items.count > capacity ? max(1, capacity - 1) : capacity
            let visible = Array(items.prefix(shown))
            // One column while it fits; then balanced, so 4 items read 2 + 2.
            let slots = visible.count + (items.count > shown ? 1 : 0)
            let perColumn = slots <= fit ? fit : max(1, (slots + columns - 1) / columns)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(title).font(.system(size: 13, weight: .bold))
                        .foregroundStyle(now != nil && renderingMode != .accented ? Color.red : Color.primary)
                        .widgetAccentable()
                    Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                if items.isEmpty {
                    Text(empty).font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(0..<columns, id: \.self) { column in
                            let part = Array(visible.dropFirst(column * perColumn).prefix(perColumn))
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(part) { item in row(item) }
                                if column == columns - 1, items.count > shown {
                                    Text("+\(items.count - shown)개 더").font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
    }
}

/// Today only, one column.
struct NativeTodayView: View {
    let entry: SimpleEntry
    var body: some View {
        NativeDayColumn(title: "오늘", label: entry.todayLabel, items: entry.todayItems,
            empty: entry.scheduleCount == 0 ? "일정 없음" : "남은 일정 없음",
            now: entry.currentTimeMinutes, columns: 2)
            .padding(14)
    }
}

/// The day disk with today's list beside it.
struct NativeDialListView: View {
    let entry: SimpleEntry
    var body: some View {
        GeometryReader { geometry in
            let list = NativeDayColumn(title: "오늘", label: entry.todayLabel, items: entry.todayItems,
                empty: entry.scheduleCount == 0 ? "일정 없음" : "남은 일정 없음",
                now: entry.currentTimeMinutes, columns: geometry.size.height > 200 ? 2 : 1)
            if geometry.size.height > 200 {
                // Square: the disk on top, two rows of the list below.
                VStack(spacing: 8) {
                    NativeDayDisk(entry: entry, inset: 34).frame(maxHeight: .infinity)
                    list.frame(height: 96)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    NativeDayDisk(entry: entry, inset: 26)
                        .frame(width: min(geometry.size.height, geometry.size.width * 0.5))
                    list
                }
            }
        }
        .padding(14)
    }
}

// MARK: - Day disk and agenda

struct DialSegment: Identifiable {
    var id: String { "\(item.id)-\(start)-\(inner)" }
    let item: ScheduleItem
    let start: Int
    let end: Int
    let inner: Double
    let outer: Double
}

extension SimpleEntry {
    /// Today's list as the user set it: what is left, or the whole day.
    var todayItems: [ScheduleItem] {
        config.hideFinished ? schedules.filter { ($0.endMinutes ?? 0) > currentTimeMinutes } : schedules
    }
    var remainingSchedules: [ScheduleItem] {
        schedules.filter { ($0.endMinutes ?? 0) > currentTimeMinutes }
            .sorted {
                let leftActive = ($0.startMinutes ?? 0) <= currentTimeMinutes
                let rightActive = ($1.startMinutes ?? 0) <= currentTimeMinutes
                if leftActive != rightActive { return leftActive }
                if $0.startMinutes != $1.startMinutes { return ($0.startMinutes ?? 0) < ($1.startMinutes ?? 0) }
                return $0.id < $1.id
            }
    }
    var segments: [DialSegment] {
        let visible = schedules.filter { ($0.endMinutes ?? 0) > ($0.startMinutes ?? 0) }.sorted {
            let left = $0.startMinutes ?? 0, right = $1.startMinutes ?? 0
            if left != right { return left < right }
            let leftEnd = $0.endMinutes ?? 0, rightEnd = $1.endMinutes ?? 0
            if leftEnd != rightEnd { return leftEnd > rightEnd }
            return $0.id < $1.id
        }
        var groups: [[ScheduleItem]] = []
        var groupEnd = -1
        for item in visible {
            let start = item.startMinutes ?? 0, end = item.endMinutes ?? 0
            if groups.isEmpty || start >= groupEnd {
                groups.append([])
                groupEnd = end
            } else {
                groupEnd = max(groupEnd, end)
            }
            groups[groups.count - 1].append(item)
        }
        var result: [DialSegment] = []
        for group in groups {
            var laneEnds: [Int] = []
            var lanes: [Int] = []
            for item in group {
                let start = item.startMinutes ?? 0, end = item.endMinutes ?? 0
                if let lane = laneEnds.firstIndex(where: { $0 <= start }) {
                    laneEnds[lane] = end
                    lanes.append(lane)
                } else {
                    lanes.append(laneEnds.count)
                    laneEnds.append(end)
                }
            }
            for (index, item) in group.enumerated() {
                let count = Double(laneEnds.count)
                let lane = Double(laneEnds.count - 1 - lanes[index])
                let gap = count > 1 ? min(0.012, 0.12 / count) : 0
                result.append(DialSegment(item: item, start: item.startMinutes ?? 0, end: item.endMinutes ?? 0,
                    inner: lane / count + (lane > 0 ? gap / 2 : 0),
                    outer: (lane + 1) / count - (lane < count - 1 ? gap / 2 : 0)))
            }
        }
        return result
    }
}

struct DaySectorShape: Shape {
    let segment: DialSegment
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let start = Angle.degrees(-90 + Double(segment.start) / 1440 * 360)
        let end = Angle.degrees(-90 + Double(segment.end) / 1440 * 360)
        var path = Path()
        if segment.inner == 0 { path.move(to: center) }
        else {
            path.move(to: CGPoint(x: center.x + cos(start.radians) * radius * segment.inner,
                                  y: center.y + sin(start.radians) * radius * segment.inner))
        }
        path.addArc(center: center, radius: radius * segment.outer,
                    startAngle: start, endAngle: end, clockwise: false)
        if segment.inner > 0 {
            path.addArc(center: center, radius: radius * segment.inner,
                        startAngle: end, endAngle: start, clockwise: true)
        }
        path.closeSubpath()
        return path
    }
}

struct NativeDayDisk: View {
    let entry: SimpleEntry
    @Environment(\.colorScheme) private var colorScheme
    /// Room around the disk for the hour labels.
    var inset: CGFloat = 40
    @Environment(\.widgetRenderingMode) private var renderingMode
    var body: some View {
        GeometryReader { geometry in
            let side = max(0, min(geometry.size.width, geometry.size.height) - inset)
            let radius = side / 2
            ZStack {
                Circle().fill(.primary.opacity(0.045)).frame(width: side, height: side)
                ForEach(entry.segments) { segment in
                    DaySectorShape(segment: segment)
                        .fill(Color(argb: segment.item.color ?? 0xFF247C83).opacity(0.65))
                        .frame(width: side, height: side)
                        .widgetAccentable()
                }
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    let angle = -Double.pi / 2 + Double(hour) / 24 * 2 * Double.pi
                    Text(String(format: "%02d", hour))
                        .font(.system(size: 9, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.secondary)
                        .offset(x: cos(angle) * (radius + 13), y: sin(angle) * (radius + 13))
                }
                // Only user-entered display text appears on the disk; titles live in the agenda.
                ForEach(Array(entry.schedules.prefix(4))) { item in
                    if let text = item.displayText, !text.isEmpty,
                       let segment = entry.segments.filter({ $0.item.id == item.id }).max(by: { ($0.end - $0.start) < ($1.end - $1.start) }),
                       segment.end - segment.start >= 90, segment.outer - segment.inner >= 0.45 {
                        let angle = -Double.pi / 2 + Double(segment.start + segment.end) / 2880 * 2 * Double.pi
                        let distance = radius * (segment.inner + segment.outer) * 0.55
                        Text(text).font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.primary).lineLimit(1)
                            .frame(width: radius * 0.65)
                            .offset(x: cos(angle) * distance, y: sin(angle) * distance)
                    }
                }
                let angle = -Double.pi / 2 + Double(entry.currentTimeMinutes) / 1440 * 2 * Double.pi
                let hand = Path { path in
                    path.move(to: CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2))
                    path.addLine(to: CGPoint(x: geometry.size.width / 2 + cos(angle) * (radius + 3),
                                             y: geometry.size.height / 2 + sin(angle) * (radius + 3)))
                }
                // A halo in the background color keeps the hand visible over a red event.
                if renderingMode == .fullColor {
                    hand.stroke(colorScheme == .dark ? Color.black : Color.white,
                                style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                }
                hand
                .stroke(renderingMode == .accented ? Color.primary : Color(red: 0.82, green: 0.22, blue: 0.23),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("24시간 하루 일정, 오늘 일정 \(entry.scheduleCount)개")
    }
}

struct NativeDayHeader: View {
    let entry: SimpleEntry
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.dateText).font(.system(size: 15, weight: .semibold))
                Text(entry.scheduleCount == 0 ? "오늘 일정 없음" : "오늘 \(entry.scheduleCount)개 · 남은 일정 \(entry.remainingSchedules.count)개")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            Text(entry.date, style: .time).font(.system(size: 13, weight: .medium)).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.8)
    }
}

struct NativeAgendaRow: View {
    let item: ScheduleItem
    let now: Int
    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(argb: item.color ?? 0xFF247C83)).frame(width: 3, height: 28).widgetAccentable()
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title ?? "일정").font(.system(size: 14, weight: .medium)).lineLimit(1)
                Text("\(item.start ?? "")–\(item.end ?? "")")
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if (item.startMinutes ?? 0) <= now, (item.endMinutes ?? 0) > now {
                Text("진행 중").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
        }
    }
}

struct NativeLargeCircularDialView: View {
    let entry: SimpleEntry
    var body: some View {
        VStack(spacing: 4) {
            NativeDayHeader(entry: entry)
            NativeDayDisk(entry: entry).frame(maxHeight: .infinity)
            if let item = entry.remainingSchedules.first {
                NativeAgendaRow(item: item, now: entry.currentTimeMinutes)
            } else {
                Text(entry.scheduleCount == 0 ? "예정된 일정 없음" : "오늘 일정을 모두 마쳤어요")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .padding(16)
    }
}

struct NativeDayAgendaView: View {
    let entry: SimpleEntry
    var body: some View {
        GeometryReader { geometry in
            let rowLimit = geometry.size.height < 500 ? 3 : 4
            let list = entry.config.hideFinished ? entry.remainingSchedules : entry.schedules
            let items = Array(list.prefix(rowLimit))
            VStack(alignment: .leading, spacing: 12) {
                NativeDayHeader(entry: entry)
                NativeDayDisk(entry: entry)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(-1)
                Divider().opacity(0.3)
                HStack {
                    Text(entry.config.hideFinished ? "남은 일정" : "오늘 일정").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    if list.count > rowLimit {
                        Text("+\(list.count - rowLimit)개")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                if items.isEmpty {
                    Text(entry.scheduleCount == 0 ? "등록된 일정이 없어요" : "오늘 일정을 모두 마쳤어요")
                        .font(.system(size: 14)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                } else {
                    ForEach(items) { item in
                        NativeAgendaRow(item: item, now: entry.currentTimeMinutes)
                            .frame(minHeight: 36)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .padding(20)
    }
}

// MARK: - Widget Definition

struct TodayScheduleWidget: Widget {
    let kind: String = "TodayScheduleWidget"

    private var families: [WidgetFamily] {
        if #available(iOS 27.0, *) { return [.systemMedium, .systemLarge, .systemExtraLargePortrait] }
        return [.systemMedium, .systemLarge]
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            TodayScheduleWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    // WidgetKit replaces this removable background with the
                    // system glass in the Home Screen Clear/Tinted appearance.
                    // A material here cannot sample the Home Screen wallpaper.
                    Color(uiColor: .secondarySystemGroupedBackground)
                }
        }
        .configurationDisplayName("AIOS")
        .description("오늘·내일 일정과 하루 시간표")
        .supportedFamilies(families)
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}
