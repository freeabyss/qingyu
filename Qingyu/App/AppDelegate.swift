import Cocoa
import SwiftUI
import os.log

/// AppKit lifecycle delegate. In v1.2 (T-006) this is reduced to lifecycle
/// callbacks plus first-run onboarding; all data bootstrap, service lifecycle
/// and window/status/command/screenshot management is delegated to
/// `AppContainer` and its controllers.
class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let logger = Logger.app

    /// Dependency injection root — owns services and window controllers.
    private let container = AppContainer()

    /// First-run onboarding window. It guides setup but never blocks product entry points.
    private var onboardingWindow: NSWindow?

    #if DEBUG
    /// 设计评审用：直接打开的标注编辑器（持有强引用，避免窗口立刻释放）。
    private var debugAnnotationWindow: AnnotationEditorWindow?
    #endif

    /// Whether the user completed the required first-run onboarding flow.
    private var isOnboardingCompleted = false

    /// Guards `startFullExperienceServices()` against double-start when the user
    /// re-opens onboarding from the menu and completes it again (v1.2.1 §3.5).
    private var hasStartedFullExperience = false

    /// Global shortcuts are product entry points, independent from whether the
    /// optional clipboard-monitoring lifecycle has started after onboarding.
    private var hasRegisteredGlobalShortcuts = false

    /// Records the app version whose downloaded `.dmg` was already cleaned up,
    /// so the cleanup runs at most once per installed version.
    private static let installerCleanupVersionKey = "installerCleanup.lastVersion"

    /// 屏幕录制授权翻转监视器：为系统「退出并重新打开」不重启的缺陷兜底
    /// （见 `ScreenRecordingGrantWatch`）。单测宿主与 UITest 下不启动。
    private var screenRecordingGrantMonitor: ScreenRecordingGrantMonitor?

    #if DEBUG
    /// Parsed UITest launch arguments. Non-nil only when at least one
    /// `--uitest-*` argument is present (review C-1).
    private var uitestSupport: UITestSupport?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.info("Qingyu launching")

        #if DEBUG
        let parsed = UITestSupport.parse()
        if parsed.isUITest {
            uitestSupport = parsed
            configureUITestDataDir(parsed)
            if parsed.mockScreenRecordingAuthorized || parsed.mockScreenRecordingDenied {
                container.setPermissionServiceForUITest(
                    UITestMockPermissionService(
                        screenRecordingAuthorized: parsed.mockScreenRecordingAuthorized
                    )
                )
            }
        }
        #endif

        container.bootstrapDataStack { [weak self] backupURL in
            self?.presentMigrationFallbackAlert(backupURL: backupURL)
        }

        #if DEBUG
        // Reset / mark onboarding AFTER bootstrapDataStack (store ready) but
        // BEFORE loadOnboardingCompletionState (review C-8).
        if let uitest = uitestSupport {
            if uitest.resetOnboarding {
                container.resetOnboardingState()
            }
            if uitest.markOnboardingCompleted {
                container.markOnboardingCompletedForUITest()
            }
        }
        #endif

        isOnboardingCompleted = container.loadOnboardingCompletionState()
        container.syncLaunchAtLoginPreference()

        // v1.2.1: 功能入口不再被 onboarding 门禁劫持（PRD §4.1）。
        // onboarding 仅在首启自动展示。
        container.statusItemController.onStartScreenshot = { [weak self] in
            self?.container.screenshotWindowController.startCapture()
        }
        container.statusItemController.install()
        setupGlobalShortcuts()

        // 向导关闭（FeatureGate.onboardingEnabled == false）时视同已完成：
        // 首启直接进入完整体验，权限引导改由完全磁盘访问启动弹窗承担。
        // 单测宿主例外：保持旧行为（不启服务、不弹引导窗）——宿主一旦
        // startFullExperienceServices 会同步登录项、起剪贴板轮询，FDA 引导窗的
        // runModal 更会直接卡死测试会话（实测 CaptureSessionControllerTests 崩溃重启）。
        #if DEBUG
        let runningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        let runningUnitTests = false
        #endif
        if isOnboardingCompleted || (!FeatureGate.onboardingEnabled && !runningUnitTests) {
            startFullExperienceServices()
            if !runningUnitTests {
                presentFullDiskAccessGuidanceIfNeeded()
            }
        } else {
            showOnboardingWindow()
        }

        container.updateService.setup()
        container.registerCommandObservers()
        cleanupDownloadedInstallersIfNeeded()

        // 系统「退出并重新打开」兜底（ScreenRecordingGrantWatch）。必须尽早启动：
        // 用户随时可能在系统设置里翻转屏幕录制开关，翻转后 ~1.5 s 就会收到系统的
        // quit AppleEvent，监视器必须在那之前完成首次采样并捕获翻转。
        #if DEBUG
        if uitestSupport == nil, !runningUnitTests {
            startScreenRecordingGrantMonitor()
        }
        #else
        startScreenRecordingGrantMonitor()
        #endif

        #if DEBUG
        if let uitest = uitestSupport, let action = uitest.validatedTriggerAction {
            // Defer trigger to next run-loop so launch setup completes first.
            DispatchQueue.main.async { [weak self] in
                self?.handleUITestTrigger(action)
            }
        }
        #endif

        #if DEBUG
        // 设计评审用：把真实窗口自绘成 PNG 后退出。
        //
        // 屏幕录制权限拿不到时 screencapture 只能得到 "could not create image from display"，
        // 而 TextField / Toggle / List 这些 AppKit 控件在 SwiftUI 的 ImageRenderer 里只能画成
        // 黄色占位块——两条路都看不到真实外观。让窗口自己把自己画出来，绕开屏幕录制，
        // 拿到的是真实布局与真实控件。仅 DEBUG 生效，且必须显式传参。
        // 放大字号变体：让 --uitest-large-text 真正生效。
        // 设计 token 用的是固定字号，不随系统字号变化；把这个因子调到 1.35，
        // 才能真的检验「放大字号下布局是否还站得住」。
        if uitestSupport?.largeText == true {
            JadeFont.scale = 1.35
        }

        // 深色评审：DEBUG 下强制 NSApp 外观，用来截深色模式下的真实窗口。
        // 系统级改外观会影响用户整台机器，不能这么做；per-app defaults 对 LSUIElement 应用无效。
        // --uitest-search-slow <seconds>：把搜索人为放慢，用来截「搜索中」状态。
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--uitest-search-slow"),
           index + 1 < ProcessInfo.processInfo.arguments.count,
           let seconds = TimeInterval(ProcessInfo.processInfo.arguments[index + 1]) {
            SearchPanelViewModel.debugSearchDelay = seconds
        }

        if ProcessInfo.processInfo.arguments.contains("--uitest-dark-appearance") {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }

        // --uitest-clipboard-disabled：强制「剪贴板已关闭」状态，用来评审禁用态。
        if ProcessInfo.processInfo.arguments.contains("--uitest-clipboard-disabled") {
            ClipboardListViewModel.debugForceClipboardDisabled = true
        }

        // --uitest-open-annotation：用一张生成的图片直接打开标注编辑器。
        // 真实入口在截图之后（需要屏幕录制授权），这条路径同样绕开它。
        if ProcessInfo.processInfo.arguments.contains("--uitest-open-annotation") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self, let image = Self.makeAnnotationSampleImage() else { return }
                let editor = AnnotationEditorWindow(
                    image: image,
                    captureDate: Date(),
                    initialTool: .rectangle,
                    onCopy: { _ in },
                    onSave: { _, _ in URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("annotation-sample.png") },
                    onComplete: { _ in }
                )
                self.debugAnnotationWindow = editor
                editor.present()
            }
        }

        // --uitest-open-pin：用一张生成的图片打开贴图窗口，用来评审贴图界面。
        // 真实入口依赖截图会话（需要屏幕录制授权），这条路径绕开它。
        if ProcessInfo.processInfo.arguments.contains("--uitest-open-pin") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self, let data = Self.makePinSampleImageData() else { return }
                _ = self.container.pinWindowController.present(payload: .image(data))
            }
        }


        // --uitest-open-pin-text：文本贴图（PRD 规定初始 420×280），
        // 图片贴图之外的另一种载荷，排版与最小尺寸需要单独看。
        if ProcessInfo.processInfo.arguments.contains("--uitest-open-pin-text") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                let sample = """
                第七轮设计评审：文本贴图
                · 初始尺寸 420×280
                · 长文本应正常换行，不裁切
                · 悬停时才出现缩放/透明度工具条
                """
                _ = self?.container.pinWindowController.present(payload: .text(sample))
            }
        }

        // --uitest-open-pin-color：颜色贴图（色值标签 + 半透明底垫）。
        if ProcessInfo.processInfo.arguments.contains("--uitest-open-pin-color") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                _ = self?.container.pinWindowController.present(
                    payload: .color(red: 74, green: 108, blue: 176)
                )
            }
        }

        // --uitest-dump-menu：把菜单栏菜单项与可用状态写进日志。
        // NSMenu 无法离屏截图，这是验证「菜单是否随插件启停变化」的唯一手段。
        if ProcessInfo.processInfo.arguments.contains("--uitest-dump-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.container.statusItemController.debugDumpMenu()
            }
        }

        if let path = Self.capturePNGPath() {
            // 截图期间抑制命令栏「失焦即关闭」：截图的 activate/makeKey
            // 会夺走命令栏 key 状态、把它关掉，导致「无窗口可截」。
            CommandBarController.debugSuppressResignClose = true
            // --uitest-force-row-hover：强制结果行显示悬停态，
            // 好在离屏截图里检查「隐藏此结果」按钮的位置与样式（真实悬停需鼠标）。
            if ProcessInfo.processInfo.arguments.contains("--uitest-force-row-hover") {
                CommandBarResultRow.debugForceHover = true
            }
            // --uitest-force-row-actions：强制剪贴板行的「按需动作」露出（删除等）。
            // 离屏截图无法制造真实鼠标悬停，没有它就验证不了这条路径。
            if ProcessInfo.processInfo.arguments.contains("--uitest-force-row-actions") {
                JadeListRow<EmptyView>.debugForceRevealsOnDemand = true
            }
            // --uitest-force-empty-reason <noMatch|noSources|allSourcesDisabled>
            // 强制命令栏空状态原因，用来核对三种空状态的文案与 CTA 指向。
            if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--uitest-force-empty-reason"),
               ProcessInfo.processInfo.arguments.indices.contains(index + 1) {
                let raw = ProcessInfo.processInfo.arguments[index + 1]
                switch raw {
                case "noMatch": SearchPanelViewModel.debugForceEmptyReason = .noMatch
                case "noSources": SearchPanelViewModel.debugForceEmptyReason = .noSources
                case "allSourcesDisabled": SearchPanelViewModel.debugForceEmptyReason = .allSourcesDisabled
                default: break
                }
            }
            let delay = Self.captureDelay()
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.captureFrontmostWindow(to: path)
            }
        }

        // --uitest-capture-live-png <path>：用 screencapture 截**真实合成像素**后退出。
        // cacheDisplay（--uitest-capture-png）渲染不出 behind-window 玻璃与材质，
        // 「玻璃化」验证曾经因此一路全绿、实际却是实心面板。截自己进程的窗口
        // 不需要屏幕录制权限，窗口级截图会把系统合成的玻璃（模糊/折射/边缘高光）一并截下。
        if let livePath = Self.captureLivePNGPath() {
            CommandBarController.debugSuppressResignClose = true
            let delay = Self.captureDelay()
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.captureLiveWindow(to: livePath)
            }
        }
        #endif

        logger.info("Qingyu launched successfully")
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.info("Qingyu terminating")
        container.stopRuntimeServices()
    }

    /// 系统「退出并重新打开」（屏幕录制授权）只退出、从不重新打开——统一日志实证
    /// （macOS 26.6，2026-12-07 13:56:34）：System Settings 的 quit AppleEvent 之后
    /// LaunchServices 零拉起尝试。授权翻转后窗口期内到来的退出请求，先 spawn
    /// `AppRelauncher` 的脱离 shell 再放行退出：shell 孤儿进程等本实例退净后才
    /// `open -n`，与退出由谁触发无关，重启必然发生。`AppRelauncher.isRelaunchScheduled`
    /// 一次性 guard 同时防住与本应用「重新启动清羽」按钮的重入双开。
    /// 终止链路不受影响：spawn 在 `applicationWillTerminate` 停服务之前同步完成。
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let monitor = screenRecordingGrantMonitor,
           ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(
               grantedAt: monitor.lastGrantDate,
               quitAt: Date()
           ) {
            logger.info("Quit requested within screen-recording grant window; scheduling self relaunch before exit")
            AppRelauncher.relaunch()
        }
        return .terminateNow
    }

    /// 启动授权翻转监视器（release 路径；DEBUG 下单测宿主与 UITest 不启动，
    /// 避免测试会话里起真实轮询定时器）。
    @MainActor
    private func startScreenRecordingGrantMonitor() {
        let monitor = ScreenRecordingGrantMonitor()
        monitor.start()
        screenRecordingGrantMonitor = monitor
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    // MARK: - Startup wiring

    @MainActor
    private func startFullExperienceServices() {
        // 幂等：菜单再次完成 onboarding 时不重复启动剪贴板监听 / 清理。
        guard !hasStartedFullExperience else { return }
        hasStartedFullExperience = true
        container.startFullExperienceServices()
    }

    /// Register global entry points as soon as the app launches. The onboarding
    /// flow may be dismissed or revisited at any time, so it must not suppress
    /// search, clipboard-history, or screenshot shortcuts.
    @MainActor
    private func setupGlobalShortcuts() {
        guard !hasRegisteredGlobalShortcuts else { return }

        #if DEBUG
        if uitestSupport?.skipShortcuts == true {
            logger.info("UITest: skipping global shortcut setup")
            return
        }
        #endif

        hasRegisteredGlobalShortcuts = true
        container.globalShortcutManager.setupShortcuts()
    }

    // MARK: - Onboarding

    @MainActor
    private func showOnboardingWindow() {
        // 向导已下线（FeatureGate）：所有入口（首启、--uitest-trigger openOnboarding）
        // 一律 no-op，代码保留待开关恢复。
        guard FeatureGate.onboardingEnabled else { return }
        guard onboardingWindow == nil else {
            onboardingWindow?.makeKeyAndOrderFront(nil)
            activateApp()
            return
        }

        let settingsService = SettingsService(persistence: .shared)

        #if DEBUG
        let viewModel: OnboardingViewModel
        if let uitest = uitestSupport,
           uitest.mockScreenRecordingAuthorized || uitest.mockScreenRecordingDenied
        {
            let mockPermission = UITestMockPermissionService(
                screenRecordingAuthorized: uitest.mockScreenRecordingAuthorized
            )
            viewModel = OnboardingViewModel(
                permissionService: mockPermission,
                settingsService: settingsService,
                onComplete: { [weak self] in
                    guard let self else { return }
                    self.isOnboardingCompleted = true
                    self.onboardingWindow?.close()
                    self.onboardingWindow = nil
                    self.startFullExperienceServices()
                }
            )
        } else {
            viewModel = OnboardingViewModel(
                settingsService: settingsService,
                onComplete: { [weak self] in
                    guard let self else { return }
                    self.isOnboardingCompleted = true
                    self.onboardingWindow?.close()
                    self.onboardingWindow = nil
                    self.startFullExperienceServices()
                }
            )
        }
        #else
        let viewModel = OnboardingViewModel(settingsService: settingsService, onComplete: { [weak self] in
            guard let self else { return }
            self.isOnboardingCompleted = true
            self.onboardingWindow?.close()
            self.onboardingWindow = nil
            self.startFullExperienceServices()
        })
        #endif
        let view = OnboardingView(viewModel: viewModel)
            .tint(JadeColor.primary) // 全局主色注入（Design Token T-004）
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 620),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        // 欢迎页包含权限说明和可缩放的系统字体；保留紧凑起始尺寸的同时，
        // 允许用户在较大字号或较窄屏幕下扩大窗口，不让 footer 被内容挤压。
        window.contentMinSize = NSSize(width: 720, height: 520)
        window.title = L10n.localized("onboarding.welcome.title")
        // 玻璃面板：窗口底透明，材质从整个窗口透出，圆角外不残留不透明底色。
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.center()
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.delegate = self  // v1.2.1: 关闭时清理 onboardingWindow 引用（防再次被困）
        onboardingWindow = window
        window.makeKeyAndOrderFront(nil)
        activateApp()
    }

    // MARK: - NSWindowDelegate

    /// 欢迎窗关闭（含标题栏红色关闭按钮）时清理引用。不改 `isOnboardingCompleted`
    /// ——从菜单主动打开并关闭不会改变已完成状态（AC-11）；下次经菜单入口重新进入
    /// 走全新创建路径，不会 `makeKeyAndOrderFront` 拉回僵尸窗口。
    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === onboardingWindow {
            onboardingWindow = nil
        }
    }

    // MARK: - Helpers

    #if DEBUG
    /// Redirects `PersistenceController.shared` and `DatabaseManager` to a
    /// temporary data directory for `--uitest-data-dir` data isolation.
    /// Must be called before `bootstrapDataStack` (design §5.4, review C-4).
    private func configureUITestDataDir(_ uitest: UITestSupport) {
        guard let dataDir = uitest.dataDirURL else { return }
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        let fileSystem = AssistantFileSystem(rootDirectory: dataDir)
        let persistence = PersistenceController(
            storeConfiguration: .persistent(storeURL: fileSystem.storeURL),
            fileSystem: fileSystem
        )
        PersistenceController.setDebugShared(persistence)
        DatabaseManager.setDebugDatabaseURL(dataDir.appendingPathComponent("assistant.db"))
        logger.info("UITest: data directory redirected to \(dataDir.path, privacy: .public)")
    }

    /// --uitest-capture-png <path>：取其后一个参数作为输出路径。
    private static func capturePNGPath() -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--uitest-capture-png"),
              index + 1 < args.count,
              !args[index + 1].hasPrefix("--") else { return nil }
        return args[index + 1]
    }

    /// --uitest-capture-live-png <path>：取其后一个参数作为输出路径（真实合成像素）。
    private static func captureLivePNGPath() -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--uitest-capture-live-png"),
              index + 1 < args.count,
              !args[index + 1].hasPrefix("--") else { return nil }
        return args[index + 1]
    }

    /// 用 `CGWindowListCreateImage` 截当前最大可见窗口的真实合成像素后退出。
    ///
    /// 与 `captureFrontmostWindow`（cacheDisplay 自绘）互补：玻璃/材质的模糊、折射、
    /// 边缘高光都由 WindowServer 合成，只有这条路截得到。截自己进程的窗口
    /// 不需要屏幕录制权限（`screencapture` CLI 会按调用方进程过 TCC，
    /// Debug 构建没有授权，实测被拒，所以走进程内 API）。
    @MainActor
    private func captureLiveWindow(to path: String, attempt: Int = 0) {
        let candidates = NSApp.windows.filter { window in
            guard window.isVisible, let view = window.contentView else { return false }
            return view.bounds.width >= 200 && view.bounds.height >= 40
        }
        guard let window = candidates.max(by: {
            $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
        }) else {
            guard attempt < 12 else {
                logger.error("UITest live capture: no visible window to capture")
                NSApp.terminate(nil)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.captureLiveWindow(to: path, attempt: attempt + 1)
            }
            return
        }

        // 先激活并置前：非活动窗口会被系统画成灰态，玻璃也会按失焦降级。
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            // screenBounds 传 .null = 以目标窗口自身 bounds 为准；
            // imageOption 带 .bestResolution 保证 Retina 下不糊。
            guard let image = CGWindowListCreateImage(
                .null,
                [.optionOnScreenOnly],
                CGWindowID(window.windowNumber),
                [.bestResolution]
            ) else {
                logger.error("UITest live capture: CGWindowListCreateImage returned nil")
                NSApp.terminate(nil)
                return
            }
            do {
                try FileManager.default.createDirectory(
                    at: URL(fileURLWithPath: path).deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let rep = NSBitmapImageRep(cgImage: image)
                guard let data = rep.representation(using: .png, properties: [:]) else {
                    logger.error("UITest live capture: PNG encoding failed")
                    NSApp.terminate(nil)
                    return
                }
                try data.write(to: URL(fileURLWithPath: path))
            } catch {
                logger.error("UITest live capture: \(error.localizedDescription)")
            }
            NSApp.terminate(nil)
        }
    }

    /// 把每个滚动文档单独画成 PNG（<base>-scrollN.png）。
    private static func captureScrollDocuments(in root: NSView, basePath: String) {
        var documents: [NSView] = []
        func walk(_ view: NSView) {
            if let clip = view as? NSClipView, let document = clip.documentView,
               document.bounds.width >= 200, document.bounds.height >= 200 {
                documents.append(document)
            }
            view.subviews.forEach(walk)
        }
        walk(root)

        let base = URL(fileURLWithPath: basePath).deletingPathExtension()
        for (index, document) in documents.enumerated() {
            guard let rep = document.bitmapImageRepForCachingDisplay(in: document.bounds) else { continue }
            document.effectiveAppearance.performAsCurrentDrawingAppearance {
                document.cacheDisplay(in: document.bounds, to: rep)
            }
            guard let data = rep.representation(using: .png, properties: [:]) else { continue }
            try? data.write(to: base.appendingPathExtension("scroll\(index).png"))
        }
    }

    /// 递归转储视图层级（类名 + frame），用于诊断「截图里某块区域是空白」。
    private static func describe(_ view: NSView, depth: Int) -> String {
        let indent = String(repeating: "  ", count: depth)
        let frame = NSStringFromRect(view.frame)
        var line = "\(indent)\(type(of: view)) \(frame) hidden=\(view.isHidden) alpha=\(view.alphaValue)\n"
        for subview in view.subviews {
            line += describe(subview, depth: depth + 1)
        }
        return line
    }

    /// --uitest-toast <text>：在剪贴板窗口里显示的 toast 文案。
    private static func toastMessageArgument() -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--uitest-toast"),
              index + 1 < args.count,
              !args[index + 1].hasPrefix("--") else { return nil }
        return args[index + 1]
    }

    /// --uitest-search-query <text>：命令栏查询串。
    private static func searchQueryArgument() -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--uitest-search-query"),
              index + 1 < args.count,
              !args[index + 1].hasPrefix("--") else { return nil }
        return args[index + 1]
    }

    /// --uitest-window-size 1000x700：截图前的窗口内容尺寸。
    private static func windowSizeArgument() -> NSSize? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--uitest-window-size"),
              index + 1 < args.count else { return nil }
        let parts = args[index + 1].lowercased().split(separator: "x")
        guard parts.count == 2,
              let width = Double(parts[0]),
              let height = Double(parts[1]) else { return nil }
        return NSSize(width: width, height: height)
    }

    /// --uitest-capture-delay <seconds>：截图前等待秒数，默认 1.5。
    private static func captureDelay() -> TimeInterval {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--uitest-capture-delay"),
              index + 1 < args.count,
              let value = TimeInterval(args[index + 1]) else { return 1.5 }
        return value
    }

    /// 生成一张用于贴图评审的示例图片（渐变 + 文字）。

    /// 设计评审用：生成一张带文字与色块的示例图片，供标注编辑器直接打开。
    /// 与 makePinSampleImageData 同一思路——绕开屏幕录制权限，单独评审标注界面。
    private static func makeAnnotationSampleImage() -> NSImage? {
        // --uitest-annotation-small：用更小的示例图把编辑器逼到最小宽度，
        // 用来检查顶部工具条在窄窗口下是否溢出。
        let isSmall = ProcessInfo.processInfo.arguments.contains("--uitest-annotation-small")
        let size = isSmall ? NSSize(width: 560, height: 380) : NSSize(width: 900, height: 600)
        let image = NSImage(size: size)
        image.lockFocus()
        defer { image.unlockFocus() }

        // 渐变底：让标注工具（矩形/箭头/文字）在真实明暗上都能看清。
        let gradient = NSGradient(colors: [
            NSColor(srgbRed: 0.24, green: 0.31, blue: 0.44, alpha: 1),
            NSColor(srgbRed: 0.47, green: 0.56, blue: 0.70, alpha: 1),
        ])
        gradient?.draw(in: NSRect(origin: .zero, size: size), angle: -90)

        let title = "标注编辑器 · Annotation Editor"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 26, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        title.draw(at: NSPoint(x: 48, y: size.height - 92), withAttributes: attributes)

        let body = "用左上工具栏绘制矩形、椭圆、箭头与文字；右侧调整颜色与线宽。"
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15),
            .foregroundColor: NSColor.white.withAlphaComponent(0.85),
        ]
        body.draw(at: NSPoint(x: 48, y: size.height - 130), withAttributes: bodyAttributes)

        NSColor.white.withAlphaComponent(0.16).setFill()
        NSBezierPath(roundedRect: NSRect(x: 48, y: 90, width: size.width - 96, height: 220), xRadius: 14, yRadius: 14).fill()

        return image
    }
    private static func makePinSampleImageData() -> Data? {
        let size = NSSize(width: 320, height: 200)
        let image = NSImage(size: size)
        image.lockFocus()
        let gradient = NSGradient(colors: [
            NSColor(srgbRed: 0.30, green: 0.39, blue: 0.53, alpha: 1),
            NSColor(srgbRed: 0.69, green: 0.77, blue: 0.87, alpha: 1)
        ])
        gradient?.draw(in: NSRect(origin: .zero, size: size), angle: -45)
        let text = "贴图预览 · Pin Preview" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let textSize = text.size(withAttributes: attributes)
        text.draw(
            at: NSPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2),
            withAttributes: attributes
        )
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    /// 把当前最大的可见窗口自绘为 PNG 并退出应用。
    ///
    /// 用 cacheDisplay(in:to:) 而不是截屏 API：它走视图自己的绘制路径，
    /// AppKit 控件（输入框、开关、侧栏列表）都会真实绘制出来。
    @MainActor
    private func captureFrontmostWindow(to path: String, attempt: Int = 0) {
        let candidates = NSApp.windows.filter { window in
            guard window.isVisible, let view = window.contentView else { return false }
            // 命令栏收起时只有 760×56，门槛放低才能截到它。
            return view.bounds.width >= 200 && view.bounds.height >= 40
        }
        guard let window = candidates.max(by: {
            $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
        }), let view = window.contentView else {
            // 窗口还没就绪就放弃，会得到「什么都没截到」的空结果；
            // 浮层（命令栏）尤其容易赶在窗口出现前被检查。重试几秒再放弃。
            guard attempt < 12 else {
                logger.error("UITest capture: no visible window to capture")
                NSApp.terminate(nil)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.captureFrontmostWindow(to: path, attempt: attempt + 1)
            }
            return
        }

        // --uitest-window-size WxH：截图前把窗口改成指定内容尺寸，
        // 用来验证大窗口下的布局（响应式一直只在最小尺寸上看过）。
        if let size = Self.windowSizeArgument() {
            window.setContentSize(size)
        }

        // 非活动窗口会把系统控件画成灰态（开关的强调色会退成灰），
        // 那样的图会让人误判成「开关关闭 / 按钮被禁用」。
        // 激活是异步的：先激活，等一个 run loop 周期后再画。
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.drawWindow(window, view: view, to: path)
        }
    }

    @MainActor
    private func drawWindow(_ window: NSWindow, view: NSView, to path: String) {
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else {
            logger.error("UITest capture: bitmap rep unavailable")
            NSApp.terminate(nil)
            return
        }
        // 必须在窗口自身外观下绘制：否则动态 NSColor（Jade 品牌色/语义色）会按
        // 浅色解析，深色截图里的开关、分段控件会显示成浅色模式的强调色。
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            view.cacheDisplay(in: bounds, to: rep)
        }
        guard let data = rep.representation(using: .png, properties: [:]) else {
            logger.error("UITest capture: PNG encoding failed")
            NSApp.terminate(nil)
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: URL(fileURLWithPath: path).deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: URL(fileURLWithPath: path))
            // 同时写一份 PDF：cacheDisplay 走的是屏幕绘制路径，某些图层可能被跳过；
            // dataWithPDF 走打印路径，两者对照就能区分「界面真的空白」和「截图方式漏画」。
            let pdfURL = URL(fileURLWithPath: path).deletingPathExtension().appendingPathExtension("pdf")
            try? view.dataWithPDF(inside: bounds).write(to: pdfURL)
            // 视图层级转储：空白区域到底是「没画」还是「根本没有这个视图」，
            // 只能靠 frames 判断。
            let dumpURL = URL(fileURLWithPath: path).deletingPathExtension().appendingPathExtension("txt")
            try? Self.describe(view, depth: 0).write(to: dumpURL, atomically: true, encoding: .utf8)

            // cacheDisplay 会跳过 PlatformContainer 里的滚动内容（窗口 PNG 里那块会显示为空白），
            // 但内容本身是存在的。逐个把滚动文档单独画出来，才能评审真实的设置页排版。
            Self.captureScrollDocuments(in: view, basePath: path)
            logger.info("UITest capture wrote \(path, privacy: .public)")
        } catch {
            logger.error("UITest capture write failed \(error.localizedDescription, privacy: .public)")
        }
        NSApp.terminate(nil)
    }

    /// Dispatches `--uitest-trigger <action>` to the corresponding controller,
    /// bypassing the status-item menu (design §5.5, cases.md §0.4).
    @MainActor
    private func handleUITestTrigger(_ action: UITestTriggerAction) {
        switch action {
        case .openSearch:
            container.commandBarController.show()
            // --uitest-search-query <text>：注入查询，截「有结果」的命令栏。
            if let query = Self.searchQueryArgument() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    self?.container.commandBarController.debugSetQuery(query)
                }
            }
        case .openClipboard:
            container.clipboardHistoryWindowController.show()
            // --uitest-toast <text>：在真实窗口里显示一条 toast，用来截取交互反馈。
            if let message = Self.toastMessageArgument() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    self?.container.clipboardHistoryWindowController
                        .debugShowToast(message, variant: .success)
                }
            }
            // --uitest-recording-paused：把窗口切到「暂停记录」态，用来截取该状态。
            if ProcessInfo.processInfo.arguments.contains("--uitest-recording-paused") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    self?.container.clipboardHistoryWindowController
                        .debugSetRecordingPaused(true)
                }
            }
        case .openSettings:
            container.settingsWindowController.show(route: .general)
        case .openClipboardSettings:
            container.settingsWindowController.show(route: .clipboard)
        case .openScreenshotSettings:
            container.settingsWindowController.show(route: .screenshot)
        case .openAbout:
            container.settingsWindowController.show(route: .about)
        case .openQuickLaunch:
            container.settingsWindowController.show(route: .quickLaunch)
        case .openOnboarding:
            showOnboardingWindow()
        case .startScreenshot:
            // 与 statusItemController.onStartScreenshot 闭包调用同一方法
            // （cases.md §0.4）；配合 --uitest-skip-screenshot-capture 仅测入口可达。
            container.screenshotWindowController.startCapture()
        }
    }
    #endif

    @MainActor
    private func presentMigrationFallbackAlert(backupURL: URL) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.localized("data.migration.failed.title")
        alert.informativeText = L10n.localized("data.migration.failed.message", backupURL.path)
        alert.addButton(withTitle: L10n.localized("data.migration.failed.reveal"))
        alert.addButton(withTitle: L10n.localized("data.migration.failed.dismiss"))
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([backupURL])
        }
    }

    private func activateApp() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - Full Disk Access guidance

    /// 启动时的完全磁盘访问引导：用一次系统级授权替代 桌面/文稿/下载 三张
    /// 逐文件夹 TCC 弹窗（用户明确要求的模式）。每版本最多问一次，已授权不问。
    ///
    /// 与屏幕录制的恢复弹窗（`ScreenshotWindowController.presentScreenRecordingGuidance`）
    /// 同一套按钮语义：去系统设置 → 授权后「重新启动清羽」让文件索引真正建起来 → 取消。
    /// 先落 per-version 标记再弹窗：即使用户点了取消，本版本也不再骚扰。
    @MainActor
    private func presentFullDiskAccessGuidanceIfNeeded() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let promptedThisVersion = UserDefaults.standard.string(forKey: Self.fullDiskAccessPromptVersionKey) == version
        guard FullDiskAccessGuidance.shouldPrompt(
            granted: PermissionService.hasFullDiskAccess(),
            promptedThisVersion: promptedThisVersion
        ) else { return }
        UserDefaults.standard.set(version, forKey: Self.fullDiskAccessPromptVersionKey)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.presentFullDiskAccessGuidanceAlert()
        }
    }

    private static let fullDiskAccessPromptVersionKey = "fullDiskAccessPrompt.lastVersion"

    @MainActor
    private func presentFullDiskAccessGuidanceAlert() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.localized("permission.fullDiskAccess.alert.title")

        var message = L10n.localized("permission.fullDiskAccess.alert.message")
        // 启动探测已让系统尝试把清羽登记进 FDA 列表（被拒的真实访问即申请），
        // 但条目是否真的出现因系统版本而异（macOS 26 未核实）；条目缺席时
        // 「+」手动添加需要定位本 App，路径必须随文案给出。
        message += "\n\n" + Bundle.main.bundleURL.path
        alert.informativeText = message

        alert.addButton(withTitle: L10n.localized("screenshot.permission.openSettings"))
        alert.addButton(withTitle: L10n.localized("screenshot.permission.relaunch"))
        alert.addButton(withTitle: L10n.localized("screenshot.permission.cancel"))
        alert.buttons.last?.keyEquivalent = "\u{1B}"

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            container.permissionService.openSystemSettings(for: .fullDiskAccess)
        case .alertSecondButtonReturn:
            // 与屏幕录制同款兜底：ad-hoc 构建且**此刻**仍未授权时，FDA 列表里只可能
            // 剩按旧代码哈希登记的失效条目，先清掉再重启，避免用户对着旧条目反复
            // 开关；用户若在弹窗挂着时已打开开关，此刻已读到授权，绝不清理。
            if ScreenRecordingRecovery.shouldResetTCCBeforeRelaunch(
                isCurrentlyAuthorized: PermissionService.hasFullDiskAccess(),
                signature: PermissionService.appSignatureStatus()
            ) {
                let bundleID = Bundle.main.bundleIdentifier ?? "com.freeabyss.qingyu"
                let succeeded = PermissionService.resetFullDiskAccessAuthorization(bundleID: bundleID)
                logger.info("FDA TCC reset before relaunch: \(succeeded, privacy: .public)")
            }
            AppRelauncher.relaunch()
        default:
            break
        }
    }

    // MARK: - Installer cleanup

    /// Moves our own downloaded installer (`.dmg`) to the Trash once the app is
    /// installed under `/Applications`. This implements the "安装完毕后自动删除
    /// 安装包" promise without ever hard-deleting user files: the archive is
    /// recycled, so it stays recoverable from the Trash.
    ///
    /// Guard rails: it only runs when the running bundle lives in
    /// `/Applications`, only touches files named `Qingyu-*.dmg`, and runs at
    /// most once per installed version.
    @MainActor
    private func cleanupDownloadedInstallersIfNeeded() {
        let appPath = Bundle.main.bundleURL.standardizedFileURL.path
        guard appPath.hasPrefix("/Applications/") else { return }

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        guard UserDefaults.standard.string(forKey: Self.installerCleanupVersionKey) != version else { return }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let searchDirectories = ["Downloads", "Desktop"].map { home.appendingPathComponent($0, isDirectory: true) }
        let removed = InstallerCleanup.removeDownloadedInstallers(in: searchDirectories) { url in
            NSWorkspace.shared.recycle([url], completionHandler: nil)
        }
        if !removed.isEmpty {
            logger.info("Installer cleanup recycled \(removed.count) archive(s): \(removed.map(\.lastPathComponent).joined(separator: ", "), privacy: .public)")
        }
        UserDefaults.standard.set(version, forKey: Self.installerCleanupVersionKey)
    }
}

