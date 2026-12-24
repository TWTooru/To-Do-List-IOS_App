import SwiftUI

public struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss
    public var store: TaskStore
    public let existingTask: TaskItem?

    @State private var title: String
    @State private var priority: TaskPriority
    @State private var status: TaskStatus
    @State private var selectedTags: Set<TaskTag>
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var estimatedMinutes: Int
    @State private var notes: String

    public init(store: TaskStore, task: TaskItem?) {
        self.store = store
        self.existingTask = task
        _title = State(initialValue: task?.title ?? "")
        _priority = State(initialValue: task?.priority ?? .p3)
        _status = State(initialValue: task?.status ?? .todo)
        _selectedTags = State(initialValue: Set(task?.tags ?? []))
        _hasDueDate = State(initialValue: task?.dueDate != nil)
        _dueDate = State(initialValue: task?.dueDate ?? Date())
        _estimatedMinutes = State(initialValue: task?.estimatedMinutes ?? 30)
        _notes = State(initialValue: task?.notes ?? "")
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("基本資訊") {
                    TextField("任務名稱", text: $title)

                    Picker("優先級", selection: $priority) {
                        ForEach(TaskPriority.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }

                    Picker("狀態", selection: $status) {
                        ForEach(TaskStatus.allCases) { s in
                            Text(s.displayName).tag(s)
                        }
                    }
                }

                Section("標籤（可多選）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.availableTags) { tag in
                                let isSelected = selectedTags.contains(tag)
                                Button {
                                    if isSelected {
                                        selectedTags.remove(tag)
                                    } else {
                                        selectedTags.insert(tag)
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
                    Toggle("設定截止日期與時間", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("截止時間", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                    }

                    Stepper("預估工時：\(estimatedMinutes) 分鐘", value: $estimatedMinutes, in: 0...480, step: 15)
                }

                Section("備註") {
                    TextEditor(text: $notes)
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
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveTask() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let sortedTags = store.availableTags.filter { selectedTags.contains($0) }
        let due = hasDueDate ? dueDate : nil
        let est = estimatedMinutes > 0 ? estimatedMinutes : nil

        if var existing = existingTask {
            existing.title = trimmedTitle
            existing.priority = priority
            existing.status = status
            existing.tags = sortedTags
            existing.dueDate = due
            existing.estimatedMinutes = est
            existing.notes = notes
            store.updateTask(existing)
        } else {
            let newTask = TaskItem(
                title: trimmedTitle,
                priority: priority,
                tags: sortedTags,
                dueDate: due,
                estimatedMinutes: est,
                notes: notes,
                status: status
            )
            store.addTask(newTask)
        }
    }
}
