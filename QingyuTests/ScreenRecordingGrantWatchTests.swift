import XCTest
@testable import Qingyu

/// 系统「退出并重新打开」不重启的回归用例（0.4.218）。
///
/// 用户报告 2026-12-07「给 qingyu 授权时，弹窗提示需要重启，点击重启后，qingyu
/// 退出，但是没有重启」。统一日志取证：System Settings 在屏幕录制授权翻转后
/// ~1.5 s 发送 quit AppleEvent，应用退出后 LaunchServices **零拉起尝试**（直到
/// 36 分钟后用户手动启动）；而本应用 AppRelauncher v3 按钮发起的重启正常。
/// 修复机制见 `ScreenRecordingGrantWatch`：翻转时间戳 + 窗口期内退出请求
/// → 先 spawn 脱离 shell 再放行退出。
@MainActor
final class ScreenRecordingGrantWatchTests: XCTestCase {

    // MARK: - 边沿判定（ScreenRecordingGrantWatch.isGrantEdge）

    /// 只有「未授权 → 已授权」是授权翻转；其余组合（保持、撤销）都不得判定为翻转。
    func test_grantEdge_detectedOnlyFromUnauthorizedToAuthorized() {
        XCTAssertFalse(ScreenRecordingGrantWatch.isGrantEdge(previous: nil, current: true),
                       "首个采样只建基线，启动时已授权不是「刚授权」")
        XCTAssertFalse(ScreenRecordingGrantWatch.isGrantEdge(previous: nil, current: false),
                       "首个采样只建基线")
        XCTAssertTrue(ScreenRecordingGrantWatch.isGrantEdge(previous: false, current: true),
                      "未授权 → 已授权：唯一的有效翻转")
        XCTAssertFalse(ScreenRecordingGrantWatch.isGrantEdge(previous: true, current: true),
                       "保持已授权不是翻转")
        XCTAssertFalse(ScreenRecordingGrantWatch.isGrantEdge(previous: true, current: false),
                       "撤销授权不触发自重启（重启对撤销无意义）")
        XCTAssertFalse(ScreenRecordingGrantWatch.isGrantEdge(previous: false, current: false),
                       "保持未授权不是翻转")
    }

    // MARK: - 退出关联判定（ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit）

