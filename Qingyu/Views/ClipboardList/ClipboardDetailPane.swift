import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Right-hand clipboard detail pane — content only (no action buttons).
///
/// Pin / copy / delete live on the list rows and stay always visible there.
/// Header top-right can maximize into a large preview sheet for long content.
struct ClipboardDetailPane: View {
    let item: ClipboardRecordSnapshot?
    var imageProvider: (ClipboardRecordSnapshot) async -> Data?
    var richTextProvider: (ClipboardRecordSnapshot) async -> NSAttributedString?
    /// File items only: when the referenced file is an image, load its bytes so
    /// the detail pane can preview the picture itself (not just its icon/name).
    var fileImageProvider: (ClipboardRecordSnapshot) async -> Data? = { _ in nil }
    /// Show the maximize control (disabled inside the maximized sheet itself).
    var allowsMaximize: Bool = true

    /// 复制当前条目。PRD §02-ui-spec：复制是带文字的主动作，其余为图标。
    /// 为 nil 时不显示该按钮（快照 / 放大预览里不需要）。
    var onCopy: ((ClipboardRecordSnapshot) -> Void)? = nil

    @State private var image: NSImage?
    @State private var rtfAttributed: NSAttributedString?
    @State private var isRichTextLoading = false
    @State private var imageLoadFinished = false
    @State private var fileIsImage = false
    @State private var fileImage: NSImage?
    @State private var fileImageLoadFinished = false
    @State private var isMaximized = false

    /// 放大按钮磁贴边长：24pt 正方形，仅用于详情头部的放大按钮；不并入 JadeSpace，那是间距档位，不是磁贴尺寸。
    private static let maximizeButtonSize: CGFloat = 24

    /// 文件图标边长：48pt 正方形，仅用于文件详情的文件图标；不并入 JadeSpace，那是间距档位，不是图标尺寸。
    private static let fileIconSize: CGFloat = 48

    /// 详情头部高度：52pt，仅用于详情内容的头部行；不并入 JadeSpace，那是间距档位，不是行高。
    /// 44pt 时纵向内边距吃掉 24pt、只剩 20pt，放不下标准主按钮（约 33pt）；
    /// PRD 要求「复制是带文字的主动作」，因此把头部放到 52pt 并把内边距收到 8pt。
    private static let headerHeight: CGFloat = 52

    /// 详情面板最小宽度：280pt，仅用于剪贴板详情面板本体的最小宽度约束；不并入 JadeSpace，那是间距档位，不是面板宽度。
    private static let detailPaneMinWidth: CGFloat = 280

    /// 放大预览最小宽度：880pt，仅用于剪贴板详情放大预览 sheet 的最小尺寸约束，与最小高度成组出现；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let maximizedPreviewMinWidth: CGFloat = 880

    /// 放大预览最小高度：640pt，仅用于剪贴板详情放大预览 sheet 的最小尺寸约束，与最小宽度成组出现；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let maximizedPreviewMinHeight: CGFloat = 640

    /// 富文本内容最小高度：160pt，仅用于剪贴板详情的 RTF 文本区；不并入 JadeSpace，那是间距档位，不是内容区高度。
    private static let richTextContentMinHeight: CGFloat = 160

    /// 预览内容最小高度：120pt，仅用于剪贴板详情里图片、加载、缺失占位等预览内容区的保底高度，防止内容区塌陷；不并入 JadeSpace，那是间距档位，不是内容区高度。
    private static let previewContentMinHeight: CGFloat = 120

    /// 放大预览空占位宽度：320pt，仅用于剪贴板详情放大预览在无内容时的透明占位宽度，与空占位高度成组出现；不并入 JadeSpace，那是间距档位，不是占位尺寸。
    private static let maximizedPreviewPlaceholderWidth: CGFloat = 320

    /// 放大预览空占位高度：240pt，仅用于剪贴板详情放大预览在无内容时的透明占位高度，与空占位宽度成组出现；不并入 JadeSpace，那是间距档位，不是占位尺寸。
    private static let maximizedPreviewPlaceholderHeight: CGFloat = 240

    /// 文件卡片边框线宽：1pt，仅用于剪贴板详情文件卡片的描边；不并入 JadeSpace，那是间距档位，不是线宽。
    private static let fileCardBorderLineWidth: CGFloat = 1

