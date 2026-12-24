# 待辦清單 App 期末改善 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 修好會遺失或打亂資料的問題，讓 App 能直接在模擬器執行，並加入「今日計畫」。

**Architecture:** 資料修改都經過 `TaskStore`；編輯草稿、篩選、排程各自抽成不依賴畫面的型別，以單元測試驗證。SwiftUI 畫面只負責顯示與呼叫。App 專案檔放在 `App/`，引用上層的本機套件。

**Tech Stack:** Swift 6、SwiftUI、Observation、Swift Testing、Swift Package Manager、Xcode 27

**Spec:** `docs/superpowers/specs/2026-12-25-todo-improvements-design.md`

## Global Constraints

- iOS 17 以上；套件保留 macOS 14 以便執行 `swift test`，共用畫面不可用 iOS 專屬 API（必要時加 `#if os(iOS)`）。
- 不加第三方套件，不需要網路。
- 資料存在 `tasks.json`，舊檔案必須讀得進來。
- 介面文字使用繁體中文。
- 在 `final-improvements` 分支工作，不 push。
- 單元測試：`swift test`。App 編譯（以下稱「App build」）：
  `xcodebuild -project App/ToDoList.xcodeproj -scheme ToDoList -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`，預期 `** BUILD SUCCEEDED **`。

## Review Focus

1. 舊檔案同一任務有兩個同名標籤：轉換後只留一個（Task 2）。
2. 刪除後先新增任務再復原：兩者都在，被刪的回到原位（Task 4）。
3. 選取後任務因狀態改變而離開目前篩選：不再算已選取（Task 6）。
4. 每個任務都比可用時間長：名單為空，全部列入「排不下」（Task 7）。
5. 今天稍早已過截止時間：仍屬第一組，不可掉到其他組（Task 7）。

---

### Task 1: 可執行的 Xcode 專案

**Files:**
- Create: `App/ToDoList.xcodeproj/project.pbxproj`
- Create: `App/ToDoList.xcodeproj/xcshareddata/xcschemes/ToDoList.xcscheme`

**Interfaces:**
- Produces: scheme `ToDoList`，後續任務用它做 App build。

- [ ] **Step 1:** `git switch -c final-improvements`
- [ ] **Step 2:** 執行 App build，預期失敗：專案不存在。
- [ ] **Step 3:** 建立專案：單一 iOS App target `ToDoList`，原始檔為 `App/ToDoListApp.swift`，以 `XCLocalSwiftPackageReference`（`relativePath = ..`）連結 `ToDoListCore`。設定：`IPHONEOS_DEPLOYMENT_TARGET=17.0`、`SWIFT_VERSION=6.0`、`GENERATE_INFOPLIST_FILE=YES`、`INFOPLIST_KEY_CFBundleDisplayName=待辦清單`、`INFOPLIST_KEY_UILaunchScreen_Generation=YES`、`PRODUCT_BUNDLE_IDENTIFIER=com.example.todolist`、`TARGETED_DEVICE_FAMILY=1,2`。
- [ ] **Step 4:** 執行 App build，預期成功。
- [ ] **Step 5:** Commit `build: add runnable iOS app project`

### Task 2: 標籤與工時不再被編輯改掉

**Files:**
- Modify: `Sources/ToDoListCore/Models/TaskItem.swift`、`ViewModels/TaskStore.swift`、`Views/TaskEditorView.swift`
- Create: `Sources/ToDoListCore/Models/TaskDraft.swift`
- Test: `Tests/ToDoListCoreTests/TaskDraftTests.swift`

**Interfaces:**
- Produces:
  - `TaskTag.presets`：五個標籤改用固定 UUID，`00000000-0000-0000-0000-000000000001` 到 `...005`，依現有順序。
  - `TaskTag.canonicalized(_ tags: [TaskTag]) -> [TaskTag]`（static）：同名者換成預設標籤，依名稱去重，保留順序。
  - `struct TaskDraft: Equatable`，欄位 `title, priority, status, selectedTags: Set<TaskTag>, hasDueDate, dueDate, estimatedMinutes: Int, notes`
  - `TaskDraft.init(task: TaskItem?, now: Date = Date())`
  - `func tagOptions(available: [TaskTag]) -> [TaskTag]`：可選標籤，後接原任務中不在清單裡的標籤
  - `func makeTask(availableTags: [TaskTag]) -> TaskItem`：編輯時保留 `id`、`sortOrder`、`createdAt`