/// Pure helpers for the post-install cleanup of the downloaded `.dmg`.
/// `AppDelegate` wires them to `NSWorkspace.recycle`; tests inject a recorder.
enum InstallerCleanup {
    /// Matches the installer file names produced by `scripts/package-release.sh`
    /// (`Qingyu-<version>.dmg`, `Qingyu-<version>-universal.dmg`, …).
    static func isOwnInstallerName(_ name: String) -> Bool {
        let lowercased = name.lowercased()
        return lowercased.hasPrefix("qingyu-") && lowercased.hasSuffix(".dmg")
    }

    /// Recycles every matching installer found in `searchDirectories` and
    /// returns the files handed to `recycle`. Missing directories are ignored.
    @discardableResult
    static func removeDownloadedInstallers(
        in searchDirectories: [URL],
        fileManager: FileManager = .default,
        recycle: (URL) -> Void
    ) -> [URL] {
        var removed: [URL] = []
        for directory in searchDirectories {
            guard let entries = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for url in entries where isOwnInstallerName(url.lastPathComponent) {
                recycle(url)
                removed.append(url)
            }
        }
        return removed
    }
}

/// 语言切换与权限生效共用的应用重启入口。
///
/// `AppleLanguages` 只在进程启动时被 `Bundle` 读一次，改语言无法热生效；屏幕录制
/// 授权在进程内被缓存，都要靠「拉起新实例 → 退出旧实例」完成。
///
/// **演进史（两代失败换来的时序结论）**：
/// - v1（0.4.212 前）：`NSWorkspace.openApplication` + completion handler 里无条件
///   `terminate`——注册被退出中断、错误被吞，「关了但没起来」。
/// - v2（0.4.212）：`/usr/bin/open -n` 直启，本实例 0.6s 后退出。`open` 虽是独立
///   进程，但它的 LaunchServices 注册仍与本实例的退出**并跑**；0.4.216 用户再次
///   报告「授权后没有成功重启」（无日志无崩溃报告，无法复盘，但并跑是仅剩的
///   可疑窗口）。
/// - v3（0.4.217）：`/bin/sh -c 'sleep N && exec open -n <bundle>'`。shell 完全脱离
///   本进程（孤儿后由 launchd 收养），**等本实例退干净之后**才触发 open——
///   启动注册与旧实例退出不再有重叠窗口，时序上无竞态可输。sleep 取
///   `respawnDelaySeconds`（> 退出宽限），`-n` 保留兜底（万一退出被 Core Data
///   保存拖长，宁可短暂双开也不要起不来）。0.4.223 起它还接到一条**新的调用方**：
///   系统屏幕录制「退出并重新打开」的 quit AppleEvent 在 `applicationShouldTerminate`
///   里同步 spawn shell 后直接放行退出（退出已在进行，无需宽限定时器）——该路径
///   系统侧从不重新打开，统一日志实证见 `ScreenRecordingGrantWatch`。
/// spawn 失败时保持本实例存活，绝不退出到「什么都没有」的死局。
/// （`applicationShouldTerminate` 里的 spawn 失败除外：退出已在进行，只能放行。）
@MainActor
enum AppRelauncher {
    /// spawn shell 之后、退出本实例之前的宽限。
    static let terminateGraceSeconds: TimeInterval = 0.6

