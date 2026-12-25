import SwiftUI
import ToDoListCore

@main
struct ToDoListApp: App {
    @State private var store = TaskStore(alarms: AlarmCoordinator(scheduler: makeSystemAlarmScheduler()))

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
        }
    }
}
