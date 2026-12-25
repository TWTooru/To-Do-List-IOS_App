import Foundation
import SwiftUI

/// 任務優先級（P1 最高 ~ P4 最低）
public enum TaskPriority: Int, Codable, CaseIterable, Identifiable, Sendable {
    case p1 = 1
    case p2 = 2
    case p3 = 3
    case p4 = 4

    public var id: Int { rawValue }

    public var label: String {
        "P\(rawValue)"
    }

    public var displayName: String {
        switch self {
        case .p1: return "P1 緊急"
        case .p2: return "P2 高"
        case .p3: return "P3 中"
        case .p4: return "P4 低"
        }
    }

    public var color: Color {
        switch self {
        case .p1: return .red
        case .p2: return .orange
        case .p3: return .blue
        case .p4: return .gray
        }
    }
}

/// 任務狀態
public enum TaskStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case todo
    case inProgress
    case paused
    case completed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .todo: return "待辦"
        case .inProgress: return "進行中"
        case .paused: return "暫停"
        case .completed: return "已完成"
        }
    }

    public var systemImage: String {
        switch self {
        case .todo: return "circle"
        case .inProgress: return "play.circle.fill"
        case .paused: return "pause.circle.fill"
        case .completed: return "checkmark.circle.fill"
        }
    }

    public var color: Color {
        switch self {
        case .todo: return .secondary
        case .inProgress: return .blue
        case .paused: return .orange
        case .completed: return .green
        }
    }
}

/// 任務標籤
public struct TaskTag: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var colorName: String

    public init(id: UUID = UUID(), name: String, colorName: String = "blue") {
        self.id = id
        self.name = name
        self.colorName = colorName
    }

    public var color: Color {
        switch colorName {
        case "red": return .red
        case "orange": return .orange
        case "green": return .green
        case "purple": return .purple
        case "pink": return .pink
        case "teal": return .teal
        default: return .blue
        }
    }

    public static let presets: [TaskTag] = [
        preset(1, "工作", "blue"),
        preset(2, "個人", "green"),
        preset(3, "學習", "purple"),
        preset(4, "健康", "teal"),
        preset(5, "重要", "red")
    ]

    private static func preset(_ number: Int, _ name: String, _ colorName: String) -> TaskTag {
        TaskTag(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)")!, name: name, colorName: colorName)
    }

    /// 同名者換成預設標籤，並依名稱去重
    public static func canonicalized(_ tags: [TaskTag]) -> [TaskTag] {
        var seen: Set<String> = []
        return tags.compactMap { tag in
            guard seen.insert(tag.name).inserted else { return nil }
            return presets.first { $0.name == tag.name } ?? tag
        }
    }
}

/// 核心任務模型
public struct TaskItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var priority: TaskPriority
    public var tags: [TaskTag]
    public var dueDate: Date?
    public var estimatedMinutes: Int?
    public var notes: String
    public var status: TaskStatus
    /// 完成前的狀態，取消完成時使用
    public private(set) var statusBeforeCompletion: TaskStatus?
    /// 在截止時間前幾分鐘響鈴；nil 表示沒有鬧鐘
    public var alarmLeadMinutes: Int?
    public var repeatRule: RepeatRule?
    /// 完成後排出的下一次
    public internal(set) var nextTaskID: UUID?
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        priority: TaskPriority = .p3,
        tags: [TaskTag] = [],
        dueDate: Date? = nil,
        estimatedMinutes: Int? = nil,
        notes: String = "",
        status: TaskStatus = .todo,
        alarmLeadMinutes: Int? = nil,
        repeatRule: RepeatRule? = nil,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.priority = priority
        self.tags = tags
        self.dueDate = dueDate
        self.estimatedMinutes = estimatedMinutes
        self.notes = notes
        self.status = status
        self.alarmLeadMinutes = alarmLeadMinutes
        self.repeatRule = repeatRule
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public mutating func changeStatus(to newStatus: TaskStatus) {
        if newStatus != .completed {
            statusBeforeCompletion = nil
        } else if status != .completed {
            statusBeforeCompletion = status
        }
        status = newStatus
    }

    public mutating func toggleCompletion() {
        changeStatus(to: status == .completed ? statusBeforeCompletion ?? .todo : .completed)
    }

    /// 鬧鐘和重複都從截止時間算起，所以沒有截止時間就一併清除
    public mutating func changeDueDate(to newDate: Date?, calendar: Calendar = .current) {
        if let newDate {
            if let dueDate, !calendar.isDate(dueDate, inSameDayAs: newDate) {
                repeatRule?.anchorDay = nil
            }
        } else {
            alarmLeadMinutes = nil
            repeatRule = nil
        }
        dueDate = newDate
    }

    public static let alarmLeadOptions = [0, 10, 30, 60, 120, 1440]

    public static func alarmLeadLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: return "準時"
        case let m where m % 1440 == 0: return "\(m / 1440) 天"
        case let m where m % 60 == 0: return "\(m / 60) 小時"
        default: return "\(minutes) 分鐘"
        }
    }

    /// 響鈴時間，捨去秒數
    public static func alarmDate(dueDate: Date, leadMinutes: Int) -> Date {
        let seconds = dueDate.timeIntervalSinceReferenceDate - Double(leadMinutes * 60)
        return Date(timeIntervalSinceReferenceDate: (seconds / 60).rounded(.down) * 60)
    }

    public var alarmDate: Date? {
        guard let dueDate, let alarmLeadMinutes else { return nil }
        return Self.alarmDate(dueDate: dueDate, leadMinutes: alarmLeadMinutes)
    }

    /// 還會響的時間；已完成或時間已到為 nil
    public func pendingAlarmDate(at now: Date) -> Date? {
        guard status != .completed, let alarmDate, alarmDate > now else { return nil }
        return alarmDate
    }

    public func isOverdue(at now: Date) -> Bool {
        guard let dueDate, status != .completed else { return false }
        return dueDate < now
    }

    public var formattedEstimatedTime: String? {
        guard let minutes = estimatedMinutes, minutes > 0 else { return nil }
        return Self.formatMinutes(minutes)
    }

    public static func formatMinutes(_ minutes: Int) -> String {
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 && mins > 0 {
            return "\(hours)h \(mins)m"
        } else if hours > 0 {
            return "\(hours)h"
        } else {
            return "\(mins)m"
        }
    }
}
