import Cocoa
import SwiftUI
import os.log

// MARK: - Region annotation host

/// 「在选区上原地标注」的宿主（由截图会话的叠层实现）。
///
/// 工具条只经由这组方法驱动标注：它不认识叠层、不认识窗口，也不知道压暗层怎么画。
/// 这样单测里可以注入记录型替身，验证「点工具只换高亮、不动别处」的契约。
@MainActor
protocol RegionAnnotationHost: AnyObject {
    /// 捕获前让出屏幕：隐藏放大镜等会污染位图的叠层内容。
    /// **不**隐藏叠层本身、**不**结束会话 —— 标注期间选区与压暗必须留在屏幕上。
    func prepareForAnnotationCapture()
    /// 进入标注态；返回 false 表示当前状态不允许（调用方收尾）。
    func beginAnnotation(
        image: NSImage,
        regionGlobal: CGRect,
        tool: AnnotationTool,
        style: AnnotationStyle
    ) -> Bool
    func updateAnnotationTool(_ tool: AnnotationTool, style: AnnotationStyle)
    /// 当前标注形状（导出时合成）。
    var annotationShapes: [AnnotationShape] { get }
    /// 选区逻辑尺寸（形状坐标 → 位图像素的换算基准）。
    var annotationRegionSize: CGSize { get }
    var isAnnotating: Bool { get }
    /// 动作完成：收起标注画布（选区与压暗层仍由会话统一收尾）。
    func finishAnnotation()
}

// MARK: - Toolbar Action

/// Actions a user can trigger from the P-05 screenshot preview toolbar.
enum ScreenshotToolbarAction: Equatable {
    case copy
    case save
    /// ⌥-click on Save (or explicit "save as") — opens an NSSavePanel.
    case saveAs
    /// Task 008: 贴图 — converts the capture into a runtime pin window.
    case pin
    case annotate(AnnotationTool)
    case cancel
    case dismiss
}

// MARK: - ScreenshotToolbarController

/// Presents a screenshot preview with a floating pill toolbar (P-05).
///
/// - capture result is previewed in-memory;
/// - Copy writes PNG/TIFF data to the system pasteboard, allowing the normal
///   clipboard monitor to persist it into history;
/// - Save writes PNG to the user-configured directory (default `~/Desktop`,
///   D-032) with the required timestamp name; ⌥-click opens an NSSavePanel;
/// - Annotate opens the P-05 annotation editor;
/// - Cancel/ESC discards the in-memory screenshot and closes the preview.
@MainActor
final class ScreenshotToolbarController {
    private let logger = Logger.screenshot

    /// 文字输入弹框 accessory 文本框宽度：320pt，仅用于 NSAlert accessoryView 的 NSTextField；不并入 JadeSpace，那是间距档位，不是控件尺寸。
    private static let textInputFieldWidth: CGFloat = 320

    /// 文字输入弹框 accessory 文本框高度：24pt，仅用于 NSAlert accessoryView 的 NSTextField；不并入 JadeSpace，那是间距档位，不是控件尺寸。
    private static let textInputFieldHeight: CGFloat = 24

    /// 截图预览窗口初始内容宽度：780pt，仅用于 ScreenshotPreviewWindow 的初始 contentRect；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let previewWindowWidth: CGFloat = 780

    /// 截图预览窗口初始内容高度：560pt，仅用于 ScreenshotPreviewWindow 的初始 contentRect；不并入 JadeSpace，那是间距档位，不是窗口尺寸。
    private static let previewWindowHeight: CGFloat = 560

    /// 样式调色板与工具条按钮间距：6pt，仅用于 paletteFrame 计算调色板与对应按钮的贴合距离，下方与翻到上方共用；不并入 JadeSpace，那是通用间距档位，不是调色板定位间距。
    private static let paletteButtonGap: CGFloat = 6

    /// 样式调色板屏幕边缘留白：4pt，仅用于 paletteFrame 将调色板约束在屏幕内，上下左右共用；不并入 JadeSpace，那是通用间距档位，不是调色板定位留白。
    private static let paletteScreenEdgeMargin: CGFloat = 4

    /// 样式调色板回退位置距屏幕底部距离：40pt，仅用于 paletteFrame 在找不到工具条按钮时的回退 rect；不并入 JadeSpace，那是通用间距档位，不是调色板定位距离。
    private static let paletteFallbackBottomOffset: CGFloat = 40

    /// 样式调色板回退居中除数：2，仅用于 paletteFrame 回退 rect 按选区中心水平居中，宽的一半；不并入 JadeSpace，那是通用间距档位，不是居中除数。
    private static let paletteCenterDivisor: CGFloat = 2

    /// 定位后预览窗口屏幕内缩量：80pt，仅用于 position(window:for:) 从屏幕可见区域宽高各减去同一内缩量，得到预览窗口最大宽高；不并入 JadeSpace，那是通用间距档位，不是窗口定位内缩量。
    private static let positionedPreviewScreenInset: CGFloat = 80

    /// 定位后预览窗口 chrome 高度：112pt，仅用于 position(window:for:) 计算目标图片高度与目标窗口高度，两处共用；不并入 JadeSpace，那是通用间距档位，不是窗口 chrome 尺寸。
    private static let positionedPreviewChromeHeight: CGFloat = 112

    /// 定位后预览窗口最大宽度：860pt，仅用于 position(window:for:) 限制预览窗口宽度上限；不并入 JadeSpace，那是通用间距档位，不是窗口尺寸上限。
    private static let positionedPreviewMaxWidth: CGFloat = 860

    /// 定位后预览窗口最大高度：640pt，仅用于 position(window:for:) 限制预览窗口高度上限；不并入 JadeSpace，那是通用间距档位，不是窗口尺寸上限。
    private static let positionedPreviewMaxHeight: CGFloat = 640

    /// 定位后预览窗口目标图片最小高度：240pt，仅用于 position(window:for:) 保证目标图片高度不低于该值；不并入 JadeSpace，那是通用间距档位，不是图片尺寸下限。
    private static let positionedPreviewMinImageHeight: CGFloat = 240

    /// 定位后预览窗口目标最小宽度：520pt，仅用于 position(window:for:) 保证目标窗口宽度不低于该值；不并入 JadeSpace，那是通用间距档位，不是窗口尺寸下限。
    private static let positionedPreviewMinTargetWidth: CGFloat = 520

    /// 定位后预览窗口水平 chrome 宽度：64pt，仅用于 position(window:for:) 由目标图片宽度加上该 chrome 宽度得到目标窗口宽度；不并入 JadeSpace，那是通用间距档位，不是窗口 chrome 尺寸。
    private static let positionedPreviewHorizontalChromeWidth: CGFloat = 64

    /// 定位后预览窗口居中除数：2，仅用于 position(window:for:) 由可见区域中心减去目标尺寸的一半得到窗口原点；不并入 JadeSpace，那是通用间距档位，不是居中计算除数。
    private static let positionedPreviewCenterDivisor: CGFloat = 2

    /// 定位后预览窗口最小宽高比：0.1，仅用于 position(window:for:) 在由最大宽度推导目标图片高度时对宽高比取下限，防止极窄图片导致高度过大；不并入 JadeSpace，那是通用间距档位，不是比例下限。
    private static let positionedPreviewMinAspectRatio: CGFloat = 0.1

    /// 定位后预览窗口兜底宽高比：1，仅用于 position(window:for:) 在结果高度无效时以正方形宽高比兜底；不并入 JadeSpace，那是通用间距档位，不是比例兜底值。
    private static let positionedPreviewFallbackAspectRatio: CGFloat = 1

    /// Task 007: all terminal actions flow through the completion coordinator;
    /// successful outcomes only end the current capture session (no history).
    private let completionCoordinator: CaptureCompletionCoordinator
    /// Task 008: pin handler converts a successful capture into a pin window.
    private let pinHandler: ((ScreenshotResult) async throws -> UUID)?

