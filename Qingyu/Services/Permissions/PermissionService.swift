import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import Security
import os.log

/// MVP permissions that must be granted before Assistant can enter the full experience.
enum PermissionKind: String, Codable, CaseIterable, Hashable {
    case screenRecording
    case accessibility
    /// 完全磁盘访问。用于替代逐文件夹的 TCC 弹窗（桌面/文稿/下载）：
    /// 文件搜索要索引这三个目录、截图默认保存到桌面，未授权完全磁盘访问时
    /// 每个目录都会单独弹系统授权窗；授权一次则全部静默（用户明确要求此模式）。
    case fullDiskAccess
}

enum PermissionStatus: String, Codable, Hashable {
    case authorized
    case denied
    case notDetermined
    case unknown

    var isAuthorized: Bool { self == .authorized }
}

protocol PermissionServiceProtocol {
    func status(for permission: PermissionKind) -> PermissionStatus
    func openSystemSettings(for permission: PermissionKind)
    func refreshStatuses() async -> [PermissionKind: PermissionStatus]

    /// 触发屏幕录制权限申请，会促使系统首次注册本 App 到 TCC 数据库并加入设置候选列表。
    /// - Returns: 当前是否已授权(`CGRequestScreenCaptureAccess()` 的直接返回值)。
    /// - Note: 首次调用会弹出系统权限 UI；必须在主线程调用。参见 Issue #3、v1.1.0 architecture §4.1。
    /// - Warning: **macOS 15 起本调用不再弹窗、也不再注册本 App**，详见
    ///   `ScreenRecordingConsentFlow`；截图入口应改用 `requestScreenRecordingAccess()`。
    @MainActor
    func requestScreenRecordingPrompt() -> Bool

    /// 触发系统的屏幕录制同意流程，并在用户回应后返回最终授权状态。
    ///
    /// 与 `requestScreenRecordingPrompt()` 的区别：后者只是一次性的老式申请，macOS 15 起
    /// 已被系统拒绝（不弹窗、不注册）；本方法补齐了「真的抓一次屏让系统弹同意窗」与
    /// 「等用户回应」两步，见 `ScreenRecordingConsentFlow`。
    ///
    /// - Returns: 用户回应（或超时）之后，本进程当前是否已获屏幕录制授权。
    /// - Note: 最多等 20 秒；等待期间取消所在 `Task`（用户再次触发入口）会立即返回。
    @MainActor
    func requestScreenRecordingAccess() async -> Bool

    /// 按需检查辅助功能权限（v1.2，PRD FR-ONBOARD-ACCESSIBILITY-ONDEMAND / AC-7）。
    ///
    /// Onboarding **不**触发辅助功能 TCC；仅当用户首次真正触发需要辅助功能的能力
    /// （如自动粘贴、模拟快捷键）时才调用本方法。若尚未授权，弹出说明 Alert，
    /// 用户可选择「打开系统设置」跳转到辅助功能设置页。
    ///
    /// - Returns: 当前辅助功能是否已授权（`AXIsProcessTrusted()`）。已授权时不弹 Alert 直接返回 true。
    @MainActor
    func onDemandAccessibilityCheck() -> Bool
}

// MARK: - App signature status

/// 本应用的代码签名状态。
///
/// 直接决定屏幕录制授权**能否跨构建保留**，因此是「明明授权了却仍提示未授权」
/// 的第一诊断项：
/// - 正式签名（开发者 ID / Apple 开发证书）：TCC 按 Team + Bundle ID 记录授权，
///   重新编译仍然有效；
/// - **ad-hoc 签名**（本地构建的默认结果）：TCC 只能按**代码哈希**记录身份，
///   每次重新编译都是「另一个 App」，旧授权立即失效 —— 而系统设置里那条旧条目
///   仍然显示为已授权，于是看起来就是「明明授权了却还说没授权」。
enum AppSignatureStatus: Equatable {
    case signed(teamIdentifier: String)
    case adhoc
    case unknown

