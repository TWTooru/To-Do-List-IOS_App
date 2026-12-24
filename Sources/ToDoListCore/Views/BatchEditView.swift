import SwiftUI

public struct BatchEditView: View {
    @Environment(\.dismiss) private var dismiss
    public var store: TaskStore
    public let selectedIDs: Set<UUID>
    public let onDone: () -> Void

    @State private var applyStatus: Bool = false
    @State private var newStatus: TaskStatus = .inProgress
    @State private var applyPriority: Bool = false
    @State private var newPriority: TaskPriority = .p2
    @State private var applyTag: Bool = false
    @State private var selectedTag: TaskTag = TaskTag.presets[0]

    public init(store: TaskStore, selectedIDs: Set<UUID>, onDone: @escaping () -> Void) {
        self.store = store
        self.selectedIDs = selectedIDs
        self.onDone = onDone
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("已選取 \(selectedIDs.count) 個任務") {
                    Toggle("修改狀態", isOn: $applyStatus)
                    if applyStatus {
                        Picker("新狀態", selection: $newStatus) {
                            ForEach(TaskStatus.allCases) { s in
                                Text(s.displayName).tag(s)
                            }
                        }
                    }

                    Toggle("修改優先級", isOn: $applyPriority)
                    if applyPriority {
                        Picker("新優先級", selection: $newPriority) {
                            ForEach(TaskPriority.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                    }

                    Toggle("加入標籤", isOn: $applyTag)
                    if applyTag {
                        Picker("標籤", selection: $selectedTag) {
                            ForEach(store.availableTags) { tag in
                                Text("#\(tag.name)").tag(tag)
                            }
                        }
                    }
                }
            }
            .navigationTitle("批次修改")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("套用") {
                        if applyStatus {
                            store.batchUpdateStatus(ids: selectedIDs, status: newStatus)
                        }
                        if applyPriority {
                            store.batchUpdatePriority(ids: selectedIDs, priority: newPriority)
                        }
                        if applyTag {
                            store.batchAddTag(ids: selectedIDs, tag: selectedTag)
                        }
                        onDone()
                        dismiss()
                    }
                    .disabled(!applyStatus && !applyPriority && !applyTag)
                }
            }
        }
    }
}
