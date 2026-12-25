import Foundation
import Testing
@testable import ToDoListCore

@Suite("RepeatRule Tests")
struct RepeatRuleTests {
    @Test(arguments: [
        (RepeatRule(unit: .week, interval: 4), "2026-12-30 14:00", "2026-12-31 10:00", "2027-01-27 14:00"),
        (RepeatRule(unit: .week, interval: 4), "2026-12-30 14:00", "2026-12-29 10:00", "2027-01-27 14:00"),
        (RepeatRule(unit: .day, interval: 1), "2026-12-20 09:00", "2026-12-26 10:00", "2026-12-27 09:00"),
        // 剛好等於現在也算過了
        (RepeatRule(unit: .day, interval: 1), "2026-12-25 09:00", "2026-12-26 09:00", "2026-12-27 09:00"),
        (RepeatRule(unit: .month, interval: 1), "2027-01-31 10:00", "2027-01-31 11:00", "2027-02-28 10:00"),
        (RepeatRule(unit: .month, interval: 1, anchorDay: 31), "2027-02-28 10:00", "2027-02-28 11:00", "2027-03-31 10:00"),
        (RepeatRule(unit: .month, interval: 1), "2028-01-31 10:00", "2028-01-31 11:00", "2028-02-29 10:00"),
        (RepeatRule(unit: .month, interval: 2), "2026-12-15 10:00", "2026-12-15 11:00", "2027-02-15 10:00"),
        // 錯過好幾個月，不會停在小月的日子
        (RepeatRule(unit: .month, interval: 1), "2027-01-31 10:00", "2027-03-01 09:00", "2027-03-31 10:00"),
        // 資料檔裡不合理的間隔
        (RepeatRule(unit: .day, interval: 0), "2026-12-26 09:00", "2026-12-26 10:00", "2026-12-27 09:00"),
        (RepeatRule(unit: .month, interval: -3), "2026-12-26 09:00", "2026-12-26 10:00", "2027-01-26 09:00")
    ])
    func nextDate(rule: RepeatRule, due: String, now: String, expected: String) {
        #expect(rule.nextDate(after: at(due), now: at(now), calendar: taipei) == at(expected))
    }

    @Test func nextDateKeepsSeconds() {
        let next = RepeatRule(unit: .month, interval: 1)
            .nextDate(after: at("2026-12-26 23:59:59"), now: at("2026-12-26 12:00"), calendar: taipei)
        #expect(next == at("2027-01-26 23:59:59"))
    }

    @Test func displayText() {
        #expect(RepeatRule(unit: .day, interval: 1).displayText == "每 1 天")
        #expect(RepeatRule(unit: .week, interval: 4).displayText == "每 4 週")
        #expect(RepeatRule(unit: .month, interval: 2).displayText == "每 2 個月")
    }
}
