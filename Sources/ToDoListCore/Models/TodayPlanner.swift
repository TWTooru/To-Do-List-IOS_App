import Foundation

public struct TodayPlan: Equatable, Sendable {
    public var scheduled: [UUID]
    public var overflow: [UUID]

    /// 依名單順序取最新內容，略過已刪除者
    public static func resolve(_ ids: [UUID], in tasks: [TaskItem]) -> [TaskItem] {
        ids.compactMap { id in tasks.first { $0.id == id } }
    }
}

/// 依截止時間與優先級，把任務排進今天的可用時間
public enum TodayPlanner {
    private static let defaultMinutes = 30

    public static func plannedMinutes(for task: TaskItem) -> Int {
        guard let minutes = task.estimatedMinutes, minutes > 0 else { return defaultMinutes }
        return minutes
    }

    public static func makePlan(tasks: [TaskItem], availableMinutes: Int, now: Date, calendar: Calendar) -> TodayPlan {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let dayAfter = calendar.date(byAdding: .day, value: 2, to: today)!

        // ①已逾期或今天截止 ②明天截止 ③其他
        func group(_ task: TaskItem) -> Int {
            guard let due = task.dueDate else { return 2 }
            if due < tomorrow { return 0 }
            return due < dayAfter ? 1 : 2
        }
        func sortKey(_ task: TaskItem) -> (Int, Int, Date, Int) {
            (group(task), task.priority.rawValue, task.dueDate ?? .distantFuture, task.sortOrder)
        }

        let candidates = tasks
            .filter { $0.status == .todo || $0.status == .inProgress }
            .sorted { sortKey($0) < sortKey($1) }

        var plan = TodayPlan(scheduled: [], overflow: [])
        var remaining = availableMinutes
        for task in candidates {
            let minutes = plannedMinutes(for: task)
            if minutes <= remaining {
                plan.scheduled.append(task.id)
                remaining -= minutes
            } else {
                plan.overflow.append(task.id)
            }
        }
        return plan
    }
}
