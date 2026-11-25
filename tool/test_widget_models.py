"""Run assertions against the actual Swift widget model without starting WidgetKit."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'ios/TodayScheduleWidget/TodayScheduleWidget.swift').read_text()
def between(start, end):
    return source[source.index(start):source.index(end)]
model = 'import Foundation\n' + between('struct ScheduleItem:', 'extension Color')
model += between('struct StoredWidgetEvent:', 'struct Provider:')
model += between('struct SimpleEntry:', '// MARK: - Arc Shape')
model = model.replace(': TimelineEntry', '')
model += between('struct DialSegment:', 'struct DaySectorShape:')
checks = r'''
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
let builder = WidgetSnapshotBuilder(calendar: calendar)
func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}
let night = StoredWidgetEvent(id: "night", title: "야간 근무", displayText: "근무",
    startEpoch: date(31, 22).timeIntervalSince1970, endEpoch: date(32, 7).timeIntervalSince1970,
    color: 0xFF247C83, isShift: true)
let early = StoredWidgetEvent(id: "early", title: "진료", displayText: nil,
    startEpoch: date(31, 8).timeIntervalSince1970, endEpoch: date(31, 9).timeIntervalSince1970,
    color: 0xFF5383CF, isShift: false)
let overlap = StoredWidgetEvent(id: "overlap", title: "회의", displayText: nil,
    startEpoch: date(31, 23).timeIntervalSince1970, endEpoch: date(32, 1).timeIntervalSince1970,
    color: 0xFFF09A52, isShift: false)
let morning = builder.entry(at: date(31, 9), events: [night, early, overlap])
assert(morning.currentTimeMinutes == 540)
assert(morning.remainingSchedules.map { $0.id } == ["night", "overlap"])
let midnight = builder.entry(at: date(32, 0), events: [night, early, overlap])
assert(midnight.monthData.year == 2027 && midnight.monthData.month == 1 && midnight.monthData.todayDay == 1)
assert(midnight.currentTimeMinutes == 0 && midnight.currentTimeText == "00:00")
assert(midnight.schedules.first!.startMinutes == 0 && midnight.schedules.first!.endMinutes == 420)
assert(midnight.monthData.shiftDays.contains(1))
assert(midnight.segments.filter { $0.start == 0 && $0.end == 60 }.count == 2)
assert(midnight.segments.filter { $0.start == 0 && $0.end == 60 }.map { $0.outer } == [0.5, 1.0])
let finished = builder.entry(at: date(32, 7), events: [night, early, overlap])
assert(finished.remainingSchedules.isEmpty)
assert(builder.entry(at: date(32, 7), events: []).schedules.isEmpty)
print("Swift widget checks passed: clock, year/month rollover, overnight, end-exclusive agenda, overlaps, empty day")
'''
with tempfile.TemporaryDirectory(prefix='aios-widget-model-') as temporary:
    path = Path(temporary)
    script = path / 'checks.swift'
    script.write_text(model + checks)
    subprocess.run(['xcrun', 'swift', '-module-cache-path', str(path / 'modules'), str(script)], check=True)
