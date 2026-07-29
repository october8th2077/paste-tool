import AppKit
import ImageIO
import SwiftUI

private enum ClipboardFilter: String, CaseIterable, Identifiable {
    case all
    case text
    case image
    case file

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .text: return "文本"
        case .image: return "图片"
        case .file: return "文件"
        }
    }

    var icon: String {
        switch self {
        case .all: return "square.stack.3d.up"
        case .text: return "doc.text"
        case .image: return "photo"
        case .file: return "folder"
        }
    }

    func matches(_ item: ClipboardItem) -> Bool {
        switch self {
        case .all: return true
        case .text: return item.type == .text
        case .image: return item.isImageLikeItem
        case .file: return item.type == .file
        }
    }
}

struct ClipboardListView: View {
    private enum SelectionDirection: String {
        case left
        case right
        case up
        case down

        var sequentialStep: Int {
            switch self {
            case .left, .up:
                return -1
            case .right, .down:
                return 1
            }
        }
    }

    @ObservedObject var store: ClipboardStore
    @ObservedObject var settings: SettingsManager
    let onOpenSettings: (() -> Void)?
    let onActivateItem: ((ClipboardItem) -> Void)?
    @State private var searchText = ""
    @State private var selectedFilter: ClipboardFilter = .all
    @State private var selectedHistoryTag: String?
    @State private var selectedSnippetTag: String?
    @State private var isSnippetMode = false
    @State private var isSearchExpanded = false
    @FocusState private var isSearchFocused: Bool
    @State private var tagEditorItem: ClipboardItem?
    @State private var isSnippetEditorPresented = false
    @State private var editingSnippet: SnippetItem?
    @State private var tokenSelectionItem: ClipboardItem?
    @State private var isClearConfirmationPresented = false
    @State private var selectedHistoryItemID: UUID?
    @State private var selectedSnippetItemID: UUID?
    @State private var isCommandModifierPressed = false
    @State private var isPreviewActive = false
    @State private var visibleHistoryItemIDs: Set<UUID> = []
    @State private var visibleSnippetItemIDs: Set<UUID> = []
    @State private var cachedWaterfallColumns: [[ClipboardItem]] = [[], []]
    @State private var cachedCompactWaterfallColumns: [[ClipboardItem]] = [[], []]
    @State private var horizontalHistoryViewportRangeX: ClosedRange<CGFloat>?
    @State private var horizontalSnippetViewportRangeX: ClosedRange<CGFloat>?
    @State private var localKeyDownMonitor: Any?
    @State private var localFlagsChangedMonitor: Any?

    init(
        store: ClipboardStore,
        settings: SettingsManager,
        onOpenSettings: (() -> Void)? = nil,
        onActivateItem: ((ClipboardItem) -> Void)? = nil
    ) {
        self.store = store
        self.settings = settings
        self.onOpenSettings = onOpenSettings
        self.onActivateItem = onActivateItem
    }

    private var isCompactMode: Bool {
        settings.compactModeEnabled
    }

    private var useHorizontalWaterfall: Bool {
        !isCompactMode && (settings.panelEdge == .top || settings.panelEdge == .bottom)
    }

    private var isHistoryWaterfallLayout: Bool {
        !isSnippetMode && !useHorizontalWaterfall && !(isCompactMode && usesCompactLinearList)
    }

    private var chromeMaxWidth: CGFloat {
        useHorizontalWaterfall ? 1180 : .infinity
    }

    private var contentSpacing: CGFloat {
        useHorizontalWaterfall ? 8 : 14
    }

    private var verticalPadding: CGFloat {
        useHorizontalWaterfall ? 6 : 16
    }

    private let horizontalCardWidth: CGFloat = 260
    private let horizontalCardHeight: CGFloat = 162
    private let horizontalSnippetWidth: CGFloat = 300
    private let horizontalSnippetHeight: CGFloat = 162
    private let horizontalScrollerGap: CGFloat = 12
    private let panelCornerRadius: CGFloat = 18
    private let compactPanelWidth: CGFloat = CompactPanelLayout.width
    private var compactDensity: CompactDensity {
        settings.compactDensity
    }

    private var compactGridSpacing: CGFloat {
        switch compactDensity {
        case .low: return 8
        case .medium: return 7
        case .high: return 6
        }
    }

    private var compactColumnWidth: CGFloat {
        switch compactDensity {
        case .low: return 172
        case .medium: return 168
        case .high: return 162
        }
    }

    private var compactImageCardSize: CGFloat {
        switch compactDensity {
        case .low: return 172
        case .medium: return 154
        case .high: return 138
        }
    }

    private var compactBodySpacing: CGFloat {
        switch compactDensity {
        case .low: return 12
        case .medium: return 10
        case .high: return 8
        }
    }

    private var compactHeaderSpacing: CGFloat {
        switch compactDensity {
        case .low: return 10
        case .medium: return 8
        case .high: return 6
        }
    }

    private var compactPanelHorizontalPadding: CGFloat {
        switch compactDensity {
        case .low: return 16
        case .medium: return 14
        case .high: return 12
        }
    }

    private var compactPanelVerticalPadding: CGFloat {
        switch compactDensity {
        case .low: return 14
        case .medium: return 12
        case .high: return 10
        }
    }

    private var compactControlFontSize: CGFloat {
        switch compactDensity {
        case .low: return 10
        case .medium: return 9.5
        case .high: return 9
        }
    }

    private var compactSearchFieldWidth: CGFloat {
        switch compactDensity {
        case .low: return 142
        case .medium: return 132
        case .high: return 122
        }
    }

    private var compactSearchIconSide: CGFloat {
        switch compactDensity {
        case .low: return 30
        case .medium: return 28
        case .high: return 26
        }
    }
    private static let quickShortcutKeys: [String] = {
        let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
        let letters = (0..<26).compactMap { index in
            UnicodeScalar(65 + index).map { String(Character($0)) }
        }
        return digits + letters
    }()
    private var compactSnippetCardWidth: CGFloat { compactPanelWidth - compactPanelHorizontalPadding * 2 }
    private var usesCompactLinearList: Bool { compactDensity != .low }
    private var isHighDensityPointerCompactMode: Bool {
        isCompactMode
        && compactDensity == .high
        && settings.compactPanelPosition == .followMouse
    }
    private let highDensityPointerPageLimit = CompactPanelLayout.highDensityPointerRowsPerPage

    private var compactDisplayedHistoryItems: [ClipboardItem] {
        if isHighDensityPointerCompactMode {
            return Array(filteredItems.prefix(highDensityPointerPageLimit))
        }
        return filteredItems
    }

    private var compactDisplayedSnippets: [SnippetItem] {
        if isHighDensityPointerCompactMode {
            return Array(filteredSnippets.prefix(highDensityPointerPageLimit))
        }
        return filteredSnippets
    }

    private var horizontalHistoryContentHeight: CGFloat {
        horizontalCardHeight + horizontalScrollerGap + 8
    }

    private var horizontalSnippetContentHeight: CGFloat {
        horizontalSnippetHeight + horizontalScrollerGap + 8
    }

    private var minPanelHeight: CGFloat {
        useHorizontalWaterfall ? 234 : 560
    }

    private var queryText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var currentSelectedHistoryItem: ClipboardItem? {
        if let selectedHistoryItemID {
            return filteredItems.first(where: { $0.id == selectedHistoryItemID })
        }
        return filteredItems.first
    }

    private var currentSelectedSnippetItem: SnippetItem? {
        if let selectedSnippetItemID {
            return filteredSnippets.first(where: { $0.id == selectedSnippetItemID })
        }
        return filteredSnippets.first
    }

    private var availableHistoryTags: [String] {
        store.availableHistoryTags
    }

    private var availableSnippetTags: [String] {
        store.availableSnippetTags
    }

    private var availableTags: [String] {
        isSnippetMode ? availableSnippetTags : availableHistoryTags
    }

    private var filteredItems: [ClipboardItem] {
        store.items
    }