    /// 是否为开发构建（ad-hoc），需要向用户解释「每次重新编译都要重新授权」。
    var isAdhoc: Bool { self == .adhoc }
}

/// 权限相关提示文案的纯逻辑（便于单测，不依赖真实签名）。
enum PermissionGuidance {
    /// 未授权且为 ad-hoc 构建时，额外展示的说明；正式签名下返回 nil。
    static func developmentSignatureNoteKey(for status: AppSignatureStatus) -> String? {
        status.isAdhoc ? "permission.adhocSignature.note" : nil
    }
}

/// 「用完全磁盘访问替代逐文件夹授权」的启动引导纯逻辑。
///
/// 用户诉求：不要为 桌面/文稿/下载 弹三张系统文件夹授权窗，像屏幕录制权限那样
/// 一次性引导授予完全磁盘访问。引导弹窗不能每次启动都骚扰——已授权不弹、
/// 本版本已问过不弹（与安装包清理同款的 per-version 一次性标记）。
enum FullDiskAccessGuidance {
    /// tccutil 的完全磁盘访问服务名（TCC 内部为 kTCCServiceSystemPolicyAllFiles）。
    static let tccService = "AllFiles"

    /// 是否应当弹引导窗。
    static func shouldPrompt(granted: Bool, promptedThisVersion: Bool) -> Bool {
        !granted && !promptedThisVersion
    }
}

/// 完全磁盘访问探测的系统调用面（可注入）。
///
/// 探测契约：对探测路径做一次**真实的只读 `open`**，成功后**立即 `close`**，
/// **不读任何内容**——结构里没有 read 绑定，读内容在编译期就不可能发生。
/// 默认绑定为真实 `open(2)`/`close(2)`；单测注入记录型替身，不触真实 TCC。
struct FullDiskAccessProbeIO {
    /// 打开探测路径；返回文件描述符，被拒（未授权时的 EPERM 等）返回 -1。
    var open: (_ path: String, _ flags: Int32) -> Int32 = { Darwin.open($0, $1) }
    /// 关闭探测打开的文件描述符。
    var close: (_ fd: Int32) -> Int32 = { Darwin.close($0) }
}

// MARK: - Screen-recording recovery

/// 屏幕录制权限未授予时的恢复流程。
///
/// 两个真实的失败模式决定了这里的按钮设计：
///
/// 1. **App 未注册进 TCC**：从未调用过 `CGRequestScreenCaptureAccess()` 的进程
///    不会出现在「系统设置 → 隐私与安全性 → 屏幕录制」列表里，用户根本无从授权，
///    表现就是「授权后一直提示没有授权」。因此调用方必须先触发一次系统申请。
/// 2. **授权判定被进程内缓存**：用户在系统设置里打开开关后，**当前运行实例**
///    通常仍读到旧的「未授权」，必须重启才生效。因此把「重新启动清羽」作为
///    一等操作给出，而不是只让用户自己去关掉重开。
enum ScreenRecordingRecovery {
    enum Action: CaseIterable {
        /// 打开系统设置的屏幕录制页。
        case openSystemSettings
        /// 重启清羽，让新授权生效。
        case relaunch
        case cancel

        var localizationKey: String {
            switch self {
            case .openSystemSettings: return "screenshot.permission.openSettings"
            case .relaunch: return "screenshot.permission.relaunch"
            case .cancel: return "screenshot.permission.cancel"
            }
        }
    }

    /// 展示给用户的操作顺序（即 NSAlert 的按钮顺序）：先给「去授权」，再给
    /// 「让授权生效」，最后才是取消。
    static let actions: [Action] = [.openSystemSettings, .relaunch, .cancel]

