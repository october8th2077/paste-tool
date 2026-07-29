import SwiftUI
import AppKit

struct CandidateDetailPreviewCard: View {
    let item: ClipboardItem?
    let snippet: SnippetItem?
    let onDismiss: () -> Void
    let onCopy: () -> Void
    let onActivate: () -> Void

    @State private var loadedImage: NSImage?
    @State private var isLoadingImage = false

    private let cardWidth: CGFloat = 340
    private let cardHeight: CGFloat = 210

    private var titleText: String {
        if let snippet {
            return snippet.title
        }
        guard let item else { return "详情预览" }
        switch item.type {
        case .text:
            return "文本详情"
        case .image:
            return "图片预览"
        case .file:
            return "文件预览"
        }
    }

    private var iconName: String {
        if snippet != nil { return "bookmark.fill" }
        guard let item else { return "doc.text" }
        if item.isImageLikeItem { return "photo.fill" }
        return item.type.icon
    }

    private var sourceAppText: String? {
        item?.sourceApp
    }

    private var tags: [String] {
        snippet?.tags ?? item?.tags ?? []
    }

    private var isImageItem: Bool {
        item?.isImageLikeItem ?? false
    }

    private var textContent: String {
        snippet?.content ?? item?.content ?? ""
    }

    private var lineCount: Int {
        textContent.components(separatedBy: .newlines).count
    }

    private var characterCount: Int {
        textContent.count
    }

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider().opacity(0.15)
            contentBodyView
            Divider().opacity(0.15)
            footerView
        }
        .frame(width: cardWidth, height: cardHeight)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.36), radius: 14, x: 0, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .task(id: item?.id ?? snippet?.id) {
            if isImageItem {
                await loadImage()
            }
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 8) {
            Image(systemName: iconName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.accentColor)

            Text(titleText)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.primary)
                .lineLimit(1)

            if let sourceAppText, !sourceAppText.isEmpty {
                Text("• \(sourceAppText)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Content Body

    @ViewBuilder
    private var contentBodyView: some View {
        if isImageItem {
            imagePreviewBody
        } else if item?.type == .file {
            filePreviewBody
        } else {
            textPreviewBody
        }
    }

    private var imagePreviewBody: some View {
        ZStack {
            Color.primary.opacity(0.02)

            if isLoadingImage {
                ProgressView()
                    .controlSize(.small)
            } else if let image = loadedImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(8)
                    .cornerRadius(8)
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "photo")
                        .font(.system(size: 28))
                        .foregroundColor(.secondary)
                    Text("无法加载图片预览")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var filePreviewBody: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.fill")
                .font(.system(size: 36))
                .foregroundColor(.accentColor)

            VStack(spacing: 4) {
                Text(item?.contentURL?.lastPathComponent ?? textContent)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)

                Text(textContent)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(12)
    }

    private var textPreviewBody: some View {
        PreviewScrollableTextView(
            text: textContent,
            font: .monospacedSystemFont(ofSize: 12, weight: .regular),
            lineSpacing: 3
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.primary.opacity(0.015))
    }

    // MARK: - Footer

    private var footerView: some View {
        HStack {
            if !isImageItem {
                Text("\(lineCount) 行 • \(characterCount) 字符")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            } else if let image = loadedImage {
                Text("\(Int(image.size.width)) × \(Int(image.size.height)) 像素")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button(action: onActivate) {
                HStack(spacing: 3) {
                    Text("回车粘贴")
                        .font(.system(size: 11, weight: .medium))
                    Image(systemName: "return")
                        .font(.system(size: 10))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.accentColor)
                .cornerRadius(5)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.02))
    }

    // MARK: - Image Loader

    private func loadImage() async {
        guard let item else { return }
        isLoadingImage = true
        defer { isLoadingImage = false }

        guard let url = item.contentURL else { return }
        if FileManager.default.fileExists(atPath: url.path) {
            if let image = NSImage(contentsOf: url) {
                self.loadedImage = image
                return
            }
        }
        let image = await ClipboardImagePreviewLoader.loadCardPreviewImage(for: url)
        self.loadedImage = image
    }
}

struct PreviewScrollableTextView: NSViewRepresentable {
    let text: String
    let font: NSFont
    let lineSpacing: CGFloat

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.scrollerStyle = .overlay

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.font = font
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        textView.defaultParagraphStyle = paragraphStyle
        textView.textColor = .labelColor
        textView.drawsBackground = false
        textView.string = text
        textView.textContainerInset = NSSize(width: 8, height: 8)

        scrollView.documentView = textView
        context.coordinator.setup(scrollView: scrollView)
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        if let textView = nsView.documentView as? NSTextView {
            if textView.string != text {
                textView.string = text
                nsView.contentView.scroll(to: .zero)
                nsView.reflectScrolledClipView(nsView.contentView)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator: NSObject {
        private weak var scrollView: NSScrollView?
        private var observer: Any?

        func setup(scrollView: NSScrollView) {
            self.scrollView = scrollView
            if observer == nil {
                observer = NotificationCenter.default.addObserver(
                    forName: .panelPreviewScroll,
                    object: nil,
                    queue: .main
                ) { [weak self] notification in
                    self?.handleScroll(notification: notification)
                }
            }
        }

        deinit {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        private func handleScroll(notification: Notification) {
            guard let scrollView,
                  let docView = scrollView.documentView else { return }
            let clipView = scrollView.contentView

            guard let dir = notification.userInfo?["direction"] as? String else { return }

            let currentY = clipView.bounds.origin.y
            let maxY = max(0, docView.bounds.height - clipView.bounds.height)
            guard maxY > 0 else { return }

            let step: CGFloat = 48
            let targetY: CGFloat
            if dir == "down" {
                targetY = min(maxY, currentY + step)
            } else if dir == "up" {
                targetY = max(0, currentY - step)
            } else {
                return
            }

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                clipView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
                scrollView.reflectScrolledClipView(clipView)
            }
        }
    }
}
