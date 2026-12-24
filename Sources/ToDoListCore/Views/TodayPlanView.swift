import SwiftUI

struct TodayPlanView: View {
    let store: TaskStore

    @AppStorage("todayAvailableMinutes") private var availableMinutes = 120
    @State private var plan: TodayPlan?

    private var scheduled: [TaskItem] {
        TodayPlan.resolve(plan?.scheduled ?? [], in: store.tasks)
    }

    private var overflow: [TaskItem] {
        TodayPlan.resolve(plan?.overflow ?? [], in: store.tasks)
    }

    private var hasCandidates: Bool {
        store.tasks.contains { $0.status == .todo || $0.status == .inProgress }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Stepper(value: $availableMinutes, in: 30...720, step: 15) {
                        LabeledContent("今天可用時間", value: TaskItem.formatMinutes(availableMinutes))
                    }
                    Button(plan == nil ? "安排今天" : "重新安排") {
                        plan = TodayPlanner.makePlan(
                            tasks: store.tasks,
                            availableMinutes: availableMinutes,
                            now: Date(),
                            calendar: .current
                        )
                    }
                    .disabled(!hasCandidates)
                }

                if plan != nil {
                    scheduledSection
                    if !overflow.isEmpty {
                        Section("排不下") {
                            ForEach(overflow) { task in
                                row(task, number: nil)
                            }
                        }
                    }
                }

                if !hasCandidates && scheduled.isEmpty && overflow.isEmpty {
                    ContentUnavailableView("今天沒有需要安排的任務", systemImage: "checkmark.circle")
                }
            }
            .navigationTitle("今日計畫")
        }
    }

    @ViewBuilder
    private var scheduledSection: some View {
        let tasks = scheduled
        if !tasks.isEmpty {
            let total = tasks.map(TodayPlanner.plannedMinutes).reduce(0, +)
            let isOver = total > availableMinutes
            Section {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    row(task, number: index + 1)
                }
            } header: {
                Text("已排 \(TaskItem.formatMinutes(total)) / \(TaskItem.formatMinutes(availableMinutes))"
                     + (isOver ? "，超出可用時間" : ""))
                    .foregroundStyle(isOver ? .red : .secondary)
            }
        }
    }

    private func row(_ task: TaskItem, number: Int?) -> some View {
        let isCompleted = task.status == .completed
        return HStack(alignment: .top, spacing: 10) {
            Button {
                store.toggleComplete(id: task.id)
            } label: {
                Image(systemName: task.status.systemImage)
                    .font(.title3)
                    .foregroundStyle(task.status.color)
            }
            .buttonStyle(.plain)

            if let number {
                Text("\(number)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(task.priority.label)
                        .font(.caption2.bold())
                        .foregroundStyle(task.priority.color)
                    Text(task.title)
                        .strikethrough(isCompleted)
                        .foregroundStyle(isCompleted ? .secondary : .primary)
                }
                HStack(spacing: 10) {
                    Text(TaskItem.formatMinutes(TodayPlanner.plannedMinutes(for: task)))
                    if let dueDate = task.dueDate {
                        Text(dueDate, format: .dateTime.month().day().hour().minute())
                            .foregroundStyle(task.isOverdue(at: Date()) ? .red : .secondary)
                        if task.isOverdue(at: Date()) {
                            Text("已逾期").foregroundStyle(.red)
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if (task.estimatedMinutes ?? 0) <= 0 {
                    Text("未填工時，以 30 分計")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }
}
