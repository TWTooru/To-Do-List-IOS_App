import Foundation

/// 測試共用的台北時間
let taipei: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
    return calendar
}()

/// 例：at("2026-12-30 14:00")、at("2026-12-30 23:59:59")
func at(_ text: String) -> Date {
    let n = text.split { !$0.isNumber }.map { Int($0)! }
    return taipei.date(from: DateComponents(
        year: n[0], month: n[1], day: n[2], hour: n[3], minute: n[4], second: n.count > 5 ? n[5] : 0
    ))!
}