- [ ] **Step 1: 寫會失敗的測試**

```swift
@Test func presetIDsAreStable() {
    #expect(TaskTag.presets[0].id.uuidString == "00000000-0000-0000-0000-000000000001")
    #expect(Set(TaskTag.presets.map(\.id)).count == 5)
}
@Test func legacyTagsMapToPresetsWithoutDuplicates() {
    let old = [TaskTag(name: "工作"), TaskTag(name: "工作"), TaskTag(name: "社團")]
    let result = TaskTag.canonicalized(old)
    #expect(result == [TaskTag.presets[0], old[2]])
}
@Test func editingKeepsUnknownTagAndMissingEstimate() {
    let club = TaskTag(name: "社團")
    let task = TaskItem(title: "A", tags: [TaskTag.presets[0], club])
    let draft = TaskDraft(task: task)
    #expect(draft.estimatedMinutes == 0)
    let saved = draft.makeTask(availableTags: TaskTag.presets)
    #expect(saved.tags == [TaskTag.presets[0], club])
    #expect(saved.estimatedMinutes == nil)
    #expect(saved.id == task.id)
}
@Test func newTaskDefaultsToThirtyMinutes() {
    #expect(TaskDraft(task: nil).estimatedMinutes == 30)
}
```

  另加 `reloadedLegacyFileUsesPresetTags`：把含隨機 ID「工作」標籤的任務以 iso8601 日期編碼寫入暫存檔，用 `TaskStore(storageURL:)` 讀取，斷言 `tasks[0].tags == [TaskTag.presets[0]]`。
- [ ] **Step 2:** `swift test`，預期因缺少 `TaskDraft` 編譯失敗。
- [ ] **Step 3:** 實作上述介面；`TaskStore.load()` 對每個任務套用 `canonicalized`。
- [ ] **Step 4:** `TaskEditorView` 改用單一 `@State private var draft: TaskDraft`，標籤列用 `tagOptions`；工時為 0 時顯示「預估工時：未設定」。
- [ ] **Step 5:** `swift test` 與 App build，預期通過。
- [ ] **Step 6:** Commit `fix: preserve tags and empty estimates when editing`

### Task 3: 篩選時拖曳不打亂其他任務

**Files:**
- Modify: `Sources/ToDoListCore/ViewModels/TaskStore.swift`
- Test: `Tests/ToDoListCoreTests/ToDoListCoreTests.swift`

**Interfaces:**
- 保留 `moveTasks(from:to:in:)` 的簽名，只改 `filteredIDs` 有值時的行為。

- [ ] **Step 1: 寫會失敗的測試**：依序加入 A、b、C、d

```swift
store.moveTasks(from: IndexSet(integer: 1), to: 0, in: [a.id, c.id])
#expect(store.tasks.map(\.title) == ["C", "b", "A", "d"])
#expect(store.tasks.map(\.sortOrder) == [0, 1, 2, 3])
```

- [ ] **Step 2:** `swift test`，預期得到 `C, A, b, d` 而失敗。
- [ ] **Step 3:** 實作：記下看得見的任務在 `tasks` 中的位置，重排後依序填回同一批位置，再呼叫 `normalizeSortOrder()`。
- [ ] **Step 4:** `swift test`，預期通過。
- [ ] **Step 5:** Commit `fix: keep hidden tasks in place when reordering`

### Task 4: 刪除確認與復原

**Files:**
- Modify: `ViewModels/TaskStore.swift`、`Views/TaskListView.swift`
- Create: `Sources/ToDoListCore/Views/UndoBanner.swift`
- Test: `Tests/ToDoListCoreTests/UndoTests.swift`

