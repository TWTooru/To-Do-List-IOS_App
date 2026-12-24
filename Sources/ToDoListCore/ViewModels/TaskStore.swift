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

/// 需要讓使用者知道的儲存問題
public enum StoreAlert: Equatable, Sendable {
    case loadFailed(backupName: String)
    case backupFailed
    case saveFailed

    public var message: String {
        switch self {
        case .loadFailed(let backupName):
            return "資料檔無法讀取，原檔已備份為 \(backupName)，目前從空白清單開始。"
        case .backupFailed:
            return "資料檔無法讀取，也無法備份。為了保留原檔，這次的變更不會儲存。"
        case .saveFailed:
            return "儲存失敗，變更可能在關閉 App 後遺失。"
        }
    }
}

@MainActor
@Observable
public final class TaskStore {
    public private(set) var tasks: [TaskItem] = []
    public var availableTags: [TaskTag] = TaskTag.presets

    public private(set) var lastDeletion: DeletedBatch?

    public var alert: StoreAlert?

    private let storageURL: URL
    private let copyFile: (URL, URL) throws -> Void
    /// 備份失敗時停止寫檔，避免覆寫原檔
    private var isSavingBlocked = false

    public init(
        storageURL: URL? = nil,
        copyFile: @escaping (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) }
    ) {
        self.copyFile = copyFile
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("tasks.json")
        }
        load()
    }

    // MARK: - CRUD

    public func addTask(_ task: TaskItem) {
        var newTask = task
        newTask.sortOrder = (tasks.map(\.sortOrder).max() ?? -1) + 1
        tasks.append(newTask)
        save()
    }

    public func updateTask(_ task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var updated = task
        updated.updatedAt = Date()
        tasks[index] = updated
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
        tasks[index].status = tasks[index].status == .completed ? .todo : .completed
        tasks[index].updatedAt = Date()
        save()
    }

    public func setStatus(id: UUID, status: TaskStatus) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].status = status
        tasks[index].updatedAt = Date()
        save()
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

    public func batchUpdateStatus(ids: Set<UUID>, status: TaskStatus) {
        let now = Date()
        for i in tasks.indices where ids.contains(tasks[i].id) {
            tasks[i].status = status
            tasks[i].updatedAt = now
        }
        save()
    }

    public func batchUpdatePriority(ids: Set<UUID>, priority: TaskPriority) {
        let now = Date()
        for i in tasks.indices where ids.contains(tasks[i].id) {
            tasks[i].priority = priority
            tasks[i].updatedAt = now
        }
        save()
    }

    public func batchAddTag(ids: Set<UUID>, tag: TaskTag) {
        let now = Date()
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
        batchModify(ids: ids) { $0.dueDate = dueDate }
    }

    public func batchSetEstimate(ids: Set<UUID>, minutes: Int?) {
        batchModify(ids: ids) { $0.estimatedMinutes = minutes == 0 ? nil : minutes }
    }

    private func batchModify(ids: Set<UUID>, _ change: (inout TaskItem) -> Void) {
        let now = Date()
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
        guard !isSavingBlocked else {
            alert = .backupFailed
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(tasks)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            alert = .saveFailed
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
            alert = .loadFailed(backupName: name)
        } catch {
            isSavingBlocked = true
            alert = .backupFailed
        }
    }
}
