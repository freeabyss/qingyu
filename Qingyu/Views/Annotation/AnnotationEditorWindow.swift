import Cocoa
import SwiftUI
import os.log

@MainActor
final class AnnotationEditorWindow: NSWindowController, NSWindowDelegate {
    private let logger = Logger.screenshot
    private let state: AnnotationCanvasState
    private let originalDate: Date
    private let onCopy: (Data) throws -> Void
    private let onSave: (Data, Date) throws -> URL
    private let onComplete: (AnnotationEditorCompletion) -> Void
    private let presentationFrame: NSRect?
    private let initialTool: AnnotationTool
    /// Task 014/04：取色输出格式；`present()` 时从设置装载。
    private var colorOptions: ColorValueOptions = .default
    /// Task 014/04：取色后的轻量反馈（复用了预览阶段「短提示」的做法）。
    private let toast = AnnotationToastModel()

    /// 文字输入弹框 accessory 文本框宽度：320pt，仅用于 NSAlert accessoryView 的 NSTextField；不并入 JadeSpace，那是间距档位，不是控件尺寸。
    private static let textInputFieldWidth: CGFloat = 320

    /// 文字输入弹框 accessory 文本框高度：24pt，仅用于 NSAlert accessoryView 的 NSTextField；不并入 JadeSpace，那是间距档位，不是控件尺寸。
    private static let textInputFieldHeight: CGFloat = 24

    /// 无主屏时回退窗口宽度：900pt，仅用于 computeWindowRect 无 NSScreen.main 时的回退 rect；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let fallbackWindowWidth: CGFloat = 900

    /// 无主屏时回退窗口高度：650pt，仅用于 computeWindowRect 无 NSScreen.main 时的回退 rect；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let fallbackWindowHeight: CGFloat = 650

    /// 标注编辑器窗口最大宽度：1100pt，仅用于 computeWindowRect 对可见区域的宽度上限；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let maxWindowWidth: CGFloat = 1100

    /// 标注编辑器窗口最大高度：820pt，仅用于 computeWindowRect 对可见区域的高度上限；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let maxWindowHeight: CGFloat = 820

    /// 标注编辑器窗口最小宽度：680pt，仅用于 computeWindowRect 的宽度下限；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let minWindowWidth: CGFloat = 680

    /// 标注编辑器窗口最小高度：480pt，仅用于 computeWindowRect 的高度下限；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let minWindowHeight: CGFloat = 480

    /// 标注编辑器窗口 chrome 高度：118pt，仅用于 computeWindowRect 的缩放与高度计算；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let chromeHeight: CGFloat = 118

    /// 标注编辑器窗口相对可见区域的占比：0.86，仅用于 computeWindowRect 对可见区域宽高的上限换算；不并入 JadeSpace，那是间距档位，不是窗口比例。
    private static let visibleFrameFraction: CGFloat = 0.86

    /// 标注编辑器窗口水平 chrome 宽度：40pt，仅用于 computeWindowRect 的宽度计算，在缩放后图片宽度之外预留的水平 chrome；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let horizontalChromeWidth: CGFloat = 40

    /// 标注编辑器窗口缩放上限：1，仅用于 computeWindowRect 的缩放计算，图片只缩小不放大；不并入 JadeSpace，那是间距档位，不是窗口比例。
    private static let maxScale: CGFloat = 1

    /// 无主屏时回退窗口原点：100pt，仅用于 computeWindowRect 无 NSScreen.main 时的回退 rect，x 与 y 同值；不并入 JadeSpace，那是间距档位，不是窗口位置。
    private static let fallbackWindowOrigin: CGFloat = 100

    /// 标注编辑器图片最小尺寸：1pt，仅用于 computeWindowRect 缩放计算中防止图片宽高为零导致除零，宽高同值；不并入 JadeSpace，那是间距档位，不是图片尺寸。
    private static let minImageDimension: CGFloat = 1

    /// 标注编辑器窗口居中除数：2，仅用于 computeWindowRect 将窗口居中于可见区域，宽高各半；不并入 JadeSpace，那是间距档位，不是窗口位置。
    private static let centerDivisor: CGFloat = 2

