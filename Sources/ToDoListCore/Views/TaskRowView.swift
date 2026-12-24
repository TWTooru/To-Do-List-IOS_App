import SwiftUI

public struct TaskRowView: View {
    public let task: TaskItem
    public let isSelected: Bool
    public let isSelectionMode: Bool
    public let onToggleComplete: () -> Void
    public let onSelect: () -> Void

    public init(
        task: TaskItem,
        isSelected: Bool,
        isSelectionMode: Bool,
        onToggleComplete: @escaping () -> Void,
        onSelect: @escaping () -> Void
    ) {
        self.task = task
        self.isSelected = isSelected
        self.isSelectionMode = isSelectionMode
        self.onToggleComplete = onToggleComplete
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if isSelectionMode {
                Button(action: onSelect) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            } else {
                Button(action: onToggleComplete) {
                    Image(systemName: task.status.systemImage)
                        .font(.title3)
                        .foregroundStyle(task.status.color)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(task.priority.label)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(task.priority.color.opacity(0.15))
                        .foregroundStyle(task.priority.color)
                        .clipShape(Capsule())

                    Text(task.title)
                        .font(.body.weight(.medium))
                        .strikethrough(task.status == .completed)
                        .foregroundStyle(task.status == .completed ? .secondary : .primary)
                        .lineLimit(2)

                    Spacer()

                    Text(task.status.displayName)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(task.status.color.opacity(0.12))
                        .foregroundStyle(task.status.color)
                        .clipShape(Capsule())
                }

                if !task.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(task.tags) { tag in
                                Text("#\(tag.name)")
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(tag.color.opacity(0.12))
                                    .foregroundStyle(tag.color)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                HStack(spacing: 12) {
                    if let dueDate = task.dueDate {
                        Label {
                            Text(dueDate, format: .dateTime.month().day().hour().minute())
                        } icon: {
                            Image(systemName: "calendar.badge.clock")
                        }
                        .font(.caption)
                        .foregroundStyle(task.isOverdue(at: Date()) ? .red : .secondary)

                        if task.isOverdue(at: Date()) {
                            Text("已逾期")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                        }
                    }

                    if let est = task.formattedEstimatedTime {
                        Label(est, systemImage: "hourglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !task.notes.isEmpty {
                    Text(task.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
