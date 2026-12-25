import Foundation
@testable import ToDoListCore

@MainActor
final class FakeAlarmScheduler: AlarmScheduling {
    struct Failure: Error {}

    var authorization: AlarmAuthorization = .authorized
    /// 詢問權限時使用者的回答
    var answer: AlarmAuthorization = .authorized
    var alarms: [UUID: AlarmRequest] = [:]
    var failingTitles: Set<String> = []
    private(set) var log: [String] = []
    private(set) var askCount = 0

    /// 打開後，schedule 會停住直到 release()
    var holdsSchedule = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    var isHolding: Bool { !waiting.isEmpty }

    func release() {
        holdsSchedule = false
        waiting.forEach { $0.resume() }
        waiting = []
    }
    func clearLog() { log = [] }

    func requestAuthorization() async -> AlarmAuthorization {
        askCount += 1
        authorization = answer
        return answer
    }
    func scheduledAlarms() throws -> [ScheduledAlarm] {
        alarms.values.map { ScheduledAlarm(id: $0.id, date: $0.date) }
    }
    func schedule(_ request: AlarmRequest) async throws {
        log.append("schedule \(request.title)")
        if holdsSchedule {
            await withCheckedContinuation { waiting.append($0) }
        }
        if failingTitles.contains(request.title) { throw Failure() }
        alarms[request.id] = request
    }
    func cancel(id: UUID) throws {
        guard let request = alarms.removeValue(forKey: id) else { throw Failure() }
        log.append("cancel \(request.title)")
    }
}
