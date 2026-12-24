import SwiftUI

public struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss
    public var store: TaskStore
    public let existingTask: TaskItem?
    private let onAdd: (TaskItem) -> Void

    @State private var draft: TaskDraft

    public init(store: TaskStore, task: TaskItem?, onAdd: @escaping (TaskItem) -> Void = { _ in }) {
        self.store = store
        self.existingTask = task
        self.onAdd = onAdd
        _draft = State(initialValue: TaskDraft(task: task))
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("基本資訊") {
                    TextField("任務名稱", text: $draft.title)

                    Picker("優先級", selection: $draft.priority) {
                        ForEach(TaskPriority.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }

                    Picker("狀態", selection: $draft.status) {
                        ForEach(TaskStatus.allCases) { s in
                            Text(s.displayName).tag(s)
                        }
                    }
                }

                Section("標籤（可多選）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(draft.tagOptions(available: store.availableTags)) { tag in
                                let isSelected = draft.selectedTags.contains(tag)
                                Button {
                                    if isSelected {
                                        draft.selectedTags.remove(tag)
                                    } else {
                                        draft.selectedTags.insert(tag)
                                    }
                                } label: {
                                    Text("#\(tag.name)")
                                        .font(.subheadline)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(isSelected ? tag.color : tag.color.opacity(0.12))
                                        .foregroundStyle(isSelected ? .white : tag.color)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("時間與工時") {
                    Toggle("設定截止日期與時間", isOn: $draft.hasDueDate)
                    if draft.hasDueDate {
                        DatePicker("截止時間", selection: $draft.dueDate, displayedComponents: [.date, .hourAndMinute])
                    }

                    Stepper(draft.estimatedMinutes == 0 ? "預估工時：未設定" : "預估工時：\(draft.estimatedMinutes) 分鐘", value: $draft.estimatedMinutes, in: 0...480, step: 15)
                }

                Section("備註") {
                    TextEditor(text: $draft.notes)
                        .frame(minHeight: 100)
                }
            }
            .navigationTitle(existingTask == nil ? "新增任務" : "編輯任務")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        saveTask()
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveTask() {
        let task = draft.makeTask(availableTags: store.availableTags)
        if existingTask == nil {
            store.addTask(task)
            onAdd(task)
        } else {
            store.updateTask(task)
        }
    }
}
