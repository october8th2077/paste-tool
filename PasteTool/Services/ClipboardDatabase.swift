import Foundation
import AppKit
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class ClipboardDatabase {
    private var db: OpaquePointer?
    private let dbQueue = DispatchQueue(label: "com.pastetool.database", qos: .userInitiated)
    let imagesDirectory: URL

    static let sharedDir: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".pastetool", isDirectory: true)
    }()

    init() {
        let baseDir = Self.sharedDir
        imagesDirectory = baseDir.appendingPathComponent("Images", isDirectory: true)

        try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)

        let dbURL = baseDir.appendingPathComponent("history.db")
        let opened = sqlite3_open(dbURL.path, &db)
        if opened != SQLITE_OK {
            print("Failed to open database at \(dbURL.path)")
        }

        setupTables()
        performLegacyMigrationIfNeeded()
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    // MARK: - Schema Setup

    private func setupTables() {
        dbQueue.sync {
            guard let db = db else { return }

            // Enable WAL mode for high concurrency & performance
            sqlite3_exec(db, "PRAGMA journal_mode=WAL;", nil, nil, nil)

            let createHistoryTable = """
            CREATE TABLE IF NOT EXISTS clipboard_history (
                id TEXT PRIMARY KEY,
                type TEXT NOT NULL,
                content TEXT NOT NULL,
                timestamp REAL NOT NULL,
                source_app TEXT,
                source_bundle_id TEXT,
                tags TEXT
            );
            CREATE INDEX IF NOT EXISTS idx_history_timestamp ON clipboard_history(timestamp DESC);
            CREATE INDEX IF NOT EXISTS idx_history_type ON clipboard_history(type);
            """

            let createSnippetsTable = """
            CREATE TABLE IF NOT EXISTS snippets (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                content TEXT NOT NULL,
                tags TEXT,
                timestamp REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_snippets_timestamp ON snippets(timestamp DESC);
            """

            sqlite3_exec(db, createHistoryTable, nil, nil, nil)
            sqlite3_exec(db, createSnippetsTable, nil, nil, nil)
        }
    }

    // MARK: - Legacy Migration

    private func performLegacyMigrationIfNeeded() {
        dbQueue.sync {
            guard let db = db else { return }

            // Check if database is empty
            var count = 0
            let checkSql = "SELECT COUNT(*) FROM clipboard_history;"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, checkSql, -1, &stmt, nil) == SQLITE_OK {
                if sqlite3_step(stmt) == SQLITE_ROW {
                    count = Int(sqlite3_column_int(stmt, 0))
                }
            }
            sqlite3_finalize(stmt)

            guard count == 0 else { return }

            // Look for legacy Application Support files
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let legacyAppDir = appSupport.appendingPathComponent("PasteTool")
            let legacyHistoryURL = legacyAppDir.appendingPathComponent("history.json")
            let legacySnippetURL = legacyAppDir.appendingPathComponent("snippets.json")
            let legacyImagesDir = legacyAppDir.appendingPathComponent("Images")

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601

            // Migrate History
            if FileManager.default.fileExists(atPath: legacyHistoryURL.path),
               let data = try? Data(contentsOf: legacyHistoryURL),
               let items = try? decoder.decode([ClipboardItem].self, from: data) {
                sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
                for item in items {
                    self.insertItemUnsafe(item)
                }
                sqlite3_exec(db, "COMMIT;", nil, nil, nil)
            }

            // Migrate Snippets
            if FileManager.default.fileExists(atPath: legacySnippetURL.path),
               let data = try? Data(contentsOf: legacySnippetURL),
               let snippets = try? decoder.decode([SnippetItem].self, from: data) {
                sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
                for snippet in snippets {
                    self.insertSnippetUnsafe(snippet)
                }
                sqlite3_exec(db, "COMMIT;", nil, nil, nil)
            }

            // Migrate Images
            if FileManager.default.fileExists(atPath: legacyImagesDir.path),
               let files = try? FileManager.default.contentsOfDirectory(at: legacyImagesDir, includingPropertiesForKeys: nil) {
                for file in files {
                    let dest = imagesDirectory.appendingPathComponent(file.lastPathComponent)
                    if !FileManager.default.fileExists(atPath: dest.path) {
                        try? FileManager.default.copyItem(at: file, to: dest)
                    }
                }
            }
        }
    }

    // MARK: - Clipboard History Methods

    func insertOrUpdateItem(_ item: ClipboardItem) {
        dbQueue.sync {
            insertItemUnsafe(item)
        }
    }

    private func insertItemUnsafe(_ item: ClipboardItem) {
        guard let db = db else { return }

        let now = Date().timeIntervalSince1970

        // Check if duplicate content exists
        let findSql = "SELECT id, tags FROM clipboard_history WHERE type = ? AND content = ? LIMIT 1;"
        var findStmt: OpaquePointer?
        var existingID: String?
        var existingTags: [String] = []

        if sqlite3_prepare_v2(db, findSql, -1, &findStmt, nil) == SQLITE_OK {
            sqlite3_bind_text(findStmt, 1, item.type.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(findStmt, 2, item.content, -1, SQLITE_TRANSIENT)
            if sqlite3_step(findStmt) == SQLITE_ROW {
                if let idStr = sqlite3_column_text(findStmt, 0) {
                    existingID = String(cString: idStr)
                }
                if let tagsStr = sqlite3_column_text(findStmt, 1) {
                    let jsonStr = String(cString: tagsStr)
                    if let tagData = jsonStr.data(using: .utf8),
                       let decoded = try? JSONDecoder().decode([String].self, from: tagData) {
                        existingTags = decoded
                    }
                }
            }
        }
        sqlite3_finalize(findStmt)

        var finalTags = item.tags
        if finalTags.isEmpty && !existingTags.isEmpty {
            finalTags = existingTags
        }

        let tagsJson = (try? String(data: JSONEncoder().encode(finalTags), encoding: .utf8)) ?? "[]"

        // Use existing ID if found to preserve UUID and UI selection
        let targetID = existingID ?? item.id.uuidString

        let sql = """
        INSERT OR REPLACE INTO clipboard_history (id, type, content, timestamp, source_app, source_bundle_id, tags)
        VALUES (?, ?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, targetID, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, item.type.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 3, item.content, -1, SQLITE_TRANSIENT)
            // Always set updated timestamp to current time (now) so item moves to top of history
            sqlite3_bind_double(stmt, 4, now)

            if let app = item.sourceApp {
                sqlite3_bind_text(stmt, 5, app, -1, SQLITE_TRANSIENT)
            } else {
                sqlite3_bind_null(stmt, 5)
            }

            if let bundleID = item.sourceBundleIdentifier {
                sqlite3_bind_text(stmt, 6, bundleID, -1, SQLITE_TRANSIENT)
            } else {
                sqlite3_bind_null(stmt, 6)
            }

            sqlite3_bind_text(stmt, 7, tagsJson, -1, SQLITE_TRANSIENT)

            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)
    }

    func updateItemTags(id: UUID, tags: [String]) {
        dbQueue.sync {
            guard let db = db else { return }
            let tagsJson = (try? String(data: JSONEncoder().encode(tags), encoding: .utf8)) ?? "[]"
            let sql = "UPDATE clipboard_history SET tags = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, tagsJson, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, id.uuidString, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func deleteItem(id: UUID) {
        dbQueue.sync {
            guard let db = db else { return }

            // Get content to check image cleanup
            let selectSql = "SELECT type, content FROM clipboard_history WHERE id = ?;"
            var selectStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, selectSql, -1, &selectStmt, nil) == SQLITE_OK {
                sqlite3_bind_text(selectStmt, 1, id.uuidString, -1, SQLITE_TRANSIENT)
                if sqlite3_step(selectStmt) == SQLITE_ROW {
                    if let typeStr = sqlite3_column_text(selectStmt, 0),
                       String(cString: typeStr) == ClipboardContentType.image.rawValue,
                       let contentStr = sqlite3_column_text(selectStmt, 1) {
                        let path = String(cString: contentStr)
                        if path.hasPrefix(imagesDirectory.path) {
                            try? FileManager.default.removeItem(atPath: path)
                        }
                    }
                }
            }
            sqlite3_finalize(selectStmt)

            let sql = "DELETE FROM clipboard_history WHERE id = ?;"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, id.uuidString, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func clearAllItems() {
        dbQueue.sync {
            guard let db = db else { return }

            // Delete all image files inside imagesDirectory
            if let files = try? FileManager.default.contentsOfDirectory(at: imagesDirectory, includingPropertiesForKeys: nil) {
                for file in files {
                    try? FileManager.default.removeItem(at: file)
                }
            }

            sqlite3_exec(db, "DELETE FROM clipboard_history;", nil, nil, nil)
        }
    }

    func fetchItems(
        filterType: String? = nil,
        tag: String? = nil,
        queryText: String? = nil,
        limit: Int,
        offset: Int
    ) -> [ClipboardItem] {
        return dbQueue.sync {
            guard let db = db else { return [] }

            var conditions: [String] = []
            var params: [Any] = []

            let imageExtCondition = """
            (type = 'image' OR (type = 'file' AND (
                LOWER(content) LIKE '%.png' OR LOWER(content) LIKE '%.jpg' OR LOWER(content) LIKE '%.jpeg' OR
                LOWER(content) LIKE '%.gif' OR LOWER(content) LIKE '%.heic' OR LOWER(content) LIKE '%.heif' OR
                LOWER(content) LIKE '%.webp' OR LOWER(content) LIKE '%.bmp' OR LOWER(content) LIKE '%.tif' OR
                LOWER(content) LIKE '%.tiff' OR LOWER(content) LIKE '%.ico' OR LOWER(content) LIKE '%.avif' OR
                LOWER(content) LIKE '%.jfif'
            )))
            """

            let nonImageFileCondition = """
            (type = 'file' AND NOT (
                LOWER(content) LIKE '%.png' OR LOWER(content) LIKE '%.jpg' OR LOWER(content) LIKE '%.jpeg' OR
                LOWER(content) LIKE '%.gif' OR LOWER(content) LIKE '%.heic' OR LOWER(content) LIKE '%.heif' OR
                LOWER(content) LIKE '%.webp' OR LOWER(content) LIKE '%.bmp' OR LOWER(content) LIKE '%.tif' OR
                LOWER(content) LIKE '%.tiff' OR LOWER(content) LIKE '%.ico' OR LOWER(content) LIKE '%.avif' OR
                LOWER(content) LIKE '%.jfif'
            ))
            """

            if let filterType = filterType, !filterType.isEmpty {
                if filterType == "image" {
                    conditions.append(imageExtCondition)
                } else if filterType == "file" {
                    conditions.append(nonImageFileCondition)
                } else {
                    conditions.append("type = ?")
                    params.append(filterType)
                }
            }

            if let tag = tag, !tag.isEmpty {
                conditions.append("tags LIKE ?")
                params.append("%\"\(tag)\"%")
            }

            if let query = queryText?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
                conditions.append("(content LIKE ? OR source_app LIKE ? OR tags LIKE ?)")
                let pattern = "%\(query)%"
                params.append(pattern)
                params.append(pattern)
                params.append(pattern)
            }

            var sql = "SELECT id, type, content, timestamp, source_app, source_bundle_id, tags FROM clipboard_history"
            if !conditions.isEmpty {
                sql += " WHERE " + conditions.joined(separator: " AND ")
            }
            sql += " ORDER BY timestamp DESC LIMIT ? OFFSET ?;"

            params.append(limit)
            params.append(offset)

            var stmt: OpaquePointer?
            var results: [ClipboardItem] = []

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                var bindIndex = 1
                for param in params {
                    if let str = param as? String {
                        sqlite3_bind_text(stmt, Int32(bindIndex), str, -1, SQLITE_TRANSIENT)
                    } else if let intVal = param as? Int {
                        sqlite3_bind_int(stmt, Int32(bindIndex), Int32(intVal))
                    }
                    bindIndex += 1
                }

                let decoder = JSONDecoder()
                while sqlite3_step(stmt) == SQLITE_ROW {
                    guard let idStr = sqlite3_column_text(stmt, 0),
                          let uuid = UUID(uuidString: String(cString: idStr)),
                          let typeStr = sqlite3_column_text(stmt, 1),
                          let type = ClipboardContentType(rawValue: String(cString: typeStr)),
                          let contentStr = sqlite3_column_text(stmt, 2) else {
                        continue
                    }

                    let content = String(cString: contentStr)
                    let timestampVal = sqlite3_column_double(stmt, 3)
                    let timestamp = Date(timeIntervalSince1970: timestampVal)

                    var sourceApp: String?
                    if let appStr = sqlite3_column_text(stmt, 4) {
                        sourceApp = String(cString: appStr)
                    }

                    var sourceBundleID: String?
                    if let bundleStr = sqlite3_column_text(stmt, 5) {
                        sourceBundleID = String(cString: bundleStr)
                    }

                    var tags: [String] = []
                    if let tagsStr = sqlite3_column_text(stmt, 6) {
                        let jsonStr = String(cString: tagsStr)
                        if let tagData = jsonStr.data(using: .utf8),
                           let decoded = try? decoder.decode([String].self, from: tagData) {
                            tags = decoded
                        }
                    }

                    results.append(ClipboardItem(
                        id: uuid,
                        type: type,
                        content: content,
                        timestamp: timestamp,
                        sourceApp: sourceApp,
                        sourceBundleIdentifier: sourceBundleID,
                        tags: tags
                    ))
                }
            }
            sqlite3_finalize(stmt)
            return results
        }
    }

    func countItems(filterType: String? = nil, tag: String? = nil, queryText: String? = nil) -> Int {
        return dbQueue.sync {
            guard let db = db else { return 0 }

            var conditions: [String] = []
            var params: [String] = []

            let imageExtCondition = """
            (type = 'image' OR (type = 'file' AND (
                LOWER(content) LIKE '%.png' OR LOWER(content) LIKE '%.jpg' OR LOWER(content) LIKE '%.jpeg' OR
                LOWER(content) LIKE '%.gif' OR LOWER(content) LIKE '%.heic' OR LOWER(content) LIKE '%.heif' OR
                LOWER(content) LIKE '%.webp' OR LOWER(content) LIKE '%.bmp' OR LOWER(content) LIKE '%.tif' OR
                LOWER(content) LIKE '%.tiff' OR LOWER(content) LIKE '%.ico' OR LOWER(content) LIKE '%.avif' OR
                LOWER(content) LIKE '%.jfif'
            )))
            """

            let nonImageFileCondition = """
            (type = 'file' AND NOT (
                LOWER(content) LIKE '%.png' OR LOWER(content) LIKE '%.jpg' OR LOWER(content) LIKE '%.jpeg' OR
                LOWER(content) LIKE '%.gif' OR LOWER(content) LIKE '%.heic' OR LOWER(content) LIKE '%.heif' OR
                LOWER(content) LIKE '%.webp' OR LOWER(content) LIKE '%.bmp' OR LOWER(content) LIKE '%.tif' OR
                LOWER(content) LIKE '%.tiff' OR LOWER(content) LIKE '%.ico' OR LOWER(content) LIKE '%.avif' OR
                LOWER(content) LIKE '%.jfif'
            ))
            """

            if let filterType = filterType, !filterType.isEmpty {
                if filterType == "image" {
                    conditions.append(imageExtCondition)
                } else if filterType == "file" {
                    conditions.append(nonImageFileCondition)
                } else {
                    conditions.append("type = ?")
                    params.append(filterType)
                }
            }

            if let tag = tag, !tag.isEmpty {
                conditions.append("tags LIKE ?")
                params.append("%\"\(tag)\"%")
            }

            if let query = queryText?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
                conditions.append("(content LIKE ? OR source_app LIKE ? OR tags LIKE ?)")
                let pattern = "%\(query)%"
                params.append(pattern)
                params.append(pattern)
                params.append(pattern)
            }

            var sql = "SELECT COUNT(*) FROM clipboard_history"
            if !conditions.isEmpty {
                sql += " WHERE " + conditions.joined(separator: " AND ")
            }
            sql += ";"

            var stmt: OpaquePointer?
            var count = 0
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                var bindIndex = 1
                for param in params {
                    sqlite3_bind_text(stmt, Int32(bindIndex), param, -1, SQLITE_TRANSIENT)
                    bindIndex += 1
                }
                if sqlite3_step(stmt) == SQLITE_ROW {
                    count = Int(sqlite3_column_int(stmt, 0))
                }
            }
            sqlite3_finalize(stmt)
            return count
        }
    }

    func fetchAllHistoryTags() -> [String] {
        return dbQueue.sync {
            guard let db = db else { return [] }
            let sql = "SELECT tags FROM clipboard_history WHERE tags IS NOT NULL AND tags != '[]';"
            var stmt: OpaquePointer?
            var tagSet = Set<String>()
            let decoder = JSONDecoder()

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let tagsStr = sqlite3_column_text(stmt, 0) {
                        let jsonStr = String(cString: tagsStr)
                        if let tagData = jsonStr.data(using: .utf8),
                           let decoded = try? decoder.decode([String].self, from: tagData) {
                            for tag in decoded {
                                tagSet.insert(tag)
                            }
                        }
                    }
                }
            }
            sqlite3_finalize(stmt)
            return Array(tagSet).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    func pruneExcessItems(maxCount: Int) {
        dbQueue.sync {
            guard let db = db, maxCount > 0 else { return }

            // Find items beyond maxCount to clean images
            let findExcessSql = "SELECT type, content FROM clipboard_history ORDER BY timestamp DESC LIMIT -1 OFFSET ?;"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, findExcessSql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_int(stmt, 1, Int32(maxCount))
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let typeStr = sqlite3_column_text(stmt, 0),
                       String(cString: typeStr) == ClipboardContentType.image.rawValue,
                       let contentStr = sqlite3_column_text(stmt, 1) {
                        let path = String(cString: contentStr)
                        if path.hasPrefix(imagesDirectory.path) {
                            try? FileManager.default.removeItem(atPath: path)
                        }
                    }
                }
            }
            sqlite3_finalize(stmt)

            let pruneSql = """
            DELETE FROM clipboard_history WHERE id NOT IN (
                SELECT id FROM clipboard_history ORDER BY timestamp DESC LIMIT ?
            );
            """
            var pruneStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, pruneSql, -1, &pruneStmt, nil) == SQLITE_OK {
                sqlite3_bind_int(pruneStmt, 1, Int32(maxCount))
                sqlite3_step(pruneStmt)
            }
            sqlite3_finalize(pruneStmt)
        }
    }

    // MARK: - Snippets Methods

    func insertOrUpdateSnippet(_ snippet: SnippetItem) {
        dbQueue.sync {
            insertSnippetUnsafe(snippet)
        }
    }

    private func insertSnippetUnsafe(_ snippet: SnippetItem) {
        guard let db = db else { return }

        let tagsJson = (try? String(data: JSONEncoder().encode(snippet.tags), encoding: .utf8)) ?? "[]"

        let sql = """
        INSERT OR REPLACE INTO snippets (id, title, content, tags, timestamp)
        VALUES (?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, snippet.id.uuidString, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, snippet.title, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 3, snippet.content, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 4, tagsJson, -1, SQLITE_TRANSIENT)
            sqlite3_bind_double(stmt, 5, snippet.timestamp.timeIntervalSince1970)

            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)
    }

    func deleteSnippet(id: UUID) {
        dbQueue.sync {
            guard let db = db else { return }
            let sql = "DELETE FROM snippets WHERE id = ?;"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, id.uuidString, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func fetchSnippets(tag: String? = nil, queryText: String? = nil) -> [SnippetItem] {
        return dbQueue.sync {
            guard let db = db else { return [] }

            var conditions: [String] = []
            var params: [String] = []

            if let tag = tag, !tag.isEmpty {
                conditions.append("tags LIKE ?")
                params.append("%\"\(tag)\"%")
            }

            if let query = queryText?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
                conditions.append("(title LIKE ? OR content LIKE ? OR tags LIKE ?)")
                let pattern = "%\(query)%"
                params.append(pattern)
                params.append(pattern)
                params.append(pattern)
            }

            var sql = "SELECT id, title, content, tags, timestamp FROM snippets"
            if !conditions.isEmpty {
                sql += " WHERE " + conditions.joined(separator: " AND ")
            }
            sql += " ORDER BY timestamp DESC;"

            var stmt: OpaquePointer?
            var results: [SnippetItem] = []
            let decoder = JSONDecoder()

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                var bindIndex = 1
                for param in params {
                    sqlite3_bind_text(stmt, Int32(bindIndex), param, -1, SQLITE_TRANSIENT)
                    bindIndex += 1
                }

                while sqlite3_step(stmt) == SQLITE_ROW {
                    guard let idStr = sqlite3_column_text(stmt, 0),
                          let uuid = UUID(uuidString: String(cString: idStr)),
                          let titleStr = sqlite3_column_text(stmt, 1),
                          let contentStr = sqlite3_column_text(stmt, 2) else {
                        continue
                    }

                    let title = String(cString: titleStr)
                    let content = String(cString: contentStr)

                    var tags: [String] = []
                    if let tagsStr = sqlite3_column_text(stmt, 3) {
                        let jsonStr = String(cString: tagsStr)
                        if let tagData = jsonStr.data(using: .utf8),
                           let decoded = try? decoder.decode([String].self, from: tagData) {
                            tags = decoded
                        }
                    }

                    let timestampVal = sqlite3_column_double(stmt, 4)
                    let timestamp = Date(timeIntervalSince1970: timestampVal)

                    results.append(SnippetItem(
                        id: uuid,
                        title: title,
                        content: content,
                        tags: tags,
                        timestamp: timestamp
                    ))
                }
            }
            sqlite3_finalize(stmt)
            return results
        }
    }

    func fetchAllSnippetTags() -> [String] {
        return dbQueue.sync {
            guard let db = db else { return [] }
            let sql = "SELECT tags FROM snippets WHERE tags IS NOT NULL AND tags != '[]';"
            var stmt: OpaquePointer?
            var tagSet = Set<String>()
            let decoder = JSONDecoder()

            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let tagsStr = sqlite3_column_text(stmt, 0) {
                        let jsonStr = String(cString: tagsStr)
                        if let tagData = jsonStr.data(using: .utf8),
                           let decoded = try? decoder.decode([String].self, from: tagData) {
                            for tag in decoded {
                                tagSet.insert(tag)
                            }
                        }
                    }
                }
            }
            sqlite3_finalize(stmt)
            return Array(tagSet).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }
}
