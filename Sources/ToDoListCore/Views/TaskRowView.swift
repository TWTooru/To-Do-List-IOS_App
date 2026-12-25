import SwiftUI

public struct TaskRowView: View {
    public let task: TaskItem
    public let isSelected: Bool
    public let isSelectionMode: Bool
    public let willRing: Bool
    public let onToggleComplete: () -> Void
    public let onSelect: () -> Void

    public init(
        task: TaskItem,
        isSelected: Bool,
        isSelectionMode: Bool,
        willRing: Bool,
        onToggleComplete: @escaping () -> Void,
        onSelect: @escaping () -> Void
    ) {
        self.task = task
        self.isSelected = isSelected
        self.isSelectionMode = isSelectionMode
        self.willRing = willRing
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

                wrappingRow { dueAndEstimate }

                if task.status != .completed, task.alarmDate != nil || task.repeatRule != nil {
                    wrappingRow { alarmAndRepeat }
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

    /// 一行放不下時改成直排，避免文字被截斷
    private func wrappingRow(@ViewBuilder content: () -> some View) -> some View {
        let content = content()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content }
            VStack(alignment: .leading, spacing: 4) { content }
                .fixedSize(horizontal: false, vertical: true)
        }
        .labelStyle(CompactLabelStyle())
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var dueAndEstimate: some View {
        if let dueDate = task.dueDate {
            let isOverdue = task.isOverdue(at: Date())
            Label {
                Text(dueDate, format: .dateTime.month().day().hour().minute())
            } icon: {
                Image(systemName: "calendar.badge.clock")
            }
            .foregroundStyle(isOverdue ? .red : .secondary)

            if isOverdue {
                Text("已逾期")
                    .fontWeight(.semibold)
                    .foregroundStyle(.red)
            }
        }

        if let est = task.formattedEstimatedTime {
            Label(est, systemImage: "hourglass")
        }
    }

    @ViewBuilder
    private var alarmAndRepeat: some View {
        if let dueDate = task.dueDate, let alarmDate = task.alarmDate {
            // 和截止同一天時只寫時間
            let isSameDay = Calendar.current.isDate(alarmDate, inSameDayAs: dueDate)
            Label {
                Text(alarmDate, format: isSameDay
                    ? .dateTime.hour().minute()
                    : .dateTime.month().day().hour().minute())
            } icon: {
                Image(systemName: willRing ? "bell.fill" : "bell.slash")
                    .accessibilityLabel(willRing ? "鬧鐘會響" : "鬧鐘不會響")
            }
        }

        if let rule = task.repeatRule {
            Label(rule.displayText, systemImage: "repeat")
        }
    }
}

/// List 內建的 Label 樣式會留很寬的間距，也無法正確判斷一行放不放得下
private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}
