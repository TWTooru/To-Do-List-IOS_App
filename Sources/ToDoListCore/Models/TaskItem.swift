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
        TaskTag(name: "工作", colorName: "blue"),
        TaskTag(name: "個人", colorName: "green"),
        TaskTag(name: "學習", colorName: "purple"),
        TaskTag(name: "健康", colorName: "teal"),
        TaskTag(name: "重要", colorName: "red")
    ]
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
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var formattedEstimatedTime: String? {
        guard let minutes = estimatedMinutes, minutes > 0 else { return nil }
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
