# 鬧鐘與重複任務 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 任務可以在截止時間前響起真正的鬧鐘，並在完成後自動排出下一次。

**Architecture:** 下次日期與響鈴時間是 `Models/` 裡的純規則。`TaskStore` 統一處理完成與收回，每次資料變動後把任務交給 `AlarmCoordinator`，由它對照「應該響的」與「系統已排的」。AlarmKit 包在 `AlarmScheduling` 協定後面，只出現在一個檔案，測試使用假的版本。

**Tech Stack:** Swift 6、SwiftUI、Observation、AlarmKit（iOS 26+）、Swift Testing、Xcode 27

**Spec:** `docs/superpowers/specs/2026-12-26-alarm-and-repeat-design.md`

## Global Constraints

- App 支援 iOS 17 以上；鬧鐘只在 iOS 26 以上提供；套件保留 macOS 14 以便執行 `swift test`。
- 不加第三方套件；介面文字使用繁體中文；資料修改統一經過 `TaskStore`。
- 舊的 `tasks.json` 必須讀得進來；新欄位都是選填。
- `import AlarmKit` 只出現在 `SystemAlarmScheduler.swift`。
- 不做：一般通知、多個鬧鐘、貪睡、自訂鈴聲、「每週一三五」、結束日期、批次修改鬧鐘或重複、倒數畫面與小工具。
- 在 `alarm-and-repeat` 分支工作，不 push。commit 訊息結尾加上 `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`。
- 單元測試：`swift test`。App 編譯（以下稱「App build」）：
  `xcodebuild -project App/ToDoList.xcodeproj -scheme ToDoList -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO build`，預期 `** BUILD SUCCEEDED **`。
  兩者互不相依，都要跑時同時執行。
- 測試日期一律用 `Asia/Taipei` 的公曆 `Calendar`，並傳入固定的現在時間。

## Review Focus

1. 只改下一次的「時間」、沒改日子（2/28 10:00 改成 15:00）：每月重複仍回到 31 號（Task 2）。
2. 資料檔裡的重複間隔是 0 或負數：當成 1，不可無限迴圈（Task 2）。
3. 同時把多個重複任務批次設為完成：每個都排出自己的下一次，位置正確（Task 3）。
4. 鬧鐘正在響時打開 App 或修改別的任務：不可被關掉（Task 4）。
5. 任務名稱含有 `%` 或 `%@`：響鈴畫面照原樣顯示（Task 1，在模擬器確認）。

## 檔案

| 檔案 | 責任 |
|---|---|
| `Alarms/AlarmScheduling.swift`（新） | 協定、權限狀態、請求型別、不支援時的版本 |
| `Alarms/SystemAlarmScheduler.swift`（新） | AlarmKit 實作與建立函式 |
| `Alarms/AlarmCoordinator.swift`（新） | 對照與同步、權限、失敗紀錄 |
| `Models/RepeatRule.swift`（新） | 重複規則與下次日期 |
| `Models/TaskItem.swift`、`Models/TaskDraft.swift` | 新欄位、響鈴時間、草稿 |
| `ViewModels/TaskStore.swift` | 完成、收回、觸發同步 |
| `Views/TaskScheduleSection.swift`（新） | 編輯畫面的「時間與工時」區塊 |
| `Views/TaskEditorView.swift`、`TaskRowView.swift`、`TaskListView.swift`、`RootView.swift` | 接上畫面 |
| `App/Info.plist`（新）、`project.pbxproj`、`ToDoListApp.swift` | 用途說明與啟動 |

表中未寫開頭的路徑都在 `Sources/ToDoListCore/` 底下，測試在 `Tests/ToDoListCoreTests/`。

---

### Task 1: 接上系統鬧鐘

先做這項，因為它會證明不加小工具延伸套件是否可行。

**Files:**
- Create: `Alarms/AlarmScheduling.swift`、`Alarms/SystemAlarmScheduler.swift`、`App/Info.plist`
- Modify: `App/ToDoList.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces（全部 `public`）：

```swift
enum AlarmAuthorization: Sendable { case unsupported, notDetermined, denied, authorized }
struct AlarmRequest: Equatable, Sendable { let id: UUID; let title: String; let date: Date }
struct ScheduledAlarm: Equatable, Sendable { let id: UUID; let date: Date? }