    /// 纯文本行距：5pt，仅用于剪贴板详情纯文本内容的行距；不并入 JadeSpace，那是布局间距档位，不是文本行距。
    private static let plainTextLineSpacing: CGFloat = 5

    var body: some View {
        Group {
            if let item {
                detail(for: item)
                    .id(item.id)
            } else {
                placeholder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: Self.detailPaneMinWidth)
        .sheet(isPresented: $isMaximized) {
            maximizedPreview(for: item)
        }
    }

    // MARK: - Maximized preview

    @ViewBuilder
    private func maximizedPreview(for item: ClipboardRecordSnapshot?) -> some View {
        if let item {
            VStack(spacing: 0) {
                HStack(spacing: JadeSpace.x2.value) {
                    Image(systemName: iconName(for: item.contentType))
                        .font(JadeFont.body)
                        .foregroundStyle(JadeColor.textSecondary)
                    Text(typeLabel(for: item.contentType))
                        .font(JadeFont.body.weight(.semibold))
                        .foregroundStyle(JadeColor.textPrimary)
                    if let size = item.formattedContentSize {
                        Text("· \(size)")
                            .font(JadeFont.callout)
                            .foregroundStyle(JadeColor.textTertiary)
                    }
                    Spacer()
                    Text(L10n.relativeTime(from: item.updatedAt))
                        .font(JadeFont.callout)
                        .foregroundStyle(JadeColor.textTertiary)
                    Button {
                        isMaximized = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(JadeFont.dismissIcon)
                            .foregroundStyle(JadeColor.textSecondary)
                    }
                    .buttonStyle(.plain)
                    // 这是「关闭放大预览」，不是「清空」——此前误用了清空的无障碍标签。
                    .help(L10n.localized("a11y.close"))
                    .accessibilityLabel(Text(L10n.localized("a11y.close")))
                }
                .jadePadding(.horizontal, .x4)
                .jadePadding(.vertical, .x3)

                Divider().overlay(JadeGlass.separator)

                // Large scrolling body — same content rendering as the side pane.
                ScrollView {
                    content(for: item)
                        .jadePadding(.x6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: Self.maximizedPreviewMinWidth, minHeight: Self.maximizedPreviewMinHeight)
            // 放大预览是长时阅读面：实底纸面（Modern Classic），玻璃只留给悬浮 HUD。
            .jadeSurface(radius: .lg, kind: .solid)
            .overlay(
                Button(action: { isMaximized = false }) { EmptyView() }
                    .keyboardShortcut(.cancelAction)
                    .hidden()
            )
        } else {
            Color.clear.frame(width: Self.maximizedPreviewPlaceholderWidth, height: Self.maximizedPreviewPlaceholderHeight)
        }
    }

    // MARK: - Placeholder

    private var placeholder: some View {
        VStack(spacing: JadeSpace.x2.value) {
            Image(systemName: "doc.on.clipboard")
                .font(JadeFont.detailEmptyIcon)
                .foregroundStyle(JadeColor.textTertiary)
                .accessibilityHidden(true)
            Text(L10n.localized("clipboard.detail.empty"))
                .font(JadeFont.callout)
                .foregroundStyle(JadeColor.textSecondary)
                .multilineTextAlignment(.center)
        }
        .jadePadding(.x6)
    }

    // MARK: - Detail

    private func detail(for item: ClipboardRecordSnapshot) -> some View {
        VStack(spacing: 0) {
            header(for: item)
                // 用 minHeight 而不是固定高度：52pt 是按正文 13pt 算的，
                // 系统文字放大到 1.35× 时「复制」主按钮刚好放得下，
                // 再大就会被裁掉。minHeight 让头部跟着内容长，不设上限。
                .frame(minHeight: Self.headerHeight)
            Divider().overlay(JadeColor.border)
            // PRD 状态表：「不可用内容」要显示内容**及不可用原因**。
            // 行内的警告图标只有 tooltip，详情区才是能完整读到原因的地方。
            if let failureReason = item.failureReason {
                HStack(alignment: .top, spacing: JadeSpace.x2.value) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(JadeFont.caption)
                        .foregroundStyle(JadeColor.warningText)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: JadeSpace.x1.value) {
                        Text(L10n.localized("clipboard.failure.title"))
                            .font(JadeFont.caption.weight(.medium))
                            .foregroundStyle(JadeColor.textPrimary)
                        Text(failureReason)
                            .font(JadeFont.caption)
                            .foregroundStyle(JadeColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .jadePadding(.horizontal, .x4)
                .jadePadding(.vertical, .x2)
                .background(JadeGlass.controlHover)
                .accessibilityIdentifier("clipboard.detail.failureReason")
                Divider().overlay(JadeColor.border)
            }
            ScrollView {
                content(for: item)
                    .jadePadding(.x4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: item.id) {
            image = nil
            rtfAttributed = nil
            isRichTextLoading = false
            imageLoadFinished = false
            fileIsImage = false
            fileImage = nil
            fileImageLoadFinished = false
            if item.contentType == .image {
                if let data = await imageProvider(item) {
                    image = NSImage(data: data)
                }
                imageLoadFinished = true
            } else if item.contentType == .richText {
                isRichTextLoading = true
                rtfAttributed = await richTextProvider(item)
                isRichTextLoading = false
            } else if item.contentType == .file, Self.isImageFile(item) {
                fileIsImage = true
                if let data = await fileImageProvider(item) {
                    fileImage = NSImage(data: data)
                }
                fileImageLoadFinished = true
            }
        }
    }

    private func header(for item: ClipboardRecordSnapshot) -> some View {
        HStack(spacing: JadeSpace.x2.value) {
            Image(systemName: iconName(for: item.contentType))
                .font(JadeFont.body)
                .foregroundStyle(JadeColor.textSecondary)
            Text(typeLabel(for: item.contentType))
                .font(JadeFont.callout.weight(.semibold))
                .foregroundStyle(JadeColor.textPrimary)
            if let size = item.formattedContentSize {
                Text("· \(size)")
                    .font(JadeFont.callout)
                    .foregroundStyle(JadeColor.textTertiary)
            }
            Spacer()
            Text(L10n.relativeTime(from: item.updatedAt))
                .font(JadeFont.callout)
                .foregroundStyle(JadeColor.textTertiary)

            // 复制不再在详情区提供按钮：选中行 + ⏎ 才是唯一入口，按钮是重复入口。

            if allowsMaximize {
                Button {
                    isMaximized = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(JadeFont.smallIconSemibold)
                        .foregroundStyle(JadeColor.textSecondary)
                        .frame(width: Self.maximizeButtonSize, height: Self.maximizeButtonSize)
                        .background(JadeGlass.controlHover)
                        .jadeRadius(.sm)
                }
                .buttonStyle(.plain)
                .help(L10n.localized("clipboard.detail.maximize"))
                .accessibilityLabel(Text(L10n.localized("clipboard.detail.maximize")))
                .accessibilityIdentifier("clipboard.detail.maximize")
            }
        }
        .jadePadding(.horizontal, .x4)
        // 头部内边距收到 8pt，给「复制」主按钮让出高度（见 headerHeight 注释）。
        .jadePadding(.vertical, .x2)
    }

    @ViewBuilder
    private func content(for item: ClipboardRecordSnapshot) -> some View {
        switch item.contentType {
        case .text:
            plainTextContent(item)
        case .richText:
            richTextContent(for: item)
        case .image:
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: Self.previewContentMinHeight)
                    .jadeRadius(.md)
            } else if imageLoadFinished {
                // Load finished without data → file missing / unreadable.
                missingImagePlaceholder
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: Self.previewContentMinHeight)
            }
        case .file:
            fileContent(for: item)
        }
    }

    private func plainTextContent(_ item: ClipboardRecordSnapshot) -> some View {
        Text(item.plainText ?? item.summary ?? L10n.localized("preview.empty"))
            .font(JadeFont.body)
            .lineSpacing(Self.plainTextLineSpacing)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .jadePadding(.x3)
            .background(JadeGlass.cardFill)
            .overlay(JadeRadius.md.shape.strokeBorder(JadeColor.border, lineWidth: Self.fileCardBorderLineWidth))
            .jadeRadius(.md)
    }

    private var missingImagePlaceholder: some View {
        VStack(spacing: JadeSpace.x2.value) {
            Image(systemName: "photo.badge.exclamationmark")
                .font(JadeFont.detailMissingImageIcon)
                .foregroundStyle(JadeColor.warningText)
                .accessibilityHidden(true)
            Text(L10n.localized("preview.imageNotAvailable"))
                .font(JadeFont.callout)
                .foregroundStyle(JadeColor.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: Self.previewContentMinHeight)
        .jadePadding(.x4)
        .background(JadeGlass.cardFill)
        .overlay(JadeRadius.md.shape.strokeBorder(JadeColor.border, lineWidth: Self.fileCardBorderLineWidth))
        .jadeRadius(.md)
    }

    @ViewBuilder
    private func richTextContent(for item: ClipboardRecordSnapshot) -> some View {
        if let rtfAttributed {
            RTFTextView(attributedString: rtfAttributed)
                .frame(maxWidth: .infinity, minHeight: Self.richTextContentMinHeight)
                .jadePadding(.x3)
        } else if isRichTextLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: Self.previewContentMinHeight)
        } else {
            // Parse failed or resources missing — still show plain text as 文本.
            plainTextContent(item)
        }
    }

    private func fileContent(for item: ClipboardRecordSnapshot) -> some View {
        VStack(alignment: .leading, spacing: JadeSpace.x3.value) {
            if fileIsImage {
                fileImagePreview
            }

            if let fileURL = item.filePath {
                let path = fileURL.path
                let displayName = item.fileDisplayName ?? fileURL.lastPathComponent

                HStack(alignment: .top, spacing: JadeSpace.x3.value) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                        .resizable()
                        .frame(width: Self.fileIconSize, height: Self.fileIconSize)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: JadeSpace.x1.value) {
                        Text(displayName)
                            .font(JadeFont.body.weight(.semibold))
                            .foregroundStyle(JadeColor.textPrimary)
                            .lineLimit(2)
                        Text(path)
                            .font(JadeFont.fileValueMono)
                            .foregroundStyle(JadeColor.textSecondary)
                            .textSelection(.enabled)
                            .lineLimit(4)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Image(systemName: "doc")
                    .font(JadeFont.placeholderIcon)
                    .foregroundStyle(JadeColor.textSecondary)
                Text(item.summary ?? item.plainText ?? L10n.localized("preview.fileNotAvailable"))
                    .font(JadeFont.body)
                    .foregroundStyle(JadeColor.textSecondary)
                    .textSelection(.enabled)
            }
        }
        .jadePadding(.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(JadeGlass.cardFill)
        .overlay(JadeRadius.md.shape.strokeBorder(JadeColor.border, lineWidth: Self.fileCardBorderLineWidth))
        .jadeRadius(.md)
    }

    /// Image preview for file clipboard items whose referenced file is an image.
    @ViewBuilder
    private var fileImagePreview: some View {
        if let fileImage {
            Image(nsImage: fileImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(minHeight: Self.previewContentMinHeight)
                .jadeRadius(.md)
        } else if fileImageLoadFinished {
            missingImagePlaceholder
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: Self.previewContentMinHeight)
        }
    }

    /// True when a `.file` item points at a file that is an image (by on-disk
    /// content type first, then the recorded UTI).
    static func isImageFile(_ item: ClipboardRecordSnapshot) -> Bool {
        guard item.contentType == .file, let url = item.filePath else { return false }
        if let values = try? url.resourceValues(forKeys: [.contentTypeKey]),
           let type = values.contentType {
            return type.conforms(to: .image)
        }
        if let uti = item.fileUTI, let type = UTType(uti) {
            return type.conforms(to: .image)
        }
        return false
    }

    private func iconName(for type: ClipboardContentType) -> String {
        switch type {
        case .text, .richText: return "doc.text"
        case .image: return "photo"
        case .file: return "doc"
        }
    }

    private func typeLabel(for type: ClipboardContentType) -> String {
        switch type {
        case .text, .richText: return L10n.localized("clipboard.filter.text")
        case .image: return L10n.localized("clipboard.filter.image")
        case .file: return L10n.localized("clipboard.filter.file")
        }
    }
}
