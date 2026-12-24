import Foundation
import Testing
@testable import ToDoListCore

@Suite("TodayPlanner Tests")
struct TodayPlannerTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }
    /// 2026 年 12 月的某個時間
    private func date(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func task(
        _ title: String, _ priority: TaskPriority = .p3, due: Date? = nil,
        minutes: Int? = 15, status: TaskStatus = .todo, order: Int = 0
    ) -> TaskItem {
        TaskItem(title: title, priority: priority, dueDate: due, estimatedMinutes: minutes, status: status, sortOrder: order)
    }
    private func plan(_ tasks: [TaskItem], minutes: Int = 720) -> (scheduled: [String], overflow: [String]) {
        let plan = TodayPlanner.makePlan(tasks: tasks, availableMinutes: minutes, now: date(25, 15), calendar: calendar)
        let title = { (id: UUID) in tasks.first { $0.id == id }!.title }
        return (plan.scheduled.map(title), plan.overflow.map(title))
    }

    @Test func ordersByDeadlineGroupThenPriority() {
        let result = plan([
            task("later", .p2, due: date(28)), task("none", .p1),
            task("tomorrow", .p1, due: date(26)), task("today", .p4, due: date(25, 18))
        ])
        #expect(result.scheduled == ["today", "tomorrow", "none", "later"])
    }
    @Test func overdueAndEarlierTodayAreFirstGroup() {
        let result = plan([
            task("yesterday", .p3, due: date(24)), task("morning", .p2, due: date(25, 9)),
            task("tomorrow", .p1, due: date(26))
        ])
        #expect(result.scheduled == ["morning", "yesterday", "tomorrow"])
    }
    @Test func tomorrowStartsAtMidnight() {
        let result = plan([task("midnight", .p1, due: date(26, 0)), task("tonight", .p4, due: date(25, 23, 59))])
        #expect(result.scheduled == ["tonight", "midnight"])
    }
    @Test func tiesUseDueDateThenListOrder() {
        let result = plan([
            task("five", .p2, due: date(30)), task("three", .p2, due: date(28)),
            task("second", .p2, order: 1), task("first", .p2, order: 0)
        ])
        #expect(result.scheduled == ["three", "five", "first", "second"])
    }
    @Test func skipsLongTaskAndContinues() {
        let result = plan([
            task("a", minutes: 45, order: 0), task("b", minutes: 30, order: 1), task("c", minutes: 15, order: 2)
        ], minutes: 60)
        #expect(result.scheduled == ["a", "c"])
        #expect(result.overflow == ["b"])
    }
    @Test func nothingFits() {
        let result = plan([task("a", minutes: 60), task("b", minutes: 90)], minutes: 30)
        #expect(result.scheduled.isEmpty)
        #expect(result.overflow.count == 2)
    }
    @Test func missingEstimateCountsAsThirty() {
        #expect(plan([task("a", minutes: nil)], minutes: 30).scheduled == ["a"])
        #expect(TodayPlanner.plannedMinutes(for: task("a", minutes: nil)) == 30)
        #expect(TodayPlanner.plannedMinutes(for: task("a", minutes: 0)) == 30)
    }
    @Test func excludesPausedAndCompleted() {
        let result = plan(TaskStatus.allCases.map { task($0.rawValue, status: $0) })
        #expect(Set(result.scheduled) == ["todo", "inProgress"])
        #expect(result.overflow.isEmpty)
    }

    @Test func resolveUsesLatestTasksAndDropsDeleted() {
        var a = task("A")
        let b = task("B"), c = task("C")
        let ids = [b.id, a.id, c.id]
        a.title = "A2"
        #expect(TodayPlan.resolve(ids, in: [a, b]).map(\.title) == ["B", "A2"])
    }
    @Test func formatsMinutes() {
        #expect([0, 45, 60, 165].map(TaskItem.formatMinutes) == ["0m", "45m", "1h", "2h 45m"])
    }
}