@MainActor protocol AlarmScheduling: AnyObject {
    var authorization: AlarmAuthorization { get }
    func requestAuthorization() async -> AlarmAuthorization
    func scheduledAlarms() throws -> [ScheduledAlarm]
    func schedule(_ request: AlarmRequest) async throws
    /// 尚未響的取消，正在響的停止
    func cancel(id: UUID) throws
}
final class UnsupportedAlarmScheduler: AlarmScheduling  // authorization 為 .unsupported，其餘不做事
@MainActor func makeSystemAlarmScheduler() -> any AlarmScheduling
```

- [ ] **Step 1: 建立協定與 `UnsupportedAlarmScheduler`**，如上。
- [ ] **Step 2: 實作 `SystemAlarmScheduler`**
  - 檔案內用 `#if canImport(AlarmKit)`，類別標 `@available(iOS 26.0, *)`；`makeSystemAlarmScheduler()` 在其他情況回傳 `UnsupportedAlarmScheduler`。
  - 使用 `.alarm(schedule: .fixed(date), attributes:)`，只提供 `alert`，不提供倒數或第二個按鈕。
  - iOS 26.1 以上用 `Alert(title:)`；26.0 用帶 `stopButton` 的版本，文字為「停止」。
  - 標題用 `LocalizedStringResource` 的字串插值 `"\(title)"`，不可把任務名稱當成 key。
  - `requestAuthorization()` 丟出錯誤時，回傳目前的權限狀態。
- [ ] **Step 3: 加入用途說明**

  `App/Info.plist` 只放 `NSAlarmKitUsageDescription` =「在任務截止前響鈴提醒你，手機靜音時也會響。」
  兩個 target 設定（`...0018`、`...0019`）加上 `INFOPLIST_FILE = Info.plist`，保留 `GENERATE_INFOPLIST_FILE = YES`。

- [ ] **Step 4: 編譯並檢查**

  同時執行 `swift test`（預期 45 個測試通過）與 App build，接著：
  `plutil -extract NSAlarmKitUsageDescription raw .build/xcode/Build/Products/Debug-iphonesimulator/ToDoList.app/Info.plist`
  預期印出上面的說明文字；`CFBundleDisplayName` 仍是「待辦清單」。

- [ ] **Step 5: 在模擬器證明會響**

  在 `ToDoListApp.swift` 暫時加入 `.task`：要求權限後，排一個 60 秒後、名稱為「看醫生 100%@」的鬧鐘。安裝到 iPhone 18 Pro 模擬器，按允許，鎖定畫面等待。
  預期：全螢幕或橫幅鬧鐘響起，名稱照原樣顯示，按停止後結束。再試一次「響的時候呼叫 `cancel(id:)`」，預期停止。
  **如果排程要求小工具延伸套件，停下來告訴使用者，不要自行加入。**
  完成後移除暫時的程式碼，用 `git diff App/ToDoListApp.swift` 確認沒有殘留。

- [ ] **Step 6: Commit** `feat: add system alarm scheduler`

---

### Task 2: 重複規則、響鈴時間與任務欄位

**Files:**
- Create: `Models/RepeatRule.swift`
- Modify: `Models/TaskItem.swift`、`Models/TaskDraft.swift`、`ViewModels/TaskStore.swift`（只改 `batchSetDueDate`）
- Test: `RepeatRuleTests.swift`、`AlarmDateTests.swift`（新）、`TaskDraftTests.swift`、`PersistenceTests.swift`

**Interfaces:**
- Produces：

```swift
public enum RepeatUnit: String, Codable, CaseIterable, Identifiable, Sendable { case day, week, month }
public struct RepeatRule: Codable, Equatable, Sendable {
    public static let intervalRange = 1...30
    public var unit: RepeatUnit
    public var interval: Int
    /// 每月重複原本的日子；nil 表示以截止日期的日子為準
    public var anchorDay: Int?
    public init(unit: RepeatUnit, interval: Int, anchorDay: Int? = nil)
    public var displayText: String          // 「每 4 週」「每 1 天」「每 2 個月」
    public func nextDate(after due: Date, now: Date, calendar: Calendar) -> Date
}
// TaskItem（init 新增 alarmLeadMinutes、repeatRule 參數，預設 nil）
public static let alarmLeadOptions = [0, 10, 30, 60, 120, 1440]
public static func alarmLeadLabel(_ minutes: Int) -> String  // 準時、10 分鐘、30 分鐘、1 小時、2 小時、1 天
public var alarmLeadMinutes: Int?
public var repeatRule: RepeatRule?
public internal(set) var nextTaskID: UUID?
public var alarmDate: Date?                          // 截止減提前，捨去秒數；不看狀態
public func pendingAlarmDate(at now: Date) -> Date?  // 已完成或 alarmDate <= now 時為 nil
public mutating func changeDueDate(to newDate: Date?, calendar: Calendar = .current)
// TaskDraft
public var hasAlarm: Bool                 // 預設 false
public var alarmLeadMinutes: Int          // 預設 60
public var repeatUnit: RepeatUnit?        // nil 表示不重複
public var repeatInterval: Int            // 預設 1
public var alarmDate: Date?               // 供畫面預覽；沒開截止或鬧鐘時為 nil
```

