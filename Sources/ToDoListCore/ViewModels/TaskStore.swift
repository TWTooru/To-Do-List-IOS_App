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

@MainActor
@Observable
public final class TaskStore {
    public private(set) var tasks: [TaskItem] = []
    public var availableTags: [TaskTag] = TaskTag.presets

    public private(set) var lastDeletion: DeletedBatch?

    private let storageURL: URL

    public init(storageURL: URL? = nil) {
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
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(tasks)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Silently ignore write errors in non-critical local store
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
        }
    }
}