    /// 重启前是否应先清掉本应用在 TCC 里的登记。
    ///
    /// 只在两个条件同时成立时执行：当前构建**仍未授权**（说明系统设置里的
    /// 条目要么是旧构建的失效条目、要么压根没有，清掉不会误删有效授权），
    /// 且为 ad-hoc 签名（正式签名的授权按 Team 记录，不存在失效旧条目）。
    /// 屏幕录制与完全磁盘访问的重启兜底共用本决策，仅 `tccutil` 服务名不同
    /// （`ScreenCapture` / `AllFiles`）。
    ///
    /// 调用方必须在**点击重启的那一刻**重新读取授权状态——用户可能在弹窗
    /// 挂着的时候已经把开关打开了，此时绝不清理。
    static func shouldResetTCCBeforeRelaunch(isCurrentlyAuthorized: Bool, signature: AppSignatureStatus) -> Bool {
        !isCurrentlyAuthorized && signature.isAdhoc
    }

    /// tccutil 的屏幕录制服务名。
    static let tccService = "ScreenCapture"

    /// `tccutil reset <service> <bundleID>` 的参数形式（供执行器与测试共用）。
    /// 服务名参数化：屏幕录制与完全磁盘访问的重启兜底共用同一决策逻辑
    /// （`shouldResetTCCBeforeRelaunch`），只有服务名不同。
    static func tccResetArguments(service: String, bundleID: String) -> [String] {
        ["reset", service, bundleID]
    }

    /// `tccutil reset ScreenCapture <bundleID>` 的参数形式（供执行器与测试共用）。
    static func tccResetArguments(bundleID: String) -> [String] {
        tccResetArguments(service: tccService, bundleID: bundleID)
    }
}

// MARK: - Screen-recording consent flow

/// 触发屏幕录制同意流程的时序（依赖全部注入，便于单测）。
///
/// **为什么不能只调用 `CGRequestScreenCaptureAccess()`**：macOS 15 起该调用不再弹窗 ——
/// tccd 直接记一行
/// `Service kTCCServiceScreenCapture does not allow prompting; returning denied.`
/// 然后返回未授权：**既不弹窗，也不把 App 写进 TCC 数据库**。于是用户在
/// 「系统设置 → 隐私与安全性 → 屏幕与系统录音」里根本找不到清羽，无从授权 ——
/// 用户报告的现象（「申请屏幕权限时列表里没有自动出现清羽」）正是如此。
/// 本机实测（macOS 26.6.2、Apple Development 签名的正式安装包）确认了这条日志。
///
/// macOS 15 起系统只在**真的尝试抓屏**时才弹同意窗（Apple 在 Sequoia release notes 中把
/// 「继续使用 `CGWindowListCreateImage` 等废弃捕获 API 会反复弹窗」列为已知行为），
/// 因此正确的时序是：
/// 1. 先按老系统的办法申请一次（macOS 15 之前靠它弹窗；之后是无害的 no-op）；
/// 2. **真的抓一次屏**，给系统弹同意窗的机会；
/// 3. 给用户几秒回应时间，期间一旦读到已授权就立刻放行。
///
/// 第 3 步是必要的：系统同意窗是异步的，用户点「允许」之前状态一直是未授权；
/// 若不等，就会在系统弹窗还挂着的时候弹出我们自己的引导窗，把用户推到
/// 「到底点哪个」的混乱里。
///
/// 等待预算必须**按人的反应速度**给足：早期实现只等 3 秒，用户还在读系统弹窗里的
/// 三个按钮，我们的引导窗就已经弹出来了 —— 用户看到的是「同时弹出两个申请授权的窗」。
/// 默认 40 × 0.5 s = 20 秒，足够读完并点掉系统弹窗；用户若认为系统压根没弹窗，
/// 再按一次截图入口即可立刻结束等待（调用方通过 `Task` 取消实现，见
/// `ScreenshotWindowController.startCapture()`）。
struct ScreenRecordingConsentFlow {
    /// 读取当前是否已授权（生产实现为 `CGPreflightScreenCaptureAccess()`）。
    var isAuthorized: () -> Bool
    /// 老系统的申请入口（生产实现为 `CGRequestScreenCaptureAccess()`）。
    var requestLegacyPrompt: () -> Void
    /// 真的抓一次屏以触发系统同意窗（结果丢弃）。
    var triggerSystemConsent: () -> Void
    /// 两次复查之间的等待。
    var waitBeforeRecheck: () async -> Void
    /// 最多复查几次。默认 40 次 × 0.5 s = 约 20 秒。
    var maxRechecks: Int = 40

