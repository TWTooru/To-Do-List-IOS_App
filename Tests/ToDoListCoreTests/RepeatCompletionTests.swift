import Foundation
import Testing
@testable import ToDoListCore

/// 測試用的時鐘，可以往前撥
@MainActor
final class TestClock {
    var now: Date
    init(_ text: String) { now = at(text) }
}

@MainActor
@Suite("Repeat Completion Tests")
struct RepeatCompletionTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")
    let clock = TestClock("2026-12-31 10:00")
    let doctor = TaskItem(
        title: "看醫生", priority: .p1, tags: [TaskTag.presets[3]], dueDate: at("2026-12-30 14:00"),
        estimatedMinutes: 60, notes: "帶健保卡", status: .inProgress,
        alarmLeadMinutes: 60, repeatRule: RepeatRule(unit: .week, interval: 4)
    )

    private func makeStore(_ items: [TaskItem] = []) -> TaskStore {
        let store = TaskStore(storageURL: url, now: { [clock] in clock.now }, calendar: taipei)
        items.forEach(store.addTask)
        return store
    }
    private func titles(_ store: TaskStore) -> [String] {
        store.tasks.map { $0.title + ($0.status == .completed ? "✓" : "") }
    }
    private func edit(_ store: TaskStore, _ index: Int, _ change: (inout TaskDraft) -> Void) {
        var draft = TaskDraft(task: store.tasks[index])
        change(&draft)
        store.updateTask(draft.makeTask(availableTags: TaskTag.presets, calendar: taipei))
    }

    @Test(arguments: ["toggle", "batch", "editor"])
    func everyRouteCreatesOneNext(route: String) {
        let store = makeStore([doctor])
        switch route {
        case "toggle": store.toggleComplete(id: doctor.id)
        case "batch": store.batchUpdateStatus(ids: [doctor.id], status: .completed)
        default: edit(store, 0) { $0.status = .completed }
        }
        #expect(titles(store) == ["看醫生✓", "看醫生"])
        #expect(store.tasks[0].dueDate == at("2026-12-30 14:00"))
        #expect(store.tasks[1].status == .todo)
        #expect(store.tasks[1].dueDate == at("2027-01-27 14:00"))
    }

    @Test func addingCompletedRepeatCreatesNext() {
        var done = doctor
        done.changeStatus(to: .completed)
        #expect(titles(makeStore([done])) == ["看醫生✓", "看醫生"])
    }

    @Test func nextCopiesContent() throws {
        let store = makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        let next = try #require(store.tasks.last)
        #expect(next.id != doctor.id && store.tasks[0].nextTaskID == next.id && next.nextTaskID == nil)
        #expect(next.title == doctor.title && next.priority == .p1 && next.tags == doctor.tags)
        #expect(next.estimatedMinutes == 60 && next.notes == "帶健保卡")
        #expect(next.alarmLeadMinutes == 60 && next.repeatRule == doctor.repeatRule)
        #expect(next.statusBeforeCompletion == nil)
    }

    @Test func nextIsPlacedAfterCompletedTask() {
        let store = makeStore([doctor, TaskItem(title: "B")])
        store.toggleComplete(id: doctor.id)
        #expect(titles(store) == ["看醫生✓", "看醫生", "B"])
        #expect(store.tasks.map(\.sortOrder) == [0, 1, 2])
    }

    @Test func completingTwiceCreatesOneNext() {
        let store = makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        store.batchUpdateStatus(ids: [doctor.id], status: .completed)
        edit(store, 0) { $0.title = "看醫生" }
        #expect(store.tasks.count == 2)
    }

    @Test func batchCompletesSeveralRepeats() {
        let items = ["A", "B", "C"].map {
            TaskItem(title: $0, dueDate: at("2026-12-30 14:00"), repeatRule: RepeatRule(unit: .day, interval: 1))
        }
        let store = makeStore(items)
        store.batchUpdateStatus(ids: Set(items.map(\.id)), status: .completed)
        #expect(titles(store) == ["A✓", "A", "B✓", "B", "C✓", "C"])
        #expect(store.tasks.map(\.sortOrder) == Array(0..<6))
        store.batchUpdateStatus(ids: Set(items.map(\.id)), status: .todo)
        #expect(titles(store) == ["A", "B", "C"])
    }

    @Test(arguments: ["toggle", "batch", "editor"])
    func uncompletingRemovesUntouchedNext(route: String) {
        let store = makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        clock.now += 60
        switch route {
        case "toggle": store.toggleComplete(id: doctor.id)
        case "batch": store.batchUpdateStatus(ids: [doctor.id], status: .inProgress)
        default: edit(store, 0) { $0.status = .inProgress }
        }
        #expect(titles(store) == ["看醫生"])
        #expect(store.tasks[0].status == .inProgress && store.tasks[0].nextTaskID == nil)
        #expect(store.lastDeletion == nil)
        store.toggleComplete(id: doctor.id)
        #expect(store.tasks.count == 2)
    }

    @Test func uncompletingAfterReloadRemovesNext() {
        makeStore([doctor]).toggleComplete(id: doctor.id)
        clock.now += 0.7
        let reloaded = makeStore()
        #expect(reloaded.tasks.count == 2)
        reloaded.toggleComplete(id: doctor.id)
        #expect(titles(reloaded) == ["看醫生"])
    }

    @Test(arguments: ["edit", "status", "batchTag"])
    func uncompletingKeepsChangedNext(change: String) {
        let store = makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        clock.now += 60
        let next = store.tasks[1].id
        switch change {
        case "edit": edit(store, 1) { $0.dueDate = at("2027-02-03 09:00") }
        case "status": store.batchUpdateStatus(ids: [next], status: .paused)
        default: store.batchAddTag(ids: [next], tag: TaskTag.presets[0])
        }
        store.toggleComplete(id: doctor.id)
        #expect(store.tasks.map(\.id) == [doctor.id, next])
        store.toggleComplete(id: doctor.id)
        #expect(store.tasks.map(\.id) == [doctor.id, next])
    }

    @Test func draggingNextIsNotAChange() {
        let store = makeStore([doctor, TaskItem(title: "B")])
        store.toggleComplete(id: doctor.id)
        clock.now += 60
        store.moveTasks(from: IndexSet(integer: 1), to: 3)
        store.toggleComplete(id: doctor.id)
        #expect(titles(store) == ["看醫生", "B"])
    }

    @Test func nextCountsFromEditedDate() {
        let store = makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        edit(store, 1) { $0.dueDate = at("2027-02-03 09:00") }
        store.toggleComplete(id: store.tasks[1].id)
        #expect(store.tasks[2].dueDate == at("2027-03-03 09:00"))
    }

    @Test func deletingRecordKeepsNext() {
        let store = makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        store.deleteTask(id: doctor.id)
        #expect(titles(store) == ["看醫生"])
    }

    @Test func deletingActiveStopsRepeatingUntilUndone() {
        let store = makeStore([doctor])
        store.deleteTask(id: doctor.id)
        #expect(store.tasks.isEmpty)
        store.undoLastDeletion()
        #expect(store.tasks[0].repeatRule == doctor.repeatRule && store.tasks[0].alarmLeadMinutes == 60)
    }

    @Test func monthlyAnchorSurvivesFebruary() {
        clock.now = at("2027-01-31 11:00")
        let rent = TaskItem(title: "繳房租", dueDate: at("2027-01-31 10:00"), repeatRule: RepeatRule(unit: .month, interval: 1))
        let store = makeStore([rent])
        store.toggleComplete(id: rent.id)
        clock.now = at("2027-02-28 11:00")
        store.toggleComplete(id: store.tasks[1].id)
        #expect(store.tasks.map(\.dueDate) == [at("2027-01-31 10:00"), at("2027-02-28 10:00"), at("2027-03-31 10:00")])
    }

    @Test func plainTaskCreatesNothing() {
        let plain = TaskItem(title: "買書", dueDate: at("2026-12-30 14:00"), alarmLeadMinutes: 60)
        let store = makeStore([plain])
        store.toggleComplete(id: plain.id)
        #expect(store.tasks.count == 1)
    }

    @Test func batchCompletionUsesOtherChanges() {
        let store = makeStore([doctor])
        store.batchEdit(ids: [doctor.id], changes: BatchChanges(
            status: .completed, priority: .p4, addedTag: TaskTag.presets[0], removedTag: TaskTag.presets[3],
            dueDate: .set(at("2027-01-05 09:00")), estimatedMinutes: 15
        ))
        #expect(store.tasks.count == 2)
        let next = store.tasks[1]
        #expect(next.priority == .p4 && next.tags == [TaskTag.presets[0]] && next.estimatedMinutes == 15)
        #expect(next.dueDate == at("2027-02-02 09:00"))
    }

    @Test func batchCompletionWithClearedDueDateCreatesNothing() {
        let store = makeStore([doctor])
        store.batchEdit(ids: [doctor.id], changes: BatchChanges(status: .completed, dueDate: .clear))
        #expect(titles(store) == ["看醫生✓"])
    }

    @Test func emptyBatchChangesNothing() {
        let store = makeStore([doctor])
        #expect(BatchChanges().isEmpty && !BatchChanges(estimatedMinutes: 0).isEmpty)
        store.batchEdit(ids: [doctor.id], changes: BatchChanges())
        #expect(store.tasks[0].priority == .p1 && store.tasks[0].status == .inProgress)
    }
}
