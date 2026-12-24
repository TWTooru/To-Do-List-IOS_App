import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("TaskStore Tests")
struct TaskStoreTests {
    private func makeTempStore() -> TaskStore {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tasks-\(UUID().uuidString).json")
        return TaskStore(storageURL: url)
    }

    @Test("Add, update, and delete task")
    func testCRUD() {
        let store = makeTempStore()
        let task = TaskItem(
            title: "寫 iOS App",
            priority: .p1,
            tags: [TaskTag(name: "工作", colorName: "blue")],
            estimatedMinutes: 90,
            notes: "使用 SwiftUI"
        )
        store.addTask(task)
        #expect(store.tasks.count == 1)
        #expect(store.tasks[0].formattedEstimatedTime == "1h 30m")

        var updated = store.tasks[0]
        updated.status = .inProgress
        store.updateTask(updated)
        #expect(store.tasks[0].status == .inProgress)

        store.deleteTask(id: task.id)
        #expect(store.tasks.isEmpty)
    }

    @Test("Toggle complete and batch operations")
    func testBatchOperations() {
        let store = makeTempStore()
        let t1 = TaskItem(title: "任務 1", priority: .p3, status: .todo)
        let t2 = TaskItem(title: "任務 2", priority: .p4, status: .paused)
        store.addTask(t1)
        store.addTask(t2)

        store.toggleComplete(id: t1.id)
        #expect(store.tasks[0].status == .completed)

        let ids = Set([t1.id, t2.id])
        store.batchUpdatePriority(ids: ids, priority: .p1)
        store.batchUpdateStatus(ids: ids, status: .inProgress)
        #expect(store.tasks.allSatisfy { $0.priority == .p1 && $0.status == .inProgress })

        store.batchDelete(ids: Set([t1.id]))
        #expect(store.tasks.count == 1)
        #expect(store.tasks[0].id == t2.id)
    }

    @Test("Move tasks updates sortOrder")
    func testMoveTasks() {
        let store = makeTempStore()
        let t1 = TaskItem(title: "A")
        let t2 = TaskItem(title: "B")
        let t3 = TaskItem(title: "C")
        store.addTask(t1)
        store.addTask(t2)
        store.addTask(t3)

        store.moveTasks(from: IndexSet(integer: 0), to: 3)
        #expect(store.tasks.map(\.title) == ["B", "C", "A"])
    }

    @Test("Filtered reorder leaves hidden tasks in place")
    func testFilteredMove() {
        let store = makeTempStore()
        let a = TaskItem(title: "A"), b = TaskItem(title: "b"), c = TaskItem(title: "C"), d = TaskItem(title: "d")
        [a, b, c, d].forEach(store.addTask)
        store.moveTasks(from: IndexSet(integer: 1), to: 0, in: [a.id, c.id])
        #expect(store.tasks.map(\.title) == ["C", "b", "A", "d"])
        #expect(store.tasks.map(\.sortOrder) == [0, 1, 2, 3])
    }
}
