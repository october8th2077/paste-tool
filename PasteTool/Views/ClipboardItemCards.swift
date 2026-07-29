import SwiftUI
import AppKit
import ImageIO

struct CompactLinearHistoryRow: View {
    let item: ClipboardItem
    let density: CompactDensity
    let isSelected: Bool
    let quickShortcutLabel: String?
    let onSelect: (() -> Void)?
    let onPrimaryAction: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onManageTags: () -> Void
    let onSaveAsSnippet: () -> Void
    let onTokenSelect: () -> Void
    @State private var loadedPreviewImage: NSImage?

    init(
        item: ClipboardItem,
        density: CompactDensity,
        isSelected: Bool = false,
        quickShortcutLabel: String? = nil,
        onSelect: (() -> Void)? = nil,
        onPrimaryAction: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onManageTags: @escaping () -> Void,
        onSaveAsSnippet: @escaping () -> Void,
        onTokenSelect: @escaping () -> Void
    ) {
        self.item = item
        self.density = density
        self.isSelected = isSelected
        self.quickShortcutLabel = quickShortcutLabel
        self.onSelect = onSelect
        self.onPrimaryAction = onPrimaryAction
        self.onCopy = onCopy
        self.onDelete = onDelete
        self.onManageTags = onManageTags
        self.onSaveAsSnippet = onSaveAsSnippet
        self.onTokenSelect = onTokenSelect
    }

    private var previewImageURL: URL? {
        guard item.isImageLikeItem, let url = item.contentURL else { return nil }
        return url.standardizedFileURL
    }

    private var rowHorizontalPadding: CGFloat {
        density == .high ? 4 : 6
    }

    private var rowVerticalPadding: CGFloat {
        density == .high ? 3 : 5
    }

    private var titleFontSize: CGFloat {
        density == .high ? 12 : 12.5
    }

    private var metaFontSize: CGFloat {
        density == .high ? 9 : 10
    }

    private var typeLabel: String {
        item.isImageLikeItem ? ClipboardContentType.image.label : item.type.label
    }

