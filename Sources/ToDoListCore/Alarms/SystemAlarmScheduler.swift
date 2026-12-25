import Foundation
#if canImport(AlarmKit)
import AlarmKit
import SwiftUI
#endif

@MainActor
public func makeSystemAlarmScheduler() -> any AlarmScheduling {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
        return SystemAlarmScheduler()
    }
    #endif
    return UnsupportedAlarmScheduler()
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
private struct TaskAlarmMetadata: AlarmMetadata {}

/// 用 AlarmKit 排固定時間的鬧鐘
@available(iOS 26.0, *)
private final class SystemAlarmScheduler: AlarmScheduling {
    private let manager = AlarmManager.shared

    var authorization: AlarmAuthorization {
        Self.convert(manager.authorizationState)
    }

    func requestAuthorization() async -> AlarmAuthorization {
        await Self.askForAuthorization()
        return authorization
    }

    func scheduledAlarms() throws -> [ScheduledAlarm] {
        try manager.alarms.map { alarm in
            guard case .fixed(let date) = alarm.schedule else {
                return ScheduledAlarm(id: alarm.id, date: nil)
            }
            return ScheduledAlarm(id: alarm.id, date: date)
        }
    }

    func schedule(_ request: AlarmRequest) async throws {
        try await Self.scheduleAlarm(request)
    }

    func cancel(id: UUID) throws {
        if try manager.alarms.first(where: { $0.id == id })?.state == .alerting {
            try manager.stop(id: id)
        } else {
            try manager.cancel(id: id)
        }
    }

    // AlarmManager 不是 Sendable，非同步呼叫要在主執行緒以外自行取用 shared
    private nonisolated static func askForAuthorization() async {
        _ = try? await AlarmManager.shared.requestAuthorization()
    }

    private nonisolated static func scheduleAlarm(_ request: AlarmRequest) async throws {
        let attributes = AlarmAttributes<TaskAlarmMetadata>(
            presentation: AlarmPresentation(alert: makeAlert(title: request.title)),
            tintColor: .blue
        )
        _ = try await AlarmManager.shared.schedule(
            id: request.id,
            configuration: .alarm(schedule: .fixed(request.date), attributes: attributes)
        )
    }

    private nonisolated static func makeAlert(title: String) -> AlarmPresentation.Alert {
        // 用插值，名稱裡的 % 才不會被當成格式
        let title: LocalizedStringResource = "\(title)"
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(title: title)
        }
        return AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(text: "停止", textColor: .white, systemImageName: "stop.fill")
        )
    }

    private static func convert(_ state: AlarmManager.AuthorizationState) -> AlarmAuthorization {
        switch state {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .denied: return .denied
        @unknown default: return .denied
        }
    }
}
#endif