    init(pinHandler: ((ScreenshotResult) async throws -> UUID)? = nil) {
        self.pinHandler = pinHandler
        var handlers = CaptureCompletionHandlers.live()
        handlers.pin = pinHandler
        self.completionCoordinator = CaptureCompletionCoordinator(handlers: handlers)
        overlayCancelObserver = NotificationCenter.default.addObserver(
            forName: .screenshotOverlayDidCancel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dismiss(reason: .userEscape)
            }
        }
    }

    /// 导出格式读取（默认读设置；测试可注入固定值）。
    ///
    /// 保存时才读取而不是启动时快照：用户改完设置无需重启即可生效。
    var imageFormatProvider: () -> ScreenshotImageFormat = { ScreenshotImageFormat.current() }

    /// 截图后行为策略（保存后同时复制）。
    var postCapturePolicy: ScreenshotPostCapturePolicy = .default

    /// Task 014/04：取色输出格式（标注窗口内 `C` / `⇧C` 使用）。
    var colorValueOptions: ColorValueOptions = .default

    /// Task 014/05：预览阶段的手势绑定（默认 Enter 复制并结束，其余不响应）。
    var gestureBindings: ScreenshotGestureBindings = .default

    /// 全局鼠标监听：只在预览可见期间存在，点击落在本应用之外（即截取画面上）
    /// 才会被识别 —— 因此天然不会与工具条按钮抢事件，也不会有「自己点自己」的歧义。
    private var gestureMonitor: Any?

    /// 当前工具条/预览窗口。`private(set)` 供测试断言窗口位置、可见性与复用情况。
    private(set) var window: ScreenshotPreviewWindow?
    private var annotationWindow: AnnotationEditorWindow?
    private var overlayCancelObserver: NSObjectProtocol?
    private var toastWorkItem: DispatchWorkItem?
    private var regionCleanup: (() -> Void)?
    /// 原地标注宿主：把「在选区上直接编辑」的实现（叠层）交给工具条。
    private var annotationHost: RegionAnnotationHost?
    /// 原地标注专用捕获（不隐藏叠层、不结束会话）；nil 时退回 `draftCapture`。
    private var annotationCapture: (() async throws -> ScreenshotResult)?
    /// 离开标注态（Esc）：工具条退回「未选中任何工具」的形态，窗口与位置不变。
    func exitAnnotationMode() {
        draftSelectedTool = nil
        refreshDraftToolbarContent()
    }

    /// 标注态当前工具（工具条据此高亮；切工具不重建窗口）。
    private var draftSelectedTool: AnnotationTool?
    /// 标注样式（颜色/笔宽/字号）：原地编辑与导出共用同一份。
    private var annotationStyle = AnnotationStyle()
    /// 草稿态（区域已定、尚未捕获）的按需捕获闭包；nil 表示当前不是草稿态。
    private var draftCapture: (() async throws -> ScreenshotResult)?
    /// 标注态捕获失败时的用户可见反馈回调。草稿动作失败已由 performCapture 弹窗，本回调只在 annotationCapture 路径调用，避免重复弹窗；未设置时保持原有仅记日志行为。
    var onCaptureFailure: ((Error) -> Void)?
    /// 是否正显示区域草稿工具条（选区已定、**尚未**捕获）。
    private(set) var isShowingRegionDraft = false

    deinit {
        toastWorkItem?.cancel()
        if let gestureMonitor {
            NSEvent.removeMonitor(gestureMonitor)
        }
        if let overlayCancelObserver {
            NotificationCenter.default.removeObserver(overlayCancelObserver)
        }
    }

    func show(result: ScreenshotResult) {
        dismiss(reason: .superseded)

        let viewModel = ScreenshotPreviewViewModel(result: result)
        let view = ScreenshotPreviewView(
            viewModel: viewModel,
            onAction: { [weak self] action in
                self?.handle(action: action, result: result, viewModel: viewModel)
            }
        )

        let window = ScreenshotPreviewWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.previewWindowWidth, height: Self.previewWindowHeight),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.onEscape = { [weak self] in
            self?.dismiss(reason: .userEscape)
        }
        window.onGesture = { [weak self] gesture in
            self?.handleGesture(gesture, result: result, viewModel: viewModel)
        }
        window.onGesture = { [weak self] gesture in
            self?.handleGesture(gesture, result: result, viewModel: viewModel)
        }
        window.contentView = NSHostingView(rootView: view)
        position(window: window, for: result)
        window.makeKeyAndOrderFront(nil)
        installGestureMonitor(result: result, viewModel: viewModel)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
        installGestureMonitor(result: result, viewModel: viewModel)
        logger.info("Screenshot preview shown for \(result.width)x\(result.height) capture")
    }

    /// Shows the region actions while the locked selection remains in place.
    ///
    /// 返回新建的视图模型：草稿态动作需要把同一个视图模型交给
    /// `handle(action:result:viewModel:)` 继续走既有动作路径。
    @discardableResult
    func showRegion(
        result: ScreenshotResult,
        selection: RegionCaptureSelection,
        onDismiss: @escaping () -> Void
    ) -> ScreenshotPreviewViewModel {
        dismiss(reason: .superseded)
        regionCleanup = onDismiss

        let viewModel = ScreenshotPreviewViewModel(result: result)
        let window = makeRegionToolbarWindow(
            globalRect: selection.globalRect,
            screenFrame: selection.screenFrame,
            stealsKey: true,
            selectedTool: nil
        )
        if let content = window.contentView as? RegionToolbarView {
            content.onAction = { [weak self, weak viewModel] action in
                guard let self, let viewModel else { return }
                self.handle(action: action, result: result, viewModel: viewModel)
            }
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
        logger.info("Region screenshot toolbar shown below locked selection")
        return viewModel
    }

    // MARK: - Region toolbar: draft (deferred capture)

    /// 区域「草稿」工具条：选区已定但**尚未捕获**，用户点动作时才按需抓屏。
    ///
    /// 与 `showRegion` 的区别只有两点：没有现成的 `ScreenshotResult`，且窗口**不夺 key**
    /// ——会话仍在进行，活动叠层必须继续持有键盘（方向键微调、`Tab` 辅助线、`Enter`
    /// 确认、`P` / `⌘S` 预设全部依赖它）。
    ///
    /// 重复调用（方向键微调后）只更新位置与捕获闭包，不重建窗口，避免闪烁。
    ///
    /// `annotationHost` 提供「在选区上原地标注」的实现（由截图会话侧的叠层提供）。
    /// 没有它时（单测/无叠层宿主）`.annotate` 行为保持老样子：懒捕获后弹出编辑器。
    ///
    /// `annotationCapture` 是原地标注专用的捕获：**不得**隐藏叠层、**不得**结束会话
    /// （选区与压暗层必须原样留在屏幕上）。缺省时退回 `capture`。
    func showRegionDraft(
        globalRect: NSRect,
        screenFrame: NSRect,
        capture: @escaping () async throws -> ScreenshotResult,
        annotationCapture: (() async throws -> ScreenshotResult)? = nil,
        onDismiss: @escaping () -> Void,
        annotationHost: RegionAnnotationHost? = nil
    ) {
        self.annotationHost = annotationHost
        // 标注进行中再次进来（会话侧任何重同步）绝不能换掉标注捕获：
        // 换掉之后下一次点复制会走「隐藏叠层 + 结束会话」的老闭包。
        if !(annotationHost?.isAnnotating == true) {
            self.annotationCapture = annotationCapture
        }
        // 已在草稿态：只更新位置与捕获闭包（微调后的选区由最新的闭包负责捕获），
        // 不重建窗口，避免闪烁。
        if isShowingRegionDraft, let window {
            draftCapture = capture
            window.setFrame(
                ScreenshotGeometry.toolbarFrame(
                    selection: globalRect,
                    toolbarSize: regionToolbarSize,
                    screenFrame: screenFrame
                ),
                display: true
            )
            return
        }

        // 先收掉上一块（`dismiss` 会清空草稿态字段），**之后**再写入本次的闭包，
        // 否则刚写入就被清掉——表现是点工具条任何按钮都毫无反应。
        dismiss(reason: .superseded)
        draftCapture = capture
        isShowingRegionDraft = true
        regionCleanup = onDismiss

        let window = makeRegionToolbarWindow(
            globalRect: globalRect,
            screenFrame: screenFrame,
            stealsKey: false,
            selectedTool: nil
        )
        // 只上屏、不 makeKey：见 `makeRegionToolbarWindow` 里对 `stealsKey` 的说明。
        window.orderFrontRegardless()
        self.window = window
        logger.info("Region draft toolbar shown; capture deferred until an action")
    }

    /// 收起区域草稿工具条（选区已失效，例如显示器拓扑变化后重建叠层）。
    /// **不**结束会话：会话自身仍在 targeting 态继续。
    func dismissRegionDraft() {
        guard isShowingRegionDraft else { return }
        // 作废不是「用户放弃」，不该连带取消会话。
        regionCleanup = nil
        dismiss(reason: .superseded)
    }

    private func handleDraft(action: ScreenshotToolbarAction) {
        // 标注已在进行：切工具只换高亮与光标；其余动作照走（结果带上标注一起合成）。
        if annotationHost?.isAnnotating == true {
            if case .annotate(let tool) = action {
                selectAnnotationTool(tool)
                return
            }
            Task { @MainActor in
                await self.performAnnotatedAction(action)
            }
            return
        }
        switch action {
        case .cancel, .dismiss:
            // 放弃工具条 = 放弃这次框选：结束会话（收尾闭包由调用方提供）。
            dismiss(reason: .cancel)
        case .annotate(let tool):
            // 点标注工具 = 在选区上原地编辑，**不**换窗口、**不**动叠层外观。
            Task { @MainActor in
                await self.performDraftAnnotation(tool: tool)
            }
        default:
            Task { @MainActor in
                await self.performDraftAction(action)
            }
        }
    }

    /// 原地标注的文字/提示框输入面板。
    ///
    /// 它挂在**工具条窗口**上而不是叠层上：叠层是 `.screenSaver` 层级、且正在被编辑，
    /// 在上面挂 sheet 会把选区状态搅乱；工具条是普通浮动窗口，回车即提交。
    func requestAnnotationTextInput(completion: @escaping (String?) -> Void) {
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

        let finish: (NSApplication.ModalResponse) -> Void = { response in
            completion(response == .alertFirstButtonReturn ? textField.stringValue : nil)
        }
        if let window {
            alert.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(alert.runModal())
        }
    }

    /// 标注态动作：先让叠层压暗层离场（否则会被拍进「复制/保存」的位图），
    /// 再把标注形状合成到已捕获的原始位图上，最后复用既有的复制/保存/贴图路径。
    private func performAnnotatedAction(_ action: ScreenshotToolbarAction) async {
        guard let host = annotationHost else {
            await performDraftAction(action)
            return
        }
        guard let capture = annotationCapture ?? draftCapture else { return }
        let shapes = host.annotationShapes
        let regionSize = host.annotationRegionSize

        host.prepareForAnnotationCapture()
        window?.orderOut(nil)

        do {
            let raw = try await capture()
            let flattened = InPlaceAnnotationFlattener.flatten(
                result: raw,
                shapes: shapes,
                regionSize: regionSize
            )
            // 形状已经烘进位图，叠层上的临时画布可以收了。
            host.finishAnnotation()
            draftCapture = nil
            isShowingRegionDraft = false
            draftSelectedTool = nil
            let resultViewModel = ScreenshotPreviewViewModel(result: flattened)
            handle(action: action, result: flattened, viewModel: resultViewModel)
        } catch {
            logger.error("Annotated action failed: \(error.localizedDescription, privacy: .public)")
            if annotationCapture != nil { onCaptureFailure?(error) }
            dismiss(reason: .action)
        }
    }

    /// 单测入口：工具条按钮的点击无法在测试宿主里合成，直接驱动同一段逻辑。
    func selectAnnotationToolForTesting(_ tool: AnnotationTool) {
        selectAnnotationTool(tool)
    }

    /// 单测入口：当前样式（颜色 / 线宽）。
    var annotationStyleForTesting: AnnotationStyle { annotationStyle }

    /// 单测入口：`performAnnotatedAction` 是私有实现细节，测试只关心它的外部效果。
    func performAnnotatedActionForTesting(_ action: ScreenshotToolbarAction) async {
        await performAnnotatedAction(action)
    }

    /// 已在标注态时选工具：只换工具与光标，不重复捕获、不重建工具条。
    private func selectAnnotationTool(_ tool: AnnotationTool) {
        draftSelectedTool = tool
        annotationHost?.updateAnnotationTool(tool, style: annotationStyle)
        // 工具条只重排高亮（窗口尺寸与位置都不变），样式面板跟着换工具。
        refreshDraftToolbarContent()
        if let selection = annotationSelection {
            showStylePalette(for: tool, selection: selection)
        }
    }

    /// 进入原地标注：懒捕获 → 把画面交给叠层 → 工具条留在原位并高亮选中工具。
    ///
    /// 关键顺序（每一步都对应一次用户可见的现象）：
    /// 1. 先隐藏放大镜 —— 它压在选区里会被 `CGDisplayCreateImage` 拍进位图；
    /// 2. 再让工具条让位 —— 同理，它是独立窗口；
    /// 3. 捕获完成、叠层仍在上屏（**不** `hideForCapture`、**不** `finish`）；
    /// 4. 叠层进入标注态、工具条重新上屏并贴着原位置。
    func performDraftAnnotation(tool: AnnotationTool) async {
        guard let annotationHost else {
            // 没有原地标注宿主（无叠层场景）：退回老路径，懒捕获后开编辑器。
            await performDraftAction(.annotate(tool))
            return
        }
        guard let capture = annotationCapture ?? draftCapture else { return }
        let wasSelected = tool

        annotationHost.prepareForAnnotationCapture()
        window?.orderOut(nil)
        // 摘掉草稿态字段，但保留 `regionCleanup`：标注期间会话仍在进行。
        draftCapture = nil
        isShowingRegionDraft = false

        do {
            let result = try await capture()
            guard let selection = result.regionSelection, let image = NSImage(data: result.imageData) else {
                dismiss(reason: .action)
                return
            }
            // 标注期间仍可再次点复制/保存：`draftCapture` 换成直接返回本次结果。
            draftCapture = { result }
            draftSelectedTool = wasSelected
            guard annotationHost.beginAnnotation(
                image: image,
                regionGlobal: selection.globalRect,
                tool: wasSelected,
                style: annotationStyle
            ) else {
                dismiss(reason: .action)
                return
            }
            isShowingRegionDraft = true
            showAnnotationToolbar(selection: selection, selectedTool: wasSelected)
            logger.info("In-place annotation active for the locked region")
        } catch {
            logger.error("Annotation capture failed: \(error.localizedDescription, privacy: .public)")
            if annotationCapture != nil { onCaptureFailure?(error) }
            dismiss(reason: .action)
        }
    }

    /// 标注态工具条：与草稿态同尺寸、同位置、同层级，只是复制/保存/贴图点击后
    /// 会把当前标注一起合成进结果。窗口不夺 key（叠层继续持有键盘）。
    private func showAnnotationToolbar(selection: RegionCaptureSelection, selectedTool: AnnotationTool) {
        draftSelectedTool = selectedTool
        // 工具条保持一行；颜色 / 粗细由贴着该按钮的样式面板展示。
        regionToolbarSize = RegionToolbarView.fittingSize(for: selectedTool)
        if let window {
            window.setFrame(
                ScreenshotGeometry.toolbarFrame(
                    selection: selection.globalRect,
                    toolbarSize: regionToolbarSize,
                    screenFrame: selection.screenFrame
                ),
                display: true
            )
            refreshDraftToolbarContent()
            window.orderFrontRegardless()
        } else {
            let window = makeRegionToolbarWindow(
                globalRect: selection.globalRect,
                screenFrame: selection.screenFrame,
                stealsKey: false,
                selectedTool: selectedTool
            )
            window.orderFrontRegardless()
            self.window = window
        }
        showStylePalette(for: selectedTool, selection: selection)
    }

    /// 草稿态动作：先按需捕获，再把「已捕获」的区域工具条换上去并执行同一动作，
    /// 从而复用 copy / save / pin / annotate 的既有路径（含标注编辑器与手势）。
    ///
    /// 非 private：工具条按钮的点击无法在单测宿主里合成（SwiftUI 手势需要真实事件流），
    /// 测试直接驱动这条链路，覆盖「点动作才抓屏」与失败收尾。
    func performDraftAction(_ action: ScreenshotToolbarAction) async {
        guard let capture = draftCapture else { return }
        // 捕获前先让出屏幕：工具条是独立窗口，若压在选区内会被 `CGDisplayCreateImage`
        // 一起拍进去（叠层已隐藏，但工具条不在叠层里）。
        window?.orderOut(nil)
        // 摘掉草稿态：`showRegion` 内部的 `dismiss(.superseded)` 不得再触发草稿的收尾
        // 闭包——那会去 cancel 一个已经结束的会话，重复广播取消。
        draftCapture = nil
        isShowingRegionDraft = false
        regionCleanup = nil

        do {
            let result = try await capture()
            guard let selection = result.regionSelection else {
                dismiss(reason: .action)
                return
            }
            let resultViewModel = showRegion(result: result, selection: selection) { }
            handle(action: action, result: result, viewModel: resultViewModel)
        } catch {
            // 捕获失败：错误提示与命令条恢复由捕获侧统一处理，这里只收掉工具条。
            logger.error("Deferred region capture failed: \(error.localizedDescription, privacy: .public)")
            dismiss(reason: .action)
        }
    }

    /// 区域工具条尺寸：**由内容决定**，建窗时记录、重定位时复用（两处必须一致，
    /// 否则工具条会与位置计算错位）。
    private(set) var regionToolbarSize = NSSize(width: 620, height: 64)

    /// 区域工具条窗口的公共构造。
    ///
    /// `stealsKey == false`（草稿态与标注态）时**禁止夺 key**：会话期间活动叠层必须保持
    /// key，否则方向键微调、`Tab` 辅助线、`Enter` 确认、`P` / `⌘S` 预设全部失效。
    ///
    /// 按钮用 AppKit 的 `NSButton`（见 `RegionToolbarView`）：SwiftUI `Button` 在非 key
    /// 窗口里不会触发动作，用户看到的正是「只有复制/贴图能用」。
    private func makeRegionToolbarWindow(
        globalRect: NSRect,
        screenFrame: NSRect,
        stealsKey: Bool,
        selectedTool: AnnotationTool?
    ) -> ScreenshotPreviewWindow {
        // 尺寸由按钮数量与「是否选中工具」推导：草稿态一行，选中工具后两行（样式行）。
        draftSelectedTool = selectedTool
        let size = RegionToolbarView.fittingSize(for: selectedTool)
        regionToolbarSize = size
        let window = ScreenshotPreviewWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.becomesKeyOnlyIfNeeded = !stealsKey
        window.onEscape = { [weak self] in
            self?.dismiss(reason: .userEscape)
        }
        window.contentView = makeRegionToolbarContent()
        window.setFrame(
            ScreenshotGeometry.toolbarFrame(
                selection: globalRect,
                toolbarSize: size,
                screenFrame: screenFrame
            ),
            display: true
        )
        return window
    }

    /// 区域工具条的内容视图（AppKit 按钮条），点击回调统一走 `handleDraft`。
    private func makeRegionToolbarContent() -> RegionToolbarView {
        let view = RegionToolbarView(
            frame: NSRect(origin: .zero, size: RegionToolbarView.fittingSize(for: draftSelectedTool))
        )
        view.onAction = { [weak self] action in
            self?.handleDraft(action: action)
        }
        view.updateSelection(selectedTool: draftSelectedTool)
        return view
    }

    /// 只替换工具条的内容（选中高亮），窗口实例、尺寸、位置一律不动。
    private func refreshDraftToolbarContent() {
        guard let view = window?.contentView as? RegionToolbarView else { return }
        view.updateSelection(selectedTool: draftSelectedTool)
    }

    /// 样式变更：草稿态只记住，标注态立即传给叠层（光标大小/颜色跟着变）。
    private func applyAnnotationStyle(_ style: AnnotationStyle) {
        annotationStyle = style
        stylePaletteView?.updateStyle(style)
        if let tool = draftSelectedTool {
            annotationHost?.updateAnnotationTool(tool, style: style)
        }
    }

    // MARK: - 样式面板（贴在选中工具下方）

    private var stylePaletteWindow: ScreenshotPreviewWindow?
    private var stylePaletteView: RegionStylePaletteView?
    /// 标注期锁定的选区；样式面板按它对齐到工具按钮并夹在屏内。
    private var annotationSelection: RegionCaptureSelection?

    /// 单测入口：样式面板视图 / 窗口。
    var stylePaletteViewForTesting: RegionStylePaletteView? { stylePaletteView }
    var stylePaletteWindowForTesting: NSWindow? { stylePaletteWindow }

    /// 在选中工具按钮的正下方展示颜色 / 粗细 / 大小 / 背景色；换工具时面板跟着换内容与位置。
    private func showStylePalette(for tool: AnnotationTool, selection: RegionCaptureSelection) {
        annotationSelection = selection
        let mode = tool.styleMode
        let view: RegionStylePaletteView
        if let existing = stylePaletteView, existing.mode == mode {
            existing.updateStyle(annotationStyle)
            view = existing
        } else {
            // 换形态会换掉视图：先把旧视图可能打开的系统颜色面板收掉。
            RegionStylePaletteView.closeSystemColorPanel()
            let fresh = RegionStylePaletteView(style: annotationStyle, mode: mode)
            fresh.onStyleChange = { [weak self] style in
                self?.applyAnnotationStyle(style)
            }
            stylePaletteView = fresh
            view = fresh
        }

        let size = RegionStylePaletteView.fittingSize(for: mode)
        let window: ScreenshotPreviewWindow
        if let existing = stylePaletteWindow {
            window = existing
        } else {
            let palette = ScreenshotPreviewWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            palette.isOpaque = false
            palette.backgroundColor = .clear
            palette.hasShadow = true
            palette.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
            palette.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            palette.isReleasedWhenClosed = false
            // 不夺 key：叠层继续持有键盘，方向键微调 / Enter / Esc 不受影响。
            palette.becomesKeyOnlyIfNeeded = true
            palette.onEscape = { [weak self] in
                self?.dismiss(reason: .userEscape)
            }
            stylePaletteWindow = palette
            window = palette
        }
        window.contentView = view
        window.setFrame(paletteFrame(for: tool, size: size, selection: selection), display: true)
        window.orderFrontRegardless()
    }

    private func paletteFrame(
        for tool: AnnotationTool,
        size: NSSize,
        selection: RegionCaptureSelection
    ) -> NSRect {
        let screen = selection.screenFrame
        let fallback = NSRect(
            x: selection.globalRect.midX - size.width / Self.paletteCenterDivisor,
            y: screen.minY + Self.paletteFallbackBottomOffset,
            width: size.width,
            height: size.height
        )
        guard let toolbar = window,
              let toolbarView = toolbar.contentView as? RegionToolbarView,
              let buttonFrame = toolbarView.buttonFrame(forTool: tool) else {
            return fallback
        }
        let buttonOnScreen = NSRect(
            x: toolbar.frame.minX + buttonFrame.minX,
            y: toolbar.frame.minY + buttonFrame.minY,
            width: buttonFrame.width,
            height: buttonFrame.height
        )
        var x = buttonOnScreen.minX
        var y = buttonOnScreen.minY - Self.paletteButtonGap - size.height
        if y < screen.minY + Self.paletteScreenEdgeMargin {
            // 下方放不下就翻到工具条上方，仍然贴着同一个按钮。
            y = buttonOnScreen.maxY + Self.paletteButtonGap
        }
        x = min(max(x, screen.minX + Self.paletteScreenEdgeMargin), screen.maxX - size.width - Self.paletteScreenEdgeMargin)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func hideStylePalette() {
        stylePaletteWindow?.orderOut(nil)
        RegionStylePaletteView.closeSystemColorPanel()
    }

    private enum DismissReason {
        case userEscape, action, cancel, superseded
    }

    private func dismiss(reason: DismissReason) {
        removeGestureMonitor()
        toastWorkItem?.cancel()
        toastWorkItem = nil
        annotationWindow?.close()
        annotationWindow = nil
        hideStylePalette()
        stylePaletteWindow = nil
        stylePaletteView = nil
        annotationSelection = nil
        draftCapture = nil
        isShowingRegionDraft = false
        if let window {
            window.orderOut(nil)
            logger.debug("Screenshot preview dismissed (reason: \(String(describing: reason)))")
        }
        window = nil
        let cleanup = regionCleanup
        regionCleanup = nil
        cleanup?()
    }

    private func position(window: NSWindow, for result: ScreenshotResult) {
        guard let screen = NSScreen.main else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        let maxWidth = min(Self.positionedPreviewMaxWidth, visible.width - Self.positionedPreviewScreenInset)
        let maxHeight = min(Self.positionedPreviewMaxHeight, visible.height - Self.positionedPreviewScreenInset)
        let imageAspect = result.height > 0 ? CGFloat(result.width) / CGFloat(result.height) : Self.positionedPreviewFallbackAspectRatio
        let targetImageHeight = min(maxHeight - Self.positionedPreviewChromeHeight, max(Self.positionedPreviewMinImageHeight, maxWidth / max(imageAspect, Self.positionedPreviewMinAspectRatio)))
        let targetWidth = min(maxWidth, max(Self.positionedPreviewMinTargetWidth, targetImageHeight * imageAspect + Self.positionedPreviewHorizontalChromeWidth))
        let targetHeight = min(maxHeight, targetImageHeight + Self.positionedPreviewChromeHeight)
        let frame = NSRect(
            x: visible.midX - targetWidth / Self.positionedPreviewCenterDivisor,
            y: visible.midY - targetHeight / Self.positionedPreviewCenterDivisor,
            width: targetWidth,
            height: targetHeight
        )
        window.setFrame(frame, display: true)
    }

    // MARK: - Post-capture policy

    /// 保存成功后按策略再写一份到剪贴板（失败不影响保存结果，仅记录日志）。
    private func copyAfterSaveIfNeeded(_ pngData: Data) {
        guard postCapturePolicy.copiesToClipboardAfterSave else { return }
        do {
            try copyToPasteboard(pngData)
        } catch {
            logger.error("Post-save clipboard copy failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Gestures (Task 014/05)

    /// 安装全局鼠标监听（仅预览可见期间）。
    ///
    /// 只监听**其它应用**派发的鼠标事件：点在自己面板上的事件不会进来，
    /// 因此不存在与工具条按钮抢事件的歧义；而点在被截取画面上（或任意应用上）
    /// 的点击会被识别 —— 正是「对刚截到的画面下指令」的手感。
    private func installGestureMonitor(result: ScreenshotResult, viewModel: ScreenshotPreviewViewModel) {
        removeGestureMonitor()
        gestureMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseUp, .otherMouseUp, .rightMouseUp]
        ) { [weak self] event in
            Task { @MainActor in
                guard let self else { return }
                guard let gesture = ScreenshotGestureDispatcher.gesture(
                    eventType: event.type,
                    buttonNumber: event.buttonNumber,
                    clickCount: event.clickCount,
                    isOutsidePanel: true
                ) else { return }
                self.handleGesture(gesture, result: result, viewModel: viewModel)
            }
        }
    }

    private func removeGestureMonitor() {
        if let gestureMonitor {
            NSEvent.removeMonitor(gestureMonitor)
        }
        gestureMonitor = nil
    }

    /// 手势 → 动作。`.ignore`（默认）时什么都不做，事件已由系统交给目标应用，
    /// 本应用不做任何拦截。
    private func handleGesture(
        _ gesture: ScreenshotGesture,
        result: ScreenshotResult,
        viewModel: ScreenshotPreviewViewModel
    ) {
        switch ScreenshotGestureDispatcher.action(for: gesture, bindings: gestureBindings) {
        case .copyAndEnd:
            handle(action: .copy, result: result, viewModel: viewModel)
        case .save:
            handle(action: .save, result: result, viewModel: viewModel)
        case .pin:
            handle(action: .pin, result: result, viewModel: viewModel)
        case .ignore:
            break
        }
    }

    private func handle(action: ScreenshotToolbarAction, result: ScreenshotResult, viewModel: ScreenshotPreviewViewModel) {
        switch action {
        case .copy:
            do {
                try copyToPasteboard(result.imageData)
                if regionCleanup != nil {
                    dismiss(reason: .action)
                    return
                }
                viewModel.showToast(L10n.localized("screenshot.toast.copied"))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                    self?.dismiss(reason: .action)
                }
            } catch {
                logger.error("Screenshot copy failed: \(error.localizedDescription, privacy: .public)")
                viewModel.showToast(L10n.localized("screenshot.toast.copyFailed", error.localizedDescription))
            }
        case .save:
            do {
                let url = try saveImage(result.imageData, date: result.captureDate)
                copyAfterSaveIfNeeded(result.imageData)
                if regionCleanup != nil {
                    dismiss(reason: .action)
                    return
                }
                viewModel.showToast(L10n.localized("screenshot.toast.saved", url.deletingLastPathComponent().path))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    self?.dismiss(reason: .action)
                }
            } catch {
                logger.error("Screenshot save failed: \(error.localizedDescription, privacy: .public)")
                viewModel.showToast(L10n.localized("screenshot.toast.saveFailed", error.localizedDescription))
            }
        case .saveAs:
            guard let url = presentSavePanel(defaultDate: result.captureDate) else {
                return  // user cancelled the panel; keep preview open
            }
            do {
                try result.imageData.write(to: url, options: .atomic)
                logger.info("Screenshot saved via panel to \(url.path, privacy: .public)")
                if regionCleanup != nil {
                    dismiss(reason: .action)
                    return
                }
                viewModel.showToast(L10n.localized("screenshot.toast.saved", url.deletingLastPathComponent().path))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    self?.dismiss(reason: .action)
                }
            } catch {
                logger.error("Screenshot save-as failed: \(error.localizedDescription, privacy: .public)")
                viewModel.showToast(L10n.localized("screenshot.toast.saveFailed", error.localizedDescription))
            }
        case .pin:
            // Capture `viewModel` explicitly: it is a function parameter, not `self`.
            Task { @MainActor [weak self, viewModel] in
                guard let self else { return }
                do {
                    let outcome = try await self.completionCoordinator.perform(.pin, result: result)
                    if case .completed(.pinned) = outcome {
                        if self.regionCleanup != nil {
                            self.dismiss(reason: .action)
                        } else {
                            viewModel.showToast(L10n.localized("screenshot.toast.pinned"))
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                                self?.dismiss(reason: .action)
                            }
                        }
                    }
                } catch {
                    self.logger.error("Screenshot pin failed: \(error.localizedDescription, privacy: .public)")
                    viewModel.showToast(L10n.localized("screenshot.toast.pinFailed", error.localizedDescription))
                }
            }
        case .annotate(let tool):
            presentAnnotationEditor(
                result: result,
                viewModel: viewModel,
                selection: result.regionSelection,
                initialTool: tool
            )
        case .cancel:
            dismiss(reason: .cancel)
        case .dismiss:
            dismiss(reason: .userEscape)
        }
    }

    private func presentAnnotationEditor(
        result: ScreenshotResult,
        viewModel: ScreenshotPreviewViewModel,
        selection: RegionCaptureSelection?,
        initialTool: AnnotationTool
    ) {
        guard let image = NSImage(data: result.imageData) else {
            viewModel.showToast(L10n.localized("screenshot.preview.unavailable"))
            return
        }
        let startedFromRegion = regionCleanup != nil
        // Keep the overlay and its locked selection alive during annotation.
        // A region editor is placed directly over the selected rectangle, so the
        // user never experiences a jump to a detached, pinned-looking image.
        window?.orderOut(nil)
        let editor = AnnotationEditorWindow(
            image: image,
            captureDate: result.captureDate,
            presentationFrame: startedFromRegion ? selection?.globalRect : nil,
            initialTool: initialTool,
            colorValueOptions: colorValueOptions,
            onCopy: { [weak self] pngData in
                try self?.copyToPasteboard(pngData)
            },
            onSave: { [weak self] pngData, date in
                guard let self else { throw SnapVaultError.screenshotFailed(reason: L10n.localized("error.serviceDeallocated")) }
                return try self.saveImage(pngData, date: date)
            },
            onComplete: { [weak self, weak viewModel] completion in
                Task { @MainActor in
                    guard let self else { return }
                    self.annotationWindow = nil
                    switch completion {
                    case .copied:
                        viewModel?.showToast(L10n.localized("screenshot.toast.copied"))
                        self.dismiss(reason: .action)
                    case .saved(let url):
                        viewModel?.showToast(L10n.localized("screenshot.toast.saved", url.deletingLastPathComponent().path))
                        self.dismiss(reason: .action)
                    case .cancelled:
                        self.window?.makeKeyAndOrderFront(nil)
                        NSApp.activate(ignoringOtherApps: true)
                    case .failed(let message):
                        self.window?.makeKeyAndOrderFront(nil)
                        NSApp.activate(ignoringOtherApps: true)
                        viewModel?.showToast(message)
                    }
                }
            }
        )
        annotationWindow = editor
        editor.present()
        logger.info("Screenshot annotation editor opened")
    }

    private func copyToPasteboard(_ pngData: Data) throws {
        guard let image = NSImage(data: pngData), let tiff = image.tiffRepresentation else {
            throw SnapVaultError.screenshotFailed(reason: L10n.localized("error.pngConversionFailed"))
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(pngData, forType: .png)
        pasteboard.setData(tiff, forType: .tiff)
        logger.info("Screenshot copied to system pasteboard")
    }

    @discardableResult
    /// 按当前导出格式落盘（PNG 逐字节原样；JPEG 白底压平后重新编码）。
    private func saveImage(_ imageData: Data, date: Date) throws -> URL {
        let fileManager = FileManager.default
        let directory = configuredSaveDirectory()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let format = imageFormatProvider()
        let encoded = ScreenshotImageEncoder.encode(imageData, format: format)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        var url = directory.appendingPathComponent(
            "Screenshot \(formatter.string(from: date)).\(format.fileExtension)"
        )
        if fileManager.fileExists(atPath: url.path) {
            url = uniqueURL(baseURL: url)
        }
        try encoded.write(to: url, options: .atomic)
        logger.info("Screenshot saved to \(url.path, privacy: .public)")
        return url
    }

    /// P-05 / D-032: the user-configured screenshot directory, defaulting to
    /// `~/Desktop`. Read synchronously from Core Data so the save path is ready
    /// the moment the user hits ⌘S; falls back to `~/Desktop` on any failure.
    private func configuredSaveDirectory() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let fallback = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent("Desktop", isDirectory: true)

        let context = PersistenceController.shared.viewContext
        var stored: String?
        context.performAndWait {
            let request = CDAppSetting.fetchRequest()
            request.fetchLimit = 1
            request.predicate = NSPredicate(format: "key == %@", SettingKey.screenshotSaveDirectory.rawValue)
            stored = try? context.fetch(request).first?.value
        }
        guard let raw = stored?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return fallback
        }
        return URL(fileURLWithPath: (raw as NSString).expandingTildeInPath, isDirectory: true)
    }

    /// P-05: ⌥-click on Save presents an NSSavePanel seeded with the default
    /// directory and timestamped filename. Returns nil if the user cancels.
    private func presentSavePanel(defaultDate: Date) -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"

        let panel = NSSavePanel()
        panel.title = L10n.localized("screenshot.savePanel.title")
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.directoryURL = configuredSaveDirectory()
        panel.nameFieldStringValue = L10n.localized("screenshot.savePanel.filename", formatter.string(from: defaultDate))

        let response = panel.runModal()
        guard response == .OK, let url = panel.url else { return nil }
        return url
    }

    private func uniqueURL(baseURL: URL) -> URL {
        let directory = baseURL.deletingLastPathComponent()
        let basename = baseURL.deletingPathExtension().lastPathComponent
        let ext = baseURL.pathExtension
        for index in 2...999 {
            let candidate = directory.appendingPathComponent("\(basename) \(index).\(ext)")
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return baseURL
    }
}

