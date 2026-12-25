import Foundation

/// 編輯畫面的草稿
public struct TaskDraft: Equatable, Sendable {
    public var title: String
    public var priority: TaskPriority
    public var status: TaskStatus
    public var selectedTags: Set<TaskTag>
    public var hasDueDate: Bool
    public var dueDate: Date
    public var hasAlarm: Bool
    public var alarmLeadMinutes: Int
    /// nil 表示不重複
    public var repeatUnit: RepeatUnit?
    public var repeatInterval: Int
    /// 0 表示未設定
    public var estimatedMinutes: Int
    public var notes: String
    private let original: TaskItem?

    var taskID: UUID? { original?.id }

    public init(task: TaskItem?, now: Date = Date()) {
        original = task
        title = task?.title ?? ""
        priority = task?.priority ?? .p3
        status = task?.status ?? .todo
        selectedTags = Set(task?.tags ?? [])
        hasDueDate = task?.dueDate != nil
        dueDate = task?.dueDate ?? Self.defaultDueDate(now: now)
        hasAlarm = task?.alarmLeadMinutes != nil
        alarmLeadMinutes = task?.alarmLeadMinutes ?? 60
        repeatUnit = task?.repeatRule?.unit
        repeatInterval = task?.repeatRule?.interval ?? 1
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

    /// 供畫面預覽的響鈴時間
    public var alarmDate: Date? {
        guard hasDueDate, hasAlarm else { return nil }
        return TaskItem.alarmDate(dueDate: dueDate, leadMinutes: alarmLeadMinutes)
    }

    public func makeTask(availableTags: [TaskTag], calendar: Calendar = .current) -> TaskItem {
        var task = original ?? TaskItem(title: "")
        task.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        task.priority = priority
        task.changeStatus(to: status)
        task.tags = tagOptions(available: availableTags).filter { selectedTags.contains($0) }
        task.changeDueDate(to: hasDueDate ? dueDate : nil, calendar: calendar)
        task.alarmLeadMinutes = hasDueDate && hasAlarm ? alarmLeadMinutes : nil
        task.repeatRule = makeRepeatRule(previous: task.repeatRule)
        task.estimatedMinutes = estimatedMinutes > 0 ? estimatedMinutes : nil
        task.notes = notes
        return task
    }

    private func makeRepeatRule(previous: RepeatRule?) -> RepeatRule? {
        guard hasDueDate, let repeatUnit else { return nil }
        let staysMonthly = repeatUnit == .month && previous?.unit == .month
        return RepeatRule(
            unit: repeatUnit,
            interval: repeatInterval,
            anchorDay: staysMonthly ? previous?.anchorDay : nil
        )
    }
}