    /// 生产环境的两次复查间隔。
    static let recheckIntervalNanoseconds: UInt64 = 500_000_000

    /// 生产时序（真实系统调用 + 0.5 秒复查间隔）。
    static func live() -> ScreenRecordingConsentFlow {
        ScreenRecordingConsentFlow(
            isAuthorized: { CGPreflightScreenCaptureAccess() },
            requestLegacyPrompt: { _ = CGRequestScreenCaptureAccess() },
            triggerSystemConsent: { PermissionService.triggerSystemConsentPrompt() },
            waitBeforeRecheck: { try? await Task.sleep(nanoseconds: recheckIntervalNanoseconds) }
        )
    }

    /// - Returns: 最终是否已授权。等待被取消（用户再次触发入口）时立即返回当前状态。
    func run() async -> Bool {
        if isAuthorized() { return true }
        requestLegacyPrompt()
        triggerSystemConsent()
        // 先等再查：系统同意窗需要一点时间才会出现，立刻查必然读到「未授权」。
        for _ in 0..<maxRechecks {
            if Task.isCancelled { return isAuthorized() }
            await waitBeforeRecheck()
            if isAuthorized() { return true }
        }
        return isAuthorized()
    }
}

// MARK: - Screen-recording grant relaunch（系统「退出并重新打开」自重启兜底）

/// 「屏幕录制授权翻转 + 退出请求」→ 是否自重启的决策（纯逻辑，便于单测）。
///
/// **为什么存在**：用户在「系统设置 → 隐私与安全性 → 屏幕录制」里打开清羽的开关时，
/// 系统弹「退出并重新打开」确认框，点确认后向本进程发送 quit AppleEvent——
/// 但**系统从不执行重新打开**。统一日志取证（macOS 26.6，2026-12-07 13:56:34）：
/// System Settings 的 quit AppleEvent 之后，LaunchServices 侧没有任何再次拉起
/// 的尝试，直到 36 分钟后用户手动启动；而同一会话里 13:56:07 由本应用
/// `AppRelauncher` v3 按钮发起的重启成功拉起了新实例（旧实例退出后 0.66 s
/// 新实例 check-in）。系统发起的这条退出路径完全绕开了应用自己的重启机制，
/// 用户看到的就是「授权 → 提示重启 → 点了 → 应用退了 → 没有重启」。
///
/// **机制**：监视器（`ScreenRecordingGrantMonitor`）以 0.5 s 轮询
/// `CGPreflightScreenCaptureAccess()`，检测到「未授权 → 已授权」翻转时记录
/// 时间戳；`applicationShouldTerminate` 里若退出落在翻转后的窗口期内，先 spawn
/// `AppRelauncher` 的脱离 shell 再放行退出——shell 孤儿进程等本实例退净后才
/// `open -n`，与退出由谁触发（系统 AE / 按钮重入 / 手速极快）无关，重启必然
/// 发生。
///
/// **为什么必须两个条件同时成立**：
/// - 只有「翻转」就主动退出会误伤截图同意窗路径——`ScreenRecordingConsentFlow`
///   里用户在系统同意窗点「允许」同样翻转授权，但系统不退出应用，截图正在
///   等待授权继续执行，此时自重启会把进行中的会话杀掉；
/// - 只有「退出请求」没有翻转时间戳，就无法把系统 TCC 退出与普通退出区分开，
///   ⌘Q 也会被错误地跟着重启。
enum ScreenRecordingGrantWatch {
    /// 翻转后多长时间内的退出请求视为系统 TCC 退出。实测系统在授权翻转后
    /// ~1.5 s 发送 quit AppleEvent（用户点「退出并重新打开」的时刻，日志
    /// 13:56:32.79 → 13:56:34.31）；5 s 给慢手用户留足余量。翻转若来自截图
    /// 同意窗（不会有退出请求），时间戳过期即自然失效。
    static let quitCorrelationWindow: TimeInterval = 5.0

