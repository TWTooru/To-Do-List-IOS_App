import Foundation

/// 批次修改要套用的內容；nil 表示不改
public struct BatchChanges: Equatable, Sendable {
    public enum DueDateChange: Equatable, Sendable {
        case set(Date)
        case clear
    }

    public var status: TaskStatus?
    public var priority: TaskPriority?
    public var addedTag: TaskTag?
    public var removedTag: TaskTag?
    public var dueDate: DueDateChange?
    /// 0 表示清除
    public var estimatedMinutes: Int?

    public init(
        status: TaskStatus? = nil,
        priority: TaskPriority? = nil,
        addedTag: TaskTag? = nil,
        removedTag: TaskTag? = nil,
        dueDate: DueDateChange? = nil,
        estimatedMinutes: Int? = nil
    ) {
        self.status = status
        self.priority = priority
        self.addedTag = addedTag
        self.removedTag = removedTag
        self.dueDate = dueDate
        self.estimatedMinutes = estimatedMinutes
    }

    public var isEmpty: Bool { self == BatchChanges() }
}