    /// 复现用户报告的时间线：授权翻转后 ~1.5 s 系统发送 quit AppleEvent，
    /// 该退出必须被判定为需要自重启。
    func test_quitInsideObservedSystemGap_armsRelaunch() {
        let grantedAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let quitAt = grantedAt.addingTimeInterval(1.5)
        XCTAssertTrue(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: grantedAt, quitAt: quitAt),
                      "实测系统间隔（~1.5 s）内的退出必须自重启")
    }

    /// 窗口边界：恰好等于窗口判定为真，超出即失效（慢于窗口的退出是普通退出）。
    func test_quitWindow_boundaryAndExpiry() {
        let grantedAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let atWindow = grantedAt.addingTimeInterval(ScreenRecordingGrantWatch.quitCorrelationWindow)
        XCTAssertTrue(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: grantedAt, quitAt: atWindow),
                      "恰好在窗口边界上的退出仍视为关联退出")
        let afterWindow = grantedAt.addingTimeInterval(ScreenRecordingGrantWatch.quitCorrelationWindow + 0.1)
        XCTAssertFalse(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: grantedAt, quitAt: afterWindow),
                       "窗口外的退出是普通退出（如截图同意窗授权后用户稍后手动 ⌘Q），不得自重启")
    }

    /// 没有翻转时间戳（监视器未启动 / 从未翻转）时，任何退出都不得自重启——
    /// 否则普通 ⌘Q 会被错误地跟着重启。
    func test_quitWithoutGrantTimestamp_neverRelaunches() {
        XCTAssertFalse(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: nil, quitAt: Date()),
                       "无翻转时间戳 → 不自重启")
    }

    /// 退出早于翻转（时钟异常的负间隔）不得判定为关联退出。
    func test_quitBeforeGrant_neverRelaunches() {
        let grantedAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let quitAt = grantedAt.addingTimeInterval(-0.5)
        XCTAssertFalse(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: grantedAt, quitAt: quitAt),
                       "负间隔是时钟异常，必须放行为普通退出")
    }

    // MARK: - 监视器全链路（ScreenRecordingGrantMonitor）

    /// 首个采样只建立基线：启动时已授权不得误标翻转时间戳，
    /// 否则此后 5 s 内的任何退出（如 ⌘Q）都会被错误自重启。
    func test_monitor_firstAuthorizedSample_buildsBaselineWithoutStamp() {
        var authorized = true
        let monitor = ScreenRecordingGrantMonitor(preflight: { authorized })

        let detected = monitor.poll(now: Date(timeIntervalSinceReferenceDate: 800_000_000))

        XCTAssertFalse(detected, "基线采样不得判定为翻转")
        XCTAssertNil(monitor.lastGrantDate, "基线采样不得落下翻转时间戳")
    }

    /// 完整复现用户报告场景：运行中从未授权翻转为已授权，随后系统 quit 到来
    /// （实测 ~1.5 s），决策必须是「先自重启再放行退出」。
    func test_monitor_flipThenSystemQuitInsideWindow_armsRelaunch() {
        var authorized = false
        let monitor = ScreenRecordingGrantMonitor(preflight: { authorized })
        let flipAt = Date(timeIntervalSinceReferenceDate: 800_000_000)

        XCTAssertFalse(monitor.poll(now: flipAt.addingTimeInterval(-0.5)), "未授权采样不翻转")
        authorized = true
        XCTAssertTrue(monitor.poll(now: flipAt), "翻转必须被检出")

        let quitAt = flipAt.addingTimeInterval(1.5)
        XCTAssertTrue(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: monitor.lastGrantDate, quitAt: quitAt),
                      "系统 quit AppleEvent（~1.5 s）必须触发自重启决策")
    }

    /// 截图同意窗路径：用户在系统同意窗点「允许」同样翻转授权，但不会有系统退出；
    /// 窗口过期后普通退出不得自重启（否则进行中的截图会话会被误杀路径波及）。
    func test_monitor_flipWithoutQuit_windowExpiresAndPlainQuitStaysPlain() {
        var authorized = false
        let monitor = ScreenRecordingGrantMonitor(preflight: { authorized })
        let flipAt = Date(timeIntervalSinceReferenceDate: 800_000_000)

        _ = monitor.poll(now: flipAt.addingTimeInterval(-0.5))
        authorized = true
        XCTAssertTrue(monitor.poll(now: flipAt))

        let lateQuitAt = flipAt.addingTimeInterval(ScreenRecordingGrantWatch.quitCorrelationWindow + 1)
        XCTAssertFalse(ScreenRecordingGrantWatch.shouldAutoRelaunchOnQuit(grantedAt: monitor.lastGrantDate, quitAt: lateQuitAt),
                       "翻转后超过窗口期的退出不得自重启")
    }

    /// 撤销授权（true → false）不得落下翻转时间戳。
    func test_monitor_revocation_doesNotArmRelaunch() {
        var authorized = true
        let monitor = ScreenRecordingGrantMonitor(preflight: { authorized })

        XCTAssertFalse(monitor.poll(now: Date(timeIntervalSinceReferenceDate: 800_000_000)))
        authorized = false
        XCTAssertFalse(monitor.poll(now: Date(timeIntervalSinceReferenceDate: 800_000_100)))
        XCTAssertNil(monitor.lastGrantDate, "撤销授权不得触发自重启")
    }

    /// 重复授权（先授 → 撤 → 再授）以最新一次翻转的时间戳为准。
    func test_monitor_regrant_rearmsWithFreshTimestamp() {
        var authorized = false
        let monitor = ScreenRecordingGrantMonitor(preflight: { authorized })
        let first = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let second = Date(timeIntervalSinceReferenceDate: 800_000_500)

        _ = monitor.poll(now: first.addingTimeInterval(-0.5))
        authorized = true
        XCTAssertTrue(monitor.poll(now: first))
        authorized = false
        _ = monitor.poll(now: first.addingTimeInterval(1))
        authorized = true
        XCTAssertTrue(monitor.poll(now: second), "再次翻转必须再次检出")
        XCTAssertEqual(monitor.lastGrantDate, second, "时间戳必须是最新一次翻转")
    }
}