// MARK: - Region Toolbar (AppKit)

/// 区域工具条（草稿态与已捕获态共用）：**AppKit 原生按钮条**。
///
/// 为什么不用 SwiftUI `Button`：区域工具条必须在截图会话进行中**不夺 key**——
/// 活动叠层要一直持着键盘（方向键微调、`Tab` 辅助线、`Enter` 确认、`P` / `⌘S` 预设）。
/// 而 SwiftUI 的 `Button` 在非 key 窗口里只把点击当作「激活窗口」吃掉，动作不触发：
/// 用户报告「除了复制/贴图，其他工具都不能用」，日志里能看到的正是
/// `acceptsFirstMouse asked` 之后什么都没有。`NSButton` 走的是同一条 AppKit
/// 鼠标追踪路径，非 key 窗口里的第一次点击就能直接触发 action。
///
/// 布局与外观延续原来的紧凑色带：17 个 30pt 图标按钮、4pt 间距、胶囊底。
final class RegionToolbarView: NSView {
    /// 工具条按钮：第一次点击就触发，即使窗口不是 key。
    private final class ToolbarButton: NSButton {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    var onAction: ((ScreenshotToolbarAction) -> Void)?

    private static let buttonSize: CGFloat = 30
    private static let spacing: CGFloat = JadeSpace.x1.value
    private static let padding: CGFloat = JadeSpace.x1.value
    private static let groupGap: CGFloat = JadeSpace.x2.value
    private static let dividerWidth: CGFloat = 1

