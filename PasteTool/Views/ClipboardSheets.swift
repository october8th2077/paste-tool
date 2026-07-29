import SwiftUI
import AppKit

struct QuickShortcutBadge: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.68), in: Capsule())
            .allowsHitTesting(false)
    }
}

struct TagStripView: View {
    let tags: [String]
    let compactStyle: Bool

    var body: some View {
        let limit = compactStyle ? 2 : 4
        let visibleTags = Array(tags.prefix(limit))
        HStack(spacing: 5) {
            ForEach(visibleTags, id: \.self) { tag in
                Text("#\(tag)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.14), in: Capsule())
            }
            if tags.count > limit {
                Text("+\(tags.count - limit)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct TagEditorSheet: View {
    let initialTags: [String]
    let onSave: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var tagsInput: String

    init(initialTags: [String], onSave: @escaping ([String]) -> Void) {
        self.initialTags = initialTags
        self.onSave = onSave
        _tagsInput = State(initialValue: TagParser.format(initialTags))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("编辑标签")
                .font(.system(size: 15, weight: .semibold, design: .rounded))

            TextField("多个标签可用逗号分隔", text: $tagsInput)
                .textFieldStyle(.roundedBorder)

            Text("示例：账号, 公司, 常用")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存") {
                    onSave(TagParser.parse(tagsInput))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}

struct SnippetEditorSheet: View {
    let title: String
    let initialTitle: String
    let initialContent: String
    let initialTags: [String]
    let onSave: (String, String, [String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var titleInput: String
    @State private var contentInput: String
    @State private var tagsInput: String

    init(
        title: String,
        initialTitle: String,
        initialContent: String,
        initialTags: [String],
        onSave: @escaping (String, String, [String]) -> Void
    ) {
        self.title = title
        self.initialTitle = initialTitle
        self.initialContent = initialContent
        self.initialTags = initialTags
        self.onSave = onSave
        _titleInput = State(initialValue: initialTitle)
        _contentInput = State(initialValue: initialContent)
        _tagsInput = State(initialValue: TagParser.format(initialTags))
    }

    private var canSave: Bool {
        !contentInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))

            TextField("标题（可选）", text: $titleInput)
                .textFieldStyle(.roundedBorder)

            TextEditor(text: $contentInput)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .frame(height: 180)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.secondary.opacity(0.16), lineWidth: 1)
                )

            TextField("标签（可选，逗号分隔）", text: $tagsInput)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存") {
                    onSave(titleInput, contentInput, TagParser.parse(tagsInput))
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
            }
        }
        .padding(16)
        .frame(width: 420)
    }
}

struct TokenSelectionSheet: View {
    let onSubmit: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    private let characters: [Character]
    private let tokenCellSize: CGFloat = 28
    private let tokenCellSpacing: CGFloat = 6
    @State private var selectedIndices: Set<Int> = []
    @State private var rangeAnchorIndex: Int?

    init(sourceText: String, onSubmit: @escaping (String) -> Void) {
        self.onSubmit = onSubmit
        self.characters = Array(sourceText)
    }

    private var selectedText: String {
        selectedIndices
            .sorted()
            .map { String(characters[$0]) }
            .joined()
    }

    private var canSubmit: Bool {
        !selectedIndices.isEmpty
    }

    private var allIndices: Set<Int> {
        Set(characters.indices)
    }

    private var selectionAreaHeight: CGFloat {
        tokenCellSize * 5 + tokenCellSpacing * 4 + 8
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("分词选择")
                .font(.system(size: 15, weight: .semibold, design: .rounded))

            Text("点选方块选择字符，按原顺序拼接后完成键入")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Text("支持 Shift + 点击做连续选择；快捷按钮会直接替换当前选择")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button("全选") {
                        selectedIndices = allIndices
                    }
                    Button("反选") {
                        selectedIndices = allIndices.subtracting(selectedIndices)
                    }
                    Button("仅数字") {
                        selectOnly(where: isDigit)
                    }
                    Button("手机号段") {
                        selectPhoneNumberLikeDigits()
                    }
                    Button("仅字母") {
                        selectOnly(where: isASCIIAlpha)
                    }
                    Button("仅空白") {
                        selectOnly(where: isWhitespace)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if characters.isEmpty {
                Text("当前文本为空")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: selectionAreaHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
                    )
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: tokenCellSize, maximum: tokenCellSize), spacing: tokenCellSpacing)],
                        spacing: tokenCellSpacing
                    ) {
                        ForEach(characters.indices, id: \.self) { index in
                            let isSelected = selectedIndices.contains(index)
                            Button {
                                handleCellTap(at: index)
                            } label: {
                                Text(displayText(for: characters[index]))
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .frame(width: tokenCellSize, height: tokenCellSize)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isSelected ? Color.accentColor : Color.secondary.opacity(0.14))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(height: selectionAreaHeight)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("已选择 \(selectedIndices.count) 个字符")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text(selectedText.isEmpty ? "（尚未选择）" : selectedText)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
                    )
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("清空选择") { selectedIndices.removeAll() }
                    .disabled(selectedIndices.isEmpty)
                Button("完成键入") {
                    guard canSubmit else { return }
                    onSubmit(selectedText)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit)
            }
        }
        .padding(16)
        .frame(width: 520)
    }

    private func displayText(for character: Character) -> String {
        switch character {
        case " ":
            return "SP"
        case "\n":
            return "\\n"
        case "\t":
            return "\\t"
        default:
            return String(character)
        }
    }

    private func handleCellTap(at index: Int) {
        let isRangeSelection = NSEvent.modifierFlags.contains(.shift)
        if isRangeSelection, let anchor = rangeAnchorIndex {
            let lower = min(anchor, index)
            let upper = max(anchor, index)
            selectedIndices.formUnion(lower...upper)
        } else {
            selectedIndices.formSymmetricDifference([index])
        }
        rangeAnchorIndex = index
    }

    private func selectOnly(where predicate: (Character) -> Bool) {
        selectedIndices = Set(characters.indices.filter { predicate(characters[$0]) })
    }

    private func selectPhoneNumberLikeDigits() {
        var result = Set<Int>()
        var runStart: Int?

        for index in characters.indices {
            if isDigit(characters[index]) {
                if runStart == nil {
                    runStart = index
                }
            } else if let start = runStart {
                if index - start >= 11 {
                    result.formUnion(start..<index)
                }
                runStart = nil
            }
        }

        if let start = runStart, characters.count - start >= 11 {
            result.formUnion(start..<characters.count)
        }

        selectedIndices = result.isEmpty
            ? Set(characters.indices.filter { isDigit(characters[$0]) })
            : result
    }

    private func isDigit(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains)
    }

    private func isWhitespace(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy(CharacterSet.whitespacesAndNewlines.contains)
    }

    private func isASCIIAlpha(_ character: Character) -> Bool {
        guard character.unicodeScalars.count == 1,
              let scalar = character.unicodeScalars.first else {
            return false
        }
        return (scalar.value >= 65 && scalar.value <= 90)
            || (scalar.value >= 97 && scalar.value <= 122)
    }
}

