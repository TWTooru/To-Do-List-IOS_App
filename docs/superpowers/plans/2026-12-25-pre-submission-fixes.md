# 繳交前修正 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 修好展示時會讓人以為 App 出錯的三個操作，並補上 App 圖示。

**Architecture:** 三項修正的規則都放在不依賴畫面的型別（`TaskDraft`、`TaskItem`、`TaskFilter`），用單元測試驗證；`TaskStore` 和 SwiftUI 畫面只負責呼叫。圖示是 `App/` 底下的資源檔，不影響套件。

**Tech Stack:** Swift 6、SwiftUI、Observation、Swift Testing、Swift Package Manager、Xcode 27

**Spec:** `docs/superpowers/specs/2026-12-25-pre-submission-fixes-design.md`

## Global Constraints

- iOS 17 以上；套件保留 macOS 14 以便執行 `swift test`，iOS 專屬 API 要加 `#if os(iOS)`。
- 不加第三方套件；介面文字使用繁體中文；資料修改統一經過 `TaskStore`。
- 舊的 `tasks.json` 必須讀得進來。
- 不做：登入、後端、推播、今日計畫存檔、深色或染色版圖示。
- 在 `pre-submission-fixes` 分支工作，不 push。
- commit 訊息結尾加上 `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`。
- 單元測試：`swift test`。App 編譯（以下稱「App build」）：
  `xcodebuild -project App/ToDoList.xcodeproj -scheme ToDoList -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO build`，預期 `** BUILD SUCCEEDED **`。

## Review Focus

1. 只改已完成任務的標題，再取消完成：仍回到完成前的狀態（Task 2）。
2. 刪除已完成的任務、復原、再取消完成：仍回到完成前的狀態（Task 2）。
3. 第二次完成時的狀態和第一次不同：回到第二次的狀態，不可用到舊紀錄（Task 2）。
4. 新增時直接選「已完成」，再取消完成：回到「待辦」（Task 2）。
5. 新任務符合搜尋文字但不符合狀態：狀態和搜尋都要重設（Task 3）。

---

### Task 1: 截止時間預設為當天結束

**Files:**
- Modify: `Sources/ToDoListCore/Models/TaskDraft.swift`、`Sources/ToDoListCore/Views/BatchEditView.swift`
- Test: `Tests/ToDoListCoreTests/TaskDraftTests.swift`

**Interfaces:**
- Produces: `TaskDraft.defaultDueDate(now: Date, calendar: Calendar = .current) -> Date`（public static）

- [ ] **Step 1:** `git switch -c pre-submission-fixes`，把 spec 和本計畫 commit 為 `docs: add pre-submission fixes design and plan`。
- [ ] **Step 2: 寫會失敗的測試**

```swift
@Test func defaultDueDateIsEndOfDay() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Taipei"))
    func date(_ h: Int, _ m: Int, _ s: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: h, minute: m, second: s))!
    }
    #expect(TaskDraft.defaultDueDate(now: date(15, 0, 0), calendar: calendar) == date(23, 59, 59))
    let late = date(23, 59, 30)
    let task = TaskItem(title: "A", dueDate: TaskDraft.defaultDueDate(now: late, calendar: calendar))
    #expect(!task.isOverdue(at: late))
}
@Test func draftUsesDefaultDueDateOnlyWhenMissing() {
    let now = Date(), existing = Date(timeIntervalSince1970: 1_000_000)
    #expect(TaskDraft(task: nil, now: now).dueDate == TaskDraft.defaultDueDate(now: now))
    #expect(TaskDraft(task: TaskItem(title: "A"), now: now).dueDate == TaskDraft.defaultDueDate(now: now))
    #expect(TaskDraft(task: TaskItem(title: "A", dueDate: existing), now: now).dueDate == existing)
}
```

- [ ] **Step 3:** `swift test`，預期因缺少 `defaultDueDate` 編譯失敗。
- [ ] **Step 4:** 實作：隔天的 `startOfDay` 減 1 秒。`TaskDraft.init` 在任務沒有截止日時使用它。
- [ ] **Step 5:** `BatchEditView.newDueDate` 的初始值改為 `TaskDraft.defaultDueDate(now: Date())`。
- [ ] **Step 6:** `swift test` 與 App build，預期通過。
- [ ] **Step 7:** Commit `fix: default due date to end of day`

### Task 2: 取消完成時回到原本狀態

**Files:**
- Modify: `Sources/ToDoListCore/Models/TaskItem.swift`、`Models/TaskDraft.swift`、`ViewModels/TaskStore.swift`、`Views/TaskListView.swift`
- Create: `Tests/ToDoListCoreTests/CompletionTests.swift`

**Interfaces:**
- Produces（皆在 `TaskItem`）：
  - `public private(set) var statusBeforeCompletion: TaskStatus?`，預設 `nil`，隨任務存檔；`init` 不增加參數
  - `public mutating func changeStatus(to newStatus: TaskStatus)`
  - `public mutating func toggleCompletion()`
- 移除 `TaskStore.setStatus(id:status:)`：唯一的呼叫處改用 `toggleComplete(id:)`。