    /// 是否为「未授权 → 已授权」翻转。previous 为 nil（首个采样）时只建基线，
    /// 不判翻转——启动时已授权的场景不得误判成「刚授权」。
    static func isGrantEdge(previous: Bool?, current: Bool) -> Bool {
        previous == false && current == true
    }

    /// 给定翻转时间与退出时刻，本次退出是否应当自重启。
    /// 退出早于翻转（时钟异常的负间隔）或超出窗口（含从未翻转）→ false。
    static func shouldAutoRelaunchOnQuit(
        grantedAt: Date?,
        quitAt: Date,
        window: TimeInterval = quitCorrelationWindow
    ) -> Bool {
        guard let grantedAt else { return false }
        let elapsed = quitAt.timeIntervalSince(grantedAt)
        return elapsed >= 0 && elapsed <= window
    }
}

/// 屏幕录制授权翻转监视器（`ScreenRecordingGrantWatch` 的运行时载体）。
///
/// 探测闭包注入（生产为 `CGPreflightScreenCaptureAccess()`），单测绝不触真实 TCC；
/// 轮询节拍显式注入时钟（`poll(now:)`），单测不依赖真实时间。
@MainActor
final class ScreenRecordingGrantMonitor {
    /// 生产轮询间隔。必须显著小于系统「翻转 → quit AE」的实测间隔（~1.5 s），
    /// 否则退出先到、时间戳未及落下，自重启决策失效。0.5 s 与
    /// `ScreenRecordingConsentFlow.recheckIntervalNanoseconds` 同节奏。
    static let pollIntervalSeconds: TimeInterval = 0.5

    private let preflight: () -> Bool
    private let logger = Logger.app
    private var lastAuthorized: Bool?
    private var timer: Timer?

    /// 最近一次检测到授权翻转的时刻；从未翻转（或监视器未启动）时为 nil。
    private(set) var lastGrantDate: Date?

    init(preflight: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() }) {
        self.preflight = preflight
    }

    /// 单次采样。返回是否检测到「未授权 → 已授权」翻转。
    @discardableResult
    func poll(now: Date = Date()) -> Bool {
        let authorized = preflight()
        defer { lastAuthorized = authorized }
        guard let previous = lastAuthorized else { return false }
        guard ScreenRecordingGrantWatch.isGrantEdge(previous: previous, current: authorized) else {
            return false
        }
        lastGrantDate = now
        logger.info("Screen recording authorization flipped to granted; arming quit-relaunch window (\(ScreenRecordingGrantWatch.quitCorrelationWindow, privacy: .public)s)")
        return true
    }

    /// 启动生产轮询。挂到主 runloop `.common` 模式：菜单等交互追踪期间也不暂停，
    /// 恰恰是「用户在系统设置里点开关」的高发时段。
    func start(interval: TimeInterval = pollIntervalSeconds) {
        guard timer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}

/// Thin macOS API wrapper for Screen Recording and Accessibility privacy permissions.
final class PermissionService: PermissionServiceProtocol {
    private let workspace: NSWorkspace
    private let logger = Logger.app

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    func status(for permission: PermissionKind) -> PermissionStatus {
        switch permission {
        case .screenRecording:
            return CGPreflightScreenCaptureAccess() ? .authorized : .denied
        case .accessibility:
            return AXIsProcessTrusted() ? .authorized : .denied
        case .fullDiskAccess:
            return Self.hasFullDiskAccess() ? .authorized : .denied
        }
    }

    func openSystemSettings(for permission: PermissionKind) {
        if permission == .accessibility {
            requestAccessibilityPromptIfNeeded()
        }

        guard let url = systemSettingsURL(for: permission) else { return }
        workspace.open(url)
        logger.info("Opened System Settings for permission: \(permission.rawValue, privacy: .public)")
    }

