import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("Undo Tests")
struct UndoTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")
    let items = ["A", "B", "C", "D"].map { TaskItem(title: $0) }

    private func makeStore() -> TaskStore {
        let store = TaskStore(storageURL: url)
        items.forEach(store.addTask)
        return store
    }
    private func titles(_ store: TaskStore) -> [String] { store.tasks.map(\.title) }

    @Test func undoRestoresOriginalPositions() {
        let store = makeStore()
        store.batchDelete(ids: [items[0].id, items[2].id])
        store.undoLastDeletion()
        #expect(titles(store) == ["A", "B", "C", "D"])
        #expect(store.lastDeletion == nil)
    }
    @Test func undoAfterAddingTask() {
        let store = makeStore()
        store.deleteTask(id: items[1].id)
        store.addTask(TaskItem(title: "E"))
        store.undoLastDeletion()
        #expect(titles(store) == ["A", "B", "C", "D", "E"])
    }
    @Test func onlyLatestDeletionIsUndoable() {
        let store = makeStore()
        store.deleteTask(id: items[0].id)
        store.deleteTask(id: items[1].id)
        store.undoLastDeletion()
        #expect(titles(store) == ["B", "C", "D"])
    }
    @Test func staleDismissKeepsNewerDeletion() throws {
        let store = makeStore()
        store.deleteTask(id: items[0].id)
        let first = try #require(store.lastDeletion)
        store.deleteTask(id: items[1].id)
        store.dismissUndo(id: first.id)
        #expect(store.lastDeletion?.entries.map(\.task.title) == ["B"])
    }
    @Test func deletingMissingIDCreatesNoUndo() {
        let store = makeStore()
        store.deleteTask(id: UUID())
        #expect(store.lastDeletion == nil)
    }
    @Test func undoIsPersisted() {
        let store = makeStore()
        store.batchDelete(ids: [items[0].id, items[2].id])
        store.undoLastDeletion()
        #expect(titles(TaskStore(storageURL: url)) == ["A", "B", "C", "D"])
    }
}
