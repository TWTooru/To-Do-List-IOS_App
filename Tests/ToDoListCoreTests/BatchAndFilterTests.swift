import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("Batch and Filter Tests")
struct BatchAndFilterTests {
    private func makeStore(_ items: [TaskItem]) -> TaskStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")
        let store = TaskStore(storageURL: url)
        items.forEach(store.addTask)
        return store
    }

    @Test func filterMatchesStatusAndSearch() {
        let tasks = [
            TaskItem(title: "report"),
            TaskItem(title: "B", notes: "Report draft"),
            TaskItem(title: "C", tags: [TaskTag(name: "report")]),
            TaskItem(title: "report done", status: .completed),
            TaskItem(title: "other")
        ]
        let filter = TaskFilter(status: .todo, searchText: "report")
        #expect(filter.apply(to: tasks).map(\.title) == ["report", "B", "C"])
    }

    @Test func selectionDropsTasksThatLeaveFilter() {
        var a = TaskItem(title: "A")
        let b = TaskItem(title: "B")
        let filter = TaskFilter(status: .todo, searchText: "")
        a.status = .completed
        #expect(filter.visibleSelection([a.id, b.id], in: [a, b]) == [b.id])
    }

    @Test func batchRemoveTagOnlyAffectsSelection() {
        let tag = TaskTag.presets[0]
        let a = TaskItem(title: "A", tags: [tag]), b = TaskItem(title: "B", tags: [tag])
        let store = makeStore([a, b])
        store.batchRemoveTag(ids: [a.id], tag: TaskTag(name: tag.name))
        #expect(store.tasks.map(\.tags) == [[], [tag]])
    }

    @Test func batchSetAndClearDueDate() {
        let a = TaskItem(title: "A"), b = TaskItem(title: "B")
        let store = makeStore([a, b])
        let date = Date(timeIntervalSince1970: 1_000_000)
        store.batchSetDueDate(ids: [a.id], dueDate: date)
        #expect(store.tasks.map(\.dueDate) == [date, nil])
        store.batchSetDueDate(ids: [a.id], dueDate: nil)
        #expect(store.tasks.map(\.dueDate) == [nil, nil])
    }

    @Test func batchSetEstimateZeroClears() {
        let a = TaskItem(title: "A", estimatedMinutes: 45), b = TaskItem(title: "B", estimatedMinutes: 60)
        let store = makeStore([a, b])
        store.batchSetEstimate(ids: [a.id], minutes: 0)
        #expect(store.tasks.map(\.estimatedMinutes) == [nil, 60])
    }

    @Test func completedTaskIsNeverOverdue() {
        let now = Date()
        let past = now.addingTimeInterval(-60)
        #expect(TaskItem(title: "A", dueDate: past).isOverdue(at: now))
        #expect(!TaskItem(title: "A", dueDate: past, status: .completed).isOverdue(at: now))
        #expect(!TaskItem(title: "A").isOverdue(at: now))
    }

    @Test func revealingResetsFilterOnlyWhenTaskIsHidden() {
        let task = TaskItem(title: "買書")
        let matching = TaskFilter(status: .todo, searchText: "買")
        #expect(matching.revealing(task) == matching)
        #expect(TaskFilter(status: .completed).revealing(task) == TaskFilter())
        #expect(TaskFilter(searchText: "報告").revealing(task) == TaskFilter())
        #expect(TaskFilter(status: .completed, searchText: "買").revealing(task) == TaskFilter())
    }
}