- [ ] **Step 1: 寫 `RepeatRuleTests`**，參數化比對 `nextDate`：

| 規則 | 截止 | 現在 | 預期 |
|---|---|---|---|
| 每 4 週 | 2026-12-30 14:00 | 2026-12-31 10:00 | 2027-01-27 14:00 |
| 每 4 週 | 2026-12-30 14:00 | 2026-12-29 10:00 | 2027-01-27 14:00 |
| 每 1 天 | 2026-12-20 09:00 | 2026-12-26 10:00 | 2026-12-27 09:00 |
| 每 1 天 | 2026-12-25 09:00 | 2026-12-26 09:00 | 2026-12-27 09:00（剛好等於現在也算過了） |
| 每 1 月 | 2027-01-31 10:00 | 2027-01-31 11:00 | 2027-02-28 10:00 |
| 每 1 月，anchorDay 31 | 2027-02-28 10:00 | 2027-02-28 11:00 | 2027-03-31 10:00 |
| 每 1 月 | 2028-01-31 10:00 | 2028-01-31 11:00 | 2028-02-29 10:00 |
| 每 2 月 | 2026-12-15 10:00 | 2026-12-15 11:00 | 2027-02-15 10:00 |
| 每 0 天 | 2026-12-26 09:00 | 2026-12-26 10:00 | 2026-12-27 09:00 |

- [ ] **Step 2: 寫 `AlarmDateTests`**
  - 截止 12/30 14:00：提前 60 → 13:00；0 → 14:00；1440 → 12/29 14:00。
  - 截止 23:59:59、提前 60 → 22:59:00。
  - 沒有截止或沒有提前時間 → `nil`。
  - `pendingAlarmDate`：現在等於響鈴時間 → `nil`；早 1 秒 → 有值；`.completed` → `nil`；`.paused` → 有值。
- [ ] **Step 3: 寫欄位與草稿的測試**
  - `changeDueDate(to: nil)` 後，`alarmLeadMinutes` 和 `repeatRule` 都是 `nil`；`batchSetDueDate(ids:dueDate: nil)` 也一樣。
  - `anchorDay` 為 31、截止 2/28 10:00：改成 2/28 15:00 後仍為 31；改成 2/27 後為 `nil`。經由 `TaskDraft` 編輯結果相同。
  - 草稿開啟鬧鐘與重複、但 `hasDueDate == false`：`makeTask` 的兩個欄位都是 `nil`。
  - 只改標題再存檔：`alarmLeadMinutes`、`repeatRule`（含 `anchorDay`）、`nextTaskID` 不變。
  - `PersistenceTests`：新欄位在重建 store 後仍在；`CompletionTests` 現有的舊 JSON 能讀取，且新欄位為 `nil`。
- [ ] **Step 4: 執行 `swift test`**，預期因缺少型別而編譯失敗。
- [ ] **Step 5: 實作**
  - `nextDate`：第 k 次（k 從 1 開始）一律從原截止時間加 `k × max(1, interval)`，不從前一個結果累加，取第一個晚於 `now` 的。月份的日子為 `min(anchorDay ?? 截止的日子, 該月天數)`，時、分、秒沿用截止時間。
  - `changeDueDate`：新舊日期不在同一天才清除 `anchorDay`。`TaskDraft.makeTask` 與 `batchSetDueDate` 都呼叫它。
  - 草稿的單位維持「月」時保留 `anchorDay`，其他情況為 `nil`。
- [ ] **Step 6: 執行 `swift test`**，預期全部通過。
- [ ] **Step 7: Commit** `feat: add repeat rules and alarm time`

