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

    @State private var applyRemoveTag: Bool = false
    @State private var removedTag: TaskTag = TaskTag.presets[0]
    @State private var applyDueDate: Bool = false
    @State private var clearDueDate: Bool = false
    @State private var newDueDate: Date = TaskDraft.defaultDueDate(now: Date())
    @State private var applyEstimate: Bool = false
    @State private var newEstimate: Int = 30

    private var hasTagConflict: Bool {
        applyTag && applyRemoveTag && selectedTag.name == removedTag.name
    }

    private var hasNoChanges: Bool {
        !(applyStatus || applyPriority || applyTag || applyRemoveTag || applyDueDate || applyEstimate)
    }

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

                    Toggle("移除標籤", isOn: $applyRemoveTag)
                    if applyRemoveTag {
                        Picker("要移除的標籤", selection: $removedTag) {
                            ForEach(store.availableTags) { tag in
                                Text("#\(tag.name)").tag(tag)
                            }
                        }
                    }
                    if hasTagConflict {
                        Text("不能同時加入和移除同一個標籤")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Toggle("修改截止日期", isOn: $applyDueDate)
                    if applyDueDate {
                        Picker("動作", selection: $clearDueDate) {
                            Text("設定").tag(false)
                            Text("清除").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if !clearDueDate {
                            DatePicker("截止時間", selection: $newDueDate, displayedComponents: [.date, .hourAndMinute])
                        }
                    }

                    Toggle("修改預估工時", isOn: $applyEstimate)
                    if applyEstimate {
                        Stepper(
                            newEstimate == 0 ? "預估工時：未設定" : "預估工時：\(newEstimate) 分鐘",
                            value: $newEstimate, in: 0...480, step: 15
                        )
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
                        if applyRemoveTag {
                            store.batchRemoveTag(ids: selectedIDs, tag: removedTag)
                        }
                        if applyDueDate {
                            store.batchSetDueDate(ids: selectedIDs, dueDate: clearDueDate ? nil : newDueDate)
                        }
                        if applyEstimate {
                            store.batchSetEstimate(ids: selectedIDs, minutes: newEstimate)
                        }
                        onDone()
                        dismiss()
                    }
                    .disabled(hasNoChanges || hasTagConflict)
                }
            }
        }
    }
}
