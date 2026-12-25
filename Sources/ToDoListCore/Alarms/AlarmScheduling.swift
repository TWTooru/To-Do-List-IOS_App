import Foundation

public enum AlarmAuthorization: Sendable {
    /// 系統沒有提供鬧鐘（iOS 26 以前）
    case unsupported
    case notDetermined
    case denied
    case authorized
}

/// 要排進系統的鬧鐘，id 與任務相同
public struct AlarmRequest: Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let date: Date

    public init(id: UUID, title: String, date: Date) {
        self.id = id
        self.title = title
        self.date = date
    }
}

/// 系統裡已經排好的鬧鐘
public struct ScheduledAlarm: Equatable, Sendable {
    public let id: UUID
    public let date: Date?

    public init(id: UUID, date: Date?) {
        self.id = id
        self.date = date
    }
}

@MainActor
public protocol AlarmScheduling: AnyObject {
    var authorization: AlarmAuthorization { get }
    func requestAuthorization() async -> AlarmAuthorization
    func scheduledAlarms() throws -> [ScheduledAlarm]
    func schedule(_ request: AlarmRequest) async throws
    /// 尚未響的取消，正在響的停止
    func cancel(id: UUID) throws
}

/// 系統不支援鬧鐘時使用，不做任何事
public final class UnsupportedAlarmScheduler: AlarmScheduling {
    public let authorization = AlarmAuthorization.unsupported

    public init() {}

    public func requestAuthorization() async -> AlarmAuthorization { authorization }
    public func scheduledAlarms() throws -> [ScheduledAlarm] { [] }
    public func schedule(_ request: AlarmRequest) async throws {}
    public func cancel(id: UUID) throws {}
}
