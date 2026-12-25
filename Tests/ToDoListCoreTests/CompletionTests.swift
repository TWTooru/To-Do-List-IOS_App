import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("Completion Tests")
struct CompletionTests {
    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")
    }

    private func makeStore(_ items: [TaskItem], url: URL? = nil) -> TaskStore {
        let store = TaskStore(storageURL: url ?? temporaryURL())
        items.forEach(store.addTask)
        return store
    }

    /// 一個由「進行中」右滑完成的任務
    private func makeCompletedStore(url: URL? = nil) -> (TaskStore, UUID) {
        let task = TaskItem(title: "A", status: .inProgress)
        let store = makeStore([task], url: url)
        store.toggleComplete(id: task.id)
        return (store, task.id)
    }

    @Test(arguments: [TaskStatus.todo, .inProgress, .paused])
    func everyRouteRestoresPreviousStatus(status: TaskStatus) {
        let a = TaskItem(title: "A", status: status), b = TaskItem(title: "B", status: status)
        let c = TaskItem(title: "C", status: status)
        let store = makeStore([a, b, c])
        store.toggleComplete(id: a.id)
        store.batchUpdateStatus(ids: [b.id], status: .completed)
        var draft = TaskDraft(task: store.tasks[2])
        draft.status = .completed
        store.updateTask(draft.makeTask(availableTags: []))
        #expect(store.tasks.allSatisfy { $0.status == .completed })
        [a, b, c].forEach { store.toggleComplete(id: $0.id) }
        #expect(store.tasks.allSatisfy { $0.status == status && $0.statusBeforeCompletion == nil })
    }

    @Test func completingTwiceKeepsFirstStatus() {
        var task = TaskItem(title: "A", status: .paused)
        task.changeStatus(to: .completed)
        task.changeStatus(to: .completed)
        task.toggleCompletion()
        #expect(task.status == .paused)
    }

    @Test func choosingStatusClearsOldRecord() {
        var task = TaskItem(title: "A", status: .inProgress)
        task.changeStatus(to: .completed)
        task.changeStatus(to: .paused)
        #expect(task.status == .paused && task.statusBeforeCompletion == nil)
        task.toggleCompletion()
        task.toggleCompletion()
        #expect(task.status == .paused)
    }

    @Test func newTaskCreatedAsCompletedReturnsToTodo() {
        var draft = TaskDraft(task: nil)
        draft.status = .completed
        var task = draft.makeTask(availableTags: [])
        task.toggleCompletion()
        #expect(task.status == .todo)
    }

    @Test func editingTitleKeepsRecord() {
        let (store, id) = makeCompletedStore()
        var draft = TaskDraft(task: store.tasks[0])
        draft.title = "改過的標題"
        store.updateTask(draft.makeTask(availableTags: []))
        store.toggleComplete(id: id)
        #expect(store.tasks[0].status == .inProgress)
    }

    @Test func undoKeepsRecord() {
        let (store, id) = makeCompletedStore()
        store.deleteTask(id: id)
        store.undoLastDeletion()
        store.toggleComplete(id: id)
        #expect(store.tasks[0].status == .inProgress)
    }

    @Test func recordSurvivesReload() {
        let url = temporaryURL()
        let (_, id) = makeCompletedStore(url: url)
        let reloaded = TaskStore(storageURL: url)
        reloaded.toggleComplete(id: id)
        #expect(reloaded.tasks[0].status == .inProgress)
    }

    @Test func legacyFileWithoutRecordReturnsToTodo() throws {
        let url = temporaryURL()
        let json = #"[{"id":"11111111-1111-1111-1111-111111111111","title":"舊任務","priority":3,"tags":[],"notes":"","status":"completed","sortOrder":0,"createdAt":"2026-12-01T00:00:00Z","updatedAt":"2026-12-01T00:00:00Z"}]"#
        try Data(json.utf8).write(to: url)
        let store = TaskStore(storageURL: url)
        #expect(store.tasks.count == 1)
        #expect(store.alert == nil)
        #expect(store.tasks[0].alarmLeadMinutes == nil && store.tasks[0].repeatRule == nil)
        store.toggleComplete(id: store.tasks[0].id)
        #expect(store.tasks[0].status == .todo)
    }
}
