import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("Alarm Coordinator Tests")
struct AlarmCoordinatorTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")
    let clock = TestClock("2026-12-30 09:00")
    let system = FakeAlarmScheduler()
    let doctor = TaskItem(
        title: "看醫生", dueDate: at("2026-12-30 14:00"),
        alarmLeadMinutes: 60, repeatRule: RepeatRule(unit: .week, interval: 4)
    )

    private func makeStore(_ items: [TaskItem] = []) async -> TaskStore {
        let coordinator = AlarmCoordinator(scheduler: system, now: { [clock] in clock.now })
        let store = TaskStore(storageURL: url, now: { [clock] in clock.now }, calendar: taipei, alarms: coordinator)
        items.forEach(store.addTask)
        await store.alarms.waitUntilIdle()
        return store
    }
    private func change(_ store: TaskStore, _ edit: (inout TaskItem) -> Void) async {
        var task = store.tasks[0]
        edit(&task)
        store.updateTask(task)
        await store.alarms.waitUntilIdle()
    }
    private func refresh(_ store: TaskStore) async {
        store.refreshAlarms()
        await store.alarms.waitUntilIdle()
    }
    /// 系統裡的鬧鐘，依時間排列
    private var scheduled: [AlarmRequest] { system.alarms.values.sorted { $0.date < $1.date } }

    @Test func addingTaskSchedulesAlarm() async {
        let store = await makeStore([doctor])
        #expect(scheduled == [AlarmRequest(id: doctor.id, title: "看醫生", date: at("2026-12-30 13:00"))])
        #expect(store.alarms.willRing(store.tasks[0]))
    }

    @Test func editingReplacesAlarm() async {
        let store = await makeStore([doctor])
        await change(store) { $0.dueDate = at("2026-12-30 16:00") }
        #expect(scheduled.map(\.date) == [at("2026-12-30 15:00")])
        await change(store) { $0.alarmLeadMinutes = 30 }
        #expect(scheduled.map(\.date) == [at("2026-12-30 15:30")])
        await change(store) { $0.title = "看牙醫" }
        #expect(scheduled.map(\.title) == ["看牙醫"])
        await change(store) { $0.alarmLeadMinutes = nil }
        #expect(scheduled.isEmpty)
    }

    @Test func completingMovesAlarmToNextAndBack() async {
        let store = await makeStore([doctor])
        store.toggleComplete(id: doctor.id)
        await store.alarms.waitUntilIdle()
        #expect(scheduled.map(\.date) == [at("2027-01-27 13:00")])
        store.toggleComplete(id: doctor.id)
        await store.alarms.waitUntilIdle()
        #expect(scheduled.map(\.id) == [doctor.id])
        #expect(scheduled.map(\.date) == [at("2026-12-30 13:00")])
    }

    @Test func deletingCancelsAndUndoRestores() async {
        let store = await makeStore([doctor])
        store.deleteTask(id: doctor.id)
        await store.alarms.waitUntilIdle()
        #expect(scheduled.isEmpty)
        store.undoLastDeletion()
        await store.alarms.waitUntilIdle()
        #expect(scheduled.count == 1)
    }

    @Test func undoAfterAlarmTimeDoesNotSchedule() async {
        let store = await makeStore([doctor])
        store.deleteTask(id: doctor.id)
        await store.alarms.waitUntilIdle()
        clock.now = at("2026-12-30 13:01")
        store.undoLastDeletion()
        await store.alarms.waitUntilIdle()
        #expect(scheduled.isEmpty)
        #expect(!store.alarms.willRing(store.tasks[0]))
    }

    @Test func pausedTaskKeepsAlarmAndRefreshChangesNothing() async {
        let store = await makeStore([doctor])
        await change(store) { $0.changeStatus(to: .paused) }
        system.clearLog()
        await refresh(store)
        #expect(system.log.isEmpty && scheduled.count == 1)
    }

    @Test func relaunchKeepsMatchingAlarm() async {
        _ = await makeStore([doctor])
        system.clearLog()
        let relaunched = await makeStore()
        await refresh(relaunched)
        #expect(system.log.isEmpty && scheduled.count == 1)
        await change(relaunched) { $0.title = "看牙醫" }
        #expect(scheduled.map(\.title) == ["看牙醫"])
    }

    @Test(arguments: ["complete", "delete"])
    func ringingAlarmStopsOnlyWithItsTask(ending: String) async {
        let store = await makeStore([doctor])
        clock.now = at("2026-12-30 13:00:20")
        system.clearLog()
        await refresh(store)
        store.addTask(TaskItem(title: "買書"))
        await store.alarms.waitUntilIdle()
        await change(store) { $0.notes = "帶健保卡" }
        #expect(system.log.isEmpty && scheduled.count == 1)
        if ending == "complete" { store.toggleComplete(id: doctor.id) } else { store.deleteTask(id: doctor.id) }
        await store.alarms.waitUntilIdle()
        #expect(system.alarms[doctor.id] == nil)
    }

    @Test func deniedSchedulesNothingUntilAllowed() async {
        system.authorization = .denied
        let store = await makeStore([doctor])
        #expect(scheduled.isEmpty && !store.alarms.willRing(store.tasks[0]))
        system.authorization = .authorized
        await refresh(store)
        #expect(scheduled.count == 1 && store.alarms.willRing(store.tasks[0]))
    }

    @Test func asksOnlyWhenNotDetermined() async {
        system.authorization = .notDetermined
        let store = await makeStore([doctor])
        #expect(system.askCount == 0 && scheduled.isEmpty)
        await store.alarms.requestAuthorization()
        await store.alarms.waitUntilIdle()
        #expect(system.askCount == 1 && scheduled.count == 1)
        #expect(store.alarms.authorization == .authorized)
        await store.alarms.requestAuthorization()
        #expect(system.askCount == 1)
    }

    @Test func failureIsReportedOnceAndCanRecover() async {
        system.failingTitles = ["看醫生"]
        let store = await makeStore([doctor])
        #expect(store.alert == .alarmFailed(taskTitles: ["看醫生"]))
        #expect(store.alert?.title == "鬧鐘設定失敗")
        #expect(store.alert?.message == "「看醫生」的鬧鐘沒有設定成功，不會響。")
        #expect(!store.alarms.willRing(store.tasks[0]))
        store.dismissAlert()
        await refresh(store)
        #expect(store.alert == nil)
        system.failingTitles = []
        await refresh(store)
        #expect(scheduled.count == 1 && store.alarms.willRing(store.tasks[0]))
    }

    @Test func alarmFailureDoesNotHideStorageProblem() async {
        system.failingTitles = ["看醫生"]
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("tasks.json")
        let coordinator = AlarmCoordinator(scheduler: system, now: { [clock] in clock.now })
        let store = TaskStore(storageURL: missing, alarms: coordinator)
        store.addTask(doctor)
        await store.alarms.waitUntilIdle()
        #expect(store.alert == .saveFailed)
        #expect(store.alert?.title == "資料儲存問題")
        store.dismissAlert()
        #expect(store.alert == .alarmFailed(taskTitles: ["看醫生"]))
        store.dismissAlert()
        #expect(store.alert == nil)
    }

    @Test func everyFailedAlarmIsNamed() async {
        system.failingTitles = ["看醫生", "看牙醫"]
        let dentist = TaskItem(title: "看牙醫", dueDate: at("2026-12-31 14:00"), alarmLeadMinutes: 60)
        let store = await makeStore([doctor, dentist])
        #expect(store.alert == .alarmFailed(taskTitles: ["看醫生", "看牙醫"]))
        #expect(store.alert?.message == "「看醫生」、「看牙醫」的鬧鐘沒有設定成功，不會響。")
    }

    @Test func savingAgainReportsFailureAgain() async {
        system.failingTitles = ["看醫生"]
        let store = await makeStore([doctor])
        store.dismissAlert()
        store.addTask(TaskItem(title: "買書"))
        await store.alarms.waitUntilIdle()
        #expect(store.alert == nil)
        await change(store) { _ in }
        #expect(store.alert == .alarmFailed(taskTitles: ["看醫生"]))
    }

    @Test func editorStatusNeverPromisesSilentAlarm() async {
        system.failingTitles = ["看醫生"]
        let store = await makeStore([doctor])
        var draft = TaskDraft(task: store.tasks[0])
        #expect(store.alarms.status(for: draft) == .failed)
        draft.alarmLeadMinutes = 30
        #expect(store.alarms.status(for: draft) == .willRing(at("2026-12-30 13:30")))
        draft.status = .completed
        #expect(store.alarms.status(for: draft) == .completed)
        draft.status = .todo
        draft.dueDate = at("2026-12-30 09:10")
        #expect(store.alarms.status(for: draft) == .past)
        draft.hasAlarm = false
        #expect(store.alarms.status(for: draft) == nil)
    }

    @Test func editorStatusFollowsPermission() async {
        system.authorization = .denied
        let store = await makeStore([doctor])
        #expect(store.alarms.status(for: TaskDraft(task: doctor)) == .denied)
        system.authorization = .notDetermined
        await refresh(store)
        #expect(store.alarms.status(for: TaskDraft(task: doctor)) == nil)
    }

    @Test func orphanAlarmIsRemoved() async {
        let orphan = AlarmRequest(id: UUID(), title: "舊的", date: at("2026-12-31 09:00"))
        system.alarms[orphan.id] = orphan
        let store = await makeStore([doctor])
        await refresh(store)
        #expect(scheduled.map(\.title) == ["看醫生"])
    }

    @Test func unreadableFileKeepsExistingAlarms() async throws {
        let old = AlarmRequest(id: UUID(), title: "看牙醫", date: at("2026-12-31 09:00"))
        system.alarms[old.id] = old
        try Data("not json".utf8).write(to: url)
        let store = await makeStore()
        await refresh(store)
        store.addTask(doctor)
        await store.alarms.waitUntilIdle()
        #expect(scheduled.map(\.title) == ["看醫生", "看牙醫"])
        store.deleteTask(id: doctor.id)
        await store.alarms.waitUntilIdle()
        #expect(scheduled.map(\.title) == ["看牙醫"])
    }

    @Test func latestChangeWinsWhileScheduling() async {
        system.holdsSchedule = true
        let coordinator = AlarmCoordinator(scheduler: system, now: { [clock] in clock.now })
        let store = TaskStore(storageURL: url, now: { [clock] in clock.now }, calendar: taipei, alarms: coordinator)
        store.addTask(doctor)
        while !system.isHolding { await Task.yield() }
        for due in ["2026-12-30 15:00", "2026-12-30 16:00"] {
            var task = store.tasks[0]
            task.dueDate = at(due)
            store.updateTask(task)
        }
        system.release()
        await store.alarms.waitUntilIdle()
        #expect(scheduled.map(\.date) == [at("2026-12-30 15:00")])
    }

    @Test func unsupportedSystemNeverRings() async {
        let store = TaskStore(storageURL: url)
        store.addTask(TaskItem(title: "A", dueDate: .distantFuture, alarmLeadMinutes: 0))
        await store.alarms.waitUntilIdle()
        #expect(store.alarms.authorization == .unsupported)
        #expect(!store.alarms.willRing(store.tasks[0]) && store.alert == nil)
    }
}