- [ ] **Step 1: 寫會失敗的測試**：新 suite `CompletionTests`（`@MainActor`），沿用其他測試檔的暫存檔 `makeStore` 寫法

```swift
@Test(arguments: [TaskStatus.todo, .inProgress, .paused])
func everyRouteRestoresPreviousStatus(status: TaskStatus) {
    let a = TaskItem(title: "A", status: status), b = TaskItem(title: "B", status: status)
    let c = TaskItem(title: "C", status: status)
    let store = makeStore([a, b, c])
    store.toggleComplete(id: a.id)
    store.batchUpdateStatus(ids: [b.id], status: .completed)
    var draft = TaskDraft(task: store.tasks[2])
    draft.status = .completed
    store.updateTask(draft.makeTask(availableTags: []))
    #expect(store.tasks.allSatisfy { $0.status == .completed })
    [a, b, c].forEach { store.toggleComplete(id: $0.id) }
    #expect(store.tasks.allSatisfy { $0.status == status && $0.statusBeforeCompletion == nil })
}
@Test func completingTwiceKeepsFirstStatus() {
    var task = TaskItem(title: "A", status: .paused)
    task.changeStatus(to: .completed)
    task.changeStatus(to: .completed)
    task.toggleCompletion()
    #expect(task.status == .paused)
}
@Test func choosingStatusClearsOldRecord() {
    var task = TaskItem(title: "A", status: .inProgress)
    task.changeStatus(to: .completed)
    task.changeStatus(to: .paused)
    #expect(task.status == .paused && task.statusBeforeCompletion == nil)
    task.toggleCompletion()
    task.toggleCompletion()
    #expect(task.status == .paused)
}
@Test func newTaskCreatedAsCompletedReturnsToTodo() {
    var draft = TaskDraft(task: nil)
    draft.status = .completed
    var task = draft.makeTask(availableTags: [])
    task.toggleCompletion()
    #expect(task.status == .todo)
}
```

  另外三個測試，都從一個「進行中」任務開始，先用 `toggleComplete` 完成：
  - `editingTitleKeepsRecord`：用 `TaskDraft` 只改標題並 `updateTask`，再 `toggleComplete` → `.inProgress`
  - `undoKeepsRecord`：`deleteTask`、`undoLastDeletion`，再 `toggleComplete` → `.inProgress`
  - `recordSurvivesReload`：以同一個 URL 重建 store，再 `toggleComplete` → `.inProgress`

  以及 `legacyFileWithoutRecordReturnsToTodo`：把下列內容寫入暫存檔後讀取，斷言 `tasks.count == 1`、`alert == nil`，`toggleComplete` 後為 `.todo`

```json
[{"id":"11111111-1111-1111-1111-111111111111","title":"舊任務","priority":3,"tags":[],"notes":"","status":"completed","sortOrder":0,"createdAt":"2026-12-01T00:00:00Z","updatedAt":"2026-12-01T00:00:00Z"}]
```

- [ ] **Step 2:** `swift test`，預期因缺少 `changeStatus` 編譯失敗。
- [ ] **Step 3:** 實作兩個方法。`changeStatus` 規則：由其他狀態進入 `.completed` 時記錄原狀態；已完成又設為已完成時不動紀錄；設為其他狀態時清除紀錄。`toggleCompletion` 取消完成時用紀錄，沒有則 `.todo`。
- [ ] **Step 4:** 改用新方法：`TaskStore.toggleComplete` 用 `toggleCompletion()`；`TaskStore.batchUpdateStatus` 和 `TaskDraft.makeTask` 用 `changeStatus(to:)`。`makeTask` 對其他欄位的處理不變。
- [ ] **Step 5:** `TaskListView` 右滑改呼叫 `store.toggleComplete(id: task.id)`，已完成時的文字由「設為待辦」改為「取消完成」；刪除 `TaskStore.setStatus`。
- [ ] **Step 6:** `swift test` 與 App build，預期通過；`grep -rn "\.status = " Sources` 只剩 `init` 和篩選器裡的指定，以及 `changeStatus` 內部。
- [ ] **Step 7:** Commit `fix: restore previous status when completion is undone`

### Task 3: 新增後看得到任務

**Files:**
- Modify: `Sources/ToDoListCore/Models/TaskFilter.swift`、`Views/TaskEditorView.swift`、`Views/TaskListView.swift`
- Test: `Tests/ToDoListCoreTests/BatchAndFilterTests.swift`

**Interfaces:**
- Produces:
  - `TaskFilter.revealing(_ task: TaskItem) -> TaskFilter`（public）：任務符合時回傳原本的篩選，否則回傳 `TaskFilter()`
  - `TaskEditorView.init(store: TaskStore, task: TaskItem?, onAdd: @escaping (TaskItem) -> Void = { _ in })`：只在新增並存入 store 後呼叫；取消和編輯都不呼叫

- [ ] **Step 1: 寫會失敗的測試**