    /// 新实例的启动延迟：必须**大于** `terminateGraceSeconds`，
    /// 保证 open 触发时本实例已退出（时序无竞态的核心约束）。
    static let respawnDelaySeconds: TimeInterval = 1.2

    /// 一次性保险：`relaunch()` 只允许生效一次。设置页的重启入口是普通按钮
    /// （非模态），退出宽限内连点两次会 spawn 两个 shell、各自 `open -n`，
    /// 直接双开菜单栏应用——第三次「重启异常」用户报告的形状。进程生命周期
    /// 内无需复位。
    static var isRelaunchScheduled = false

    /// 交给 `/bin/sh -c` 的重启命令。单引号包裹 bundle 路径（防空格），
    /// 引号内的单引号用 `'\''` 转义。
    static func relaunchShellCommand(bundlePath: String, delaySeconds: Double) -> String {
        let quoted = "'" + bundlePath.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return "sleep \(delaySeconds) && exec /usr/bin/open -n \(quoted)"
    }

    static func relaunch() {
        guard !isRelaunchScheduled else {
            Logger.app.info("Relaunch: already scheduled, ignoring duplicate request")
            return
        }
        isRelaunchScheduled = true

        let bundlePath = Bundle.main.bundleURL.path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", relaunchShellCommand(bundlePath: bundlePath, delaySeconds: respawnDelaySeconds)]

        do {
            try process.run()
            Logger.app.info("Relaunch: detached shell scheduled open(1) for \(bundlePath, privacy: .public) in \(respawnDelaySeconds, privacy: .public)s")
        } catch {
            // sh 都起不来属于系统级异常：保持本实例存活，让用户至少还能手动操作，
            // 绝不退出到死局。
            Logger.app.error("Relaunch: failed to spawn /bin/sh: \(error.localizedDescription, privacy: .public)")
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + terminateGraceSeconds) {
            NSApp.terminate(nil)
        }
    }
}