**Interfaces:**
- Produces:
  - `struct DeletedBatch: Identifiable, Equatable { let id: UUID; let entries: [Entry] }`，`Entry` 含 `index: Int`、`task: TaskItem`
  - `TaskStore.lastDeletion: DeletedBatch?`（`private(set)`）
  - `TaskStore.undoLastDeletion()`、`TaskStore.dismissUndo(id: UUID)`：後者只清除 ID 相符的批次

- [ ] **Step 1: 寫會失敗的測試**：每個測試都從 A、B、C、D 開始
  - `undoRestoresOriginalPositions`：批次刪除 A、C，復原後順序為 `A,B,C,D`，且 `lastDeletion == nil`
  - `undoAfterAddingTask`：刪除 B、新增 E、復原，順序為 `A,B,C,D,E`
  - `onlyLatestDeletionIsUndoable`：刪除 A 再刪除 B，復原後為 `B,C,D`
  - `staleDismissKeepsNewerDeletion`：用第一批的 ID 呼叫 `dismissUndo`，第二批仍在
  - `deletingMissingIDCreatesNoUndo`：刪除不存在的 ID，`lastDeletion == nil`
  - `undoIsPersisted`：復原後以同一個 URL 重建 store，四個任務都在
- [ ] **Step 2:** `swift test`，預期編譯失敗。
- [ ] **Step 3:** 實作；`deleteTask` 改為呼叫 `batchDelete`。復原時依 index 由小到大插入，index 超過長度時放到最後。
- [ ] **Step 4:** `UndoBanner` 顯示「已刪除 N 項」與「復原」；用 `.task(id: batch.id)` 等 5 秒後呼叫 `dismissUndo`，被取消時不可呼叫。批次刪除前以 `confirmationDialog` 詢問「確定刪除 N 個任務？」。
- [ ] **Step 5:** `swift test` 與 App build，預期通過。
- [ ] **Step 6:** Commit `feat: confirm batch delete and support undo`

### Task 5: 讀寫失敗提示與備份

**Files:**
- Modify: `ViewModels/TaskStore.swift`、`Views/TaskListView.swift`
- Test: `Tests/ToDoListCoreTests/PersistenceTests.swift`

**Interfaces:**
- Produces:
  - `enum StoreAlert: Equatable { case loadFailed(backupName: String), backupFailed, saveFailed }`，附 `message: String`
  - `TaskStore.alert: StoreAlert?`（可由畫面清除）
  - `TaskStore.init(storageURL: URL? = nil, copyFile: (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) })`

- [ ] **Step 1: 寫會失敗的測試**：損壞內容為 `Data("not json".utf8)`，每個測試使用獨立暫存資料夾
  - `corruptFileIsBackedUp`：`tasks` 為空；`alert` 為 `.loadFailed`；該名稱的備份內容等於原始位元組；之後新增任務並重建 store，讀得到 1 個任務且 `alert == nil`
  - `failedBackupNeverOverwritesOriginal`：`copyFile` 丟出錯誤，新增任務後原檔位元組不變、`alert == .backupFailed`、記憶體中有 1 個任務
  - `saveFailureKeepsTasksInMemory`：URL 指向不存在的資料夾，新增後 `alert == .saveFailed`、`tasks.count == 1`
- [ ] **Step 2:** `swift test`，預期編譯失敗。
- [ ] **Step 3:** 實作。備份與原檔同資料夾，檔名 `tasks-backup-<yyyyMMdd-HHmmss>-<UUID 前 8 碼>.json`。備份失敗後，該次執行的 `save()` 一律不寫檔，並設定 `.backupFailed`。
- [ ] **Step 4:** `TaskListView` 以 `.alert` 顯示 `message`。
- [ ] **Step 5:** `swift test` 與 App build，預期通過。
- [ ] **Step 6:** Commit `fix: back up unreadable data and report storage errors`

### Task 6: 篩選、批次操作與清單畫面

**Files:**
- Create: `Sources/ToDoListCore/Models/TaskFilter.swift`
- Modify: `ViewModels/TaskStore.swift`、`Views/TaskListView.swift`、`Views/BatchEditView.swift`、`Views/TaskRowView.swift`
- Test: `Tests/ToDoListCoreTests/BatchAndFilterTests.swift`