    init(
        image: NSImage,
        captureDate: Date,
        presentationFrame: NSRect? = nil,
        initialTool: AnnotationTool = .rectangle,
        colorValueOptions: ColorValueOptions = .default,
        onCopy: @escaping (Data) throws -> Void,
        onSave: @escaping (Data, Date) throws -> URL,
        onComplete: @escaping (AnnotationEditorCompletion) -> Void
    ) {
        self.state = AnnotationCanvasState(image: image)
        self.originalDate = captureDate
        self.onCopy = onCopy
        self.onSave = onSave
        self.onComplete = onComplete
        self.presentationFrame = presentationFrame
        self.initialTool = initialTool
        self.colorOptions = colorValueOptions
        super.init(window: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func present() {
        state.tool = initialTool
        let root = AnnotationEditorRootView(
            state: state,
            toast: toast,
            onRequestColorSample: { [weak self] shifted in
                self?.sampleColor(shifted: shifted)
            },
            onUndo: { [weak self] in self?.undo() },
            onRedo: { [weak self] in self?.redo() },
            onCancel: { [weak self] in self?.cancel() },
            onCopy: { [weak self] in self?.copyAnnotatedImage() },
            onSave: { [weak self] in self?.saveAnnotatedImage() },
            onRequestTextInput: { [weak self] point, completion in
                self?.requestTextInput(at: point, completion: completion)
            }
        )

        let isRegionEditor = presentationFrame != nil
        let targetContent = presentationFrame ?? computeWindowRect()
        let window = AnnotationEditorPanel(
            contentRect: targetContent,
            styleMask: isRegionEditor ? [.borderless, .fullSizeContentView] : [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.localized("annotation.window.title")
        window.level = isRegionEditor
            ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
            : .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentViewController = NSHostingController(rootView: root)
        // 赋 `contentViewController` 会把窗口尺寸改成内容的**固有尺寸**：画布是
        // NSViewRepresentable（没有固有尺寸），只有上下工具条有，于是窗口会被缩成
        // 一条约 312×132 的窄条。区域截图下这表现为「点标注后截图突然缩小了」——
        // 窗口本该与选区严丝合缝。这里在赋完 VC 之后把尺寸钉回目标矩形（原点不动）。
        window.setContentSize(targetContent.size)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.onEscape = { [weak self] in self?.cancel() }
        if !isRegionEditor {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
        Task { @MainActor in await loadColorOptions() }
    }

    // MARK: - Color sampling (Task 014/04)

    /// 跟随设置刷新（注入值作为首帧默认，避免设置读取延迟导致首次取色用错格式）。
    private func loadColorOptions() async {
        let service = SettingsService(persistence: .shared)
        colorOptions = (try? await service.value(for: .colorValueOptions, as: ColorValueOptions.self)) ?? colorOptions
    }

    /// `C` / `⇧C`：取指针所在像素的颜色并复制到剪贴板（PRD 键位表）。
    ///
    /// 采样直接来自画布底图，**不重新抓屏**：既不需要额外权限，也保证取到的
    /// 就是用户看到的那一个像素。
    private func sampleColor(shifted: Bool) {
        guard let point = state.lastHoveredImagePoint else {
            toast.show(L10n.localized("annotation.colorSample.unavailable"))
            return
        }
        copyColor(at: point, shifted: shifted)
    }

    private func copyColor(at point: CGPoint, shifted: Bool) {
        guard let color = state.sampledColor(atImagePoint: point) else {
            toast.show(L10n.localized("annotation.colorSample.unavailable"))
            return
        }
        let text = ColorValueFormatter.string(
            red: color.red,
            green: color.green,
            blue: color.blue,
            style: shifted ? .components : .hex,
            options: colorOptions
        )
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        logger.info("Color copied: \(text, privacy: .public)")
        toast.show(text)
    }

    private func computeWindowRect() -> NSRect {
        guard let screen = NSScreen.main else {
            return NSRect(x: Self.fallbackWindowOrigin, y: Self.fallbackWindowOrigin, width: Self.fallbackWindowWidth, height: Self.fallbackWindowHeight)
        }
        let visible = screen.visibleFrame
        let maxW = min(Self.maxWindowWidth, visible.width * Self.visibleFrameFraction)
        let maxH = min(Self.maxWindowHeight, visible.height * Self.visibleFrameFraction)
        let imageSize = state.imageSize
        let scale = min(maxW / max(imageSize.width, Self.minImageDimension), (maxH - Self.chromeHeight) / max(imageSize.height, Self.minImageDimension), Self.maxScale)
        let width = max(Self.minWindowWidth, min(maxW, imageSize.width * scale + Self.horizontalChromeWidth))
        let height = max(Self.minWindowHeight, min(maxH, imageSize.height * scale + Self.chromeHeight))
        return NSRect(x: visible.midX - width / Self.centerDivisor, y: visible.midY - height / Self.centerDivisor, width: width, height: height)
    }

    private func undo() {
        state.undo()
    }

    private func redo() {
        state.redo()
    }

    private func cancel() {
        onComplete(.cancelled)
        window?.close()
    }

    private func copyAnnotatedImage() {
        do {
            let png = try state.renderedPNGData()
            try onCopy(png)
            onComplete(.copied)
            window?.close()
        } catch {
            logger.error("Annotated copy failed: \(error.localizedDescription, privacy: .public)")
            onComplete(.failed(error.localizedDescription))
        }
    }

    private func saveAnnotatedImage() {
        do {
            let png = try state.renderedPNGData()
            let url = try onSave(png, originalDate)
            onComplete(.saved(url))
            window?.close()
        } catch {
            logger.error("Annotated save failed: \(error.localizedDescription, privacy: .public)")
            onComplete(.failed(error.localizedDescription))
        }
    }

    private func requestTextInput(at point: CGPoint, completion: @escaping (String?) -> Void) {
        let alert = NSAlert()
        alert.messageText = L10n.localized("annotation.textInput.title")
        alert.informativeText = L10n.localized("annotation.textInput.message")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L10n.localized("annotation.textInput.add"))
        alert.addButton(withTitle: L10n.localized("annotation.textInput.cancel"))

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: Self.textInputFieldWidth, height: Self.textInputFieldHeight))
        textField.placeholderString = L10n.localized("annotation.textInput.placeholder")
        textField.bezelStyle = .roundedBezel
        alert.accessoryView = textField

        guard let window else {
            completion(nil)
            return
        }
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn ? textField.stringValue : nil)
        }
    }