    /// 选中高亮与胶囊底色：底色 0.22 与描边 0.55 同为 Jade 主色但透明度与角色不同，不合并；胶囊底色是窗口底色 0.82 半透明，盖在截图内容上仍可读，与样式面板的 0.94 不同，不合并。
    private static let selectedBackground: NSColor = JadeColor.primaryNS.withAlphaComponent(0.22)
    private static let selectedBorder: NSColor = JadeColor.primaryNS.withAlphaComponent(0.55)
    private static let pillFill: NSColor = NSColor.windowBackgroundColor.withAlphaComponent(0.82)

    /// 左侧：全部标注工具。
    static var toolActions: [ScreenshotToolbarAction] {
        AnnotationTool.toolbarTools.map { .annotate($0) }
    }

    /// 右侧：关闭 / 贴图 / 保存 / 复制（0.4.218 用户要求逆转原「复制 / 保存 / 贴图 / 关闭」）。
    static var actionActions: [ScreenshotToolbarAction] {
        [.cancel, .pin, .save, .copy]
    }

    /// 按钮顺序：工具在左、动作在右，中间一条竖线。
    static var actions: [ScreenshotToolbarAction] {
        toolActions + actionActions
    }

    /// 工具条始终只有一行；颜色 / 粗细由独立的样式面板贴在选中工具下方展示。
    static func fittingSize(for tool: AnnotationTool?) -> NSSize {
        let toolCount = CGFloat(toolActions.count)
        let actionCount = CGFloat(actionActions.count)
        let toolsWidth = toolCount * buttonSize + max(0, toolCount - 1) * spacing
        let actionsWidth = actionCount * buttonSize + max(0, actionCount - 1) * spacing
        let rawWidth = padding * 2 + toolsWidth + groupGap * 2 + dividerWidth + actionsWidth
        // 取偶数宽度：窗口位置会被 AppKit 取整，奇数宽度居中时会出现 0.5pt 偏移。
        let width = (rawWidth / 2).rounded(.up) * 2
        return NSSize(width: width, height: buttonSize + padding * 2)
    }

