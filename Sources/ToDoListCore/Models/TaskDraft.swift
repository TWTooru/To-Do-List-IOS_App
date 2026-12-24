import Foundation

/// 編輯畫面的草稿
public struct TaskDraft: Equatable, Sendable {
    public var title: String
    public var priority: TaskPriority
    public var status: TaskStatus
    public var selectedTags: Set<TaskTag>
    public var hasDueDate: Bool
    public var dueDate: Date
    /// 0 表示未設定
    public var estimatedMinutes: Int
    public var notes: String
    private let original: TaskItem?

    public init(task: TaskItem?, now: Date = Date()) {
        original = task
        title = task?.title ?? ""
        priority = task?.priority ?? .p3
        status = task?.status ?? .todo
        selectedTags = Set(task?.tags ?? [])
        hasDueDate = task?.dueDate != nil
        dueDate = task?.dueDate ?? Self.defaultDueDate(now: now)
        estimatedMinutes = task == nil ? 30 : task?.estimatedMinutes ?? 0
        notes = task?.notes ?? ""
    }

    /// 當天 23:59:59，避免剛設定就逾期
    public static func defaultDueDate(now: Date, calendar: Calendar = .current) -> Date {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        return calendar.startOfDay(for: tomorrow).addingTimeInterval(-1)
    }

    /// 可選標籤，後接原任務中不在清單裡的標籤
    public func tagOptions(available: [TaskTag]) -> [TaskTag] {
        available + (original?.tags ?? []).filter { !available.contains($0) }
    }

    public func makeTask(availableTags: [TaskTag]) -> TaskItem {
        var task = original ?? TaskItem(title: "")
        task.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        task.priority = priority
        task.changeStatus(to: status)
        task.tags = tagOptions(available: availableTags).filter { selectedTags.contains($0) }
        task.dueDate = hasDueDate ? dueDate : nil
        task.estimatedMinutes = estimatedMinutes > 0 ? estimatedMinutes : nil
        task.notes = notes
        return task
    }
}