    func windowWillClose(_ notification: Notification) {}
}

enum AnnotationEditorCompletion {
    case copied
    case saved(URL)
    case cancelled
    case failed(String)
}

private final class AnnotationEditorPanel: NSWindow {
    var onEscape: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
        } else {
            super.keyDown(with: event)
        }
    }
}

/// Task 014/04：标注窗口内的短提示（取色结果 / 取不到）。
@MainActor
final class AnnotationToastModel: ObservableObject {
    @Published var message: String?

    func show(_ message: String, duration: TimeInterval = 1.5) {
        self.message = message
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            if self?.message == message {
                self?.message = nil
            }
        }
    }
}

private struct AnnotationEditorRootView: View {
    @ObservedObject var state: AnnotationCanvasState
    @ObservedObject var toast: AnnotationToastModel
    let onRequestColorSample: (Bool) -> Void
    let onUndo: () -> Void
    let onRedo: () -> Void
    let onCancel: () -> Void
    let onCopy: () -> Void
    let onSave: () -> Void
    let onRequestTextInput: (CGPoint, @escaping (String?) -> Void) -> Void

    /// 工具栏切换为图标模式的宽度阈值：12 个带文字工具约需 780pt 加上左右留白，
    /// 低于 820pt 时改只显示图标（编辑器最小宽度 680pt）。
    private static let compactToolbarWidth: CGFloat = 820

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < Self.compactToolbarWidth
            ZStack {
                // Black canvas fills the whole window (P-05).
                AnnotationCanvasView(state: state, onRequestTextInput: onRequestTextInput)
                    .ignoresSafeArea()

            if let message = toast.message {
                VStack {
                    Spacer()
                    Text(message)
                        .font(JadeFont.callout)
                        .foregroundStyle(JadeColor.textPrimary)
                        .jadePadding(.horizontal, .x3)
                        .jadePadding(.vertical, .x2)
                        // 玻璃浮层：与 JadeToast 同语汇，材质 + tint 叠加保证压在画布上也清晰。
                        .jadeSurface(radius: .md, kind: .floating)
                        .jadeGlassEdge(radius: .md)
                        .padding(.bottom, 96)
                }
                .allowsHitTesting(false)
            }

                VStack {
                    AnnotationTopToolbar(state: state, compact: compact)
                        .padding(.top, JadeSpace.x4.value)
                    Spacer()
                    AnnotationBottomToolbar(
                        state: state,
                        onUndo: onUndo,
                        onRedo: onRedo,
                        onCancel: onCancel,
                        onCopy: onCopy,
                        onSave: onSave
                    )
                    .padding(.bottom, JadeSpace.x4.value)
                }
            }
        }
        // Hidden buttons carry the ⌘C / ⌘S / ⎋ shortcuts so they fire regardless
        // of focus. ESC is also handled by the panel's keyDown as a fallback.
        .background(shortcutButtons)
    }

    private var shortcutButtons: some View {
        ZStack {
            Button(action: onCopy) { EmptyView() }
                .keyboardShortcut("c", modifiers: .command)
            // Task 014/04：`C` / `⇧C` 取色（PRD 键位表）。
            Button { onRequestColorSample(false) } label: { EmptyView() }
                .keyboardShortcut("c", modifiers: [])
            Button { onRequestColorSample(true) } label: { EmptyView() }
                .keyboardShortcut("c", modifiers: [.shift])
            Button(action: onSave) { EmptyView() }
                .keyboardShortcut("s", modifiers: .command)
            Button(action: onCancel) { EmptyView() }
                .keyboardShortcut(.cancelAction)
            Button(action: onUndo) { EmptyView() }
                .keyboardShortcut("z", modifiers: .command)
            Button(action: onRedo) { EmptyView() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
            // 1-9 选择工具条分组（组内循环）；第 10/11 组（序号、提示框）无数字快捷键。
            ForEach(Array(AnnotationTool.toolbarGroups.enumerated().prefix(9)), id: \.offset) { index, group in
                Button { state.tool = AnnotationTool.next(in: group, after: state.tool) } label: { EmptyView() }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [])
            }
        }
        .opacity(0)
        .allowsHitTesting(false)
    }
}