    static func fittingSize() -> NSSize { fittingSize(for: nil) }

    private var buttons: [NSButton] = []
    private var selectedTool: AnnotationTool? {
        didSet { updateActionSelection() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        buildMainRow()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateSelection(selectedTool: AnnotationTool?) {
        self.selectedTool = selectedTool
    }

    /// 某个工具按钮在工具条视图坐标系里的位置（样式面板据此对齐到按钮下方）。
    func buttonFrame(forTool tool: AnnotationTool) -> NSRect? {
        buttonFrame(for: .annotate(tool))
    }

    func buttonFrame(for action: ScreenshotToolbarAction) -> NSRect? {
        guard let index = Self.actions.firstIndex(of: action), buttons.indices.contains(index) else {
            return nil
        }
        return buttons[index].frame
    }

    // MARK: - 主行（左工具 / 右动作）

    private func buildMainRow() {
        var x = Self.padding
        let y = Self.padding

        for (index, action) in Self.toolActions.enumerated() {
            let button = makeActionButton(action, tag: index, x: x, y: y)
            addSubview(button)
            buttons.append(button)
            x += Self.buttonSize + Self.spacing
        }
        x -= Self.spacing
        x += Self.groupGap

        let divider = NSBox(frame: NSRect(
            x: x,
            y: Self.padding + 4,
            width: Self.dividerWidth,
            height: Self.buttonSize - 8
        ))
        divider.boxType = .separator
        addSubview(divider)
        x += Self.dividerWidth + Self.groupGap

        let toolCount = Self.toolActions.count
        for (index, action) in Self.actionActions.enumerated() {
            let button = makeActionButton(action, tag: toolCount + index, x: x, y: y)
            addSubview(button)
            buttons.append(button)
            x += Self.buttonSize + Self.spacing
        }

        updateActionSelection()
    }

    private func makeActionButton(
        _ action: ScreenshotToolbarAction,
        tag: Int,
        x: CGFloat,
        y: CGFloat
    ) -> NSButton {
        let button = ToolbarButton(frame: NSRect(x: x, y: y, width: Self.buttonSize, height: Self.buttonSize))
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.wantsLayer = true
        button.image = Self.icon(for: action)
        button.tag = tag
        button.target = self
        button.action = #selector(buttonClicked(_:))
        button.toolTip = Self.label(for: action)
        button.setAccessibilityLabel(Self.label(for: action))
        return button
    }

    @objc private func buttonClicked(_ sender: NSButton) {
        guard Self.actions.indices.contains(sender.tag) else { return }
        onAction?(Self.actions[sender.tag])
    }

    /// 选中工具高亮：底色 + 描边 + 主题色图标，和未选中的按钮一眼可分。
    private func updateActionSelection() {
        for (index, action) in Self.actions.enumerated() where index < buttons.count {
            let button = buttons[index]
            let isSelected: Bool
            if case .annotate(let tool) = action {
                isSelected = tool == selectedTool
            } else {
                isSelected = false
            }
            button.layer?.cornerRadius = JadeRadius.md.value
            button.layer?.backgroundColor = isSelected
                ? Self.selectedBackground.cgColor
                : NSColor.clear.cgColor
            button.layer?.borderWidth = isSelected ? 1 : 0
            button.layer?.borderColor = isSelected
                ? Self.selectedBorder.cgColor
                : NSColor.clear.cgColor
            button.contentTintColor = isSelected ? JadeColor.primaryNS : Self.tint(for: action)
        }
    }

    // MARK: - 单测入口

    var buttonCountForTesting: Int { buttons.count }
    func buttonForTesting(_ index: Int) -> NSButton? {
        buttons.indices.contains(index) ? buttons[index] : nil
    }

    // MARK: - Appearance

    private static func icon(for action: ScreenshotToolbarAction) -> NSImage? {
        let name: String
        switch action {
        case .copy: name = "doc.on.doc"
        case .save, .saveAs: name = "square.and.arrow.down"
        case .pin: name = "pin"
        case .annotate(let tool): name = tool.systemImage
        case .cancel, .dismiss: name = "xmark"
        }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        return image?.withSymbolConfiguration(configuration)
    }

    private static func label(for action: ScreenshotToolbarAction) -> String {
        switch action {
        case .copy: return L10n.localized("screenshot.toolbar.copy")
        case .save, .saveAs: return L10n.localized("screenshot.toolbar.save")
        case .pin: return L10n.localized("screenshot.toolbar.pin")
        case .annotate(let tool): return tool.displayName
        case .cancel, .dismiss: return L10n.localized("screenshot.toolbar.cancel")
        }
    }

    private static func tint(for action: ScreenshotToolbarAction) -> NSColor {
        switch action {
        case .cancel, .dismiss: return .systemRed
        default: return .labelColor
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                                xRadius: bounds.height / 2,
                                yRadius: bounds.height / 2)
        Self.pillFill.setFill()
        pill.fill()
        JadeColor.borderNS.setStroke()
        pill.lineWidth = 1
        pill.stroke()
    }
}

/// 选中工具后贴在**该工具按钮正下方**的样式面板（颜色 / 粗细 / 大小 / 背景色）。
///
/// 与工具条分开成窗：工具条保持一行、位置固定；面板按工具类型换内容并跟随按钮移动，
/// 不占工具条空间，也就不会把「点工具后才出现选项」变成整条工具条变形。
/// 选中工具后贴在**该工具按钮正下方**的样式面板（颜色 / 粗细 / 大小 / 字体字号 / 背景色）。
///
/// 与工具条分开成窗：工具条保持一行、位置固定；面板按工具类型换内容并跟随按钮移动。
final class RegionStylePaletteView: NSView {
    private final class PaletteButton: NSButton {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    var onStyleChange: ((AnnotationStyle) -> Void)?

    let mode: AnnotationStyleMode
    private(set) var style: AnnotationStyle

    private static let swatchSize: CGFloat = 16
    private static let swatchSpacing: CGFloat = 5
    private static let rowHeight: CGFloat = 18
    private static let panelPadding: CGFloat = 10
    private static let rowGap: CGFloat = 6
    private static let labelGap: CGFloat = 4
    private static let sizeWidth: CGFloat = 24
    private static let fontWidth: CGFloat = 30
    private static let textSizeWidth: CGFloat = 26

    /// 调色板小控件圆角：4pt，仅用于本面板内 16pt 色板与 18pt 高的粗细 / 字体 / 字号按钮；不并入 JadeRadius，最小档 sm=6 用在 16pt 色板上过圆，不并入 JadeSpace，那是间距档位，不是圆角。
    private static let paletteCornerRadius: CGFloat = 4

    /// 透明棋盘格单格尺寸：4pt，仅用于 checkerImage 的棋盘格绘制，两个对角格共用同一单格尺寸；不并入 JadeSpace，那是间距档位，不是图案尺寸。
    private static let checkerCellSize: CGFloat = 4

    /// 透明棋盘格图像尺寸：8pt，仅用于 checkerImage 的棋盘格图像整体尺寸，宽高同值；不并入 JadeSpace，那是间距档位，不是图案尺寸。
    private static let checkerImageSize: CGFloat = 8

    /// 色板类按钮默认描边：1pt 黑 0.25，本面板内自定义颜色按钮初始描边、色板按钮描边、未选中时的选择环三处同角色共用；选中时选择环改为 2pt 主色，不与选中描边合并，也不并入 Jade 边框色，那是面板外框。
    private static let defaultBorder: NSColor = NSColor.black.withAlphaComponent(0.25)

    /// 粗细按钮选中底色：Jade 主色 0.22，与工具条选中底色同值但属不同组件、不同按钮角色，不跨组件合并；与本面板选中描边（2pt 主色不透明）和默认描边黑 0.25 角色不同，不合并。
    private static let sizeSelectedBackground: NSColor = JadeColor.primaryNS.withAlphaComponent(0.22)

    /// 面板底色：窗口底色 0.94 半透明，盖在截图上仍可读；与工具条胶囊底色 0.82 不同，不合并；与 Jade 边框色（面板外框描边）角色不同，不合并。
    private static let panelFill: NSColor = NSColor.windowBackgroundColor.withAlphaComponent(0.94)

    /// 尺寸图标模板墨色：固定黑色，填充与描边在 sizeIcon 内同角色共用；图标 isTemplate = true，实际显示色由按钮 contentTintColor 决定，固定黑不是动态色，不并入 Jade 动态色，也不与带透明度的黑 0.25 默认描边合并。
    private static let sizeIconTemplate: NSColor = NSColor.black

    /// 透明棋盘格底色与对角格色：白色底 + 灰 0.78 对角格，固定画布对比色，用于透明背景示意，不并入 Jade 动态色；两者亮度角色不同，不合并。
    private static let checkerBase: NSColor = NSColor.white
    private static let checkerCell: NSColor = NSColor(white: 0.78, alpha: 1)

    private var colorButtons: [NSButton] = []
    private var backgroundButtons: [NSButton] = []
    private var sizeButtons: [NSButton] = []
    private var fontButtons: [NSButton] = []
    private var textSizeButtons: [NSButton] = []
    private var customColorButton: NSButton?
    private var eyedropperButton: NSButton?
    private var colorSampler: NSColorSampler?

    init(style: AnnotationStyle, mode: AnnotationStyleMode) {
        self.style = style
        self.mode = mode
        super.init(frame: NSRect(origin: .zero, size: Self.fittingSize(for: mode)))
        wantsLayer = true
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        // 只清 action/target，不关闭用户可能还开着的面板（会话结束由控制器统一关闭）。
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
    }

    static func fittingSize(for mode: AnnotationStyleMode) -> NSSize {
        switch mode {
        case .sizeOnlyBrush:
            return NSSize(width: sizeRowWidth + panelPadding * 2, height: panelPadding * 2 + rowHeight)
        case .line, .coloredBrush:
            return NSSize(
                width: max(colorRowWidth, sizeRowWidth) + panelPadding * 2,
                height: panelPadding * 2 + rowHeight * 2 + rowGap
            )
        case .text:
            let width = max(
                max(textColorRowWidth, backgroundRowWidthWithLabel),
                max(fontRowWidthWithLabel, sizeRowWidthWithLabel)
            )
            return NSSize(
                width: width + panelPadding * 2,
                height: panelPadding * 2 + rowHeight * 4 + rowGap * 3
            )
        }
    }

    func updateStyle(_ style: AnnotationStyle) {
        self.style = style
        updateSelection()
    }

    /// 关闭可能打开的系统颜色面板（会话结束时调用）。
    static func closeSystemColorPanel() {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.orderOut(nil)
    }

    // MARK: - Layout

    private func build() {
        switch mode {
        case .sizeOnlyBrush:
            let y = (bounds.height - Self.rowHeight) / 2
            _ = addSizeButtons(at: Self.panelPadding, y: y)

        case .line, .coloredBrush:
            let top = bounds.height - Self.panelPadding - Self.rowHeight
            let bottom = Self.panelPadding
            _ = addColorRow(at: Self.panelPadding, y: top)
            _ = addSizeButtons(at: Self.panelPadding, y: bottom)

        case .text:
            let padding = Self.panelPadding
            let row = Self.rowHeight + Self.rowGap
            let backgroundY = padding
            let fontY = backgroundY + row
            let textColorY = backgroundY + row * 2
            let sizeY = backgroundY + row * 3

            var x = addLabel(L10n.localized("annotation.style.textColor"), at: padding, y: textColorY)
            x += Self.labelGap
            _ = addColorRow(at: x, y: textColorY)

            var bx = addLabel(L10n.localized("annotation.style.backgroundColor"), at: padding, y: backgroundY)
            bx += Self.labelGap
            _ = addBackgroundSwatches(at: bx, y: backgroundY)

            var fx = addLabel(L10n.localized("annotation.style.font"), at: padding, y: fontY)
            fx += Self.labelGap
            _ = addFontButtons(at: fx, y: fontY)

            var sx = addLabel(L10n.localized("annotation.style.textSize"), at: padding, y: sizeY)
            sx += Self.labelGap
            _ = addTextSizeButtons(at: sx, y: sizeY)
        }
        updateSelection()
    }

    @discardableResult
    private func addLabel(_ text: String, at x: CGFloat, y: CGFloat) -> CGFloat {
        let label = NSTextField(labelWithString: text)
        label.font = JadeFont.appKitCaptionMedium
        label.textColor = .secondaryLabelColor
        label.sizeToFit()
        label.frame.origin = NSPoint(x: x, y: y + (Self.rowHeight - label.frame.height) / 2)
        addSubview(label)
        return x + label.frame.width
    }

    @discardableResult
    private func addColorRow(at x: CGFloat, y: CGFloat) -> CGFloat {
        var cursor = addColorSwatches(at: x, y: y)
        cursor += Self.swatchSpacing
        cursor = addCustomControls(at: cursor, y: y)
        return cursor
    }

    @discardableResult
    private func addColorSwatches(at x: CGFloat, y: CGFloat) -> CGFloat {
        var cursor = x
        for (index, color) in AnnotationColor.allCases.enumerated() {
            let button = makeSwatchButton(
                fill: color.nsColor,
                tag: index,
                action: #selector(colorClicked(_:)),
                tooltip: color.displayName,
                x: cursor,
                y: y
            )
            addSubview(button)
            colorButtons.append(button)
            cursor += Self.swatchSize + Self.swatchSpacing
        }
        return cursor - Self.swatchSpacing
    }

    @discardableResult
    private func addBackgroundSwatches(at x: CGFloat, y: CGFloat) -> CGFloat {
        var cursor = x
        for (index, background) in AnnotationBackground.allCases.enumerated() {
            let fill = background.nsColor ?? NSColor(patternImage: Self.checkerImage())
            let button = makeSwatchButton(
                fill: fill,
                tag: index,
                action: #selector(backgroundClicked(_:)),
                tooltip: background.displayName,
                x: cursor,
                y: y
            )
            addSubview(button)
            backgroundButtons.append(button)
            cursor += Self.swatchSize + Self.swatchSpacing
        }
        return cursor - Self.swatchSpacing
    }

    /// 自定义颜色（打开系统颜色面板，支持取色器与不透明度）+ 屏幕取色器。
    @discardableResult
    private func addCustomControls(at x: CGFloat, y: CGFloat) -> CGFloat {
        let custom = PaletteButton(frame: NSRect(x: x, y: y, width: Self.swatchSize, height: Self.swatchSize))
        custom.isBordered = false
        custom.bezelStyle = .regularSquare
        custom.wantsLayer = true
        custom.layer?.cornerRadius = Self.paletteCornerRadius
        custom.layer?.masksToBounds = true
        custom.layer?.borderWidth = 1
        custom.layer?.borderColor = Self.defaultBorder.cgColor
        custom.tag = -1
        custom.target = self
        custom.action = #selector(customColorClicked(_:))
        custom.toolTip = L10n.localized("annotation.color.custom")
        custom.setAccessibilityLabel(L10n.localized("annotation.color.custom"))
        custom.image = Self.symbolImage("paintpalette.fill", pointSize: 10)
        custom.imagePosition = .imageOnly
        addSubview(custom)
        customColorButton = custom

        let eyedropper = PaletteButton(frame: NSRect(
            x: custom.frame.maxX + Self.swatchSpacing,
            y: y,
            width: Self.swatchSize,
            height: Self.swatchSize
        ))
        eyedropper.isBordered = false
        eyedropper.bezelStyle = .regularSquare
        eyedropper.wantsLayer = true
        eyedropper.layer?.cornerRadius = Self.paletteCornerRadius
        eyedropper.image = Self.symbolImage("eyedropper", pointSize: 11)
        eyedropper.imagePosition = .imageOnly
        eyedropper.contentTintColor = .labelColor
        eyedropper.toolTip = L10n.localized("annotation.color.picker")
        eyedropper.setAccessibilityLabel(L10n.localized("annotation.color.picker"))
        eyedropper.target = self
        eyedropper.action = #selector(eyedropperClicked(_:))
        addSubview(eyedropper)
        eyedropperButton = eyedropper
        return eyedropper.frame.maxX
    }

    private func makeSwatchButton(
        fill: NSColor,
        tag: Int,
        action: Selector,
        tooltip: String,
        x: CGFloat,
        y: CGFloat
    ) -> NSButton {
        let button = PaletteButton(frame: NSRect(x: x, y: y, width: Self.swatchSize, height: Self.swatchSize))
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.title = ""
        button.wantsLayer = true
        button.layer?.backgroundColor = fill.cgColor
        button.layer?.cornerRadius = Self.paletteCornerRadius
        button.layer?.masksToBounds = true
        button.layer?.borderWidth = 1
        button.layer?.borderColor = Self.defaultBorder.cgColor
        button.tag = tag
        button.target = self
        button.action = action
        button.toolTip = tooltip
        button.setAccessibilityLabel(tooltip)
        return button
    }

    /// 粗细 / 大小：用「不同粗细的线」或「不同大小的圆点」图标表示，不再用 S/M/L 文字。
    @discardableResult
    private func addSizeButtons(at x: CGFloat, y: CGFloat) -> CGFloat {
        var cursor = x
        for (index, width) in AnnotationLineWidth.allCases.enumerated() {
            let button = PaletteButton(frame: NSRect(x: cursor, y: y, width: Self.sizeWidth, height: Self.rowHeight))
            button.isBordered = false
            button.bezelStyle = .regularSquare
            button.title = ""
            button.image = Self.sizeIcon(for: width, mode: mode)
            button.imagePosition = .imageOnly
            button.wantsLayer = true
            button.layer?.cornerRadius = Self.paletteCornerRadius
            button.tag = index
            button.target = self
            button.action = #selector(sizeClicked(_:))
            button.toolTip = width.displayName
            button.setAccessibilityLabel(width.displayName)
            addSubview(button)
            sizeButtons.append(button)
            cursor += Self.sizeWidth + Self.swatchSpacing
        }
        return cursor - Self.swatchSpacing
    }

    @discardableResult
    private func addFontButtons(at x: CGFloat, y: CGFloat) -> CGFloat {
        var cursor = x
        for (index, font) in AnnotationTextFont.allCases.enumerated() {
            let button = PaletteButton(frame: NSRect(x: cursor, y: y, width: Self.fontWidth, height: Self.rowHeight))
            button.isBordered = false
            button.bezelStyle = .regularSquare
            button.attributedTitle = NSAttributedString(string: "Aa", attributes: [
                // 字号走 Jade 令牌：此前是裸 11pt，与同尺寸的 appKitSubheadMedium
                // 分属两条路径，改字阶时会漏掉这里。字体家族仍按样本变化。
                .font: font.font(ofSize: JadeFont.appKitSubheadMedium.pointSize, weight: .semibold),
                .foregroundColor: NSColor.labelColor
            ])
            button.wantsLayer = true
            button.layer?.cornerRadius = Self.paletteCornerRadius
            button.tag = index
            button.target = self
            button.action = #selector(fontClicked(_:))
            button.toolTip = font.displayName
            button.setAccessibilityLabel(font.displayName)
            addSubview(button)
            fontButtons.append(button)
            cursor += Self.fontWidth + Self.swatchSpacing
        }
        return cursor - Self.swatchSpacing
    }

    @discardableResult
    private func addTextSizeButtons(at x: CGFloat, y: CGFloat) -> CGFloat {
        let points: [CGFloat] = [11, 14, 18]
        var cursor = x
        for (index, size) in AnnotationTextSize.allCases.enumerated() {
            let button = PaletteButton(frame: NSRect(x: cursor, y: y, width: Self.textSizeWidth, height: Self.rowHeight))
            button.isBordered = false
            button.bezelStyle = .regularSquare
            let pointSize = points.indices.contains(index) ? points[index] : 14
            button.attributedTitle = NSAttributedString(string: "A", attributes: [
                .font: style.font(ofSize: pointSize, weight: .semibold),
                .foregroundColor: NSColor.labelColor
            ])
            button.wantsLayer = true
            button.layer?.cornerRadius = Self.paletteCornerRadius
            button.tag = index
            button.target = self
            button.action = #selector(textSizeClicked(_:))
            button.toolTip = size.displayName
            button.setAccessibilityLabel(size.displayName)
            addSubview(button)
            textSizeButtons.append(button)
            cursor += Self.textSizeWidth + Self.swatchSpacing
        }
        return cursor - Self.swatchSpacing
    }

    // MARK: - Actions

    @objc private func colorClicked(_ sender: NSButton) {
        let colors = AnnotationColor.allCases
        guard colors.indices.contains(sender.tag) else { return }
        style.color = colors[sender.tag]
        style.customColor = nil
        updateSelection()
        onStyleChange?(style)
    }

    @objc private func backgroundClicked(_ sender: NSButton) {
        let backgrounds = AnnotationBackground.allCases
        guard backgrounds.indices.contains(sender.tag) else { return }
        style.backgroundColor = backgrounds[sender.tag]
        updateSelection()
        onStyleChange?(style)
    }

    @objc private func sizeClicked(_ sender: NSButton) {
        let widths = AnnotationLineWidth.allCases
        guard widths.indices.contains(sender.tag) else { return }
        style.lineWidth = widths[sender.tag]
        updateSelection()
        onStyleChange?(style)
    }

    @objc private func fontClicked(_ sender: NSButton) {
        let fonts = AnnotationTextFont.allCases
        guard fonts.indices.contains(sender.tag) else { return }
        style.textFont = fonts[sender.tag]
        updateSelection()
        onStyleChange?(style)
    }

    @objc private func textSizeClicked(_ sender: NSButton) {
        let sizes = AnnotationTextSize.allCases
        guard sizes.indices.contains(sender.tag) else { return }
        style.textSize = sizes[sender.tag]
        updateSelection()
        onStyleChange?(style)
    }

    @objc private func customColorClicked(_ sender: NSButton) {
        let panel = NSColorPanel.shared
        panel.showsAlpha = true
        panel.color = style.customColor?.nsColor ?? style.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelChanged(_:)))
        panel.orderFront(nil)
    }

    @objc private func colorPanelChanged(_ sender: NSColorPanel) {
        guard let codable = CodableColor(nsColor: sender.color) else { return }
        style.customColor = codable
        updateSelection()
        onStyleChange?(style)
    }

    @objc private func eyedropperClicked(_ sender: NSButton) {
        let sampler = NSColorSampler()
        colorSampler = sampler
        sampler.show { [weak self] color in
            guard let self else { return }
            defer { self.colorSampler = nil }
            guard let color, let codable = CodableColor(nsColor: color) else { return }
            self.style.customColor = codable
            self.updateSelection()
            self.onStyleChange?(self.style)
        }
    }

    private func updateSelection() {
        for (index, color) in AnnotationColor.allCases.enumerated() where index < colorButtons.count {
            let selected = style.customColor == nil && color == style.color
            applySelectionRing(to: colorButtons[index], selected: selected)
        }
        for (index, background) in AnnotationBackground.allCases.enumerated() where index < backgroundButtons.count {
            applySelectionRing(to: backgroundButtons[index], selected: background == style.backgroundColor)
        }
        if let customColorButton {
            let custom = style.customColor?.nsColor
            customColorButton.layer?.backgroundColor = (custom ?? NSColor.controlBackgroundColor).cgColor
            customColorButton.image = custom == nil ? Self.symbolImage("paintpalette.fill", pointSize: 10) : nil
            customColorButton.contentTintColor = custom == nil ? .labelColor : .clear
            applySelectionRing(to: customColorButton, selected: custom != nil)
        }
        for (index, width) in AnnotationLineWidth.allCases.enumerated() where index < sizeButtons.count {
            let selected = width == style.lineWidth
            sizeButtons[index].layer?.backgroundColor = selected
                ? Self.sizeSelectedBackground.cgColor
                : NSColor.clear.cgColor
            sizeButtons[index].contentTintColor = selected ? JadeColor.primaryNS : .labelColor
        }
        for (index, font) in AnnotationTextFont.allCases.enumerated() where index < fontButtons.count {
            applySelectionRing(to: fontButtons[index], selected: font == style.textFont)
        }
        for (index, size) in AnnotationTextSize.allCases.enumerated() where index < textSizeButtons.count {
            applySelectionRing(to: textSizeButtons[index], selected: size == style.textSize)
        }
    }

    private func applySelectionRing(to button: NSButton, selected: Bool) {
        button.layer?.borderWidth = selected ? 2 : 1
        button.layer?.borderColor = selected
            ? JadeColor.primaryNS.cgColor
            : Self.defaultBorder.cgColor
    }

    // MARK: - 单测入口

    var styleForTesting: AnnotationStyle { style }
    var modeForTesting: AnnotationStyleMode { mode }
    func colorButtonForTesting(_ index: Int) -> NSButton? {
        colorButtons.indices.contains(index) ? colorButtons[index] : nil
    }
    func backgroundButtonForTesting(_ index: Int) -> NSButton? {
        backgroundButtons.indices.contains(index) ? backgroundButtons[index] : nil
    }
    func sizeButtonForTesting(_ index: Int) -> NSButton? {
        sizeButtons.indices.contains(index) ? sizeButtons[index] : nil
    }
    func fontButtonForTesting(_ index: Int) -> NSButton? {
        fontButtons.indices.contains(index) ? fontButtons[index] : nil
    }
    func textSizeButtonForTesting(_ index: Int) -> NSButton? {
        textSizeButtons.indices.contains(index) ? textSizeButtons[index] : nil
    }
    var customColorButtonForTesting: NSButton? { customColorButton }
    var eyedropperButtonForTesting: NSButton? { eyedropperButton }

    // MARK: - Geometry / appearance

    private static var colorRowWidth: CGFloat {
        let count = CGFloat(AnnotationColor.allCases.count) + 2 // 自定义 + 取色器
        return count * swatchSize + (count - 1) * swatchSpacing
    }

    private static var backgroundRowWidth: CGFloat {
        let count = CGFloat(AnnotationBackground.allCases.count)
        return count * swatchSize + max(0, count - 1) * swatchSpacing
    }

    private static var sizeRowWidth: CGFloat {
        let count = CGFloat(AnnotationLineWidth.allCases.count)
        return count * sizeWidth + max(0, count - 1) * swatchSpacing
    }

    private static var fontRowWidth: CGFloat {
        let count = CGFloat(AnnotationTextFont.allCases.count)
        return count * fontWidth + max(0, count - 1) * swatchSpacing
    }

    private static var textSizeRowWidth: CGFloat {
        let count = CGFloat(AnnotationTextSize.allCases.count)
        return count * textSizeWidth + max(0, count - 1) * swatchSpacing
    }

    private static var textColorRowWidth: CGFloat {
        labelWidth("annotation.style.textColor") + labelGap + colorRowWidth
    }

    private static var backgroundRowWidthWithLabel: CGFloat {
        labelWidth("annotation.style.backgroundColor") + labelGap + backgroundRowWidth
    }

    private static var fontRowWidthWithLabel: CGFloat {
        labelWidth("annotation.style.font") + labelGap + fontRowWidth
    }

    private static var sizeRowWidthWithLabel: CGFloat {
        labelWidth("annotation.style.textSize") + labelGap + textSizeRowWidth
    }

    private static func labelWidth(_ key: String) -> CGFloat {
        (L10n.localized(key) as NSString).size(withAttributes: [
            .font: JadeFont.appKitCaptionMedium
        ]).width
    }

    private static func symbolImage(_ name: String, pointSize: CGFloat) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
    }