```swift
@Test func revealingResetsFilterOnlyWhenTaskIsHidden() {
    let task = TaskItem(title: "買書")
    let matching = TaskFilter(status: .todo, searchText: "買")
    #expect(matching.revealing(task) == matching)
    #expect(TaskFilter(status: .completed).revealing(task) == TaskFilter())
    #expect(TaskFilter(searchText: "報告").revealing(task) == TaskFilter())
    #expect(TaskFilter(status: .completed, searchText: "買").revealing(task) == TaskFilter())
}
```

- [ ] **Step 2:** `swift test`，預期因缺少 `revealing` 編譯失敗；實作後預期通過。
- [ ] **Step 3:** `TaskEditorView` 加入 `onAdd`。
- [ ] **Step 4:** `TaskListView` 把 `selectedStatusFilter` 和 `searchText` 兩個 `@State` 合併為 `@State private var filter = TaskFilter()`，狀態按鈕與搜尋欄改綁定它。
- [ ] **Step 5:** `TaskListView` 加入 `@State private var addedTaskID: UUID?`，並用 `ScrollViewReader` 包住清單與新增用的 sheet：
  - `onAdd`：`filter = filter.revealing(task)`，並記下 `addedTaskID`
  - 新增 sheet 的 `onDismiss`：有 `addedTaskID` 時 `withAnimation` 捲動到它（`anchor: .center`），再清為 `nil`。等 sheet 關閉才捲動，是為了讓清單先更新完。
- [ ] **Step 6:** `swift test` 與 App build，預期通過。
- [ ] **Step 7:** Commit `fix: reveal newly added task`

### Task 4: App 圖示

**Files:**
- Create: `App/Assets.xcassets/Contents.json`、`App/Assets.xcassets/AppIcon.appiconset/Contents.json`、`App/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
- Modify: `App/ToDoList.xcodeproj/project.pbxproj`

- [ ] **Step 1:** App build 後執行以下指令，預期沒有輸出（目前沒有圖示）：
  `plutil -p .build/xcode/Build/Products/Debug-iphonesimulator/ToDoList.app/Info.plist | grep CFBundleIconName`
- [ ] **Step 2:** 用一次性的 CoreGraphics 腳本畫出 PNG，腳本不進 repo：
  - 1024×1024、sRGB、不透明，底色 `#007AFF`，填滿整張，不自己畫圓角
  - 白色圓環：圓心 (512, 512)、半徑 300、線寬 64
  - 白色勾：由左上原點算起 (380, 520) → (475, 615) → (650, 415)，線寬 72，圓頭、圓角
  - 自己畫線，不使用 SF Symbols 圖案，因為 Apple 的授權不允許用在 App 圖示
- [ ] **Step 3:** `sips -g pixelWidth -g pixelHeight -g hasAlpha App/Assets.xcassets/AppIcon.appiconset/AppIcon.png`，預期 1024、1024、`no`；並打開圖檔看過。
- [ ] **Step 4:** `AppIcon.appiconset/Contents.json` 只列一張圖：`idiom: universal`、`platform: ios`、`size: 1024x1024`、`filename: AppIcon.png`。
- [ ] **Step 5:** 修改專案檔：
  - `A10000000000000000000020`：`PBXFileReference`，`folder.assetcatalog`，`Assets.xcassets`，加入主群組 `...0002`
  - `A10000000000000000000021`：對應的 `PBXBuildFile`
  - `A10000000000000000000022`：`PBXResourcesBuildPhase`，加入 target `...0013` 的 `buildPhases`
  - target 的 Debug 與 Release（`...0018`、`...0019`）加上 `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;`
- [ ] **Step 6:** App build，再執行 Step 1 的指令，預期出現 `"CFBundleIconName" => "AppIcon"`。
- [ ] **Step 7:** Commit `feat: add app icon`

### Task 5: 模擬器驗收

**Files:** 不預期修改；發現問題時，先在負責的 Task 補會失敗的測試再修。

- [ ] **Step 1:** 選一台 iPhone 模擬器。若已裝過 `com.example.todolist`，先用 `xcrun simctl get_app_container <UDID> com.example.todolist data` 找到 `Documents/tasks.json` 並備份，驗收後還原。
- [ ] **Step 2:** 安裝並開啟 App，放入至少 15 個示範任務，讓清單超過一個畫面。
- [ ] **Step 3:** 逐項確認並截圖：
  - 主畫面看得到圖示
  - 新增時打開截止日期顯示當天 23:59，直接儲存後沒有「已逾期」；批次修改的預設也是 23:59
  - 停在「已完成」並輸入搜尋文字時新增待辦：切回「全部」、搜尋清空、捲到新任務
  - 停在「待辦」時新增待辦：篩選不變，捲到新任務
  - 新增時按「取消」、編輯舊任務後儲存：篩選、搜尋、捲動位置不變
  - 「進行中」任務右滑完成，再右滑「取消完成」：回到「進行中」；在今日計畫勾選再取消也一樣
  - 左滑刪除與復原、拖曳、批次修改仍正常
- [ ] **Step 4:** 最後執行一次 `swift test` 與 App build，預期通過；`git status --short` 沒有多餘檔案。
- [ ] **Step 5:** 回報結果，無法操作的項目如實列出。合併回 `main` 與 push 都要先得到使用者同意。