    private var filteredSnippets: [SnippetItem] {
        store.snippets.filter { snippet in
            (selectedSnippetTag.map { snippet.tags.contains($0) } ?? true)
            && (
                queryText.isEmpty
                || snippet.displayTitle.localizedCaseInsensitiveContains(queryText)
                || snippet.content.localizedCaseInsensitiveContains(queryText)
                || snippet.tags.contains(where: { $0.localizedCaseInsensitiveContains(queryText) })
            )
        }
    }

    private var visibleHistoryItems: [ClipboardItem] {
        filteredItems.filter { visibleHistoryItemIDs.contains($0.id) }
    }

    private var visibleSnippetItems: [SnippetItem] {
        filteredSnippets.filter { visibleSnippetItemIDs.contains($0.id) }
    }

    private var horizontalVisibleHistoryItems: [ClipboardItem] {
        guard let visibleRange = horizontalHistoryViewportRangeX else { return [] }
        let itemStride = horizontalCardWidth + 8
        return filteredItems.enumerated().compactMap { index, item in
            let minX = CGFloat(index) * itemStride
            let maxX = minX + horizontalCardWidth
            return maxX > visibleRange.lowerBound && minX < visibleRange.upperBound ? item : nil
        }
    }

    private var horizontalVisibleSnippetItems: [SnippetItem] {
        guard let visibleRange = horizontalSnippetViewportRangeX else { return [] }
        let itemStride = horizontalSnippetWidth + 8
        return filteredSnippets.enumerated().compactMap { index, snippet in
            let minX = CGFloat(index) * itemStride
            let maxX = minX + horizontalSnippetWidth
            return maxX > visibleRange.lowerBound && minX < visibleRange.upperBound ? snippet : nil
        }
    }

    private var quickShortcutCapacity: Int {
        Self.quickShortcutKeys.count
    }

    private var quickSelectableHistoryItems: [ClipboardItem] {
        let sourceItems: [ClipboardItem]
        if useHorizontalWaterfall {
            sourceItems = horizontalVisibleHistoryItems
        } else if isHighDensityPointerCompactMode {
            sourceItems = compactDisplayedHistoryItems
        } else if isCompactMode && usesCompactLinearList {
            sourceItems = visibleHistoryItems.isEmpty ? compactDisplayedHistoryItems : visibleHistoryItems
        } else {
            sourceItems = visibleHistoryItems.isEmpty ? filteredItems : visibleHistoryItems
        }
        return Array(sourceItems.prefix(quickShortcutCapacity))
    }

    private var quickSelectableSnippets: [SnippetItem] {
        let sourceSnippets: [SnippetItem]
        if useHorizontalWaterfall {
            sourceSnippets = horizontalVisibleSnippetItems
        } else if isHighDensityPointerCompactMode {
            sourceSnippets = compactDisplayedSnippets
        } else if isCompactMode && usesCompactLinearList {
            sourceSnippets = visibleSnippetItems.isEmpty ? compactDisplayedSnippets : visibleSnippetItems
        } else {
            sourceSnippets = visibleSnippetItems.isEmpty ? filteredSnippets : visibleSnippetItems
        }
        return Array(sourceSnippets.prefix(quickShortcutCapacity))
    }

    private var firstVisibleHistoryItemID: UUID? {
        if useHorizontalWaterfall {
            return horizontalVisibleHistoryItems.first?.id
        }
        if isHighDensityPointerCompactMode {
            return compactDisplayedHistoryItems.first?.id
        }
        if isCompactMode && usesCompactLinearList {
            return (visibleHistoryItems.isEmpty ? compactDisplayedHistoryItems : visibleHistoryItems).first?.id
        }
        return (visibleHistoryItems.isEmpty ? filteredItems : visibleHistoryItems).first?.id
    }

    private var firstVisibleSnippetItemID: UUID? {
        if useHorizontalWaterfall {
            return horizontalVisibleSnippetItems.first?.id
        }
        if isHighDensityPointerCompactMode {
            return compactDisplayedSnippets.first?.id
        }
        if isCompactMode && usesCompactLinearList {
            return (visibleSnippetItems.isEmpty ? compactDisplayedSnippets : visibleSnippetItems).first?.id
        }
        return (visibleSnippetItems.isEmpty ? filteredSnippets : visibleSnippetItems).first?.id
    }

    private var historyQuickLabelsByID: [UUID: String] {
        guard isCommandModifierPressed else { return [:] }
        var labels: [UUID: String] = [:]
        for (index, item) in quickSelectableHistoryItems.enumerated() {
            labels[item.id] = "⌘\(Self.quickShortcutKeys[index])"
        }
        return labels
    }

    private var snippetQuickLabelsByID: [UUID: String] {
        guard isCommandModifierPressed else { return [:] }
        var labels: [UUID: String] = [:]
        for (index, snippet) in quickSelectableSnippets.enumerated() {
            labels[snippet.id] = "⌘\(Self.quickShortcutKeys[index])"
        }
        return labels
    }

    private var selectedHistoryIndex: Int? {
        guard let selectedHistoryItemID else { return nil }
        return filteredItems.firstIndex(where: { $0.id == selectedHistoryItemID })
    }

    private var selectedSnippetIndex: Int? {
        guard let selectedSnippetItemID else { return nil }
        return filteredSnippets.firstIndex(where: { $0.id == selectedSnippetItemID })
    }

    private var horizontalHistoryVisibleRangeX: ClosedRange<CGFloat>? {
        guard let selectedHistoryIndex else { return nil }
        let itemStride = horizontalCardWidth + 8
        let minX = CGFloat(selectedHistoryIndex) * itemStride
        return minX...(minX + horizontalCardWidth)
    }

    private var horizontalSnippetVisibleRangeX: ClosedRange<CGFloat>? {
        guard let selectedSnippetIndex else { return nil }
        let itemStride = horizontalSnippetWidth + 8
        let minX = CGFloat(selectedSnippetIndex) * itemStride
        return minX...(minX + horizontalSnippetWidth)
    }

