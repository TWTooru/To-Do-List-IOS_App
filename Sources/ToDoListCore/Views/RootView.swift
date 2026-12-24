import SwiftUI

public struct RootView: View {
    @Bindable private var store: TaskStore

    public init(store: TaskStore) {
        self.store = store
    }

    public var body: some View {
        TabView {
            TaskListView(store: store)
                .tabItem { Label("任務", systemImage: "checklist") }

            TodayPlanView(store: store)
                .tabItem { Label("今日計畫", systemImage: "calendar") }
        }
        .alert(
            "資料儲存問題",
            isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } }),
            presenting: store.alert
        ) { _ in
            Button("好", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
    }
}
