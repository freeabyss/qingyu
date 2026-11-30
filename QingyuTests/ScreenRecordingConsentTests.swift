import XCTest
@testable import Qingyu

/// `ScreenRecordingConsentFlow` 的时序契约。
///
/// 背景（用户报告 2026-10-18：「打开截图申请屏幕权限时，系统设置里没有自动出现清羽」）：
/// macOS 15 起 tccd 对 `kTCCServiceScreenCapture` 直接返回
/// `does not allow prompting; returning denied` —— 只调 `CGRequestScreenCaptureAccess()`
/// **既不弹窗、也不把 App 写进 TCC**，于是用户去列表里找根本找不到。
/// 因此流程必须补齐两步：**真的抓一次屏**（这才是系统弹同意窗的触发点）**并等用户回应**。
/// 这三步少任何一步，用户都会卡在「系统设置里没有清羽」。
@MainActor
final class ScreenRecordingConsentTests: XCTestCase {

    /// 记录各步骤的调用次数，并按脚本决定何时「授权」。
    private final class Recorder {
        private(set) var legacyPrompts = 0
        private(set) var consentCaptures = 0
        private(set) var waits = 0

        /// 一开始就已授权（正常路径）。
        var initiallyAuthorized = false
        /// 等待若干次之后才授权（用户在系统弹窗上点了「允许」）；nil = 始终未授权。
        var authorizedAfterWaits: Int?

        func isAuthorized() -> Bool {
            if initiallyAuthorized { return true }
            guard let threshold = authorizedAfterWaits else { return false }
            return waits >= threshold
        }

        func recordLegacyPrompt() { legacyPrompts += 1 }
        func recordConsentCapture() { consentCaptures += 1 }
        func recordWait() { waits += 1 }
    }

    private func makeFlow(_ recorder: Recorder, maxRechecks: Int = 6) -> ScreenRecordingConsentFlow {
        ScreenRecordingConsentFlow(
            isAuthorized: { recorder.isAuthorized() },
            requestLegacyPrompt: { recorder.recordLegacyPrompt() },
            triggerSystemConsent: { recorder.recordConsentCapture() },
            waitBeforeRecheck: { recorder.recordWait() },
            maxRechecks: maxRechecks
        )
    }

    /// 已授权：一次多余的系统调用都不该发生（避免无谓地打扰用户）。
    func testAlreadyAuthorizedSkipsEveryStep() async {
        let recorder = Recorder()
        recorder.initiallyAuthorized = true

        let granted = await makeFlow(recorder).run()

        XCTAssertTrue(granted)
        XCTAssertEqual(recorder.legacyPrompts, 0, "已授权时不得再调老式申请接口")
        XCTAssertEqual(recorder.consentCaptures, 0, "已授权时不得再抓屏")
        XCTAssertEqual(recorder.waits, 0, "已授权时不得等待")
    }

    /// 核心契约：先申请 → **真的抓一次屏**（触发系统同意窗）→ 等用户回应 → 放行。
    func testTriggersConsentCaptureThenWaitsUntilGranted() async {
        let recorder = Recorder()
        recorder.authorizedAfterWaits = 2   // 用户在第 2 次复查前点了「允许」

        let granted = await makeFlow(recorder).run()

        XCTAssertTrue(granted)
        XCTAssertEqual(recorder.legacyPrompts, 1, "老式申请接口仍要调一次（macOS 15 之前靠它弹窗）")
        XCTAssertEqual(recorder.consentCaptures, 1, "必须真的抓一次屏：这才是 macOS 15 起系统弹同意窗的触发点")
        XCTAssertEqual(recorder.waits, 2, "授权一到就立刻放行，不把剩余等待跑完")
    }

    /// 用户始终未回应（或点了「不允许」）：跑满复查次数后返回未授权，
    /// 由调用方展示「用 + 手动添加」的引导。
    func testReturnsFalseAfterAllRechecksWhenNeverGranted() async {
        let recorder = Recorder()

        let granted = await makeFlow(recorder, maxRechecks: 4).run()

        XCTAssertFalse(granted)
        XCTAssertEqual(recorder.consentCaptures, 1)
        XCTAssertEqual(recorder.waits, 4, "必须把复查跑满，给用户足够的回应时间")
    }

    /// 最后一次复查才授权：仍要判定为已授权（差一次就白等）。
    func testGrantOnTheLastRecheckStillSucceeds() async {
        let recorder = Recorder()
        recorder.authorizedAfterWaits = 3

        let granted = await makeFlow(recorder, maxRechecks: 3).run()

        XCTAssertTrue(granted)
        XCTAssertEqual(recorder.waits, 3)
    }

    /// 先等再查：立刻查必然读到「未授权」（系统弹窗还没出现），
    /// 因此第一次复查必须发生在第一次等待之后。
    func testFirstRecheckHappensAfterAWait() async {
        let recorder = Recorder()
        recorder.authorizedAfterWaits = 1

        let granted = await makeFlow(recorder, maxRechecks: 2).run()

        XCTAssertTrue(granted)
        XCTAssertEqual(recorder.waits, 1, "第一次等待之后就应读到授权")
    }

    // MARK: - 等待预算（用户报告 2026-10-18：「出现两个弹出申请授权」）