    var body: some View {
        let base = Group {
            if isCompactMode {
                compactModeBody
            } else {
                regularModeBody
            }
        }
        return applyNotificationHandlers(
            applyChangeHandlers(
                applySheets(base)
            )
        )
        .overlay {
            if isPreviewActive {
                ZStack {
                    Color.black.opacity(0.36)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                isPreviewActive = false
                            }
                        }

                    CandidateDetailPreviewCard(
                        item: isSnippetMode ? nil : currentSelectedHistoryItem,
                        snippet: isSnippetMode ? currentSelectedSnippetItem : nil,
                        onDismiss: {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                isPreviewActive = false
                            }
                        },
                        onCopy: {
                            if isSnippetMode {
                                if let snippet = currentSelectedSnippetItem {
                                    store.copySnippetToClipboard(snippet)
                                }
                            } else {
                                if let item = currentSelectedHistoryItem {
                                    store.copyToClipboard(item)
                                }
                            }
                        },
                        onActivate: {
                            if isSnippetMode {
                                if let snippet = currentSelectedSnippetItem {
                                    activateSnippet(snippet)
                                }
                            } else {
                                if let item = currentSelectedHistoryItem {
                                    activateClipboardItem(item)
                                }
                            }
                            withAnimation(.easeInOut(duration: 0.14)) {
                                isPreviewActive = false
                            }
                        }
                    )
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
                .animation(.easeInOut(duration: 0.16), value: isPreviewActive)
            }
        }
    }

    @ViewBuilder
    private func applySheets<Content: View>(_ content: Content) -> some View {
        content
            .sheet(item: $tagEditorItem) { item in
                TagEditorSheet(
                    initialTags: item.tags,
                    onSave: { tags in
                        store.setTags(for: item.id, tags: tags)
                    }
                )
            }
            .sheet(isPresented: $isSnippetEditorPresented, onDismiss: {
                editingSnippet = nil
            }) {
                SnippetEditorSheet(
                    title: editingSnippet == nil ? "新建常用片段" : "编辑常用片段",
                    initialTitle: editingSnippet?.title ?? "",
                    initialContent: editingSnippet?.content ?? "",
                    initialTags: editingSnippet?.tags ?? [],
                    onSave: { title, content, tags in
                        saveSnippet(title: title, content: content, tags: tags)
                        editingSnippet = nil
                        isSnippetEditorPresented = false
                    }
                )
            }
            .sheet(item: $tokenSelectionItem) { item in
                TokenSelectionSheet(
                    sourceText: item.content,
                    onSubmit: { selectedText in
                        activateClipboardItem(
                            ClipboardItem(
                                type: .text,
                                content: selectedText,
                                sourceApp: item.sourceApp,
                                sourceBundleIdentifier: item.sourceBundleIdentifier,
                                tags: item.tags
                            )
                        )
                    }
                )
            }
            .alert("确认清空历史记录？", isPresented: $isClearConfirmationPresented) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) {
                    store.clearAll()
                }
            } message: {
                Text("清空后不可恢复。")
            }
    }

    private func updateHistoryQuery() {
        let filterStr = selectedFilter == .all ? nil : selectedFilter.rawValue
        store.reloadHistory(filterType: filterStr, tag: selectedHistoryTag, queryText: queryText)
    }

    @ViewBuilder
    private func applyChangeHandlers<Content: View>(_ content: Content) -> some View {
        content
            .onAppear {
                updateHistoryQuery()
            }
            .onChange(of: availableHistoryTags) { tags in
                if let selectedHistoryTag, !tags.contains(selectedHistoryTag) {
                    self.selectedHistoryTag = nil
                }
            }
            .onChange(of: availableSnippetTags) { tags in
                if let selectedSnippetTag, !tags.contains(selectedSnippetTag) {
                    self.selectedSnippetTag = nil
                }
            }
            .onChange(of: settings.compactModeEnabled) { isEnabled in
                if isEnabled {
                    isSnippetMode = false
                    selectedFilter = .all
                    selectedHistoryTag = nil
                    selectedSnippetTag = nil
                    isSearchExpanded = false
                }
            }
            .onChange(of: isHighDensityPointerCompactMode) { isEnabled in
                if isEnabled {
                    isSnippetMode = false
                    selectedFilter = .all
                    selectedHistoryTag = nil
                    selectedSnippetTag = nil
                    selectedHistoryItemID = nil
                    selectedSnippetItemID = nil
                    syncHighDensitySearchModeIfNeeded()
                }
            }
            .onChange(of: isSnippetMode) { _ in isPreviewActive = false }
            .onChange(of: selectedFilter) { _ in
                isPreviewActive = false
                updateHistoryQuery()
            }
            .onChange(of: selectedHistoryTag) { _ in
                isPreviewActive = false
                updateHistoryQuery()
            }
            .onChange(of: selectedSnippetTag) { _ in isPreviewActive = false }
            .onChange(of: searchText) { _ in
                syncHighDensitySearchModeIfNeeded()
                isPreviewActive = false
                updateHistoryQuery()
            }
            .onChange(of: compactDensity) { _ in
                rebuildWaterfallCaches()
            }
            .onChange(of: filteredItems.map(\.id)) { _ in
                syncHighDensitySearchModeIfNeeded()
                syncSelectionIfNeeded()
                syncVisibleItemsIfNeeded()
                rebuildWaterfallCaches()
            }
            .onChange(of: filteredSnippets.map(\.id)) { _ in
                syncHighDensitySearchModeIfNeeded()
                syncSelectionIfNeeded()
                syncVisibleItemsIfNeeded()
            }
    }

    @ViewBuilder
    private func applyNotificationHandlers<Content: View>(_ content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .panelDidShow)) { _ in
                selectedHistoryItemID = filteredItems.first?.id
                selectedSnippetItemID = filteredSnippets.first?.id
                horizontalHistoryViewportRangeX = 0...horizontalCardWidth
                horizontalSnippetViewportRangeX = 0...horizontalSnippetWidth
                isPreviewActive = false
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelEscapePressed)) { _ in
                if isPreviewActive {
                    isPreviewActive = false
                } else if isSearchExpanded {
                    searchText = ""
                    isSearchExpanded = false
                    isSearchFocused = false
                } else {
                    (NSApp.keyWindow as? FloatingPanel)?.close()
                        ?? (NSApp.windows.first(where: { $0 is FloatingPanel }) as? FloatingPanel)?.close()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelDidHide)) { _ in
                searchText = ""
                isSearchExpanded = false
                isSearchFocused = false
                selectedHistoryItemID = nil
                selectedSnippetItemID = nil
                horizontalHistoryViewportRangeX = 0...horizontalCardWidth
                horizontalSnippetViewportRangeX = 0...horizontalSnippetWidth
                isCommandModifierPressed = false
                isPreviewActive = false
                ImagePreviewCache.shared.removeAllObjects()
                ImageIconPreviewCache.shared.removeAllObjects()
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelSelectionPreviewToggle)) { _ in
                guard !isSearchFocused else { return }
                isPreviewActive.toggle()
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelSelectionDelete)) { _ in
                guard !isSearchFocused else { return }
                deleteSelectedItem()
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelSelectionMove)) { notification in
                guard let directionRaw = notification.userInfo?["direction"] as? String,
                      let direction = SelectionDirection(rawValue: directionRaw) else { return }
                if isPreviewActive && (direction == .up || direction == .down) {
                    NotificationCenter.default.post(
                        name: .panelPreviewScroll,
                        object: nil,
                        userInfo: ["direction": directionRaw]
                    )
                    return
                }
                moveSelection(direction: direction)
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelSelectionActivate)) { _ in
                activateSelectedItem()
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelCommandModifierChanged)) { notification in
                guard let isPressed = notification.userInfo?["isPressed"] as? Bool else { return }
                isCommandModifierPressed = isPressed
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelQuickSelect)) { notification in
                guard let index = notification.userInfo?["index"] as? Int else { return }
                quickSelectAndActivate(index: index)
            }
            .onReceive(NotificationCenter.default.publisher(for: .panelKeyboardInput)) { notification in
                guard let characters = notification.userInfo?["characters"] as? String else { return }
                if !isSearchExpanded {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isSearchExpanded = true
                    }
                }
                let shouldFocusSearch = !isSearchFocused
                searchText += characters
                if shouldFocusSearch {
                    focusSearchFieldForTyping()
                }
            }
            .onAppear {
                installLocalKeyboardBridgingIfNeeded()
                rebuildWaterfallCaches()
            }
            .onDisappear {
                removeLocalKeyboardBridging()
            }
    }

    private var regularModeBody: some View {
        ZStack {
            panelBackground

            VStack(spacing: contentSpacing) {
                controlArea
                contentArea
            }
            .padding(.horizontal, 16)
            .padding(.vertical, verticalPadding)
        }
        .frame(minWidth: 480, minHeight: minPanelHeight)
        .clipShape(RoundedRectangle(cornerRadius: panelCornerRadius, style: .continuous))
    }

    private var compactModeBody: some View {
        GeometryReader { _ in
            ZStack {
                panelBackground

                VStack(spacing: compactBodySpacing) {
                    if !isHighDensityPointerCompactMode {
                        compactHeader
                    }
                    if isHighDensityPointerCompactMode && (isSearchExpanded || !searchText.isEmpty) {
                        compactInlineSearchControl
                    }
                    compactContentArea
                }
                .padding(.horizontal, compactPanelHorizontalPadding)
                .padding(.vertical, compactPanelVerticalPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                collapseSearchIfNeeded()
            }
            .clipShape(RoundedRectangle(cornerRadius: panelCornerRadius, style: .continuous))
        }
        .frame(width: compactPanelWidth)
    }

    private var panelBackground: some View {
        Rectangle()
            .fill(.clear)
            .background(.ultraThinMaterial)
            .ignoresSafeArea()
    }

    private var compactHeader: some View {
        VStack(spacing: compactHeaderSpacing) {
            HStack(spacing: 8) {
                compactModeTabs
                compactHeaderActions
            }

            if !isSnippetMode {
                compactHistoryFilterRow
            }

            compactTagFilterRow
        }
    }

    private var compactModeTabs: some View {
        HStack(spacing: compactDensity == .high ? 4 : 6) {
            compactModeTab(
                title: "历史",
                systemImage: "clock.arrow.circlepath",
                count: store.items.count,
                isActive: !isSnippetMode
            ) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    isSnippetMode = false
                }
            }

            compactModeTab(
                title: "常用片段",
                systemImage: "bookmark.fill",
                count: store.snippets.count,
                isActive: isSnippetMode
            ) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    isSnippetMode = true
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(compactDensity == .low ? 4 : 3)
        .background(
            Color(nsColor: .controlBackgroundColor).opacity(0.82),
            in: RoundedRectangle(cornerRadius: compactDensity == .high ? 12 : 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: compactDensity == .high ? 12 : 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactHeaderActions: some View {
        HStack(spacing: 8) {
            compactSearchControl
            if !(isSearchExpanded || !searchText.isEmpty) {
                if isSnippetMode {
                    compactSnippetAddButton
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
                settingsButton
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .animation(.easeInOut(duration: 0.16), value: isSearchExpanded || !searchText.isEmpty)
    }

    private var compactContentArea: some View {
        Group {
            if isSnippetMode {
                compactSnippetList
            } else {
                compactHistoryList
            }
        }
    }

    private var compactHistoryList: some View {
        Group {
            if compactDisplayedHistoryItems.isEmpty {
                EmptyStateCard(
                    icon: "list.bullet.rectangle",
                    title: "暂无记录",
                    subtitle: queryText.isEmpty
                        ? "复制文本、图片或文件后会按时间顺序出现在这里"
                        : "没有匹配当前搜索条件的结果"
                )
            } else {
                if usesCompactLinearList {
                    compactLinearHistoryContent
                } else {
                    compactWaterfallContent
                }
            }
        }
    }

    private var compactSnippetList: some View {
        Group {
            if compactDisplayedSnippets.isEmpty {
                EmptyStateCard(
                    icon: "bookmark",
                    title: "暂无常用片段",
                    subtitle: queryText.isEmpty
                        ? "可保存地址、账号、代码片段等，单击即可快速使用"
                        : "没有匹配当前搜索条件的片段"
                )
            } else {
                if usesCompactLinearList {
                    compactLinearSnippetContent
                } else {
                    compactSnippetContent
                }
            }
        }
    }

    private var compactSearchControl: some View {
        Group {
            if isHighDensityPointerCompactMode && !isSearchExpanded && searchText.isEmpty {
                EmptyView()
            } else
            if isSearchExpanded || !searchText.isEmpty {
                HStack(spacing: compactDensity == .high ? 4 : 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField("搜索", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: compactDensity == .high ? 11 : 12, weight: .medium, design: .rounded))
                        .focused($isSearchFocused)

                    Button {
                        if !searchText.isEmpty {
                            searchText = ""
                        } else {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                isSearchExpanded = false
                            }
                            isSearchFocused = false
                        }
                    } label: {
                        Image(systemName: searchText.isEmpty ? "chevron.left.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, compactDensity == .high ? 8 : 10)
                .padding(.vertical, compactDensity == .low ? 7 : 6)
                .frame(width: compactSearchFieldWidth)
                .background(
                    Color(nsColor: .controlBackgroundColor).opacity(0.82),
                    in: RoundedRectangle(cornerRadius: compactDensity == .low ? 11 : 10, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compactDensity == .low ? 11 : 10, style: .continuous)
                        .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                )
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isSearchExpanded = true
                    }
                    DispatchQueue.main.async {
                        isSearchFocused = true
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .frame(width: compactSearchIconSide, height: compactSearchIconSide)
                        .background(
                            Color(nsColor: .controlBackgroundColor).opacity(0.82),
                            in: RoundedRectangle(cornerRadius: compactDensity == .high ? 9 : 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: compactDensity == .high ? 9 : 10, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.easeInOut(duration: 0.16), value: isSearchExpanded)
    }

    private var compactInlineSearchControl: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("搜索", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .focused($isSearchFocused)

            Button {
                if !searchText.isEmpty {
                    searchText = ""
                } else {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isSearchExpanded = false
                    }
                    isSearchFocused = false
                }
            } label: {
                Image(systemName: searchText.isEmpty ? "chevron.left.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(nsColor: .controlBackgroundColor).opacity(0.82),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var compactHistoryFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compactDensity == .high ? 4 : 6) {
                ForEach(ClipboardFilter.allCases) { filter in
                    Button {
                        selectedFilter = filter
                    } label: {
                        Text(filter.title)
                            .font(.system(size: compactControlFontSize, weight: .semibold, design: .rounded))
                            .foregroundStyle(selectedFilter == filter ? .white : .primary)
                            .padding(.horizontal, compactDensity == .high ? 8 : 9)
                            .padding(.vertical, compactDensity == .low ? 5 : 4)
                            .background(
                                selectedFilter == filter ? Color.accentColor : Color.secondary.opacity(0.12),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactTagFilterRow: some View {
        Group {
            if availableTags.isEmpty {
                EmptyView()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: compactDensity == .high ? 4 : 6) {
                        Button {
                            if isSnippetMode {
                                selectedSnippetTag = nil
                            } else {
                                selectedHistoryTag = nil
                            }
                        } label: {
                            Text("全部")
                                .font(.system(size: compactControlFontSize, weight: .semibold, design: .rounded))
                                .foregroundStyle(compactSelectedTag == nil ? .white : .primary)
                                .padding(.horizontal, compactDensity == .high ? 8 : 9)
                                .padding(.vertical, compactDensity == .low ? 5 : 4)
                                .background(
                                    compactSelectedTag == nil ? Color.accentColor : Color.secondary.opacity(0.12),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)

                        ForEach(availableTags, id: \.self) { tag in
                            Button {
                                if isSnippetMode {
                                    selectedSnippetTag = selectedSnippetTag == tag ? nil : tag
                                } else {
                                    selectedHistoryTag = selectedHistoryTag == tag ? nil : tag
                                }
                            } label: {
                                Text("#\(tag)")
                                    .font(.system(size: compactControlFontSize, weight: .semibold, design: .rounded))
                                    .foregroundStyle(compactSelectedTag == tag ? .white : .primary)
                                    .padding(.horizontal, compactDensity == .high ? 8 : 9)
                                    .padding(.vertical, compactDensity == .low ? 5 : 4)
                                    .background(
                                        compactSelectedTag == tag ? Color.accentColor : Color.secondary.opacity(0.12),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
    }

    private var compactSelectedTag: String? {
        isSnippetMode ? selectedSnippetTag : selectedHistoryTag
    }

    private var compactWaterfallContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
                let columns = cachedCompactWaterfallColumns
                HStack(alignment: .top, spacing: compactGridSpacing) {
                    ForEach(0..<2, id: \.self) { col in
                        LazyVStack(spacing: compactGridSpacing) {
                            ForEach(columns[col]) { item in
                                CompactClipboardCard(
                                    item: item,
                                    cardWidth: compactColumnWidth,
                                    imageCardSize: compactImageCardSize,
                                    density: compactDensity,
                                    onSelect: { selectedHistoryItemID = item.id },
                                    onPrimaryAction: {
                                        selectedHistoryItemID = item.id
                                        activateClipboardItem(item)
                                    },
                                    onCopy: {
                                        selectedHistoryItemID = item.id
                                        activateClipboardItem(item)
                                    },
                                    onDelete: { store.remove(item) },
                                    onManageTags: { tagEditorItem = item },
                                    onSaveAsSnippet: { quickSaveAsSnippet(item) },
                                    onTokenSelect: { tokenSelectionItem = item },
                                    isSelected: selectedHistoryItemID == item.id,
                                    quickShortcutLabel: historyQuickLabelsByID[item.id]
                                )
                                .onAppear {
                                    trackHistoryVisibility(item.id, isVisible: true)
                                }
                                .onDisappear {
                                    trackHistoryVisibility(item.id, isVisible: false)
                                }
                            }
                        }
                        .frame(width: compactColumnWidth, alignment: .top)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 2)
                .background(
                    ScrollWheelInterventionObserver {
                        if selectedHistoryItemID != nil {
                            selectedHistoryItemID = nil
                        }
                    }
                    .frame(width: 0, height: 0)
                )
        }
    }

    private var compactSnippetContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: compactGridSpacing) {
                    ForEach(filteredSnippets) { snippet in
                        SnippetCard(
                            snippet: snippet,
                            onSelect: { selectedSnippetItemID = snippet.id },
                            onPrimaryAction: {
                                selectedSnippetItemID = snippet.id
                                activateSnippet(snippet)
                            },
                            onCopy: {
                                selectedSnippetItemID = snippet.id
                                activateSnippet(snippet)
                            },
                            onEdit: { beginEditSnippet(snippet) },
                            onDelete: { store.removeSnippet(snippet) },
                            preferredWidth: compactSnippetCardWidth,
                            compactStyle: true,
                            compactDensity: compactDensity,
                            isSelected: selectedSnippetItemID == snippet.id,
                            quickShortcutLabel: snippetQuickLabelsByID[snippet.id]
                        )
                        .onAppear {
                            trackSnippetVisibility(snippet.id, isVisible: true)
                        }
                        .onDisappear {
                            trackSnippetVisibility(snippet.id, isVisible: false)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(
                    ScrollWheelInterventionObserver {
                        if selectedSnippetItemID != nil {
                            selectedSnippetItemID = nil
                        }
                    }
                    .frame(width: 0, height: 0)
                )
        }
    }

    private var compactLinearHistoryContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: compactDensity == .high ? 3 : 4) {
                    ForEach(compactDisplayedHistoryItems) { item in
                        CompactLinearHistoryRow(
                            item: item,
                            density: compactDensity,
                            isSelected: selectedHistoryItemID == item.id,
                            quickShortcutLabel: historyQuickLabelsByID[item.id],
                            onSelect: { selectedHistoryItemID = item.id },
                            onPrimaryAction: {
                                selectedHistoryItemID = item.id
                                activateClipboardItem(item)
                            },
                            onCopy: {
                                selectedHistoryItemID = item.id
                                activateClipboardItem(item)
                            },
                            onDelete: { store.remove(item) },
                            onManageTags: { tagEditorItem = item },
                            onSaveAsSnippet: { quickSaveAsSnippet(item) },
                            onTokenSelect: { tokenSelectionItem = item }
                        )
                        .id(item.id)
                        .onAppear {
                            trackHistoryVisibility(item.id, isVisible: true)
                        }
                        .onDisappear {
                            trackHistoryVisibility(item.id, isVisible: false)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 1)
                .background(
                    ScrollWheelInterventionObserver {
                        if selectedHistoryItemID != nil {
                            selectedHistoryItemID = nil
                        }
                    }
                    .frame(width: 0, height: 0)
                )
        }
    }

    private var compactLinearSnippetContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: compactDensity == .high ? 3 : 4) {
                    ForEach(compactDisplayedSnippets) { snippet in
                        CompactLinearSnippetRow(
                            snippet: snippet,
                            density: compactDensity,
                            isSelected: selectedSnippetItemID == snippet.id,
                            quickShortcutLabel: snippetQuickLabelsByID[snippet.id],
                            onSelect: { selectedSnippetItemID = snippet.id },
                            onPrimaryAction: {
                                selectedSnippetItemID = snippet.id
                                activateSnippet(snippet)
                            },
                            onCopy: {
                                selectedSnippetItemID = snippet.id
                                activateSnippet(snippet)
                            },
                            onEdit: { beginEditSnippet(snippet) },
                            onDelete: { store.removeSnippet(snippet) }
                        )
                        .id(snippet.id)
                        .onAppear {
                            trackSnippetVisibility(snippet.id, isVisible: true)
                        }
                        .onDisappear {
                            trackSnippetVisibility(snippet.id, isVisible: false)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 1)
                .background(
                    ScrollWheelInterventionObserver {
                        if selectedSnippetItemID != nil {
                            selectedSnippetItemID = nil
                        }
                    }
                    .frame(width: 0, height: 0)
                )
        }
    }

    private var contentArea: some View {
        Group {
            if isSnippetMode {
                snippetContentArea
            } else {
                historyContentArea
            }
        }
    }

    private var historyContentArea: some View {
        Group {
            if filteredItems.isEmpty {
                EmptyStateCard()
                    .frame(maxHeight: useHorizontalWaterfall ? horizontalHistoryContentHeight : .infinity)
            } else if useHorizontalWaterfall {
                horizontalWaterfallContent
            } else {
                verticalWaterfallContent
            }
        }
    }

    private var snippetContentArea: some View {
        Group {
            if filteredSnippets.isEmpty {
                EmptyStateCard(
                    icon: "bookmark",
                    title: "暂无常用片段",
                    subtitle: "可保存地址、账号、代码片段等，单击即可快速使用"
                )
                .frame(maxHeight: useHorizontalWaterfall ? horizontalSnippetContentHeight : .infinity)
            } else if useHorizontalWaterfall {
                horizontalSnippetContent
            } else {
                verticalSnippetContent
            }
        }
    }

    private var controlArea: some View {
        VStack(spacing: useHorizontalWaterfall ? 6 : 10) {
            if useHorizontalWaterfall {
                horizontalControlRow
            } else {
                sideControlRows
            }
            if !availableTags.isEmpty {
                tagFilterRow
            }
        }
        .frame(maxWidth: chromeMaxWidth)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var horizontalControlRow: some View {
        HStack(spacing: 8) {
            searchControl
            modeToggleButton
            if isSnippetMode {
                snippetAddButton
            } else {
                filterChips
            }
            settingsButton
        }
    }

    private var sideControlRows: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                searchControl
                modeToggleButton
                if isSnippetMode {
                    snippetAddButton
                } else {
                    filterChips
                }
                Spacer(minLength: 6)
                settingsButton
            }
        }
    }

    private var searchControl: some View {
        Group {
            if isSearchExpanded || !searchText.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField("搜索内容、标签或来源应用", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .focused($isSearchFocused)

                    Button {
                        if !searchText.isEmpty {
                            searchText = ""
                        } else {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                isSearchExpanded = false
                            }
                            isSearchFocused = false
                        }
                    } label: {
                        Image(systemName: searchText.isEmpty ? "chevron.left.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, useHorizontalWaterfall ? 8 : 10)
                .frame(width: useHorizontalWaterfall ? 260 : 220)
                .background(
                    Color(nsColor: .controlBackgroundColor).opacity(0.85),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                )
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isSearchExpanded = true
                    }
                    DispatchQueue.main.async {
                        isSearchFocused = true
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .frame(width: useHorizontalWaterfall ? 30 : 34, height: useHorizontalWaterfall ? 30 : 34)
                        .background(
                            Color(nsColor: .controlBackgroundColor).opacity(0.85),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.easeInOut(duration: 0.16), value: isSearchExpanded)
    }

    private var verticalWaterfallContent: some View {
        GeometryReader { geometry in
            ScrollView {
                    let columns = cachedWaterfallColumns
                    let columnWidth = max((geometry.size.width - 10) / 2, 220)
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(0..<2, id: \.self) { col in
                            LazyVStack(spacing: 10) {
                                ForEach(columns[col]) { item in
                                    ClipboardCard(
                                        item: item,
                                        onSelect: { selectedHistoryItemID = item.id },
                                        onPrimaryAction: {
                                            selectedHistoryItemID = item.id
                                            activateClipboardItem(item)
                                        },
                                        onCopy: {
                                            selectedHistoryItemID = item.id
                                            activateClipboardItem(item)
                                        },
                                        onDelete: { store.remove(item) },
                                        onManageTags: { tagEditorItem = item },
                                        onSaveAsSnippet: { quickSaveAsSnippet(item) },
                                        onTokenSelect: { tokenSelectionItem = item },
                                        preferredWidth: columnWidth,
                                        isSelected: selectedHistoryItemID == item.id,
                                        quickShortcutLabel: historyQuickLabelsByID[item.id]
                                    )
                                    .onAppear {
                                        trackHistoryVisibility(item.id, isVisible: true)
                                    }
                                    .onDisappear {
                                        trackHistoryVisibility(item.id, isVisible: false)
                                    }
                                }
                            }
                            .frame(width: columnWidth, alignment: .top)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
                    .background(
                        ScrollWheelInterventionObserver {
                            if selectedHistoryItemID != nil {
                                selectedHistoryItemID = nil
                            }
                        }
                        .frame(width: 0, height: 0)
                    )
            }
        }
    }

    private var horizontalWaterfallContent: some View {
        HorizontalWheelScrollView(
            indicatorBottomInset: 0,
            targetVisibleRangeX: horizontalHistoryVisibleRangeX,
            onVisibleRangeChange: { rangeX in
                if horizontalHistoryViewportRangeX != rangeX {
                    horizontalHistoryViewportRangeX = rangeX
                }
            },
            onUserScrollIntervention: {
                if selectedHistoryItemID != nil {
                    selectedHistoryItemID = nil
                }
            }
        ) {
            LazyHStack(alignment: .top, spacing: 8) {
                ForEach(filteredItems) { item in
                    ClipboardCard(
                        item: item,
                        onSelect: { selectedHistoryItemID = item.id },
                        onPrimaryAction: {
                            selectedHistoryItemID = item.id
                            activateClipboardItem(item)
                        },
                        onCopy: {
                            selectedHistoryItemID = item.id
                            activateClipboardItem(item)
                        },
                        onDelete: { store.remove(item) },
                        onManageTags: { tagEditorItem = item },
                        onSaveAsSnippet: { quickSaveAsSnippet(item) },
                        onTokenSelect: { tokenSelectionItem = item },
                        preferredWidth: horizontalCardWidth,
                        preferredHeight: horizontalCardHeight,
                        compactStyle: true,
                        isSelected: selectedHistoryItemID == item.id,
                        quickShortcutLabel: historyQuickLabelsByID[item.id]
                    )
                    .onAppear {
                        trackHistoryVisibility(item.id, isVisible: true)
                    }
                    .onDisappear {
                        trackHistoryVisibility(item.id, isVisible: false)
                    }
                }
            }
            .padding(.top, 2)
            .padding(.bottom, horizontalScrollerGap)
        }
        .frame(height: horizontalHistoryContentHeight)
    }

    private var verticalSnippetContent: some View {
        ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(filteredSnippets) { snippet in
                        SnippetCard(
                            snippet: snippet,
                            onSelect: { selectedSnippetItemID = snippet.id },
                            onPrimaryAction: {
                                selectedSnippetItemID = snippet.id
                                activateSnippet(snippet)
                            },
                            onCopy: {
                                selectedSnippetItemID = snippet.id
                                activateSnippet(snippet)
                            },
                            onEdit: { beginEditSnippet(snippet) },
                            onDelete: { store.removeSnippet(snippet) },
                            isSelected: selectedSnippetItemID == snippet.id,
                            quickShortcutLabel: snippetQuickLabelsByID[snippet.id]
                        )
                        .onAppear {
                            trackSnippetVisibility(snippet.id, isVisible: true)
                        }
                        .onDisappear {
                            trackSnippetVisibility(snippet.id, isVisible: false)
                        }
                    }
                }
                .padding(.vertical, 4)
                .background(
                    ScrollWheelInterventionObserver {
                        if selectedSnippetItemID != nil {
                            selectedSnippetItemID = nil
                        }
                    }
                    .frame(width: 0, height: 0)
                )
        }
    }

    private var horizontalSnippetContent: some View {
        HorizontalWheelScrollView(
            indicatorBottomInset: 0,
            targetVisibleRangeX: horizontalSnippetVisibleRangeX,
            onVisibleRangeChange: { rangeX in
                if horizontalSnippetViewportRangeX != rangeX {
                    horizontalSnippetViewportRangeX = rangeX
                }
            },
            onUserScrollIntervention: {
                if selectedSnippetItemID != nil {
                    selectedSnippetItemID = nil
                }
            }
        ) {
            LazyHStack(alignment: .top, spacing: 8) {
                ForEach(filteredSnippets) { snippet in
                    SnippetCard(
                        snippet: snippet,
                        onSelect: { selectedSnippetItemID = snippet.id },
                        onPrimaryAction: {
                            selectedSnippetItemID = snippet.id
                            activateSnippet(snippet)
                        },
                        onCopy: {
                            selectedSnippetItemID = snippet.id
                            activateSnippet(snippet)
                        },
                        onEdit: { beginEditSnippet(snippet) },
                        onDelete: { store.removeSnippet(snippet) },
                        preferredWidth: horizontalSnippetWidth,
                        preferredHeight: horizontalSnippetHeight,
                        compactStyle: true,
                        isSelected: selectedSnippetItemID == snippet.id,
                        quickShortcutLabel: snippetQuickLabelsByID[snippet.id]
                    )
                    .onAppear {
                        trackSnippetVisibility(snippet.id, isVisible: true)
                    }
                    .onDisappear {
                        trackSnippetVisibility(snippet.id, isVisible: false)
                    }
                }
            }
            .padding(.top, 2)
            .padding(.bottom, horizontalScrollerGap)
        }
        .frame(height: horizontalSnippetContentHeight)
    }

    private func rebuildWaterfallCaches() {
        cachedWaterfallColumns = waterfallColumns(from: filteredItems)
        cachedCompactWaterfallColumns = compactWaterfallColumns(from: filteredItems)
    }

    private func waterfallColumns(from items: [ClipboardItem]) -> [[ClipboardItem]] {
        var columns: [[ClipboardItem]] = [[], []]
        var heights: [CGFloat] = [0, 0]
        for item in items {
            let col = heights[0] <= heights[1] ? 0 : 1
            columns[col].append(item)
            heights[col] += estimatedHeight(for: item)
        }
        return columns
    }

    private func compactWaterfallColumns(from items: [ClipboardItem]) -> [[ClipboardItem]] {
        var columns: [[ClipboardItem]] = [[], []]
        var heights: [CGFloat] = [0, 0]

        for item in items {
            let column = heights[0] <= heights[1] ? 0 : 1
            columns[column].append(item)
            heights[column] += compactEstimatedHeight(for: item)
        }

        return columns
    }

    private func estimatedHeight(for item: ClipboardItem) -> CGFloat {
        switch item.type {
        case .image: return 200
        case .file: return item.isImageLikeItem ? 200 : 100
        case .text:
            let len = item.displayText.count
            if len > 100 { return 150 }
            if len > 40 { return 120 }
            return 90
        }
    }

    private func compactEstimatedHeight(for item: ClipboardItem) -> CGFloat {
        switch item.type {
        case .image:
            return compactImageCardSize
        case .file:
            if item.isImageLikeItem {
                return compactImageCardSize
            }
            switch compactDensity {
            case .low: return 110
            case .medium: return 100
            case .high: return 90
            }
        case .text:
            let len = item.displayText.count
            switch compactDensity {
            case .low:
                if len > 120 { return 160 }
                if len > 60 { return 136 }
                return 112
            case .medium:
                if len > 120 { return 142 }
                if len > 60 { return 124 }
                return 102
            case .high:
                if len > 120 { return 128 }
                if len > 60 { return 112 }
                return 92
            }
        }
    }

    private var filterChips: some View {
        HStack(spacing: 8) {
            ForEach(ClipboardFilter.allCases) { filter in
                Button {
                    selectedFilter = filter
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: filter.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(filter.title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(selectedFilter == filter ? .white : .primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        selectedFilter == filter ? Color.accentColor : Color.secondary.opacity(0.12),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var modeToggleButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                isSnippetMode.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "bookmark")
                    .font(.system(size: 12, weight: .semibold))
                Text("常用片段")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(isSnippetMode ? .white : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                isSnippetMode ? Color.accentColor : Color.secondary.opacity(0.12),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }

    private var tagFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                let activeSelectedTag = isSnippetMode ? selectedSnippetTag : selectedHistoryTag
                Button {
                    if isSnippetMode {
                        selectedSnippetTag = nil
                    } else {
                        selectedHistoryTag = nil
                    }
                } label: {
                    Text("全部标签")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(activeSelectedTag == nil ? .white : .primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            activeSelectedTag == nil ? Color.accentColor : Color.secondary.opacity(0.12),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)

                ForEach(availableTags, id: \.self) { tag in
                    Button {
                        if isSnippetMode {
                            selectedSnippetTag = selectedSnippetTag == tag ? nil : tag
                        } else {
                            selectedHistoryTag = selectedHistoryTag == tag ? nil : tag
                        }
                    } label: {
                        Text("#\(tag)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(activeSelectedTag == tag ? .white : .primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                activeSelectedTag == tag ? Color.accentColor : Color.secondary.opacity(0.12),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var statusBadge: some View {
        let countText: String = {
            if isSnippetMode {
                return "\(store.snippets.count) 条片段"
            }
            if store.hasMoreHistory {
                return "\(store.items.count) / \(store.totalHistoryCount) 条"
            }
            return "\(store.totalHistoryCount) 条"
        }()
        return Text(countText)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.18), in: Capsule())
    }

    private var snippetAddButton: some View {
        Button {
            beginAddSnippet()
        } label: {
            Image(systemName: "plus")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("新增常用片段")
    }

    private var clearButton: some View {
        Button("清空", role: .destructive) {
            isClearConfirmationPresented = true
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
    }

    private var compactClearButton: some View {
        Button {
            isClearConfirmationPresented = true
        } label: {
            Image(systemName: "trash")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("清空历史")
        .disabled(store.items.isEmpty)
    }

    private var compactSnippetAddButton: some View {
        Button {
            beginAddSnippet()
        } label: {
            Image(systemName: "plus")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("新增常用片段")
    }

    private func compactModeTab(
        title: String,
        systemImage: String,
        count: Int,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: compactDensity == .high ? 4 : 6) {
                Image(systemName: systemImage)
                    .font(.system(size: compactDensity == .high ? 10 : 11, weight: .semibold))

                Text(title)
                    .font(.system(size: compactDensity == .high ? 10 : 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)

                Text("\(count)")
                    .font(.system(size: compactDensity == .high ? 9 : 10, weight: .bold, design: .rounded))
                    .padding(.horizontal, compactDensity == .high ? 5 : 6)
                    .padding(.vertical, compactDensity == .high ? 1.5 : 2)
                    .background(
                        isActive ? Color.white.opacity(0.18) : Color.secondary.opacity(0.12),
                        in: Capsule()
                    )
            }
            .foregroundStyle(isActive ? .white : .primary)
            .padding(.horizontal, compactDensity == .high ? 8 : 10)
            .padding(.vertical, compactDensity == .low ? 8 : 6)
            .frame(maxWidth: .infinity, minHeight: compactDensity == .low ? 34 : 30)
            .background(
                isActive ? Color.accentColor : Color.clear,
                in: RoundedRectangle(cornerRadius: compactDensity == .high ? 8 : 10, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func collapseSearchIfNeeded() {
        guard isSearchExpanded, searchText.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.14)) {
            isSearchExpanded = false
        }
        isSearchFocused = false
    }

    private func syncHighDensitySearchModeIfNeeded() {
        guard isHighDensityPointerCompactMode else { return }

        if queryText.isEmpty {
            if isSnippetMode {
                isSnippetMode = false
                selectedSnippetItemID = nil
            }
            return
        }

        let hasHistoryMatch = !filteredItems.isEmpty
        let hasSnippetMatch = !filteredSnippets.isEmpty

        if hasSnippetMatch && !hasHistoryMatch {
            if !isSnippetMode {
                isSnippetMode = true
                selectedHistoryItemID = nil
            }
        } else {
            if isSnippetMode {
                isSnippetMode = false
                selectedSnippetItemID = nil
            }
        }
    }

    private func focusSearchFieldForTyping() {
        DispatchQueue.main.async {
            isSearchFocused = true
            moveSearchCaretToEnd(retryCount: 6)
        }
    }

    private func moveSearchCaretToEnd(retryCount: Int) {
        guard let textView = NSApp.keyWindow?.firstResponder as? NSTextView else {
            guard retryCount > 0 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
                moveSearchCaretToEnd(retryCount: retryCount - 1)
            }
            return
        }
        let end = textView.string.count
        textView.setSelectedRange(NSRange(location: end, length: 0))
    }

    private func syncSelectionIfNeeded() {
        if let selectedHistoryItemID,
           !filteredItems.contains(where: { $0.id == selectedHistoryItemID }) {
            self.selectedHistoryItemID = nil
        }
        if let selectedSnippetItemID,
           !filteredSnippets.contains(where: { $0.id == selectedSnippetItemID }) {
            self.selectedSnippetItemID = nil
        }
    }

    private func syncVisibleItemsIfNeeded() {
        let validHistoryIDs = Set(filteredItems.map(\.id))
        visibleHistoryItemIDs = visibleHistoryItemIDs.intersection(validHistoryIDs)

        let validSnippetIDs = Set(filteredSnippets.map(\.id))
        visibleSnippetItemIDs = visibleSnippetItemIDs.intersection(validSnippetIDs)
    }

    private func trackHistoryVisibility(_ itemID: UUID, isVisible: Bool) {
        let isCurrentlyVisible = visibleHistoryItemIDs.contains(itemID)
        guard isCurrentlyVisible != isVisible else { return }
        if isVisible {
            visibleHistoryItemIDs.insert(itemID)
            if itemID == store.items.last?.id && store.hasMoreHistory {
                store.loadNextHistoryPage()
            }
        } else {
            visibleHistoryItemIDs.remove(itemID)
        }
    }

    private func trackSnippetVisibility(_ snippetID: UUID, isVisible: Bool) {
        let isCurrentlyVisible = visibleSnippetItemIDs.contains(snippetID)
        guard isCurrentlyVisible != isVisible else { return }
        if isVisible {
            visibleSnippetItemIDs.insert(snippetID)
        } else {
            visibleSnippetItemIDs.remove(snippetID)
        }
    }

    private func moveSelection(direction: SelectionDirection) {
        if isSnippetMode {
            let sourceSnippets = isHighDensityPointerCompactMode ? compactDisplayedSnippets : filteredSnippets
            let ids = sourceSnippets.map(\.id)
            let currentID = selectedSnippetItemID

            if useHorizontalWaterfall, let currentID {
                let visibleSnippetIDSet = Set(horizontalVisibleSnippetItems.map(\.id))
                if !visibleSnippetIDSet.contains(currentID) {
                    self.selectedSnippetItemID = firstVisibleSnippetItemID
                    return
                }
            }

            selectedSnippetItemID = advancedSelectionID(
                currentID: currentID,
                allIDs: ids,
                step: direction.sequentialStep,
                startID: firstVisibleSnippetItemID
            )
            return
        }

        if isHistoryWaterfallLayout, direction == .up || direction == .down {
            moveHistorySelectionInSameColumn(direction: direction)
            return
        }

        let sourceItems = isHighDensityPointerCompactMode ? compactDisplayedHistoryItems : filteredItems
        let ids = sourceItems.map(\.id)
        let currentID = selectedHistoryItemID

        if useHorizontalWaterfall, let currentID {
            let visibleHistoryIDSet = Set(horizontalVisibleHistoryItems.map(\.id))
            if !visibleHistoryIDSet.contains(currentID) {
                self.selectedHistoryItemID = firstVisibleHistoryItemID
                return
            }
        }

        selectedHistoryItemID = advancedSelectionID(
            currentID: currentID,
            allIDs: ids,
            step: direction.sequentialStep,
            startID: firstVisibleHistoryItemID
        )
    }

    private func moveHistorySelectionInSameColumn(direction: SelectionDirection) {
        guard !filteredItems.isEmpty else {
            selectedHistoryItemID = nil
            return
        }

        guard let selectedHistoryItemID else {
            self.selectedHistoryItemID = firstVisibleHistoryItemID ?? filteredItems[0].id
            return
        }

        let columns = isCompactMode
            ? compactWaterfallColumns(from: filteredItems)
            : waterfallColumns(from: filteredItems)
        for column in columns {
            guard let currentIndex = column.firstIndex(where: { $0.id == selectedHistoryItemID }) else { continue }
            let targetIndex = direction == .down ? currentIndex + 1 : currentIndex - 1
            guard column.indices.contains(targetIndex) else { return }
            self.selectedHistoryItemID = column[targetIndex].id
            return
        }

        self.selectedHistoryItemID = firstVisibleHistoryItemID ?? filteredItems[0].id
    }

    private func advancedSelectionID(currentID: UUID?, allIDs: [UUID], step: Int, startID: UUID?) -> UUID? {
        guard !allIDs.isEmpty else { return nil }
        guard let currentID,
              let currentIndex = allIDs.firstIndex(of: currentID) else {
            if let startID, allIDs.contains(startID) {
                return startID
            }
            return allIDs[0]
        }
        let next = min(max(currentIndex + step, 0), allIDs.count - 1)
        return allIDs[next]
    }

    private func activateSelectedItem() {
        if isSnippetMode {
            let sourceSnippets = isHighDensityPointerCompactMode ? compactDisplayedSnippets : filteredSnippets
            guard let selectedSnippetItemID,
                  let snippet = sourceSnippets.first(where: { $0.id == selectedSnippetItemID }) else {
                return
            }
            activateSnippet(snippet)
            return
        }

        let sourceItems = isHighDensityPointerCompactMode ? compactDisplayedHistoryItems : filteredItems
        guard let selectedHistoryItemID,
              let item = sourceItems.first(where: { $0.id == selectedHistoryItemID }) else {
            return
        }
        activateClipboardItem(item)
    }

    private func quickSelectAndActivate(index: Int) {
        guard index >= 0 else { return }
        if isSnippetMode {
            let quickSnippets = quickSelectableSnippets
            guard quickSnippets.indices.contains(index) else { return }
            let snippet = quickSnippets[index]
            selectedSnippetItemID = snippet.id
            activateSnippet(snippet)
            return
        }

        let quickItems = quickSelectableHistoryItems
        guard quickItems.indices.contains(index) else { return }
        let item = quickItems[index]
        selectedHistoryItemID = item.id
        activateClipboardItem(item)
    }

    private var shouldBridgeSearchFocusedKeys: Bool {
        isSearchFocused
        && (NSApp.keyWindow is FloatingPanel)
    }

    private var isSearchInputComposing: Bool {
        guard let textView = NSApp.keyWindow?.firstResponder as? NSTextView else { return false }
        return textView.hasMarkedText()
    }

    private func installLocalKeyboardBridgingIfNeeded() {
        if localKeyDownMonitor == nil {
            localKeyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard shouldBridgeSearchFocusedKeys else { return event }
                guard !isSearchInputComposing else { return event }

                let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if modifiers.contains(.command), let quickIndex = quickSelectIndex(from: event) {
                    let hasItem: Bool
                    if self.isSnippetMode {
                        hasItem = self.quickSelectableSnippets.indices.contains(quickIndex)
                    } else {
                        hasItem = self.quickSelectableHistoryItems.indices.contains(quickIndex)
                    }
                    if hasItem {
                        NotificationCenter.default.post(
                            name: .panelQuickSelect,
                            object: nil,
                            userInfo: ["index": quickIndex]
                        )
                        return nil
                    }
                }

                return event
            }
        }

        if localFlagsChangedMonitor == nil {
            localFlagsChangedMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                guard shouldBridgeSearchFocusedKeys else { return event }
                guard !isSearchInputComposing else { return event }

                let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                NotificationCenter.default.post(
                    name: .panelCommandModifierChanged,
                    object: nil,
                    userInfo: ["isPressed": modifiers.contains(.command)]
                )
                return event
            }
        }
    }

    private func removeLocalKeyboardBridging() {
        if let localKeyDownMonitor {
            NSEvent.removeMonitor(localKeyDownMonitor)
            self.localKeyDownMonitor = nil
        }

        if let localFlagsChangedMonitor {
            NSEvent.removeMonitor(localFlagsChangedMonitor)
            self.localFlagsChangedMonitor = nil
        }
    }

    private func selectionDirectionRaw(for keyCode: UInt16) -> String? {
        switch keyCode {
        case 123:
            return "left"
        case 124:
            return "right"
        case 125:
            return "down"
        case 126:
            return "up"
        default:
            return nil
        }
    }

    private func quickSelectIndex(from event: NSEvent) -> Int? {
        guard let chars = event.charactersIgnoringModifiers?.lowercased(),
              chars.count == 1 else {
            return nil
        }
        return Self.quickShortcutKeys.firstIndex(where: { $0.lowercased() == chars })
    }

    private func beginAddSnippet() {
        editingSnippet = nil
        isSnippetEditorPresented = true
    }

    private func beginEditSnippet(_ snippet: SnippetItem) {
        editingSnippet = snippet
        isSnippetEditorPresented = true
    }

    private func saveSnippet(title: String, content: String, tags: [String]) {
        if let editingSnippet {
            store.updateSnippet(
                SnippetItem(
                    id: editingSnippet.id,
                    title: title,
                    content: content,
                    tags: tags,
                    timestamp: editingSnippet.timestamp
                )
            )
            return
        }
        store.addSnippet(title: title, content: content, tags: tags)
    }

    private func quickSaveAsSnippet(_ item: ClipboardItem) {
        guard item.type == .text else { return }
        store.addSnippet(title: "", content: item.content, tags: item.tags)
        isSnippetMode = true
    }

    private func deleteSelectedItem() {
        if isSnippetMode {
            if let selectedID = selectedSnippetItemID,
               let index = filteredSnippets.firstIndex(where: { $0.id == selectedID }) {
                let itemToRemove = filteredSnippets[index]
                if filteredSnippets.count > 1 {
                    let nextIndex = index < filteredSnippets.count - 1 ? index + 1 : index - 1
                    selectedSnippetItemID = filteredSnippets[nextIndex].id
                } else {
                    selectedSnippetItemID = nil
                }
                store.removeSnippet(itemToRemove)
            }
        } else {
            if let selectedID = selectedHistoryItemID,
               let index = filteredItems.firstIndex(where: { $0.id == selectedID }) {
                let itemToRemove = filteredItems[index]
                if filteredItems.count > 1 {
                    let nextIndex = index < filteredItems.count - 1 ? index + 1 : index - 1
                    selectedHistoryItemID = filteredItems[nextIndex].id
                } else {
                    selectedHistoryItemID = nil
                }
                store.remove(itemToRemove)
            }
        }
    }

    private func activateClipboardItem(_ item: ClipboardItem) {
        if let onActivateItem {
            onActivateItem(item)
            return
        }
        store.copyToClipboard(item)
    }

    private func activateSnippet(_ snippet: SnippetItem) {
        if let onActivateItem {
            onActivateItem(
                ClipboardItem(
                    type: .text,
                    content: snippet.content,
                    tags: snippet.tags
                )
            )
            return
        }
        store.copySnippetToClipboard(snippet)
    }

    private var settingsButton: some View {
        Button {
            onOpenSettings?()
        } label: {
            Image(systemName: "gearshape")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("打开设置")
    }
}