enum TagParser {
    static func parse(_ raw: String) -> [String] {
        var set = Set<String>()
        var result: [String] = []
        let parts = raw.components(separatedBy: CharacterSet(charactersIn: ",，\n"))
        for part in parts {
            let value = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            if !set.contains(value) {
                set.insert(value)
                result.append(value)
            }
        }
        return result
    }

    static func format(_ tags: [String]) -> String {
        tags.joined(separator: ", ")
    }
}

struct CardIconButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(tint.opacity(configuration.isPressed ? 0.95 : 0.78), in: Circle())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

enum ClipboardImagePreviewLoader {
    private static let cardThumbnailMaxPixelSize = 560
    private static let iconThumbnailMaxPixelSize = 72

    static func cachedCardPreviewImage(for url: URL) -> NSImage? {
        cachedImage(for: url, cache: ImagePreviewCache.shared)
    }

    static func cachedIconPreviewImage(for url: URL) -> NSImage? {
        cachedImage(for: url, cache: ImageIconPreviewCache.shared)
    }

    static func loadCardPreviewImage(for url: URL) async -> NSImage? {
        await loadPreviewImage(
            for: url,
            maxPixelSize: cardThumbnailMaxPixelSize,
            cache: ImagePreviewCache.shared
        )
    }

    static func loadIconPreviewImage(for url: URL) async -> NSImage? {
        await loadPreviewImage(
            for: url,
            maxPixelSize: iconThumbnailMaxPixelSize,
            cache: ImageIconPreviewCache.shared
        )
    }

    private static func cachedImage(
        for url: URL,
        cache: NSCache<NSURL, NSImage>
    ) -> NSImage? {
        let normalizedURL = url.standardizedFileURL
        let key = normalizedURL as NSURL
        return cache.object(forKey: key)
    }

    private static func loadPreviewImage(
        for url: URL,
        maxPixelSize: Int,
        cache: NSCache<NSURL, NSImage>
    ) async -> NSImage? {
        let normalizedURL = url.standardizedFileURL
        let key = normalizedURL as NSURL
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let image = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let image = makeThumbnailImage(from: normalizedURL, maxPixelSize: maxPixelSize)
                    ?? NSImage(contentsOf: normalizedURL)
                continuation.resume(returning: image)
            }
        }

        if let image {
            cache.setObject(image, forKey: key, cost: memoryCost(of: image))
        }
        return image
    }

    private static func makeThumbnailImage(from url: URL, maxPixelSize: Int) -> NSImage? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
    }

    private static func memoryCost(of image: NSImage) -> Int {
        if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return max(cgImage.bytesPerRow * cgImage.height, 1)
        }

        if let bitmap = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first {
            return max(bitmap.bytesPerRow * bitmap.pixelsHigh, 1)
        }

        return 1
    }
}

enum ImagePreviewCache {
    static let shared: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 64
        cache.totalCostLimit = 72 * 1024 * 1024
        return cache
    }()
}

enum ImageIconPreviewCache {
    static let shared: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 160
        cache.totalCostLimit = 12 * 1024 * 1024
        return cache
    }()
}

enum AppIconCache {
    static let shared: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 80
        return cache
    }()
}

enum ClipboardTimeFormatter {
    static let shared: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}