    private static func sizeIcon(for width: AnnotationLineWidth, mode: AnnotationStyleMode) -> NSImage {
        let size = NSSize(width: sizeWidth, height: rowHeight)
        let image = NSImage(size: size)
        image.lockFocus()
        Self.sizeIconTemplate.setFill()
        Self.sizeIconTemplate.setStroke()
        switch mode {
        case .line:
            let thickness: CGFloat = width == .thin ? 2 : (width == .medium ? 4 : 7)
            let path = NSBezierPath()
            path.lineWidth = thickness
            path.lineCapStyle = .round
            path.move(to: NSPoint(x: 3, y: size.height / 2))
            path.line(to: NSPoint(x: size.width - 3, y: size.height / 2))
            path.stroke()
        default:
            let diameter: CGFloat = width == .thin ? 5 : (width == .medium ? 10 : 15)
            let rect = NSRect(
                x: (size.width - diameter) / 2,
                y: (size.height - diameter) / 2,
                width: diameter,
                height: diameter
            )
            NSBezierPath(ovalIn: rect).fill()
        }
        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    private static func checkerImage() -> NSImage {
        let size = NSSize(width: Self.checkerImageSize, height: Self.checkerImageSize)
        let image = NSImage(size: size)
        image.lockFocus()
        Self.checkerBase.setFill()
        NSRect(origin: .zero, size: size).fill()
        Self.checkerCell.setFill()
        NSRect(x: 0, y: 0, width: Self.checkerCellSize, height: Self.checkerCellSize).fill()
        NSRect(x: Self.checkerCellSize, y: Self.checkerCellSize, width: Self.checkerCellSize, height: Self.checkerCellSize).fill()
        image.unlockFocus()
        return image
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let panel = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        Self.panelFill.setFill()
        panel.fill()
        JadeColor.borderNS.setStroke()
        panel.lineWidth = 1
        panel.stroke()
    }
}
// MARK: - Preview Window

final class ScreenshotPreviewWindow: NSPanel {
    var onEscape: (() -> Void)?
    /// Task 014/05：`Enter` / 小键盘 Enter。
    var onGesture: ((ScreenshotGesture) -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53:
            onEscape?()
        case 36, 76:
            onGesture?(.enter)
        default:
            super.keyDown(with: event)
        }
    }
}

// MARK: - Preview View Model

@MainActor
final class ScreenshotPreviewViewModel: ObservableObject {
    /// nil 表示「区域草稿」态：选区已定但尚未捕获，此时只有工具条与提示文案，
    /// 没有可预览的画面（捕获在用户点动作时才发生）。
    let result: ScreenshotResult?
    @Published var toastMessage: String?

