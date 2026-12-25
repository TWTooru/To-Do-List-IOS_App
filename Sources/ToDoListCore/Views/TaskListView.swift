import SwiftUI

public struct TaskListView: View {
    @Bindable public var store: TaskStore
    @State private var filter = TaskFilter()
    @State private var addedTaskID: UUID? = nil
    @State private var isSelectionMode: Bool = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showingNewTaskSheet: Bool = false
    @State private var editingTask: TaskItem? = nil
    @State private var showingBatchSheet: Bool = false
    @State private var confirmingDelete: Bool = false

    public init(store: TaskStore) {
        self.store = store
    }

    private var filteredTasks: [TaskItem] {
        filter.apply(to: store.tasks)
    }

    public var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    statusFilterBar

                    List {
                        ForEach(filteredTasks) { task in
                            TaskRowView(
                                task: task,
                                isSelected: selectedIDs.contains(task.id),
                                isSelectionMode: isSelectionMode,
                                willRing: store.alarms.willRing(task),
                                onToggleComplete: {
                                    store.toggleComplete(id: task.id)
                                },
                                onSelect: {
                                    toggleSelection(for: task.id)
                                }
                            )
                            .onTapGesture {
                                if isSelectionMode {
                                    toggleSelection(for: task.id)
                                } else {
                                    editingTask = task
                                }
                            }
                            // 右滑完成
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    store.toggleComplete(id: task.id)
                                } label: {
                                    Label(
                                        task.status == .completed ? "取消完成" : "完成",
                                        systemImage: task.status == .completed ? "arrow.uturn.backward" : "checkmark"
                                    )
                                }
                                .tint(.green)
                            }
                            // 左滑刪除
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.deleteTask(id: task.id)
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                        }
                        // 長按拖曳排序
                        .onMove { source, destination in
                            store.moveTasks(
                                from: source,
                                to: destination,
                                in: filteredTasks.map(\.id)
                            )
                        }
                    }
                    .listStyle(.plain)
                    .overlay { emptyState }

                    if let batch = store.lastDeletion {
                        UndoBanner(store: store, batch: batch)
                    }

                    if isSelectionMode {
                        batchActionBar
                    }
                }
                .onChange(of: filteredTasks.map(\.id)) {
                    selectedIDs = filter.visibleSelection(selectedIDs, in: store.tasks)
                }
                .navigationTitle("待辦清單")
                .searchable(text: $filter.searchText, placement: searchPlacement, prompt: "搜尋任務、標籤或備註")
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        HStack(spacing: 12) {
                            Button(isSelectionMode ? "完成選取" : "批次選取") {
                                isSelectionMode.toggle()
                                if !isSelectionMode {
                                    selectedIDs.removeAll()
                                }
                            }

                            Button {
                                showingNewTaskSheet = true
                            } label: {
                                Image(systemName: "plus")
                            }
                        }
                    }
                }
                // 等 sheet 關閉、清單更新完再捲動
                .sheet(isPresented: $showingNewTaskSheet, onDismiss: {
                    guard let id = addedTaskID else { return }
                    withAnimation {
                        proxy.scrollTo(id, anchor: .center)
                    }
                    addedTaskID = nil
                }) {
                    TaskEditorView(store: store, task: nil) { task in
                        filter = filter.revealing(task)
                        addedTaskID = task.id
                    }
                }
                .sheet(item: $editingTask) { task in
                    TaskEditorView(store: store, task: task)
                }
                .sheet(isPresented: $showingBatchSheet) {
                    BatchEditView(
                        store: store,
                        selectedIDs: selectedIDs,
                        onDone: {
                            selectedIDs.removeAll()
                            isSelectionMode = false
                        }
                    )
                }
            }
        }
    }

    /// 放在分頁裡時，預設位置不會顯示搜尋欄
    private var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .always)
        #else
        .automatic
        #endif
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.tasks.isEmpty {
            ContentUnavailableView {
                Label("還沒有任務", systemImage: "checklist")
            } actions: {
                Button("新增任務") {
                    showingNewTaskSheet = true
                }
                .buttonStyle(.borderedProminent)
            }
        } else if filteredTasks.isEmpty {
            ContentUnavailableView("找不到符合的任務", systemImage: "magnifyingglass")
        }
    }

    private var statusFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "全部", status: nil)
                ForEach(TaskStatus.allCases) { status in
                    filterChip(title: status.displayName, status: status)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private func filterChip(title: String, status: TaskStatus?) -> some View {
        let isSelected = filter.status == status
        return Button {
            filter.status = status
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.12))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var batchActionBar: some View {
        HStack {
            Text("已選取 \(selectedIDs.count) 項")
                .font(.subheadline.weight(.medium))

            Spacer()

            Button("全選") {
                selectedIDs = Set(filteredTasks.map(\.id))
            }
            .font(.subheadline)

            Button("批次修改") {
                showingBatchSheet = true
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedIDs.isEmpty)

            Button("刪除", role: .destructive) {
                confirmingDelete = true
            }
            .buttonStyle(.bordered)
            .disabled(selectedIDs.isEmpty)
            .confirmationDialog(
                "確定刪除 \(selectedIDs.count) 個任務？",
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button("刪除", role: .destructive) {
                    store.batchDelete(ids: selectedIDs)
                    selectedIDs.removeAll()
                    isSelectionMode = false
                }
                Button("取消", role: .cancel) {}
            }
        }
        .padding()
        .background(.bar)
    }

    private func toggleSelection(for id: UUID) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }
}
