import Foundation
import Observation

/// 最近一次刪除的內容，供復原使用
public struct DeletedBatch: Identifiable, Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let index: Int
        public let task: TaskItem
    }

    public let id: UUID
    public let entries: [Entry]
}

/// 需要讓使用者知道的問題
public enum StoreAlert: Equatable, Sendable {
    case loadFailed(backupName: String)
    case backupFailed
    case saveFailed
    case alarmFailed(taskTitles: [String])

    public var title: String {
        switch self {
        case .loadFailed, .backupFailed, .saveFailed: return "資料儲存問題"
        case .alarmFailed: return "鬧鐘設定失敗"
        }
    }

    public var message: String {
        switch self {
        case .loadFailed(let backupName):
            return "資料檔無法讀取，原檔已備份為 \(backupName)，目前從空白清單開始。"
        case .backupFailed:
            return "資料檔無法讀取，也無法備份。為了保留原檔，這次的變更不會儲存。"
        case .saveFailed:
            return "儲存失敗，變更可能在關閉 App 後遺失。"
        case .alarmFailed(let taskTitles):
            let names = taskTitles.map { "「\($0)」" }.joined(separator: "、")
            return "\(names)的鬧鐘沒有設定成功，不會響。"
        }
    }
}

@MainActor
@Observable
public final class TaskStore {
    public private(set) var tasks: [TaskItem] = []
    public var availableTags: [TaskTag] = TaskTag.presets

    public private(set) var lastDeletion: DeletedBatch?

    /// 儲存問題比較嚴重，先顯示；關掉後再顯示鬧鐘問題
    public var alert: StoreAlert? {
        storageAlert ?? (failedAlarmTitles.isEmpty ? nil : .alarmFailed(taskTitles: failedAlarmTitles))
    }
    private var storageAlert: StoreAlert?
    private var failedAlarmTitles: [String] = []

    public let alarms: AlarmCoordinator

    private let storageURL: URL
    private let copyFile: (URL, URL) throws -> Void
    private let now: () -> Date
    private let calendar: Calendar
    /// 備份失敗時停止寫檔，避免覆寫原檔
    private var isSavingBlocked = false
    /// 讀檔失敗時任務不完整，不能據此取消系統裡的鬧鐘
    private var didFailToLoad = false

