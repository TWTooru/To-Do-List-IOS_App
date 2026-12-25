import Foundation

public enum RepeatUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .day: return "天"
        case .week: return "週"
        case .month: return "月"
        }
    }
}

/// 每 N 天、週、月重複
public struct RepeatRule: Codable, Equatable, Sendable {
    public static let intervalRange = 1...30

    public var unit: RepeatUnit
    public var interval: Int
    /// 每月重複原本的日子（例如 31）；nil 表示以截止日期的日子為準
    public var anchorDay: Int?

    public init(unit: RepeatUnit, interval: Int, anchorDay: Int? = nil) {
        self.unit = unit
        self.interval = interval
        self.anchorDay = anchorDay
    }

    public var displayText: String {
        "每 \(interval) \(unit == .month ? "個月" : unit.displayName)"
    }

    /// 從原訂時間往後算，第一個晚於現在的時間
    public func nextDate(after due: Date, now: Date, calendar: Calendar) -> Date {
        // 資料檔可能有不合理的間隔，至少要往後移動
        let step = max(1, interval)
        var count = step
        var next = date(due, adding: count, calendar: calendar)
        while next <= now {
            count += step
            next = date(due, adding: count, calendar: calendar)
        }
        return next
    }

    private func date(_ due: Date, adding count: Int, calendar: Calendar) -> Date {
        switch unit {
        case .day:
            return calendar.date(byAdding: .day, value: count, to: due)!
        case .week:
            return calendar.date(byAdding: .day, value: count * 7, to: due)!
        case .month:
            // 小月排在最後一天，之後的月份回到原本的日子
            let shifted = calendar.date(byAdding: .month, value: count, to: due)!
            let lastDay = calendar.range(of: .day, in: .month, for: shifted)!.count
            let day = min(anchorDay ?? calendar.component(.day, from: due), lastDay)
            return calendar.date(byAdding: .day, value: day - calendar.component(.day, from: shifted), to: shifted)!
        }
    }
}