**Interfaces:**
- Produces:
  - `struct TaskFilter: Equatable { var status: TaskStatus?; var searchText: String }`
  - `func apply(to tasks: [TaskItem]) -> [TaskItem]`：沿用現有的標題、備註、標籤搜尋
  - `func visibleSelection(_ ids: Set<UUID>, in tasks: [TaskItem]) -> Set<UUID>`
  - `TaskStore.batchRemoveTag(ids: Set<UUID>, tag: TaskTag)`：依名稱比對
  - `TaskStore.batchSetDueDate(ids: Set<UUID>, dueDate: Date?)`
  - `TaskStore.batchSetEstimate(ids: Set<UUID>, minutes: Int?)`：0 視為 `nil`
  - `TaskItem.isOverdue(at now: Date) -> Bool`

- [ ] **Step 1: 寫會失敗的測試**
  - `filterMatchesStatusAndSearch`：狀態與搜尋同時成立才顯示；標題、備註、標籤各驗證一次
  - `selectionDropsTasksThatLeaveFilter`：在「待辦」選取 A、B，A 改為已完成後，`visibleSelection` 只剩 B
  - `batchRemoveTagOnlyAffectsSelection`、`batchSetAndClearDueDate`、`batchSetEstimateZeroClears`：都斷言未選取的任務不變
  - `completedTaskIsNeverOverdue`：過期的待辦為 true，過期的已完成為 false，沒有截止日為 false
- [ ] **Step 2:** `swift test`，預期編譯失敗。
- [ ] **Step 3:** 實作上述介面。
- [ ] **Step 4:** `TaskListView` 改用 `TaskFilter`，並在看得見的任務 ID 改變時，以 `visibleSelection` 更新 `selectedIDs`。
- [ ] **Step 5:** 進入批次選取就顯示操作列；沒有選取時只停用「批次修改」與「刪除」，「全選」保持可用。
- [ ] **Step 6:** `BatchEditView` 增加「移除標籤」、「修改截止日期」（設定或清除）、「修改預估工時」，沿用現有的開關形式。加入與移除同一個標籤時，停用「套用」。
- [ ] **Step 7:** 用 `ContentUnavailableView` 顯示「還沒有任務」（附「新增任務」按鈕）與「找不到符合的任務」；逾期任務在日期旁顯示「已逾期」。
- [ ] **Step 8:** `swift test` 與 App build，預期通過。
- [ ] **Step 9:** Commit `feat: improve filtering, batch editing and empty states`

### Task 7: 今日計畫排程規則

**Files:**
- Create: `Sources/ToDoListCore/Models/TodayPlanner.swift`
- Test: `Tests/ToDoListCoreTests/TodayPlannerTests.swift`

**Interfaces:**
- Produces:
  - `struct TodayPlan: Equatable { var scheduled: [UUID]; var overflow: [UUID] }`
  - `TodayPlanner.makePlan(tasks: [TaskItem], availableMinutes: Int, now: Date, calendar: Calendar) -> TodayPlan`（static）
  - `TodayPlanner.plannedMinutes(for task: TaskItem) -> Int`（static）：沒填或小於等於 0 時為 30

- [ ] **Step 1: 寫會失敗的測試**：固定使用 `Asia/Taipei` 的公曆，`now` 為 2026-12-25 15:00
  - `ordersByDeadlineGroupThenPriority`：P4 今天、P1 明天、P1 無期限、P2 三天後 → 依此順序
  - `overdueAndEarlierTodayAreFirstGroup`：P3 昨天、P2 今天 09:00、P1 明天 → P2、P3、P1
  - `tomorrowStartsAtMidnight`：P4 今天 23:59 排在 P1 明天 00:00 之前
  - `tiesUseDueDateThenListOrder`：同為第三組 P2：五天後、三天後、無期限 `sortOrder` 1、無期限 `sortOrder` 0 → 三天後、五天後、`sortOrder` 0、`sortOrder` 1
  - `skipsLongTaskAndContinues`：可用 60 分，依序為 45、30、15 分 → 排入 45 與 15，30 排不下
  - `nothingFits`：可用 30 分，任務為 60 與 90 分 → `scheduled` 為空，`overflow` 有 2 個
  - `missingEstimateCountsAsThirty`：可用 30 分，一個沒填工時的任務 → 排入
  - `excludesPausedAndCompleted`：四種狀態各一個 → 只有待辦與進行中
