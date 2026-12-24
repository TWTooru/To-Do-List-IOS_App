import SwiftUI

/// 刪除後顯示 5 秒的復原列
struct UndoBanner: View {
    let store: TaskStore
    let batch: DeletedBatch

    var body: some View {
        HStack {
            Text("已刪除 \(batch.entries.count) 項")
                .font(.subheadline)
            Spacer()
            Button("復原") {
                store.undoLastDeletion()
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding()
        .background(.bar)
        .task(id: batch.id) {
            do {
                try await Task.sleep(for: .seconds(5))
                store.dismissUndo(id: batch.id)
            } catch {
                // 畫面消失時取消，保留復原機會
            }
        }
    }
}
