import Foundation
import Testing
@testable import ToDoListCore

/// 鬧鐘與重複欄位在編輯、批次、存檔時的行為
@MainActor
@Suite("Schedule Field Tests")
struct ScheduleFieldTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")

    /// 原本是每月 31 號，目前排在 2/28
    private func february() -> TaskItem {
        var task = TaskItem(
            title: "看醫生", dueDate: at("2027-02-28 10:00"), alarmLeadMinutes: 60,
            repeatRule: RepeatRule(unit: .month, interval: 1, anchorDay: 31)
        )
        task.nextTaskID = UUID()
        return task
    }

    @Test func clearingDueDateClearsAlarmAndRepeat() {
        var task = february()
        task.changeDueDate(to: nil)
        #expect(task.dueDate == nil && task.alarmLeadMinutes == nil && task.repeatRule == nil)
    }

    @Test func batchClearingDueDateClearsAlarmAndRepeat() {
        let store = TaskStore(storageURL: url), task = february()
        store.addTask(task)
        store.batchSetDueDate(ids: [task.id], dueDate: nil)
        #expect(store.tasks[0].alarmLeadMinutes == nil && store.tasks[0].repeatRule == nil)
    }

    @Test func anchorDaySurvivesTimeChangeOnly() {
        var task = february()
        task.changeDueDate(to: at("2027-02-28 15:00"), calendar: taipei)
        #expect(task.repeatRule?.anchorDay == 31)
        task.changeDueDate(to: at("2027-02-27 15:00"), calendar: taipei)
        #expect(task.repeatRule == RepeatRule(unit: .month, interval: 1))
    }

    @Test func draftKeepsAnchorDayOnlyWhenDayIsUnchanged() {
        var draft = TaskDraft(task: february())
        draft.dueDate = at("2027-02-28 15:00")
        #expect(draft.makeTask(availableTags: [], calendar: taipei).repeatRule?.anchorDay == 31)
        draft.dueDate = at("2027-02-27 10:00")
        #expect(draft.makeTask(availableTags: [], calendar: taipei).repeatRule?.anchorDay == nil)
    }

    @Test func draftDropsAnchorDayWhenUnitChanges() {
        var draft = TaskDraft(task: february())
        draft.repeatUnit = .week
        draft.repeatInterval = 4
        #expect(draft.makeTask(availableTags: []).repeatRule == RepeatRule(unit: .week, interval: 4))
        draft.repeatUnit = nil
        #expect(draft.makeTask(availableTags: []).repeatRule == nil)
    }

    @Test func draftWithoutDueDateHasNoAlarmOrRepeat() {
        var draft = TaskDraft(task: nil)
        draft.title = "看醫生"
        draft.hasAlarm = true
        draft.repeatUnit = .day
        #expect(draft.alarmDate == nil)
        let task = draft.makeTask(availableTags: [])
        #expect(task.alarmLeadMinutes == nil && task.repeatRule == nil)
    }

    @Test func draftDefaultsAndPreview() {
        var draft = TaskDraft(task: nil)
        #expect(!draft.hasAlarm && draft.alarmLeadMinutes == 60)
        #expect(draft.repeatUnit == nil && draft.repeatInterval == 1)
        draft.hasDueDate = true
        draft.dueDate = at("2026-12-30 14:00")
        #expect(draft.alarmDate == nil)
        draft.hasAlarm = true
        #expect(draft.alarmDate == at("2026-12-30 13:00"))
        #expect(draft.makeTask(availableTags: []).alarmLeadMinutes == 60)
    }

    @Test func editingTitleKeepsSchedule() {
        let task = february()
        var draft = TaskDraft(task: task)
        draft.title = "回診"
        let saved = draft.makeTask(availableTags: [])
        #expect(saved.alarmLeadMinutes == 60)
        #expect(saved.repeatRule == task.repeatRule)
        #expect(saved.nextTaskID == task.nextTaskID)
    }

    @Test func scheduleSurvivesReload() {
        let task = february()
        TaskStore(storageURL: url).addTask(task)
        let reloaded = TaskStore(storageURL: url).tasks[0]
        #expect(reloaded.alarmLeadMinutes == 60)
        #expect(reloaded.repeatRule == task.repeatRule)
        #expect(reloaded.nextTaskID == task.nextTaskID)
    }
}