    func refreshStatuses() async -> [PermissionKind: PermissionStatus] {
        Dictionary(uniqueKeysWithValues: PermissionKind.allCases.map { ($0, status(for: $0)) })
    }

    @MainActor
    func requestScreenRecordingPrompt() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    @MainActor
    func requestScreenRecordingAccess() async -> Bool {
        let granted = await ScreenRecordingConsentFlow.live().run()
        logger.info("Screen recording access request finished: granted=\(granted, privacy: .public)")
        return granted
    }

    /// 真的抓一次屏，以触发系统的屏幕录制同意窗。
    ///
    /// 未授权时系统返回的是**桌面壁纸占位图**（不含任何窗口），这里刻意丢弃结果 ——
    /// 本次调用的唯一目的是让系统有机会弹同意窗并把清羽写进 TCC（见
    /// `ScreenRecordingConsentFlow` 的说明）。1×1 的裁剪框已经足够触发权限判定，
    /// 不必抓整屏。
    static func triggerSystemConsentPrompt() {
        _ = CGWindowListCreateImage(
            CGRect(x: 0, y: 0, width: 1, height: 1),
            .optionOnScreenOnly,
            kCGNullWindowID,
            []
        )
    }

    @MainActor
    func onDemandAccessibilityCheck() -> Bool {
        if AXIsProcessTrusted() {
            return true
        }

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.localized("permission.onDemand.accessibility.title")
        alert.informativeText = L10n.localized("permission.onDemand.accessibility.message")
        alert.addButton(withTitle: L10n.localized("permission.onDemand.accessibility.openSettings"))
        alert.addButton(withTitle: L10n.localized("permission.onDemand.accessibility.cancel"))

        if alert.runModal() == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
        return false
    }

    /// 打开系统设置的「辅助功能」隐私页，并触发系统 prompt 让本 App 出现在列表中。
    @MainActor
    private func openAccessibilitySettings() {
        openSystemSettings(for: .accessibility)
    }