- [ ] **Step 2:** `swift test`，預期編譯失敗。
- [ ] **Step 3:** 實作；以 `calendar.startOfDay` 加 1 天與 2 天作為三組的分界。
- [ ] **Step 4:** `swift test`，預期通過。
- [ ] **Step 5:** Commit `feat: add today planner rules`

### Task 8: 今日計畫畫面

**Files:**
- Create: `Sources/ToDoListCore/Views/RootView.swift`、`Sources/ToDoListCore/Views/TodayPlanView.swift`
- Modify: `App/ToDoListApp.swift`、`Models/TaskItem.swift`、`Models/TodayPlanner.swift`
- Test: `Tests/ToDoListCoreTests/TodayPlannerTests.swift`

**Interfaces:**
- Consumes: Task 7 全部介面、`TaskItem.isOverdue(at:)`、`TaskStore.toggleComplete(id:)`
- Produces:
  - `public struct RootView: View`，`init(store: TaskStore)`：分頁「任務」與「今日計畫」
  - `TodayPlan.resolve(_ ids: [UUID], in tasks: [TaskItem]) -> [TaskItem]`（static）：依名單順序取最新內容，略過已刪除者
  - `TaskItem.formatMinutes(_ minutes: Int) -> String`（static）：`formattedEstimatedTime` 改用它；0 為 `0m`

- [ ] **Step 1: 寫會失敗的測試**
  - `resolveUsesLatestTasksAndDropsDeleted`：名單 B、A、C，刪除 C 並把 A 改名 → 得到 B 與改名後的 A
  - `formatsMinutes`：0、45、60、165 → `0m`、`45m`、`1h`、`2h 45m`
- [ ] **Step 2:** `swift test`，預期編譯失敗；實作後預期通過。
- [ ] **Step 3:** 建立 `TodayPlanView`，版面依設計文件的草圖：
  - Stepper 範圍 `30...720`、每次 15，存於 `@AppStorage("todayAvailableMinutes")`，預設 120
  - 按鈕第一次為「安排今天」，之後為「重新安排」；計畫存在 `@State`，只有按下按鈕才重算
  - 顯示「已排 X / Y」，超出時以紅字加上「超出可用時間」
  - 可勾選完成，已完成者劃線保留；沒填工時者標示「未填工時，以 30 分計」
  - 「排不下」區塊有內容才顯示
  - 沒有待辦或進行中的任務可安排時，顯示「今天沒有需要安排的任務」
- [ ] **Step 4:** `ToDoListApp` 改為顯示 `RootView(store: store)`。
- [ ] **Step 5:** `swift test` 與 App build，預期通過。
- [ ] **Step 6:** Commit `feat: add today plan tab`

### Task 9: 模擬器驗證與說明文件

**Files:**
- Modify: `README.md`
- Create: `docs/images/tasks.png`、`docs/images/today-plan.png`

- [ ] **Step 1:** 在 iPhone 模擬器安裝並開啟 App。
- [ ] **Step 2:** 手動走一遍：新增、左滑刪除與復原、右滑完成、長按拖曳（含篩選中）、批次修改與刪除、重開 App 後編輯並確認標籤仍在、今日計畫的安排、勾選與重新安排。發現問題就先補會失敗的測試再修；無法操作的項目要如實列出。
- [ ] **Step 3:** 以示範資料截取兩張圖，不可含個人資料。
- [ ] **Step 4:** README 寫入功能、截圖、執行步驟（開啟 `App/ToDoList.xcodeproj`、選 iPhone 模擬器、按執行）、資料夾架構、今日計畫規則、`swift test`。
- [ ] **Step 5:** 最後執行一次 `swift test` 與 App build，預期通過。
- [ ] **Step 6:** Commit `docs: add README and screenshots`