    /// 等待预算必须按**人的反应速度**给足。
    ///
    /// 预算太短（曾是 6 × 0.5 s = 3 秒）时，用户还在读系统弹窗里的按钮，我们自己的
    /// 引导窗就弹出来了 —— 用户看到的就是「同时弹出两个申请授权的窗」。
    func testDefaultBudgetCoversAHumanAnsweringTheSystemDialog() {
        let flow = ScreenRecordingConsentFlow.live()
        let seconds = Double(flow.maxRechecks)
            * Double(ScreenRecordingConsentFlow.recheckIntervalNanoseconds) / 1_000_000_000

        XCTAssertGreaterThanOrEqual(
            seconds, 15,
            "预算 \(seconds) 秒太短：系统同意窗还挂着就会弹出我们的引导窗"
        )
    }

    /// 用户想得久一点（在系统弹窗上停留十几秒）也必须能拿到授权，而不是被判成「没授权」。
    func testLateGrantWithinDefaultBudgetIsDetected() async {
        let recorder = Recorder()
        recorder.authorizedAfterWaits = 24   // 约 12 秒后才点「允许」

        let granted = await makeFlow(recorder, maxRechecks: 40).run()

        XCTAssertTrue(granted)
        XCTAssertEqual(recorder.waits, 24, "迟到但仍在预算内的授权必须被识别")
    }

    /// 取消（用户再次触发截图入口 = 认为系统没弹窗）必须**立即**返回，
    /// 而不是把 20 秒预算跑满——否则用户再按一次也毫无反馈。
    func testCancelledWaitReturnsWithoutRunningTheWholeBudget() async {
        let counter = WaitCounter()
        let flow = ScreenRecordingConsentFlow(
            isAuthorized: { false },
            requestLegacyPrompt: {},
            triggerSystemConsent: {},
            waitBeforeRecheck: {
                counter.record()
                try? await Task.sleep(nanoseconds: 10_000_000)
            },
            maxRechecks: 40
        )

        let task = Task { await flow.run() }
        try? await Task.sleep(nanoseconds: 60_000_000)   // 让若干次复查先跑起来
        task.cancel()
        let granted = await task.value

        XCTAssertFalse(granted)
        XCTAssertLessThan(counter.count, 40, "取消后不得把整个预算跑满")
    }

    @MainActor
    private final class WaitCounter {
        private(set) var count = 0
        func record() { count += 1 }
    }

    // MARK: - 重启前的 tccutil 清理（用户报告 2026-11-30：授权后仍偶尔提示未授权）

    /// ad-hoc 构建每次重编译后，TCC 里按旧代码哈希登记的条目就失效了——系统设置
    /// 里那条「看似已开实则无效」的旧条目正是「授权了还提示没授权」的根源。
    /// 重启前自动 `tccutil reset` 可以清掉它；但**绝不能在已授权时清**——
    /// 那会误删用户刚授予的有效授权。
    func testShouldResetTCCBeforeRelaunchOnlyForUnauthorizedAdhocBuilds() {
        XCTAssertTrue(
            ScreenRecordingRecovery.shouldResetTCCBeforeRelaunch(
                isCurrentlyAuthorized: false,
                signature: .adhoc
            ),
            "ad-hoc 且未授权：系统设置里的条目是失效旧条目，应当清掉"
        )
        XCTAssertFalse(
            ScreenRecordingRecovery.shouldResetTCCBeforeRelaunch(
                isCurrentlyAuthorized: true,
                signature: .adhoc
            ),
            "当前构建已授权：清掉会把用户刚授予的权限误删"
        )
        XCTAssertFalse(
            ScreenRecordingRecovery.shouldResetTCCBeforeRelaunch(
                isCurrentlyAuthorized: false,
                signature: .signed(teamIdentifier: "TEAM")
            ),
            "正式签名按 Team 记录授权，不存在失效旧条目，不得清"
        )
        XCTAssertFalse(
            ScreenRecordingRecovery.shouldResetTCCBeforeRelaunch(
                isCurrentlyAuthorized: false,
                signature: .unknown
            ),
            "签名状态未知时不清理，避免误伤"
        )
    }

    func testTCCResetArgumentsFollowTCCUtilSyntax() {
        XCTAssertEqual(
            ScreenRecordingRecovery.tccResetArguments(bundleID: "com.freeabyss.qingyu"),
            ["reset", "ScreenCapture", "com.freeabyss.qingyu"]
        )
    }

    /// 执行器契约：参数按 `tccResetArguments` 透传，退出状态映射为返回值。
    func testResetScreenCaptureAuthorizationDelegatesToExecutorAndReportsResult() {
        let originalExecutor = PermissionService.tccResetExecutor
        defer { PermissionService.tccResetExecutor = originalExecutor }

        var receivedArguments: [String] = []
        PermissionService.tccResetExecutor = { arguments in
            receivedArguments = arguments
            return true
        }

        let succeeded = PermissionService.resetScreenCaptureAuthorization(bundleID: "com.freeabyss.qingyu")

        XCTAssertTrue(succeeded)
        XCTAssertEqual(
            receivedArguments,
            ScreenRecordingRecovery.tccResetArguments(bundleID: "com.freeabyss.qingyu")
        )

        PermissionService.tccResetExecutor = { _ in false }
        XCTAssertFalse(PermissionService.resetScreenCaptureAuthorization(bundleID: "com.freeabyss.qingyu"))
    }
}