    init(result: ScreenshotResult?) {
        self.result = result
    }

    func showToast(_ message: String) {
        toastMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }
}

// MARK: - SwiftUI Preview

private struct ScreenshotPreviewView: View {
    @ObservedObject var viewModel: ScreenshotPreviewViewModel
    let onAction: (ScreenshotToolbarAction) -> Void

    /// 预览画布底色不透明度：0.8，仅用于截图预览画布的黑色底衬；与 overlay 的 0.4 黑色遮罩角色不同，不合并。
    private static let canvasBackingOpacity: Double = 0.8

    /// 来源徽标底色不透明度：0.55，仅用于来源徽标胶囊的黑色衬底；与画布底 0.8 角色不同，不合并。
    private static let sourceBadgeBackgroundOpacity: Double = 0.55

    /// 来源徽标尺寸次级不透明度：0.75，仅用于徽标内尺寸文字以不透明度降级，与标签区分层级；与徽标底 0.55 角色不同，不合并。
    private static let sourceBadgeDimensionOpacity: Double = 0.75

    private var image: NSImage? {
        viewModel.result.flatMap { NSImage(data: $0.imageData) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Image canvas fills the panel; the toolbar floats above it.
            ZStack(alignment: .topLeading) {
                Color.black.opacity(Self.canvasBackingOpacity)  // P-05 canvas backing
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(JadeSpace.x6.value)
                } else {
                    Label(L10n.localized("screenshot.preview.unavailable"), systemImage: "exclamationmark.triangle")
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                sourceBadge
                    .padding(JadeSpace.x3.value)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(JadeMaterial.commandBar.material)
            .clipShape(JadeRadius.xxl.shape)
            .jadeShadow(.xl, radius: .xxl)

            floatingToolbar
                .padding(.bottom, JadeSpace.x6.value)

            if let toast = viewModel.toastMessage {
                // T-007: unified JadeToast. The preview is a standalone
                // NSHostingView, so render JadeToast directly (auto-dismiss is
                // handled by ScreenshotPreviewViewModel.showToast).
                JadeToast(toast, variant: .info)
                    .padding(.bottom, JadeSpace.x8.value * 2)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(minWidth: 520, minHeight: 380)
    }

    /// Non-interactive badge (top-left) showing the capture source type.
    /// 草稿态（尚无捕获结果）不显示。
    @ViewBuilder
    private var sourceBadge: some View {
        if let result = viewModel.result {
            HStack(spacing: JadeSpace.x1.value) {
                // 徽标内只用 medium 一种字重：图标 11pt、标签与尺寸 10pt，层级靠字号与尺寸的 0.75 不透明度区分，不再混用 semibold / medium / regular 三种字重。
                Image(systemName: iconName(for: result.sourceType))
                    .font(JadeFont.subhead)
                    .accessibilityHidden(true)
                Text(sourceLabel(for: result.sourceType))
                    .font(JadeFont.caption)
                Text("\(result.width)×\(result.height)")
                    .font(JadeFont.caption.monospaced())
                    .opacity(Self.sourceBadgeDimensionOpacity)
            }
            .foregroundColor(.white)
            .padding(.horizontal, JadeSpace.x3.value)
            .padding(.vertical, JadeSpace.x2.value)
            .background(Color.black.opacity(Self.sourceBadgeBackgroundOpacity), in: Capsule(style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    private var floatingToolbar: some View {
        HStack(spacing: JadeSpace.x1.value) {
            ToolbarButton(systemName: "doc.on.doc", label: L10n.localized("screenshot.toolbar.copy")) {
                onAction(.copy)
            }
            ToolbarButton(systemName: "square.and.arrow.down", label: L10n.localized("screenshot.toolbar.save")) {
                // ⌥-click → NSSavePanel; plain click → save to default directory.
                if NSEvent.modifierFlags.contains(.option) {
                    onAction(.saveAs)
                } else {
                    onAction(.save)
                }
            }
            ToolbarButton(systemName: "pin", label: L10n.localized("screenshot.toolbar.pin")) {
                onAction(.pin)
            }
            ToolbarButton(systemName: "pencil.tip", label: L10n.localized("screenshot.toolbar.annotate")) {
                onAction(.annotate(.rectangle))
            }
            ToolbarButton(systemName: "xmark", label: L10n.localized("screenshot.toolbar.cancel"), tint: JadeColor.danger) {
                onAction(.cancel)
            }
        }
        .padding(JadeSpace.x2.value)
        .background(JadeMaterial.pill.material, in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(JadeColor.border, lineWidth: 1))
        .jadeShadow(.md, radius: .xl)
    }

    private func iconName(for source: CaptureSource) -> String {
        switch source {
        case .region: return "crop"
        case .window: return "macwindow"
        case .screen: return "rectangle.inset.filled"
        }
    }

    private func sourceLabel(for source: CaptureSource) -> String {
        switch source {
        case .region: return L10n.localized("screenshot.source.region")
        case .window: return L10n.localized("screenshot.source.window")
        case .screen: return L10n.localized("screenshot.source.screen")
        }
    }
}

private struct ToolbarButton: View {
    let systemName: String
    let label: String
    var tint: Color? = nil
    /// 紧凑态：只画图标（选区旁的横条动作多、空间窄），名称走悬停说明与辅助功能标签。
    var isCompact: Bool = false
    /// 选中态：当前生效的工具用 Jade 底色与主色图标标出（唯一允许的视觉变化）。
    var isSelected: Bool = false
    let action: () -> Void

    /// 工具按钮选中底色不透明度：0.18，仅用于预览浮动工具栏按钮选中态的主色浅底；与选中描边角色不同，不合并。
    private static let selectedBackgroundOpacity: Double = 0.18

    /// 紧凑按钮边长：30pt，仅用于预览浮动工具栏紧凑态图标按钮的正方形尺寸；与标注工具栏磁贴 30pt 属于不同组件，角色不同，不合并；不并入 JadeSpace，那是间距档位，不是控件尺寸。
    private static let compactButtonSize: CGFloat = 30

    /// 带标签按钮宽度：72pt，仅用于预览浮动工具栏带标签按钮的宽度；与高度 40pt 角色不同，不合并。
    private static let labeledButtonWidth: CGFloat = 72

    /// 带标签按钮高度：40pt，仅用于预览浮动工具栏带标签按钮的高度；与宽度 72pt 角色不同，不合并。
    private static let labeledButtonHeight: CGFloat = 40

    /// 带标签按钮图标与标签间距：3pt，仅用于带标签按钮内图标与标签之间的垂直间距；不并入 JadeSpace，那是通用间距档位，不是该按钮内部的图标标签间距。
    private static let labeledStackSpacing: CGFloat = 3

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Group {
                if isCompact {
                    Image(systemName: systemName)
                        .font(JadeFont.toolbarIcon)
                        .frame(width: Self.compactButtonSize, height: Self.compactButtonSize)
                } else {
                    VStack(spacing: Self.labeledStackSpacing) {
                        Image(systemName: systemName)
                            .font(JadeFont.toolbarIconLabeled)
                        Text(label)
                            .font(JadeFont.caption)
                    }
                    .frame(width: Self.labeledButtonWidth, height: Self.labeledButtonHeight)
                }
            }
            .foregroundColor(isSelected ? JadeColor.primary : (tint ?? JadeColor.textPrimary))
            .background(
                JadeRadius.md.shape
                    .fill(isSelected
                          ? JadeColor.primary.opacity(Self.selectedBackgroundOpacity)
                          : (hovering ? JadeColor.surface3 : Color.clear))
            )
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(Text(label))
        .onHover { hovering = $0 }
    }
}