    public init(
        storageURL: URL? = nil,
        copyFile: @escaping (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) },
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        alarms: AlarmCoordinator? = nil
    ) {
        self.alarms = alarms ?? AlarmCoordinator(scheduler: UnsupportedAlarmScheduler())
        self.copyFile = copyFile
        self.now = now
        self.calendar = calendar
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("tasks.json")
        }
        load()
        self.alarms.onFailure = { [weak self] titles in
            guard let self else { return }
            failedAlarmTitles += titles.filter { !self.failedAlarmTitles.contains($0) }
        }
    }

    public func dismissAlert() {
        if storageAlert != nil {
            storageAlert = nil
        } else {
            failedAlarmTitles = []
        }
    }

    /// 重新讀取權限並對照鬧鐘，App 啟動或回到前景時呼叫
    public func refreshAlarms() {
        alarms.update(tasks: tasks, keepsUnknown: didFailToLoad)
    }

    // MARK: - CRUD

    public func addTask(_ task: TaskItem) {
        var newTask = task
        newTask.sortOrder = (tasks.map(\.sortOrder).max() ?? -1) + 1
        tasks.append(newTask)
        statusDidChange(id: newTask.id, from: .todo)
        save()
    }

    public func updateTask(_ task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var updated = task
        updated.updatedAt = now()
        let oldStatus = tasks[index].status
        tasks[index] = updated
        statusDidChange(id: task.id, from: oldStatus)
        alarms.reportFailureAgain(id: task.id)
        save()
    }

    public func deleteTask(id: UUID) {
        batchDelete(ids: [id])
    }

    public func undoLastDeletion() {
        guard let batch = lastDeletion else { return }
        for entry in batch.entries.sorted(by: { $0.index < $1.index }) {
            tasks.insert(entry.task, at: min(entry.index, tasks.count))
        }
        lastDeletion = nil
        normalizeSortOrder()
        save()
    }

    public func dismissUndo(id: UUID) {
        if lastDeletion?.id == id {
            lastDeletion = nil
        }
    }

    // MARK: - Status Actions

    public func toggleComplete(id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        let oldStatus = tasks[index].status
        tasks[index].toggleCompletion()
        tasks[index].updatedAt = now()
        statusDidChange(id: id, from: oldStatus)
        save()
    }

    // MARK: - Repeating

    /// 所有會改變狀態的操作都要呼叫：進入完成時排出下一次，離開完成時收回
    private func statusDidChange(id: UUID, from oldStatus: TaskStatus) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        let isCompleted = tasks[index].status == .completed
        guard isCompleted != (oldStatus == .completed) else { return }
        if isCompleted {
            insertNextTask(after: index)
        } else {
            removeUntouchedNextTask(of: index)
        }
    }

    private func insertNextTask(after index: Int) {
        let task = tasks[index]
        guard var rule = task.repeatRule, let dueDate = task.dueDate,
              !tasks.contains(where: { $0.id == task.nextTaskID }) else { return }
        let now = now()
        let nextDate = rule.nextDate(after: dueDate, now: now, calendar: calendar)
        if rule.unit == .month {
            rule.anchorDay = rule.anchorDay ?? calendar.component(.day, from: dueDate)
        }
        let next = TaskItem(
            title: task.title,
            priority: task.priority,
            tags: task.tags,
            dueDate: nextDate,
            estimatedMinutes: task.estimatedMinutes,
            notes: task.notes,
            alarmLeadMinutes: task.alarmLeadMinutes,
            repeatRule: rule,
            createdAt: now,
            updatedAt: now
        )
        tasks[index].nextTaskID = next.id
        tasks.insert(next, at: index + 1)
        normalizeSortOrder()
    }

    /// 使用者改過的下一次要保留
    private func removeUntouchedNextTask(of index: Int) {
        guard let nextIndex = tasks.firstIndex(where: { $0.id == tasks[index].nextTaskID }) else { return }
        let next = tasks[nextIndex]
        guard next.updatedAt == next.createdAt, next.status == .todo, next.nextTaskID == nil else { return }
        tasks[index].nextTaskID = nil
        tasks.remove(at: nextIndex)
        normalizeSortOrder()
    }

    // MARK: - Drag & Drop Reordering

    public func moveTasks(from source: IndexSet, to destination: Int, in filteredIDs: [UUID]? = nil) {
        if let filteredIDs {
            // 看得見的任務只在原本佔的位置之間互換
            let positions = filteredIDs.compactMap { id in tasks.firstIndex { $0.id == id } }
            var visible = positions.map { tasks[$0] }
            visible.move(fromOffsets: source, toOffset: destination)
            for (position, task) in zip(positions.sorted(), visible) {
                tasks[position] = task
            }
        } else {
            tasks.move(fromOffsets: source, toOffset: destination)
        }
        normalizeSortOrder()
        save()
    }

    // MARK: - Batch Actions

    /// 狀態最後才改，完成時排出的下一次才會用到其他新內容
    public func batchEdit(ids: Set<UUID>, changes: BatchChanges) {
        if let priority = changes.priority {
            batchUpdatePriority(ids: ids, priority: priority)
        }
        if let tag = changes.addedTag {
            batchAddTag(ids: ids, tag: tag)
        }
        if let tag = changes.removedTag {
            batchRemoveTag(ids: ids, tag: tag)
        }
        switch changes.dueDate {
        case .set(let date): batchSetDueDate(ids: ids, dueDate: date)
        case .clear: batchSetDueDate(ids: ids, dueDate: nil)
        case nil: break
        }
        if let minutes = changes.estimatedMinutes {
            batchSetEstimate(ids: ids, minutes: minutes)
        }
        if let status = changes.status {
            batchUpdateStatus(ids: ids, status: status)
        }
    }

    public func batchUpdateStatus(ids: Set<UUID>, status: TaskStatus) {
        let now = now()
        // 排出或收回下一次會改變索引，所以改完狀態再逐一處理
        var changed: [(id: UUID, oldStatus: TaskStatus)] = []
        for i in tasks.indices where ids.contains(tasks[i].id) {
            changed.append((tasks[i].id, tasks[i].status))
            tasks[i].changeStatus(to: status)
            tasks[i].updatedAt = now
        }
        for change in changed {
            statusDidChange(id: change.id, from: change.oldStatus)
        }
        save()
    }

    public func batchUpdatePriority(ids: Set<UUID>, priority: TaskPriority) {
        let now = now()
        for i in tasks.indices where ids.contains(tasks[i].id) {
            tasks[i].priority = priority
            tasks[i].updatedAt = now
        }
        save()
    }

    public func batchAddTag(ids: Set<UUID>, tag: TaskTag) {
        let now = now()
        for i in tasks.indices where ids.contains(tasks[i].id) {
            if !tasks[i].tags.contains(where: { $0.id == tag.id || $0.name == tag.name }) {
                tasks[i].tags.append(tag)
                tasks[i].updatedAt = now
            }
        }
        save()
    }

    public func batchRemoveTag(ids: Set<UUID>, tag: TaskTag) {
        batchModify(ids: ids) { $0.tags.removeAll { $0.name == tag.name } }
    }

    public func batchSetDueDate(ids: Set<UUID>, dueDate: Date?) {
        batchModify(ids: ids) { [calendar] in $0.changeDueDate(to: dueDate, calendar: calendar) }
    }

    public func batchSetEstimate(ids: Set<UUID>, minutes: Int?) {
        batchModify(ids: ids) { $0.estimatedMinutes = minutes == 0 ? nil : minutes }
    }

    private func batchModify(ids: Set<UUID>, _ change: (inout TaskItem) -> Void) {
        let now = now()
        for i in tasks.indices where ids.contains(tasks[i].id) {
            let before = tasks[i]
            change(&tasks[i])
            if tasks[i] != before {
                tasks[i].updatedAt = now
            }
        }
        save()
    }

    public func batchDelete(ids: Set<UUID>) {
        let entries = tasks.enumerated()
            .filter { ids.contains($0.element.id) }
            .map { DeletedBatch.Entry(index: $0.offset, task: $0.element) }
        guard !entries.isEmpty else { return }
        lastDeletion = DeletedBatch(id: UUID(), entries: entries)
        tasks.removeAll { ids.contains($0.id) }
        normalizeSortOrder()
        save()
    }

    // MARK: - Persistence

    private func normalizeSortOrder() {
        for i in tasks.indices {
            tasks[i].sortOrder = i
        }
    }

    private func save() {
        defer { refreshAlarms() }
        guard !isSavingBlocked else {
            storageAlert = .backupFailed
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(tasks)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            storageAlert = .saveFailed
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            tasks = try decoder.decode([TaskItem].self, from: data)
                .sorted { $0.sortOrder < $1.sortOrder }
            for i in tasks.indices {
                tasks[i].tags = TaskTag.canonicalized(tasks[i].tags)
            }
        } catch {
            tasks = []
            didFailToLoad = true
            backUpUnreadableFile()
        }
    }

    private func backUpUnreadableFile() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "tasks-backup-\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(8)).json"
        do {
            try copyFile(storageURL, storageURL.deletingLastPathComponent().appendingPathComponent(name))
            storageAlert = .loadFailed(backupName: name)
        } catch {
            isSavingBlocked = true
            storageAlert = .backupFailed
        }
    }
}
