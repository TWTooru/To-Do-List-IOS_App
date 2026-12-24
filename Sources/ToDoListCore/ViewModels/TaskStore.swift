import Foundation
import Observation

@MainActor
@Observable
public final class TaskStore {
    public private(set) var tasks: [TaskItem] = []
    public var availableTags: [TaskTag] = TaskTag.presets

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
        tasks.removeAll { $0.id == id }
        normalizeSortOrder()
        save()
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
            var reorderedIDs = filteredIDs
            reorderedIDs.move(fromOffsets: source, toOffset: destination)
            var orderMap: [UUID: Int] = [:]
            for (idx, id) in reorderedIDs.enumerated() {
                orderMap[id] = idx
            }
            let remaining = tasks.filter { orderMap[$0.id] == nil }.sorted { $0.sortOrder < $1.sortOrder }
            for (offset, item) in remaining.enumerated() {
                orderMap[item.id] = reorderedIDs.count + offset
            }
            for i in tasks.indices {
                if let newOrder = orderMap[tasks[i].id] {
                    tasks[i].sortOrder = newOrder
                }
            }
            tasks.sort { $0.sortOrder < $1.sortOrder }
        } else {
            tasks.move(fromOffsets: source, toOffset: destination)
            normalizeSortOrder()
        }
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
