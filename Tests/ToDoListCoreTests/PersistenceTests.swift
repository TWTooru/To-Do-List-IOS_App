import Foundation
import Testing
@testable import ToDoListCore

@MainActor
@Suite("Persistence Tests")
struct PersistenceTests {
    let corrupt = Data("not json".utf8)

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func corruptFileIsBackedUp() throws {
        let folder = try makeFolder()
        let url = folder.appendingPathComponent("tasks.json")
        try corrupt.write(to: url)
        let store = TaskStore(storageURL: url)
        #expect(store.tasks.isEmpty)
        guard case .loadFailed(let name) = store.alert else {
            Issue.record("expected loadFailed")
            return
        }
        #expect(try Data(contentsOf: folder.appendingPathComponent(name)) == corrupt)
        store.addTask(TaskItem(title: "A"))
        let reloaded = TaskStore(storageURL: url)
        #expect(reloaded.tasks.count == 1)
        #expect(reloaded.alert == nil)
    }

    @Test func failedBackupNeverOverwritesOriginal() throws {
        let url = try makeFolder().appendingPathComponent("tasks.json")
        try corrupt.write(to: url)
        let store = TaskStore(storageURL: url, copyFile: { _, _ in throw CocoaError(.fileWriteUnknown) })
        store.addTask(TaskItem(title: "A"))
        #expect(try Data(contentsOf: url) == corrupt)
        #expect(store.alert == .backupFailed)
        #expect(store.tasks.count == 1)
    }

    @Test func saveFailureKeepsTasksInMemory() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("tasks.json")
        let store = TaskStore(storageURL: url)
        store.addTask(TaskItem(title: "A"))
        #expect(store.alert == .saveFailed)
        #expect(store.tasks.count == 1)
    }
}
