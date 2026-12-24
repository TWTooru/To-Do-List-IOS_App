import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("TaskDraft Tests")
struct TaskDraftTests {
    @Test func presetIDsAreStable() {
        #expect(TaskTag.presets[0].id.uuidString == "00000000-0000-0000-0000-000000000001")
        #expect(Set(TaskTag.presets.map(\.id)).count == 5)
    }
    @Test func legacyTagsMapToPresetsWithoutDuplicates() {
        let old = [TaskTag(name: "工作"), TaskTag(name: "工作"), TaskTag(name: "社團")]
        let result = TaskTag.canonicalized(old)
        #expect(result == [TaskTag.presets[0], old[2]])
    }
    @Test func editingKeepsUnknownTagAndMissingEstimate() {
        let club = TaskTag(name: "社團")
        let task = TaskItem(title: "A", tags: [TaskTag.presets[0], club])
        let draft = TaskDraft(task: task)
        #expect(draft.estimatedMinutes == 0)
        let saved = draft.makeTask(availableTags: TaskTag.presets)
        #expect(saved.tags == [TaskTag.presets[0], club])
        #expect(saved.estimatedMinutes == nil)
        #expect(saved.id == task.id)
    }
    @Test func newTaskDefaultsToThirtyMinutes() {
        #expect(TaskDraft(task: nil).estimatedMinutes == 30)
    }
    @Test func reloadedLegacyFileUsesPresetTags() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tasks-\(UUID().uuidString).json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([TaskItem(title: "A", tags: [TaskTag(name: "工作")])]).write(to: url)
        #expect(TaskStore(storageURL: url).tasks[0].tags == [TaskTag.presets[0]])
    }
}