---

### Task 3: 完成後排出下一次

**Files:**
- Modify: `ViewModels/TaskStore.swift`
- Test: `RepeatCompletionTests.swift`（新）

**Interfaces:**
- Consumes: Task 2 的 `RepeatRule.nextDate`、`TaskItem.nextTaskID`。
- Produces: `TaskStore.init(storageURL:copyFile:now:calendar:)`，新增 `now: @escaping () -> Date = { Date() }`、`calendar: Calendar = .current`。原本用 `Date()` 設定 `updatedAt` 的地方都改用 `now()`。

- [ ] **Step 1: 寫失敗的測試**。基準任務：「看醫生」，截止 12/30 14:00、每 4 週、提前 60、P1、標籤「健康」、工時 60、備註「帶健保卡」、狀態「進行中」；現在是 12/31 10:00。

```swift
@Test(arguments: ["toggle", "batch", "editor"])
func everyRouteCreatesOneNext(route: String)      // 共 2 筆；[0] 已完成，[1] 待辦且截止 2027-01-27 14:00
@Test func nextCopiesContent()                    // 名稱、優先級、標籤、工時、備註、提前、重複相同；id 不同；nextTaskID 為 nil
@Test func nextIsPlacedAfterCompletedTask()       // [醫生, B] → [醫生✓, 醫生, B]，sortOrder 為 0,1,2
@Test func completingTwiceCreatesOneNext()        // 已完成再批次設為完成，仍為 2 筆
@Test func batchCompletesSeveralRepeats()         // [A, B, C] 全為重複 → [A✓, A, B✓, B, C✓, C]
@Test func uncompletingRemovesUntouchedNext()     // 回到 1 筆、「進行中」、nextTaskID 為 nil、lastDeletion 為 nil
@Test func uncompletingAfterReloadRemovesNext()   // 重建 store 後再取消完成，結果相同
@Test(arguments: ["edit", "status", "batchTag"])
func uncompletingKeepsChangedNext(change: String) // 仍為 2 筆；再次完成後還是 2 筆
@Test func draggingNextIsNotAChange()             // 拖曳後取消完成，仍會收回
@Test func deletingRecordKeepsNext()              // 刪除已完成的那筆，下一次仍在
@Test func deletingActiveStopsRepeating()         // 刪除未完成的那筆後不再產生；復原後設定仍在
@Test func monthlyAnchorSurvivesFebruary()        // 1/31 → 2/28 → 3/31，連續完成兩次
@Test func plainTaskCreatesNothing()              // 不重複的任務完成後仍為 1 筆
```

  「改過」的測試要讓 `now` 前進 1 分鐘後再修改。

- [ ] **Step 2: 執行 `swift test --filter RepeatCompletionTests`**，預期失敗。
- [ ] **Step 3: 實作** `private func statusDidChange(id: UUID, from old: TaskStatus)`
  - `addTask`（`old` 為 `.todo`）、`updateTask`、`toggleComplete`、`batchUpdateStatus` 在改完資料後呼叫。批次要先收集所有 `(id, old)`，改完再逐一呼叫，因為插入會改變索引。
  - 進入完成：有重複規則和截止時間，而且 `nextTaskID` 對應的任務不在清單裡，才建立下一次。下一次的 `createdAt` 與 `updatedAt` 使用同一個 `now()`，並寫入 `anchorDay`（沿用，或取這次截止的日子）。
  - 離開完成：下一次還在，且 `updatedAt == createdAt`、狀態為 `.todo`、`nextTaskID == nil` 時，直接從 `tasks` 移除並清除 `nextTaskID`，不經過 `batchDelete`。
- [ ] **Step 4: 執行 `swift test`**，預期全部通過，包括原有的 `CompletionTests` 和 `UndoTests`。
- [ ] **Step 5: Commit** `feat: create next task when a repeat is completed`

---

### Task 4: 讓鬧鐘跟著任務

**Files:**
- Create: `Alarms/AlarmCoordinator.swift`
- Modify: `ViewModels/TaskStore.swift`、`Views/RootView.swift`、`App/ToDoListApp.swift`
- Test: `AlarmCoordinatorTests.swift`、`FakeAlarmScheduler.swift`（新）

**Interfaces:**
- Consumes: Task 1 的 `AlarmScheduling`、`makeSystemAlarmScheduler()`；Task 2 的 `alarmDate`、`pendingAlarmDate(at:)`。
- Produces：

