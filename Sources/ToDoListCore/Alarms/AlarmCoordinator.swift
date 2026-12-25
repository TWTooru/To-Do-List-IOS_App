import Foundation
import Observation

/// 編輯畫面對鬧鐘的說明
enum AlarmStatus: Equatable {
    case denied
    case completed
    case past
    case failed
    case willRing(Date)
}

/// 讓系統裡的鬧鐘和任務保持一致
@MainActor
@Observable
public final class AlarmCoordinator {
    public private(set) var authorization: AlarmAuthorization
    /// 沒有排成功的鬧鐘
    private var failed: [UUID: AlarmRequest] = [:]

    @ObservationIgnored private let scheduler: any AlarmScheduling
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored var onFailure: (([String]) -> Void)?

    @ObservationIgnored private var tasks: [TaskItem] = []
    @ObservationIgnored private var keepsUnknown = false
    @ObservationIgnored private var needsSync = false
    @ObservationIgnored private var syncing: Task<Void, Never>?

    /// 系統不提供鬧鐘名稱，所以自己記住排進去的內容
    @ObservationIgnored private var known: [UUID: AlarmRequest] = [:]
    /// 已經提示過的失敗，內容沒變就不重複提示
    @ObservationIgnored private var reported: [UUID: AlarmRequest] = [:]
    /// 這次執行期間出現過的任務
    @ObservationIgnored private var seenIDs: Set<UUID> = []

    public init(scheduler: any AlarmScheduling, now: @escaping () -> Date = { Date() }) {
        self.scheduler = scheduler
        self.now = now
        authorization = scheduler.authorization
    }

    public func requestAuthorization() async {
        authorization = scheduler.authorization
        if authorization == .notDetermined {
            authorization = await scheduler.requestAuthorization()
        }
        startSync()
    }

    public func willRing(_ task: TaskItem) -> Bool {
        authorization == .authorized && failed[task.id] == nil && task.pendingAlarmDate(at: now()) != nil
    }

    /// 草稿存檔後鬧鐘會怎樣；沒有鬧鐘或還不確定時為 nil
    func status(for draft: TaskDraft) -> AlarmStatus? {
        guard let date = draft.alarmDate else { return nil }
        switch authorization {
        case .unsupported, .notDetermined: return nil
        case .denied: return .denied
        case .authorized: break
        }
        if draft.status == .completed { return .completed }
        if date <= now() { return .past }
        if let id = draft.taskID, failed[id]?.date == date { return .failed }
        return .willRing(date)
    }

    /// 使用者重新存檔後，再失敗就要再提示
    func reportFailureAgain(id: UUID) {
        reported[id] = nil
    }

    /// - Parameter keepsUnknown: 任務資料不完整時，保留不認得的鬧鐘
    func update(tasks: [TaskItem], keepsUnknown: Bool) {
        self.tasks = tasks
        self.keepsUnknown = keepsUnknown
        seenIDs.formUnion(tasks.map(\.id))
        startSync()
    }

    func waitUntilIdle() async {
        while let syncing {
            await syncing.value
        }
    }

    // MARK: - Sync

    /// 同時只跑一個同步；途中有新的變動，結束後再跑一次
    private func startSync() {
        needsSync = true
        guard syncing == nil else { return }
        syncing = Task {
            while needsSync {
                needsSync = false
                await sync()
            }
            syncing = nil
        }
    }

    private func sync() async {
        authorization = scheduler.authorization
        guard authorization == .authorized else { return }

        let now = now()
        var wanted: [UUID: AlarmRequest] = [:]
        for task in tasks {
            if let date = task.pendingAlarmDate(at: now) {
                wanted[task.id] = AlarmRequest(id: task.id, title: task.title, date: date)
            }
        }
        failed = failed.filter { wanted[$0.key] != nil }

        // 讀不到現有鬧鐘時當成沒有，讓排程本身回報失敗
        for alarm in (try? scheduler.scheduledAlarms()) ?? [] {
            if shouldKeep(alarm, wanted: wanted[alarm.id]) {
                known[alarm.id] = known[alarm.id] ?? wanted[alarm.id]
                failed[alarm.id] = nil
                wanted[alarm.id] = nil
            } else {
                try? scheduler.cancel(id: alarm.id)
                known[alarm.id] = nil
            }
        }

        for request in wanted.values.sorted(by: { $0.date < $1.date }) {
            guard !needsSync else { return }
            await schedule(request)
        }
        // 途中又有變動時先不提示，等下一輪的結果
        guard !needsSync else { return }
        reportNewFailures()
    }

    private func reportNewFailures() {
        let new = failed.values.filter { reported[$0.id] != $0 }.sorted { $0.date < $1.date }
        reported = failed
        if !new.isEmpty {
            onFailure?(new.map(\.title))
        }
    }

    private func shouldKeep(_ alarm: ScheduledAlarm, wanted: AlarmRequest?) -> Bool {
        guard let task = tasks.first(where: { $0.id == alarm.id }) else {
            return keepsUnknown && !seenIDs.contains(alarm.id)
        }
        guard task.status != .completed, let date = alarm.date, let alarmDate = task.alarmDate,
              abs(date.timeIntervalSince(alarmDate)) < 1 else { return false }
        // 時間已到的可能正在響，不要動它
        guard let wanted, let current = known[alarm.id] else { return true }
        return current.title == wanted.title
    }

    private func schedule(_ request: AlarmRequest) async {
        do {
            try await scheduler.schedule(request)
            known[request.id] = request
            failed[request.id] = nil
        } catch {
            failed[request.id] = request
        }
    }
}
