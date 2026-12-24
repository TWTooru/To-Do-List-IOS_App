import SwiftUI
import ToDoListCore

@main
struct ToDoListApp: App {
    @State private var store = TaskStore()

    var body: some Scene {
        WindowGroup {
            TaskListView(store: store)
        }
    }
}
