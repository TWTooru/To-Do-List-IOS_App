import Foundation
import Testing
@testable import ToDoListCore

@Suite("Alarm Date Tests")
struct AlarmDateTests {
    private func task(due: String?, lead: Int?, status: TaskStatus = .todo) -> TaskItem {
        TaskItem(title: "看醫生", dueDate: due.map(at), status: status, alarmLeadMinutes: lead)
    }

    @Test(arguments: [
        ("2026-12-30 14:00", 60, "2026-12-30 13:00"),
        ("2026-12-30 14:00", 0, "2026-12-30 14:00"),
        ("2026-12-30 14:00", 1440, "2026-12-29 14:00"),
        ("2026-12-30 23:59:59", 60, "2026-12-30 22:59")
    ])
    func alarmDate(due: String, lead: Int, expected: String) {
        #expect(task(due: due, lead: lead).alarmDate == at(expected))
    }

    @Test func alarmNeedsDueDateAndLead() {
        #expect(task(due: nil, lead: 60).alarmDate == nil)
        #expect(task(due: "2026-12-30 14:00", lead: nil).alarmDate == nil)
    }

    @Test func pendingOnlyBeforeAlarmTime() {
        let task = task(due: "2026-12-30 14:00", lead: 60)
        #expect(task.pendingAlarmDate(at: at("2026-12-30 12:59:59")) == at("2026-12-30 13:00"))
        #expect(task.pendingAlarmDate(at: at("2026-12-30 13:00")) == nil)
    }

    @Test func completedTaskHasNoPendingAlarmButPausedDoes() {
        let now = at("2026-12-30 09:00")
        #expect(task(due: "2026-12-30 14:00", lead: 60, status: .completed).pendingAlarmDate(at: now) == nil)
        #expect(task(due: "2026-12-30 14:00", lead: 60, status: .paused).pendingAlarmDate(at: now) != nil)
    }

    @Test func leadLabels() {
        #expect(TaskItem.alarmLeadOptions.map(TaskItem.alarmLeadLabel)
            == ["準時", "10 分鐘", "30 分鐘", "1 小時", "2 小時", "1 天"])
    }
}