```swift
@MainActor @Observable public final class AlarmCoordinator {
    public private(set) var authorization: AlarmAuthorization
    public init(scheduler: any AlarmScheduling, now: @escaping () -> Date = { Date() })
    public func requestAuthorization() async     // 只在 .notDetermined 時詢問，之後重新同步
    public func willRing(_ task: TaskItem) -> Bool
    func update(tasks: [TaskItem], keepsUnknown: Bool)
    func waitUntilIdle() async                   // 測試用
    var onFailure: ((String) -> Void)?           // 傳入任務名稱
}
// TaskStore：init 新增 alarms 參數，預設使用 UnsupportedAlarmScheduler
public let alarms: AlarmCoordinator
public func refreshAlarms()                      // 重讀權限並同步
// StoreAlert
case alarmFailed(taskTitle: String)
public var title: String                         // 「資料儲存問題」；alarmFailed 為「鬧鐘設定失敗」
```

  `alarmFailed` 的訊息：「「看醫生」的鬧鐘沒有設定成功，不會響。」

- [ ] **Step 1: 寫 `FakeAlarmScheduler`**：以字典保存鬧鐘，記錄 `schedule` 與 `cancel` 的呼叫，可設定權限、指定名稱排程失敗，以及讓 `schedule` 暫停到測試放行。
- [ ] **Step 2: 寫失敗的測試**，透過 `TaskStore` 操作，每次用 `await store.alarms.waitUntilIdle()` 等待：
  - 新增 → 排在 13:00；改截止、改提前、改名稱 → 只剩一個更新後的鬧鐘。
  - 完成 → 取消，而且重複任務的下一次排在 2027-01-27 13:00；取消完成 → 恢復原本的，下一次的取消。
  - 刪除 → 取消；復原 → 恢復。時間已過才復原 → 不排。
  - 「暫停」仍保留；沒有變動時再次 `refreshAlarms()` → 沒有新的 `schedule` 或 `cancel`。
  - `now` 超過響鈴時間，但系統仍有該鬧鐘（正在響）：`refreshAlarms()` 或修改別的任務 → 不取消；完成或刪除該任務 → 取消。
  - `.denied` → 不排、`willRing` 為 `false`；改為 `.authorized` 後 `refreshAlarms()` → 排上。
  - 排程失敗 → `alert == .alarmFailed(taskTitle: "看醫生")`、`willRing` 為 `false`；內容沒變時再同步，不重複跳提示；之後成功則 `willRing` 為 `true`。
  - 啟動時系統有一個不屬於任何任務的鬧鐘 → `refreshAlarms()` 後取消；若資料檔損壞 → 保留，但這次執行期間新增再刪除的任務，鬧鐘仍要取消。
  - 第一次 `schedule` 還沒結束時連續改兩次時間 → 最後只剩最新時間的鬧鐘。
- [ ] **Step 3: 執行 `swift test --filter AlarmCoordinatorTests`**，預期失敗。
- [ ] **Step 4: 實作 `AlarmCoordinator`**
  - `update` 只記下最新的任務；同時只有一個同步迴圈在跑，跑完發現有更新的內容就再跑一次。
  - 權限不是 `.authorized` 時不排也不取消。
  - 系統已有的鬧鐘，符合以下任一項就保留：任務未完成，且鬧鐘時間與 `alarmDate` 相差不到 1 秒、名稱沒變；時間已到而任務未完成、時間沒變；`keepsUnknown` 為真，而且不是這次執行期間處理過的任務。其他的取消。
  - AlarmKit 讀不到名稱，所以在記憶體保存每個 id 最後一次的 `AlarmRequest`；啟動後第一次看到、時間相符的，視為名稱相同。
  - 更新已存在的鬧鐘：先取消再排。
- [ ] **Step 5: 接上 `TaskStore` 與 App**
  - `save()` 不論成功、失敗或被擋下，最後都呼叫 `alarms.update`。`load()` 失敗時，這次執行期間 `keepsUnknown` 為 `true`。
  - `RootView` 在 `scenePhase` 變成 `.active` 時（包括啟動）呼叫 `refreshAlarms()`，提示標題改用 `alert.title`。
  - `ToDoListApp` 建立 store 時傳入 `AlarmCoordinator(scheduler: makeSystemAlarmScheduler())`。
