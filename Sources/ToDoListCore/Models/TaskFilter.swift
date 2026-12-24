import Foundation

/// 清單的狀態與搜尋篩選
public struct TaskFilter: Equatable, Sendable {
    public var status: TaskStatus?
    public var searchText: String

    public init(status: TaskStatus? = nil, searchText: String = "") {
        self.status = status
        self.searchText = searchText
    }

    public func apply(to tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter { task in
            let matchesStatus = status == nil || task.status == status
            let matchesSearch = searchText.isEmpty
                || task.title.localizedCaseInsensitiveContains(searchText)
                || task.notes.localizedCaseInsensitiveContains(searchText)
                || task.tags.contains { $0.name.localizedCaseInsensitiveContains(searchText) }
            return matchesStatus && matchesSearch
        }
    }

    /// 任務會被目前條件藏住時，回到不篩選
    public func revealing(_ task: TaskItem) -> TaskFilter {
        apply(to: [task]).isEmpty ? TaskFilter() : self
    }

    public func visibleSelection(_ ids: Set<UUID>, in tasks: [TaskItem]) -> Set<UUID> {
        ids.intersection(apply(to: tasks).map(\.id))
    }
}
