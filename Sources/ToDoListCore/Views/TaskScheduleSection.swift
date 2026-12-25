import SwiftUI
#if os(iOS)
import UIKit
#endif

/// 編輯畫面的截止時間、鬧鐘、重複與工時
struct TaskScheduleSection: View {
    @Binding var draft: TaskDraft
    let alarms: AlarmCoordinator

    @Environment(\.openURL) private var openURL

    var body: some View {
        Section("時間與工時") {
            Toggle("設定截止日期與時間", isOn: $draft.hasDueDate)
            if draft.hasDueDate {
                DatePicker("截止時間", selection: $draft.dueDate, displayedComponents: [.date, .hourAndMinute])
                alarmRows
                repeatRows
            }

            Stepper(draft.estimatedMinutes == 0 ? "預估工時：未設定" : "預估工時：\(draft.estimatedMinutes) 分鐘", value: $draft.estimatedMinutes, in: 0...480, step: 15)
        }
    }

    @ViewBuilder
    private var alarmRows: some View {
        let isUnsupported = alarms.authorization == .unsupported
        Toggle(isOn: $draft.hasAlarm) {
            Text("鬧鐘")
            if isUnsupported {
                Text("需要 iOS 26 以上")
            }
        }
        .disabled(isUnsupported)
        // 打開開關，或編輯已有鬧鐘的任務時，還沒問過才會詢問
        .task(id: draft.hasAlarm) {
            if draft.hasAlarm {
                await alarms.requestAuthorization()
            }
        }

        if draft.hasAlarm && !isUnsupported {
            Picker("提前", selection: $draft.alarmLeadMinutes) {
                ForEach(TaskItem.alarmLeadOptions, id: \.self) { minutes in
                    Text(TaskItem.alarmLeadLabel(minutes)).tag(minutes)
                }
            }
            alarmStatus
        }
    }

    @ViewBuilder
    private var alarmStatus: some View {
        switch alarms.status(for: draft) {
        case .denied:
            statusText("未允許鬧鐘，不會響", .red)
            #if os(iOS)
            Button("前往設定") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            #endif
        case .completed:
            statusText("任務已完成，不會響", .secondary)
        case .past:
            statusText("這個時間已經過了，不會響", .orange)
        case .failed:
            statusText("鬧鐘沒有設定成功，不會響", .red)
        case .willRing(let date):
            statusText("會在 \(date.formatted(.dateTime.month().day().hour().minute())) 響", .secondary)
        case nil:
            EmptyView()
        }
    }

    private func statusText(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(color)
    }

    @ViewBuilder
    private var repeatRows: some View {
        Picker("重複", selection: $draft.repeatUnit) {
            Text("不重複").tag(RepeatUnit?.none)
            ForEach(RepeatUnit.allCases) { unit in
                Text(unit.displayName).tag(RepeatUnit?.some(unit))
            }
        }
        if let unit = draft.repeatUnit {
            Stepper(
                RepeatRule(unit: unit, interval: draft.repeatInterval).displayText,
                value: $draft.repeatInterval, in: RepeatRule.intervalRange
            )
        }
    }
}