    private func requestAccessibilityPromptIfNeeded() {
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// 读取自身签名状态。
    ///
    /// 取不到签名信息时返回 `.unknown`（此时不展示开发构建说明，避免误导）。
    static func appSignatureStatus() -> AppSignatureStatus {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return .unknown }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return .unknown }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode,
            SecCSFlags(rawValue: UInt32(kSecCSSigningInformation)),
            &information
        ) == errSecSuccess, let dictionary = information as? [String: Any] else {
            return .unknown
        }

        let flags = (dictionary[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        if flags & SecCodeSignatureFlags.adhoc.rawValue != 0 {
            return .adhoc
        }
        if let team = dictionary[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty {
            return .signed(teamIdentifier: team)
        }
        return .unknown
    }

    /// 系统设置锚点 URL（internal 供测试断言锚点正确）。
    func systemSettingsURL(for permission: PermissionKind) -> URL? {
        let anchor: String
        switch permission {
        case .screenRecording:
            anchor = "Privacy_ScreenCapture"
        case .accessibility:
            anchor = "Privacy_Accessibility"
        case .fullDiskAccess:
            anchor = "Privacy_AllFiles"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
    }

    // MARK: - Full Disk Access

    /// 生产实现执行 `/usr/bin/tccutil`；测试替换成记录调用的闭包，不碰真实 TCC。
    /// 声明为 `nonisolated(unsafe)` 仅供测试改写；生产路径只读。
    nonisolated(unsafe) static var tccResetExecutor: ([String]) -> Bool = { arguments in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = arguments
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// 清掉本应用在 TCC 数据库里的屏幕录制登记（含按旧代码哈希登记的失效条目）。
    ///
    /// ad-hoc 构建每次重编译后，系统设置里那条「看似已开启」的旧条目不再匹配
    /// 当前构建，用户反复开关也无效；`tccutil reset` 按 bundle ID 清掉全部旧条目，
    /// 下一次截图入口重新触发同意流程时按当前哈希重新登记，一次授权即可生效。
    @discardableResult
    static func resetScreenCaptureAuthorization(bundleID: String) -> Bool {
        let succeeded = tccResetExecutor(ScreenRecordingRecovery.tccResetArguments(bundleID: bundleID))
        return succeeded
    }

    /// 完全磁盘访问的探测路径：系统级 TCC 数据库。它**只受完全磁盘访问保护**
    /// ——不在「文件与文件夹」的逐目录授权范围（桌面/文稿/下载才走那个），
    /// 未授权时打开被拒也不会触发任何逐文件夹授权弹窗。
    static let fullDiskAccessProbePath = "/Library/Application Support/com.apple.TCC/TCC.db"

    /// 完全磁盘访问的探测实现。
    ///
    /// 系统没有公开的查询/申请 API（连 tccd 预检都没有），判定靠访问受保护路径：
    /// 未授权时 `open` 返回 EPERM、授权后可打开。**必须是真实 `open(2)`**——
    /// 旧实现用 `isReadableFile`（基于 `access`/`stat`），这种检查不经过 tccd 的
    /// 授权判定，系统根本不知道清羽想访问，于是清羽从未被登记进「系统设置 →
    /// 隐私与安全性 → 完全磁盘访问」列表（用户机器 tccd 日志零记录），只能点
    /// 「+」手动添加。改为真实 `open(O_RDONLY)` + 立即 `close`（不读内容）后，
    /// 未授权时这次**被拒的访问**就是申请：tccd 据此把清羽写进 FDA 列表
    /// （开关为关，macOS 13–15 的既定行为；macOS 26 未独立核实），用户只需
    /// 打开开关；「+」手动添加保留为列表里始终没有清羽时的兜底。
    ///
    /// 调用频率（刻意保持低频，不做轮询）：启动引导判定、设置页权限刷新、
    /// 文件搜索索引构建各**每次至多一次**，即每轮启动约 2–3 次；已授权时
    /// 打开成功即关，被拒时不开。做成可注入的静态闭包，单测里替换，不触真实 TCC。
    /// 声明为 `nonisolated(unsafe)` 仅供测试改写；生产路径只读。
    nonisolated(unsafe) static var fullDiskAccessProbe: () -> Bool = {
        performFullDiskAccessProbe()
    }

    /// 探测的单次执行：只读打开 → 立即关闭 → 返回是否打得开。
    /// `io` 可注入，单测据此断言「只读、立即关、不读内容、被拒返回 false」。
    static func performFullDiskAccessProbe(
        path: String = fullDiskAccessProbePath,
        io: FullDiskAccessProbeIO = FullDiskAccessProbeIO()
    ) -> Bool {
        let fd = io.open(path, O_RDONLY)
        guard fd >= 0 else { return false }
        _ = io.close(fd)
        return true
    }

    /// 当前进程是否拥有完全磁盘访问。
    static func hasFullDiskAccess() -> Bool {
        fullDiskAccessProbe()
    }

    /// 清掉本应用在 TCC 数据库里的完全磁盘访问登记（含按旧代码哈希登记的失效条目）。
    ///
    /// 与屏幕录制同理：ad-hoc 构建每次重编译都是「另一个 App」，FDA 列表里会
    /// 留下按旧哈希登记的失效条目；本探测未授权时每次启动还会再登记一条当前
    /// 构建的关态条目，旧条目会逐渐累积。授权前的重启兜底先 `tccutil reset
    /// AllFiles` 清掉全部旧条目，重启后探测按当前哈希重新登记，一次开关即生效。
    @discardableResult
    static func resetFullDiskAccessAuthorization(bundleID: String) -> Bool {
        tccResetExecutor(
            ScreenRecordingRecovery.tccResetArguments(service: FullDiskAccessGuidance.tccService, bundleID: bundleID)
        )
    }
}
