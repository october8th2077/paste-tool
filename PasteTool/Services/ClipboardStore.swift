import Foundation
import AppKit

@MainActor
final class ClipboardStore: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    @Published private(set) var snippets: [SnippetItem] = []
    @Published private(set) var totalHistoryCount: Int = 0
    @Published private(set) var hasMoreHistory: Bool = false
    @Published private(set) var availableHistoryTags: [String] = []
    @Published private(set) var availableSnippetTags: [String] = []

    let pageSize = 50
    let db: ClipboardDatabase
    var imagesDirectory: URL { db.imagesDirectory }
    var onClipboardWrite: (() -> Void)?

    var maxItems: Int {
        let v = UserDefaults.standard.integer(forKey: "maxHistoryCount")
        return v > 0 ? v : 1000
    }

    private let maxTextLength = 20_000

    private var currentFilterType: String?
    private var currentTag: String?
    private var currentQueryText: String?

    init() {
        self.db = ClipboardDatabase()
        reloadHistory()
        reloadSnippets()
    }

    // MARK: - History Methods

    func reloadHistory(filterType: String? = nil, tag: String? = nil, queryText: String? = nil) {
        self.currentFilterType = filterType
        self.currentTag = tag
        self.currentQueryText = queryText

        let loaded = db.fetchItems(
            filterType: filterType,
            tag: tag,
            queryText: queryText,
            limit: pageSize,
            offset: 0
        )
        self.items = loaded
        self.totalHistoryCount = db.countItems(filterType: filterType, tag: tag, queryText: queryText)
        self.hasMoreHistory = items.count < totalHistoryCount
        self.availableHistoryTags = db.fetchAllHistoryTags()
    }

    func loadNextHistoryPage() {
        guard hasMoreHistory else { return }
        let nextBatch = db.fetchItems(
            filterType: currentFilterType,
            tag: currentTag,
            queryText: currentQueryText,
            limit: pageSize,
            offset: items.count
        )
        guard !nextBatch.isEmpty else {
            hasMoreHistory = false
            return
        }
        items.append(contentsOf: nextBatch)
        hasMoreHistory = items.count < totalHistoryCount
    }

    func add(_ item: ClipboardItem) {
        let normalized = normalizedItem(item)
        db.insertOrUpdateItem(normalized)
        db.pruneExcessItems(maxCount: maxItems)

        reloadHistory(filterType: currentFilterType, tag: currentTag, queryText: currentQueryText)
    }

    func remove(_ item: ClipboardItem) {
        db.deleteItem(id: item.id)
        items.removeAll { $0.id == item.id }
        totalHistoryCount = max(0, totalHistoryCount - 1)
        hasMoreHistory = items.count < totalHistoryCount
        availableHistoryTags = db.fetchAllHistoryTags()
    }

    func clearAll() {
        db.clearAllItems()
        items.removeAll()
        totalHistoryCount = 0
        hasMoreHistory = false
        availableHistoryTags = []
    }

    func setTags(for itemID: UUID, tags: [String]) {
        let sanitized = Self.sanitizedTags(tags)
        db.updateItemTags(id: itemID, tags: sanitized)

        if let index = items.firstIndex(where: { $0.id == itemID }) {
            let item = items[index]
            items[index] = ClipboardItem(
                id: item.id,
                type: item.type,
                content: item.content,
                timestamp: item.timestamp,
                sourceApp: item.sourceApp,
                sourceBundleIdentifier: item.sourceBundleIdentifier,
                tags: sanitized
            )
        }
        availableHistoryTags = db.fetchAllHistoryTags()
    }

    // MARK: - Snippets Methods

    func reloadSnippets(tag: String? = nil, queryText: String? = nil) {
        self.snippets = db.fetchSnippets(tag: tag, queryText: queryText)
        self.availableSnippetTags = db.fetchAllSnippetTags()
    }

    func addSnippet(title: String, content: String, tags: [String]) {
        let normalizedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedContent.isEmpty else { return }

        let sanitizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitizedTags = Self.sanitizedTags(tags)

        let snippet = SnippetItem(
            title: sanitizedTitle,
            content: String(normalizedContent.prefix(maxTextLength)),
            tags: sanitizedTags
        )
        db.insertOrUpdateSnippet(snippet)
        reloadSnippets()
    }

    func updateSnippet(_ snippet: SnippetItem) {
        let normalizedContent = snippet.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedContent.isEmpty else { return }
        let updated = SnippetItem(
            id: snippet.id,
            title: snippet.title.trimmingCharacters(in: .whitespacesAndNewlines),
            content: String(normalizedContent.prefix(maxTextLength)),
            tags: Self.sanitizedTags(snippet.tags),
            timestamp: snippet.timestamp
        )
        db.insertOrUpdateSnippet(updated)
        reloadSnippets()
    }

    func removeSnippet(_ snippet: SnippetItem) {
        db.deleteSnippet(id: snippet.id)
        snippets.removeAll { $0.id == snippet.id }
        availableSnippetTags = db.fetchAllSnippetTags()
    }

    // MARK: - Clipboard Operations

    func copyToClipboard(_ item: ClipboardItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.type {
        case .text:
            pasteboard.setString(item.content, forType: .string)
        case .image:
            if let url = item.contentURL,
               let image = NSImage(contentsOf: url) {
                pasteboard.writeObjects([image])
            }
        case .file:
            if let url = item.contentURL {
                pasteboard.writeObjects([url as NSURL])
            }
        }

        onClipboardWrite?()
    }

    func copySnippetToClipboard(_ snippet: SnippetItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(snippet.content, forType: .string)
        onClipboardWrite?()
    }

    private func normalizedItem(_ item: ClipboardItem) -> ClipboardItem {
        guard item.type == .text, item.content.count > maxTextLength else { return item }
        let shortened = String(item.content.prefix(maxTextLength))
        return ClipboardItem(
            id: item.id,
            type: item.type,
            content: shortened,
            timestamp: item.timestamp,
            sourceApp: item.sourceApp,
            sourceBundleIdentifier: item.sourceBundleIdentifier,
            tags: item.tags
        )
    }

    private static func sanitizedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var normalized: [String] = []
        for tag in tags {
            let value = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            if !seen.contains(value) {
                seen.insert(value)
                normalized.append(value)
            }
        }
        return normalized
    }
}