- [ ] **Step 6: 同時執行 `swift test` 與 App build**，預期都通過。
- [ ] **Step 7: Commit** `feat: keep alarms in sync with tasks`

---

### Task 5: 編輯畫面與清單

**Files:**
- Create: `Views/TaskScheduleSection.swift`
- Modify: `Views/TaskEditorView.swift`、`Views/TaskRowView.swift`、`Views/TaskListView.swift`

**Interfaces:**
- Consumes: Task 2 的 `TaskDraft` 欄位；Task 4 的 `AlarmCoordinator`。
- Produces: `TaskScheduleSection(draft: Binding<TaskDraft>, alarms: AlarmCoordinator)`；`TaskRowView` 新增 `willRing: Bool` 參數，由 `TaskListView` 傳入 `store.alarms.willRing(task)`。

- [ ] **Step 1: 把「時間與工時」區塊移到 `TaskScheduleSection`**，原有欄位行為不變。
- [ ] **Step 2: 加入鬧鐘**（只在開啟截止時間後顯示）
  - 「鬧鐘」開關；打開時呼叫 `requestAuthorization()`。
  - 「提前」選單使用 `alarmLeadOptions`。
  - 說明文字依序判斷，只顯示第一個符合的：

| 情況 | 顯示 |
|---|---|
| `.unsupported` | 開關停用，顯示「需要 iOS 26 以上」 |
| `.denied` | 紅字「未允許鬧鐘，不會響」和「前往設定」按鈕（`UIApplication.openSettingsURLString`，包在 `#if os(iOS)`） |
| 響鈴時間已過 | 橘字「這個時間已經過了，不會響」 |
| 其他 | 「會在 12/30 13:00 響」 |

- [ ] **Step 3: 加入重複**（只在開啟截止時間後顯示）：選單「不重複／天／週／月」；選了單位後顯示步進器，文字用 `displayText`，範圍 `RepeatRule.intervalRange`。
- [ ] **Step 4: 清單列**：未完成的任務，有設鬧鐘時顯示 `bell.fill` 和響鈴時間，`willRing` 為 `false` 時改用 `bell.slash`；有重複時顯示 `repeat` 圖示和 `displayText`。兩種鈴鐺的輔助使用標籤為「鬧鐘會響」與「鬧鐘不會響」。截止、工時、鬧鐘、重複放不下一行時要換行，不可截斷。
- [ ] **Step 5: 同時執行 `swift test` 與 App build**，預期都通過。
- [ ] **Step 6: 在模擬器看畫面**：上表四種說明（`.unsupported` 用暫時傳入 `UnsupportedAlarmScheduler` 的方式看，看完還原）、淺色與深色、最大字級。
- [ ] **Step 7: Commit** `feat: add alarm and repeat settings`

---

### Task 6: 整體驗收與說明文件

**Files:**
- Modify: `README.md`

- [ ] **Step 1: 在 iPhone 18 Pro 模擬器走一遍**，每項記下結果，失敗就先修好並補測試：
  1. 新增「看醫生」，截止設為 12 分鐘後、提前 10 分鐘、每 4 週；清單顯示鈴鐺和「每 4 週」。
  2. 關閉 App，約 2 分鐘後鬧鐘響起；按停止後，任務仍未完成。
  3. 右滑完成 → 出現下一次，日期為 4 週後；取消完成 → 下一次消失。
  4. 完成後修改下一次的日期，再取消完成 → 下一次保留。
  5. 在今日計畫和批次修改中完成重複任務，結果相同；今日計畫名單沒有自動增加。
  6. 刪除與復原、拖曳、篩選、搜尋仍正常；重開 App 後資料都在。
  7. 在系統設定關閉鬧鐘權限 → 清單改為劃掉的鈴鐺；重新允許後回到 App → 恢復。
- [ ] **Step 2: 更新 README**：「功能」加入鬧鐘與重複任務，寫明鬧鐘需要 iOS 26 以上、第一次使用要允許；「資料夾架構」加入 `Alarms/`；更新任務清單截圖 `docs/images/tasks.png`。
- [ ] **Step 3: 同時執行 `swift test` 與 App build**，預期都通過。
- [ ] **Step 4: Commit** `docs: describe alarms and repeating tasks`
- [ ] **Step 5: 回報未驗證的項目**：靜音時會響（需要 iOS 26 以上實機）、iOS 17–25 的畫面（需要舊版模擬器）。