    private var titleText: String {
        item.displayText
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var metaText: String {
        var parts = [typeLabel]
        if let app = item.sourceApp?.trimmingCharacters(in: .whitespacesAndNewlines),
           !app.isEmpty {
            parts.append(app)
        }
        parts.append(ClipboardTimeFormatter.shared.string(from: item.timestamp))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var logo: some View {
        if item.isImageLikeItem, let loadedPreviewImage {
            Image(nsImage: loadedPreviewImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(width: 14, height: 14)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        } else if item.type == .file {
            Image(systemName: "doc.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(red: 0.96, green: 0.69, blue: 0.26))
                .frame(width: 14, height: 14)
        } else {
            Image(systemName: item.isImageLikeItem ? ClipboardContentType.image.icon : item.type.icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 14, height: 14)
        }
    }

    var body: some View {
        HStack(spacing: density == .high ? 6 : 8) {
            logo

            VStack(alignment: .leading, spacing: density == .high ? 0 : 2) {
                Text(titleText.isEmpty ? "空内容" : titleText)
                    .font(.system(size: titleFontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if density == .medium {
                    Text(metaText)
                        .font(.system(size: metaFontSize, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            if let quickShortcutLabel {
                Text(quickShortcutLabel)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }
        }
        .padding(.horizontal, rowHorizontalPadding)
        .padding(.vertical, rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: density == .high ? 24 : 34, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: density == .high ? 7 : 9, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: density == .high ? 7 : 9, style: .continuous)
                .stroke(isSelected ? Color.accentColor.opacity(0.9) : Color.clear, lineWidth: 1)
        )
        .onCardClick(onSelect: onSelect, onActivate: onPrimaryAction)
        .contextMenu {
            Button("完成键入", action: onPrimaryAction)
            Button("重新复制", action: onCopy)
            Button("编辑标签", action: onManageTags)
            if item.type == .text {
                Button("分词选择", action: onTokenSelect)
                Button("添加到常用片段", action: onSaveAsSnippet)
            }
            Divider()
            Button("删除", role: .destructive, action: onDelete)
        }
        .task(id: previewImageURL?.absoluteString) {
            guard let previewImageURL else {
                loadedPreviewImage = nil
                return
            }
            if let cached = ClipboardImagePreviewLoader.cachedIconPreviewImage(for: previewImageURL) {
                loadedPreviewImage = cached
                return
            }
            loadedPreviewImage = nil
            let image = await ClipboardImagePreviewLoader.loadIconPreviewImage(for: previewImageURL)
            guard !Task.isCancelled else { return }
            loadedPreviewImage = image
        }
        .onDisappear {
            loadedPreviewImage = nil
        }
    }
}

struct CompactLinearSnippetRow: View {
    let snippet: SnippetItem
    let density: CompactDensity
    let isSelected: Bool
    let quickShortcutLabel: String?
    let onSelect: (() -> Void)?
    let onPrimaryAction: () -> Void
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    init(
        snippet: SnippetItem,
        density: CompactDensity,
        isSelected: Bool = false,
        quickShortcutLabel: String? = nil,
        onSelect: (() -> Void)? = nil,
        onPrimaryAction: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onEdit: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.snippet = snippet
        self.density = density
        self.isSelected = isSelected
        self.quickShortcutLabel = quickShortcutLabel
        self.onSelect = onSelect
        self.onPrimaryAction = onPrimaryAction
        self.onCopy = onCopy
        self.onEdit = onEdit
        self.onDelete = onDelete
    }

    private var rowHorizontalPadding: CGFloat {
        density == .high ? 4 : 6
    }

    private var rowVerticalPadding: CGFloat {
        density == .high ? 3 : 5
    }

    private var titleFontSize: CGFloat {
        density == .high ? 12 : 12.5
    }

    private var metaFontSize: CGFloat {
        density == .high ? 9 : 10
    }

    private var contentText: String {
        let text = snippet.content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "空内容" : text
    }

    var body: some View {
        HStack(spacing: density == .high ? 6 : 8) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: density == .high ? 0 : 2) {
                Text(snippet.displayTitle)
                    .font(.system(size: titleFontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(contentText)
                    .font(.system(size: metaFontSize, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if let quickShortcutLabel {
                Text(quickShortcutLabel)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }
        }
        .padding(.horizontal, rowHorizontalPadding)
        .padding(.vertical, rowVerticalPadding)
        .frame(maxWidth: .infinity, minHeight: density == .high ? 24 : 34, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: density == .high ? 7 : 9, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: density == .high ? 7 : 9, style: .continuous)
                .stroke(isSelected ? Color.accentColor.opacity(0.9) : Color.clear, lineWidth: 1)
        )
        .onCardClick(onSelect: onSelect, onActivate: onPrimaryAction)
        .contextMenu {
            Button("完成键入", action: onPrimaryAction)
            Button("重新复制", action: onCopy)
            Button("编辑片段", action: onEdit)
            Divider()
            Button("删除", role: .destructive, action: onDelete)
        }
    }
}

struct CompactClipboardCard: View {
    let item: ClipboardItem
    let cardWidth: CGFloat
    let imageCardSize: CGFloat
    let density: CompactDensity
    let onSelect: (() -> Void)?
    let onPrimaryAction: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onManageTags: () -> Void
    let onSaveAsSnippet: () -> Void
    let onTokenSelect: () -> Void
    let isSelected: Bool
    let quickShortcutLabel: String?
    @State private var isHovering = false
    @State private var loadedPreviewImage: NSImage?

    init(
        item: ClipboardItem,
        cardWidth: CGFloat,
        imageCardSize: CGFloat,
        density: CompactDensity,
        onSelect: (() -> Void)? = nil,
        onPrimaryAction: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onManageTags: @escaping () -> Void,
        onSaveAsSnippet: @escaping () -> Void,
        onTokenSelect: @escaping () -> Void,
        isSelected: Bool = false,
        quickShortcutLabel: String? = nil
    ) {
        self.item = item
        self.cardWidth = cardWidth
        self.imageCardSize = imageCardSize
        self.density = density
        self.onSelect = onSelect
        self.onPrimaryAction = onPrimaryAction
        self.onCopy = onCopy
        self.onDelete = onDelete
        self.onManageTags = onManageTags
        self.onSaveAsSnippet = onSaveAsSnippet
        self.onTokenSelect = onTokenSelect
        self.isSelected = isSelected
        self.quickShortcutLabel = quickShortcutLabel
    }

    private var accent: Color {
        if item.isImageLikeItem {
            return Color(red: 0.34, green: 0.68, blue: 1.00)
        }
        switch item.type {
        case .text: return Color(red: 0.20, green: 0.78, blue: 0.76)
        case .image: return Color(red: 0.34, green: 0.68, blue: 1.00)
        case .file: return Color(red: 0.96, green: 0.69, blue: 0.26)
        }
    }

    private var previewImageURL: URL? {
        guard item.isImageLikeItem, let url = item.contentURL else { return nil }
        return url.standardizedFileURL
    }

    private var sourceAppIcon: NSImage? {
        guard let appName = item.sourceApp, !appName.isEmpty else { return nil }
        let key = appName as NSString
        if let cached = AppIconCache.shared.object(forKey: key) {
            return cached
        }

        if let bundleID = item.sourceBundleIdentifier,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let icon = NSWorkspace.shared.icon(forFile: appURL.path)
            icon.size = NSSize(width: 14, height: 14)
            AppIconCache.shared.setObject(icon, forKey: key)
            return icon
        }

        if let runningIcon = NSWorkspace.shared.runningApplications.first(where: { app in
            app.localizedName == appName
        })?.icon {
            runningIcon.size = NSSize(width: 14, height: 14)
            AppIconCache.shared.setObject(runningIcon, forKey: key)
            return runningIcon
        }

        return nil
    }

    private var isImageCard: Bool {
        item.isImageLikeItem
    }

    private var textLineLimit: Int {
        return item.type == .text ? 6 : 2
    }

    private var isSingleLineText: Bool {
        let trimmed = item.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("\n") || trimmed.contains("\r") {
            return false
        }
        return trimmed.count <= 20
    }

    private var cardHorizontalPadding: CGFloat {
        switch density {
        case .low: return 14
        case .medium: return 12
        case .high: return 10
        }
    }

    private var cardVerticalPadding: CGFloat {
        switch density {
        case .low: return 10
        case .medium: return 9
        case .high: return 8
        }
    }

    private var titleFontSize: CGFloat {
        switch density {
        case .low: return 13
        case .medium: return 12
        case .high: return 11
        }
    }

    private var helperFontSize: CGFloat {
        switch density {
        case .low, .medium: return 10
        case .high: return 9
        }
    }

    private var shouldShowHoverHint: Bool {
        density != .high
    }

    var body: some View {
        Group {
            if isImageCard {
                imageCardBody
            } else if item.type == .file {
                fileCardBody
            } else {
                regularCardBody
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .overlay(alignment: .topTrailing) {
            if let quickShortcutLabel {
                QuickShortcutBadge(label: quickShortcutLabel)
                    .padding(8)
            }
        }
        .onCardClick(onSelect: onSelect, onActivate: onPrimaryAction)
        .contextMenu {
            Button("完成键入", action: onPrimaryAction)
            Button("重新复制", action: onCopy)
            Button("编辑标签", action: onManageTags)
            if item.type == .text {
                Button("分词选择", action: onTokenSelect)
                Button("添加到常用片段", action: onSaveAsSnippet)
            }
            Divider()
            Button("删除", role: .destructive, action: onDelete)
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .task(id: previewImageURL?.absoluteString) {
            guard let previewImageURL else {
                loadedPreviewImage = nil
                return
            }
            if let cached = ClipboardImagePreviewLoader.cachedCardPreviewImage(for: previewImageURL) {
                loadedPreviewImage = cached
                return
            }
            loadedPreviewImage = nil
            let image = await ClipboardImagePreviewLoader.loadCardPreviewImage(for: previewImageURL)
            guard !Task.isCancelled else { return }
            loadedPreviewImage = image
        }
        .onDisappear {
            loadedPreviewImage = nil
        }
    }

    private var imageCardBody: some View {
        ZStack(alignment: .bottomLeading) {
            imageCardBackground

            compactFooterRow(foreground: .white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(6)
        }
        .frame(width: cardWidth, height: imageCardSize)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovering ? 0.86 : 0.72))
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var imageCardBackground: some View {
        if let loadedPreviewImage {
            Image(nsImage: loadedPreviewImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(width: cardWidth, height: imageCardSize)
                .clipped()
        } else {
            Rectangle()
                .fill(accent.opacity(0.18))
                .overlay {
                    Image(systemName: "photo")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(accent)
                }
        }
    }

    private var regularCardBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.displayText)
                .font(.system(size: titleFontSize, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
                .multilineTextAlignment(isSingleLineText ? .center : .leading)
                .lineLimit(textLineLimit)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isSingleLineText ? .center : .leading)

            Spacer(minLength: 0)

            compactFooterRow(foreground: .secondary)

            if isHovering && shouldShowHoverHint {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                    Text("单击选中，双击复制")
                        .lineLimit(1)
                }
                .font(.system(size: helperFontSize, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, cardHorizontalPadding)
        .padding(.vertical, cardVerticalPadding)
        .frame(width: cardWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovering ? 0.86 : 0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 5) {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(CardIconButtonStyle(tint: accent))

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(CardIconButtonStyle(tint: .pink))
            }
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .padding(6)
        }
    }

    private var fileCardBody: some View {
        VStack(alignment: .center, spacing: 6) {
            VStack(spacing: 6) {
                Image(systemName: "doc.fill")
                    .font(.system(size: density == .high ? 24 : 28, weight: .semibold))
                    .foregroundStyle(accent)

                Text(item.displayText)
                    .font(.system(size: titleFontSize, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            compactFooterRow(foreground: .secondary)

            if isHovering && shouldShowHoverHint {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                    Text("单击选中，双击复制")
                        .lineLimit(1)
                }
                .font(.system(size: helperFontSize, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, cardHorizontalPadding)
        .padding(.vertical, cardVerticalPadding)
        .frame(width: cardWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovering ? 0.86 : 0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 5) {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(CardIconButtonStyle(tint: accent))

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(CardIconButtonStyle(tint: .pink))
            }
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .padding(6)
        }
    }

    private func compactMetaRow(foreground: Color, secondary: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: item.isImageLikeItem ? ClipboardContentType.image.icon : item.type.icon)
                .font(.system(size: helperFontSize, weight: .bold))
                .foregroundStyle(foreground)
                .frame(width: 16, height: 16)
                .background(foreground.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text("·")
                .foregroundStyle(secondary)
            Text(ClipboardTimeFormatter.shared.string(from: item.timestamp))
                .foregroundStyle(secondary)
            Spacer(minLength: 0)
        }
        .font(.system(size: helperFontSize, weight: .semibold, design: .rounded))
        .lineLimit(1)
    }

    private func compactFooterRow(foreground: Color) -> some View {
        HStack(spacing: 6) {
            if let app = item.sourceApp, !app.isEmpty {
                HStack(spacing: 4) {
                    if let sourceAppIcon {
                        Image(nsImage: sourceAppIcon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 12, height: 12)
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }
                    Text(app)
                        .lineLimit(1)
                }
            }

            if !item.tags.isEmpty {
                Text(item.tags.prefix(1).map { "#\($0)" }.joined())
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .font(.system(size: helperFontSize, weight: .medium, design: .rounded))
        .foregroundStyle(foreground)
    }
}

struct ScrollWheelInterventionObserver: NSViewRepresentable {
    let onUserScrollIntervention: () -> Void

    func makeNSView(context: Context) -> ScrollWheelObservationView {
        let view = ScrollWheelObservationView()
        view.onUserScrollIntervention = onUserScrollIntervention
        return view
    }

    func updateNSView(_ nsView: ScrollWheelObservationView, context: Context) {
        nsView.onUserScrollIntervention = onUserScrollIntervention
        nsView.attachIfNeeded()
    }
}

final class ScrollWheelObservationView: NSView {
    var onUserScrollIntervention: (() -> Void)?
    private weak var observedClipView: NSClipView?
    private var boundsObserver: NSObjectProtocol?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        attachIfNeeded()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        attachIfNeeded()
    }

    deinit {
        detach()
    }

    func attachIfNeeded() {
        guard let clipView = enclosingScrollView?.contentView else { return }
        guard observedClipView !== clipView else { return }
        detach()
        observedClipView = clipView
        clipView.postsBoundsChangedNotifications = true
        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: clipView,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            guard NSApp.currentEvent?.type == .scrollWheel else { return }
            self.onUserScrollIntervention?()
        }
    }

    private func detach() {
        if let boundsObserver {
            NotificationCenter.default.removeObserver(boundsObserver)
            self.boundsObserver = nil
        }
        observedClipView = nil
    }
}

struct CardClickModifier: ViewModifier {
    let onSelect: (() -> Void)?
    let onActivate: () -> Void

    @State private var lastClickTime: Double = 0

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .simultaneousGesture(
                TapGesture().onEnded {
                    let now = ProcessInfo.processInfo.systemUptime
                    let interval = now - lastClickTime
                    lastClickTime = now

                    // Instant 0ms selection!
                    onSelect?()

                    if interval > 0.04 && interval < NSEvent.doubleClickInterval {
                        onActivate()
                    }
                }
            )
    }
}

extension View {
    func onCardClick(onSelect: (() -> Void)?, onActivate: @escaping () -> Void) -> some View {
        self.modifier(CardClickModifier(onSelect: onSelect, onActivate: onActivate))
    }
}

final class MinimalHorizontalScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {
        // Do not draw any track background rectangle (removes white box & sharp corners)
    }

    override func drawKnob() {
        let knobRect = rect(for: .knob).insetBy(dx: 2, dy: 3)
        guard knobRect.width > 0 && knobRect.height > 0 else { return }
        let path = NSBezierPath(roundedRect: knobRect, xRadius: knobRect.height / 2, yRadius: knobRect.height / 2)
        NSColor.labelColor.withAlphaComponent(0.25).setFill()
        path.fill()
    }
}

struct HorizontalWheelScrollView<Content: View>: NSViewRepresentable {
    let indicatorBottomInset: CGFloat
    let targetVisibleRangeX: ClosedRange<CGFloat>?
    let onVisibleRangeChange: ((ClosedRange<CGFloat>) -> Void)?
    let onUserScrollIntervention: (() -> Void)?
    let content: Content

    init(
        indicatorBottomInset: CGFloat = 0,
        targetVisibleRangeX: ClosedRange<CGFloat>? = nil,
        onVisibleRangeChange: ((ClosedRange<CGFloat>) -> Void)? = nil,
        onUserScrollIntervention: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.indicatorBottomInset = indicatorBottomInset
        self.targetVisibleRangeX = targetVisibleRangeX
        self.onVisibleRangeChange = onVisibleRangeChange
        self.onUserScrollIntervention = onUserScrollIntervention
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(rootView: content)
    }

    func makeNSView(context: Context) -> WheelEnabledHorizontalScrollView {
        let scrollView = WheelEnabledHorizontalScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.horizontalScroller = MinimalHorizontalScroller()
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(
            top: 0,
            left: 0,
            bottom: indicatorBottomInset,
            right: 0
        )

        let hostingView = context.coordinator.hostingView
        context.coordinator.targetVisibleRangeX = targetVisibleRangeX
        context.coordinator.onVisibleRangeChange = onVisibleRangeChange
        scrollView.documentView = hostingView
        scrollView.onVisibleRangeChange = { [weak coordinator = context.coordinator] range in
            coordinator?.onVisibleRangeChange?(range)
        }
        scrollView.onUserScrollIntervention = onUserScrollIntervention
        scrollView.onLayout = { [weak scrollView, weak hostingView, weak coordinator = context.coordinator] in
            guard let scrollView, let hostingView else { return }
            Self.syncDocumentFrame(scrollView: scrollView, hostingView: hostingView)
            Self.ensureVisibleRange(
                targetRangeX: coordinator?.targetVisibleRangeX,
                scrollView: scrollView,
                animated: false
            )
            scrollView.reportVisibleRange(force: true)
        }
        Self.syncDocumentFrame(scrollView: scrollView, hostingView: hostingView)
        Self.ensureVisibleRange(targetRangeX: targetVisibleRangeX, scrollView: scrollView, animated: false)
        return scrollView
    }

    func updateNSView(_ scrollView: WheelEnabledHorizontalScrollView, context: Context) {
        let hostingView = context.coordinator.hostingView
        context.coordinator.targetVisibleRangeX = targetVisibleRangeX
        context.coordinator.onVisibleRangeChange = onVisibleRangeChange
        hostingView.rootView = content
        scrollView.onVisibleRangeChange = { [weak coordinator = context.coordinator] range in
            coordinator?.onVisibleRangeChange?(range)
        }
        scrollView.onUserScrollIntervention = onUserScrollIntervention
        scrollView.contentInsets = NSEdgeInsets(
            top: 0,
            left: 0,
            bottom: indicatorBottomInset,
            right: 0
        )
        Self.syncDocumentFrame(scrollView: scrollView, hostingView: hostingView)
        Self.ensureVisibleRange(targetRangeX: targetVisibleRangeX, scrollView: scrollView, animated: false)
    }

    private static func syncDocumentFrame(
        scrollView: NSScrollView,
        hostingView: NSHostingView<Content>
    ) {
        let fit = hostingView.fittingSize
        let clipBounds = scrollView.contentView.bounds
        let targetSize = NSSize(
            width: max(fit.width, clipBounds.width),
            height: max(fit.height, clipBounds.height)
        )
        if hostingView.frame.size != targetSize {
            hostingView.frame = NSRect(origin: .zero, size: targetSize)
        }
    }

    private static func ensureVisibleRange(
        targetRangeX: ClosedRange<CGFloat>?,
        scrollView: NSScrollView,
        animated: Bool
    ) {
        guard let targetRangeX, let documentView = scrollView.documentView else { return }
        let visibleMinX = scrollView.contentView.bounds.minX
        let visibleMaxX = visibleMinX + scrollView.contentView.bounds.width

        let targetX: CGFloat
        if targetRangeX.lowerBound < visibleMinX {
            targetX = targetRangeX.lowerBound
        } else if targetRangeX.upperBound > visibleMaxX {
            targetX = targetRangeX.upperBound - scrollView.contentView.bounds.width
        } else {
            return
        }

        let maxOffsetX = max(documentView.frame.width - scrollView.contentView.bounds.width, 0)
        let clampedX = min(max(targetX, 0), maxOffsetX)
        let currentX = scrollView.contentView.bounds.origin.x
        guard abs(currentX - clampedX) > 1 else { return }

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                scrollView.contentView.animator().setBoundsOrigin(NSPoint(x: clampedX, y: 0))
            } completionHandler: {
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        } else {
            scrollView.contentView.scroll(to: NSPoint(x: clampedX, y: 0))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    final class Coordinator {
        let hostingView: NSHostingView<Content>
        var targetVisibleRangeX: ClosedRange<CGFloat>?
        var onVisibleRangeChange: ((ClosedRange<CGFloat>) -> Void)?

        init(rootView: Content) {
            hostingView = NSHostingView(rootView: rootView)
        }
    }
}

final class WheelEnabledHorizontalScrollView: NSScrollView {
    var onLayout: (() -> Void)?
    var onVisibleRangeChange: ((ClosedRange<CGFloat>) -> Void)?
    var onUserScrollIntervention: (() -> Void)?
    private var isLayoutCallbackScheduled = false
    private var lastReportedVisibleRangeX: ClosedRange<CGFloat>?

    override func layout() {
        super.layout()
        guard !isLayoutCallbackScheduled else { return }
        isLayoutCallbackScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isLayoutCallbackScheduled = false
            self.onLayout?()
            self.reportVisibleRange(force: true)
        }
    }

    override func reflectScrolledClipView(_ cView: NSClipView) {
        super.reflectScrolledClipView(cView)
        reportVisibleRange()
    }

    func reportVisibleRange(force: Bool = false) {
        let minX = contentView.bounds.minX
        let maxX = minX + contentView.bounds.width
        let currentRange = minX...maxX

        if !force, let lastRange = lastReportedVisibleRangeX,
           abs(lastRange.lowerBound - currentRange.lowerBound) < 0.5,
           abs(lastRange.upperBound - currentRange.upperBound) < 0.5 {
            return
        }

        lastReportedVisibleRangeX = currentRange
        onVisibleRangeChange?(currentRange)
    }

    override func scrollWheel(with event: NSEvent) {
        let horizontalDelta = abs(event.scrollingDeltaX)
        let verticalDelta = abs(event.scrollingDeltaY)
        if horizontalDelta > 0.1 || verticalDelta > 0.1 {
            onUserScrollIntervention?()
        }

        if horizontalDelta < 0.1, verticalDelta > 0.1 {
            guard let documentView else {
                super.scrollWheel(with: event)
                return
            }
            let maxOffsetX = max(documentView.frame.width - contentView.bounds.width, 0)
            guard maxOffsetX > 0 else {
                super.scrollWheel(with: event)
                return
            }

            let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
            let delta = event.scrollingDeltaY * multiplier
            let targetOffsetX = min(max(contentView.bounds.origin.x - delta, 0), maxOffsetX)
            contentView.scroll(to: NSPoint(x: targetOffsetX, y: 0))
            reflectScrolledClipView(contentView)
            return
        }

        super.scrollWheel(with: event)
    }
}

struct EmptyStateCard: View {
    let icon: String
    let title: String
    let subtitle: String

    init(
        icon: String = "tray",
        title: String = "暂无匹配记录",
        subtitle: String = "复制文本、图片或文件后会自动出现在这里"
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
        .background(
            Color(nsColor: .controlBackgroundColor).opacity(0.72),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
    }
}

struct ClipboardCard: View {
    let item: ClipboardItem
    let onSelect: (() -> Void)?
    let onPrimaryAction: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onManageTags: () -> Void
    let onSaveAsSnippet: () -> Void
    let onTokenSelect: () -> Void
    let preferredWidth: CGFloat?
    let preferredHeight: CGFloat?
    let compactStyle: Bool
    let isSelected: Bool
    let quickShortcutLabel: String?
    @State private var isHovering = false
    @State private var isPressing = false
    @State private var loadedPreviewImage: NSImage?

    init(
        item: ClipboardItem,
        onSelect: (() -> Void)? = nil,
        onPrimaryAction: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onManageTags: @escaping () -> Void,
        onSaveAsSnippet: @escaping () -> Void,
        onTokenSelect: @escaping () -> Void,
        preferredWidth: CGFloat? = nil,
        preferredHeight: CGFloat? = nil,
        compactStyle: Bool = false,
        isSelected: Bool = false,
        quickShortcutLabel: String? = nil
    ) {
        self.item = item
        self.onSelect = onSelect
        self.onPrimaryAction = onPrimaryAction
        self.onCopy = onCopy
        self.onDelete = onDelete
        self.onManageTags = onManageTags
        self.onSaveAsSnippet = onSaveAsSnippet
        self.onTokenSelect = onTokenSelect
        self.preferredWidth = preferredWidth
        self.preferredHeight = preferredHeight
        self.compactStyle = compactStyle
        self.isSelected = isSelected
        self.quickShortcutLabel = quickShortcutLabel
    }

    private var accent: Color {
        if item.isImageLikeItem {
            return Color(red: 0.34, green: 0.68, blue: 1.00)
        }
        switch item.type {
        case .text: return Color(red: 0.20, green: 0.78, blue: 0.76)
        case .image: return Color(red: 0.34, green: 0.68, blue: 1.00)
        case .file: return Color(red: 0.96, green: 0.69, blue: 0.26)
        }
    }

    private var previewImageURL: URL? {
        guard item.isImageLikeItem, let url = item.contentURL else { return nil }
        return url.standardizedFileURL
    }

    private var sourceAppIcon: NSImage? {
        guard let appName = item.sourceApp, !appName.isEmpty else { return nil }
        let key = appName as NSString
        if let cached = AppIconCache.shared.object(forKey: key) {
            return cached
        }

        if let bundleID = item.sourceBundleIdentifier,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let icon = NSWorkspace.shared.icon(forFile: appURL.path)
            icon.size = NSSize(width: 14, height: 14)
            AppIconCache.shared.setObject(icon, forKey: key)
            return icon
        }

        if let runningIcon = NSWorkspace.shared.runningApplications.first(where: { app in
            app.localizedName == appName
        })?.icon {
            runningIcon.size = NSSize(width: 14, height: 14)
            AppIconCache.shared.setObject(runningIcon, forKey: key)
            return runningIcon
        }

        return nil
    }

    /// 与紧凑模式大图卡片一致：含顶/底边横向列表（`compactStyle == true`）时的图片项。
    private var usesFullBleedImageLayout: Bool {
        item.isImageLikeItem
    }

    private static let verticalImageCardHeight: CGFloat = 200

    private var fullBleedImageHeight: CGFloat {
        preferredHeight ?? Self.verticalImageCardHeight
    }

    @ViewBuilder
    private var nonCompactImageFillBackground: some View {
        if let loadedPreviewImage {
            Image(nsImage: loadedPreviewImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else {
            Rectangle()
                .fill(accent.opacity(0.18))
                .overlay {
                    Image(systemName: "photo")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(accent)
                }
        }
    }

    private var nonCompactImageMetaRow: some View {
        HStack(spacing: 4) {
            Image(systemName: ClipboardContentType.image.icon)
                .font(.system(size: 10, weight: .semibold))
            Text(ClipboardContentType.image.label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white.opacity(0.96))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.34), in: Capsule())
    }

    private var nonCompactImageFooterRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            if item.type == .file {
                Text(item.displayText)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.96))
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 10))
                Text(ClipboardTimeFormatter.shared.string(from: item.timestamp))
                    .font(.system(size: 10, weight: .medium, design: .rounded))

                if !item.tags.isEmpty {
                    Text(item.tags.prefix(1).map { "#\($0)" }.joined())
                        .lineLimit(1)
                }

                if let app = item.sourceApp, !app.isEmpty {
                    Spacer()
                    HStack(spacing: 4) {
                        if let sourceAppIcon {
                            Image(nsImage: sourceAppIcon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 12, height: 12)
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        Text(app)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.26), in: Capsule())
                }
            }
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.9))
        }
    }

    private var fullBleedImageCardBody: some View {
        ZStack {
            nonCompactImageFillBackground
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: preferredWidth, height: fullBleedImageHeight)
        .frame(maxWidth: preferredWidth == nil ? .infinity : nil)
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 6) {
                    Button(action: onCopy) {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(CardIconButtonStyle(tint: accent))

                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(CardIconButtonStyle(tint: .pink))
                }
                .opacity(isHovering ? 1 : 0)
                .padding(8)
            }
            .overlay(alignment: .bottomLeading) {
                nonCompactImageFooterRow
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(6)
            }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovering ? 0.86 : 0.72))
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
    }

    private var isSingleLineText: Bool {
        let trimmed = item.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("\n") || trimmed.contains("\r") {
            return false
        }
        return trimmed.count <= 24
    }

    private var standardCardContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.displayText)
                .lineLimit(item.type == .text ? 6 : 2)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
                .multilineTextAlignment(isSingleLineText ? .center : .leading)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isSingleLineText ? .center : .leading)

            if !item.tags.isEmpty {
                TagStripView(tags: item.tags, compactStyle: compactStyle)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 10))
                Text(ClipboardTimeFormatter.shared.string(from: item.timestamp))
                    .font(.system(size: 10, weight: .medium, design: .rounded))

                if let app = item.sourceApp, !app.isEmpty {
                    Spacer()
                    HStack(spacing: 4) {
                        if let sourceAppIcon {
                            Image(nsImage: sourceAppIcon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 12, height: 12)
                                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                        }
                        Text(app)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                }
            }
            .foregroundStyle(.secondary)
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 6) {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(CardIconButtonStyle(tint: accent))

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(CardIconButtonStyle(tint: .pink))
            }
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .padding(8)
        }
    }

    private var fileCardContent: some View {
        VStack(alignment: .center, spacing: 6) {
            VStack(spacing: 6) {
                Image(systemName: "doc.fill")
                    .font(.system(size: compactStyle ? 26 : 30, weight: .semibold))
                    .foregroundStyle(accent)

                Text(item.displayText)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            if !item.tags.isEmpty {
                TagStripView(tags: item.tags, compactStyle: compactStyle)
            }

            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 10))
                Text(ClipboardTimeFormatter.shared.string(from: item.timestamp))
                    .font(.system(size: 10, weight: .medium, design: .rounded))

                if let app = item.sourceApp, !app.isEmpty {
                    Spacer()
                    HStack(spacing: 4) {
                        if let sourceAppIcon {
                            Image(nsImage: sourceAppIcon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 12, height: 12)
                                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                        }
                        Text(app)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                }
            }
            .foregroundStyle(.secondary)
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 6) {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(CardIconButtonStyle(tint: accent))

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(CardIconButtonStyle(tint: .pink))
            }
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .padding(8)
        }
    }

    var body: some View {
        Group {
            if usesFullBleedImageLayout {
                fullBleedImageCardBody
            } else if item.type == .file {
                fileCardContent
                    .padding(.horizontal, compactStyle ? 12 : 14)
                    .padding(.vertical, compactStyle ? 8 : 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                    )
            } else {
                standardCardContent
                    .padding(.horizontal, compactStyle ? 12 : 14)
                    .padding(.vertical, compactStyle ? 8 : 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                    )
            }
        }
        .frame(maxWidth: usesFullBleedImageLayout && preferredWidth == nil ? .infinity : nil)
        .frame(width: preferredWidth, height: preferredHeight, alignment: .topLeading)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.accentColor.opacity(isPressing ? 0.08 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .overlay(alignment: .topTrailing) {
            if let quickShortcutLabel {
                QuickShortcutBadge(label: quickShortcutLabel)
                    .padding(8)
            }
        }
        .onCardClick(onSelect: onSelect, onActivate: onPrimaryAction)
        .contextMenu {
            Button("完成键入", action: onPrimaryAction)
            Button("重新复制", action: onCopy)
            Button("编辑标签", action: onManageTags)
            if item.type == .text {
                Button("分词选择", action: onTokenSelect)
                Button("添加到常用片段", action: onSaveAsSnippet)
            }
            Divider()
            Button("删除", role: .destructive, action: onDelete)
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onLongPressGesture(minimumDuration: 0, maximumDistance: 14, pressing: { pressing in
            withAnimation(.easeOut(duration: 0.12)) {
                isPressing = pressing
            }
        }, perform: {})
        .task(id: previewImageURL?.absoluteString) {
            guard let previewImageURL else {
                loadedPreviewImage = nil
                return
            }
            if let cached = ClipboardImagePreviewLoader.cachedCardPreviewImage(for: previewImageURL) {
                loadedPreviewImage = cached
                return
            }
            loadedPreviewImage = nil
            let image = await ClipboardImagePreviewLoader.loadCardPreviewImage(for: previewImageURL)
            guard !Task.isCancelled else { return }
            loadedPreviewImage = image
        }
        .onDisappear {
            loadedPreviewImage = nil
        }
    }
}

struct SnippetCard: View {
    let snippet: SnippetItem
    let onSelect: (() -> Void)?
    let onPrimaryAction: () -> Void
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let preferredWidth: CGFloat?
    let preferredHeight: CGFloat?
    let compactStyle: Bool
    let compactDensity: CompactDensity
    let isSelected: Bool
    let quickShortcutLabel: String?
    @State private var isHovering = false
    @State private var isPressing = false

    init(
        snippet: SnippetItem,
        onSelect: (() -> Void)? = nil,
        onPrimaryAction: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onEdit: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        preferredWidth: CGFloat? = nil,
        preferredHeight: CGFloat? = nil,
        compactStyle: Bool = false,
        compactDensity: CompactDensity = .low,
        isSelected: Bool = false,
        quickShortcutLabel: String? = nil
    ) {
        self.snippet = snippet
        self.onSelect = onSelect
        self.onPrimaryAction = onPrimaryAction
        self.onCopy = onCopy
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.preferredWidth = preferredWidth
        self.preferredHeight = preferredHeight
        self.compactStyle = compactStyle
        self.compactDensity = compactDensity
        self.isSelected = isSelected
        self.quickShortcutLabel = quickShortcutLabel
    }

    private var isSnippetSingleLine: Bool {
        let trimmed = snippet.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("\n") || trimmed.contains("\r") {
            return false
        }
        return trimmed.count <= 24
    }

    private var compactContentLineLimit: Int {
        guard compactStyle else { return 8 }
        return 6
    }

    private var compactTitleFontSize: CGFloat {
        guard compactStyle else { return 14 }
        switch compactDensity {
        case .low: return 14
        case .medium: return 13
        case .high: return 12
        }
    }

    private var compactBodyFontSize: CGFloat {
        guard compactStyle else { return 13 }
        switch compactDensity {
        case .low: return 13
        case .medium: return 12
        case .high: return 11
        }
    }

    private var compactFooterFontSize: CGFloat {
        guard compactStyle else { return 10 }
        switch compactDensity {
        case .low, .medium: return 10
        case .high: return 9
        }
    }

    private var compactPadding: CGFloat {
        guard compactStyle else { return 10 }
        switch compactDensity {
        case .low: return 8
        case .medium: return 7
        case .high: return 6
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(snippet.displayTitle)
                    .font(.system(size: compactTitleFontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    Button(action: onCopy) {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(CardIconButtonStyle(tint: Color.accentColor))

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(CardIconButtonStyle(tint: .orange))

                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(CardIconButtonStyle(tint: .pink))
                }
                .opacity(isHovering ? 1 : 0)
            }

            Text(snippet.displayText)
                .lineLimit(compactContentLineLimit)
                .font(.system(size: compactBodyFontSize, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
                .multilineTextAlignment(isSnippetSingleLine ? .center : .leading)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: isSnippetSingleLine ? .center : .leading)

            if !snippet.tags.isEmpty {
                TagStripView(tags: snippet.tags, compactStyle: compactStyle)
            }

            if compactStyle {
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: compactFooterFontSize))
                Text(ClipboardTimeFormatter.shared.string(from: snippet.timestamp))
                    .font(.system(size: compactFooterFontSize, weight: .medium, design: .rounded))
            }
            .foregroundStyle(.secondary)
        }
        .padding(compactPadding)
        .frame(width: preferredWidth, height: preferredHeight, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.accentColor.opacity(isPressing ? 0.08 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .overlay(alignment: .topTrailing) {
            if let quickShortcutLabel {
                QuickShortcutBadge(label: quickShortcutLabel)
                    .padding(8)
            }
        }
        .onCardClick(onSelect: onSelect, onActivate: onPrimaryAction)
        .contextMenu {
            Button("完成键入", action: onPrimaryAction)
            Button("重新复制", action: onCopy)
            Button("编辑片段", action: onEdit)
            Divider()
            Button("删除", role: .destructive, action: onDelete)
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onLongPressGesture(minimumDuration: 0, maximumDistance: 14, pressing: { pressing in
            withAnimation(.easeOut(duration: 0.12)) {
                isPressing = pressing
            }
        }, perform: {})
    }
}

