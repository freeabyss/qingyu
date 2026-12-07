import XCTest
@testable import Qingyu

/// 完全磁盘访问「主动申请」探测的回归用例（0.4.225）。
///
/// 背景（用户诉求 2026-12-07：「像屏幕录制那样由应用发起，清羽自己出现在
/// 完全磁盘访问列表里」）：旧探测用 `isReadableFile`（基于 `access`/`stat`），
/// 不经过 tccd 的授权判定，系统从不知道清羽想访问受保护文件——用户机器的
/// tccd 日志里清羽零记录，FDA 列表里永远没有清羽，只能「+」手动添加。
/// 新探测对仅受 FDA 保护的系统 TCC 库做一次**真实的 `open(O_RDONLY)` +
/// 立即 `close`**：未授权时这次**被拒的访问**就是申请，tccd 据此把清羽登记进
/// FDA 列表（开关为关；macOS 13–15 行为，macOS 26 未独立核实）。
///
/// 本组用例全部通过注入验证系统调用面契约，**绝不触真实 TCC**：
/// 替身只记录调用，不执行任何真实系统调用。
final class FullDiskAccessProbeTests: XCTestCase {

    // MARK: - 系统调用面契约（PERM-OD-006）

    /// 记录型替身：只记录 open/close 的调用与参数。`FullDiskAccessProbeIO`
    /// 只有 open/close 两个绑定，没有 read——「不读内容」由类型结构保证。
    private final class ProbeIORecorder {
        enum Event: Equatable {
            case open(path: String, flags: Int32)
            case close(fd: Int32)
        }

        private(set) var events: [Event] = []

        /// 组装注入用 IO。`openResult` 模拟 open 的返回值（-1 = 被拒/EPERM）。
        func io(openResult: Int32, closeResult: Int32 = 0) -> FullDiskAccessProbeIO {
            var io = FullDiskAccessProbeIO()
            io.open = { [weak self] path, flags in
                self?.events.append(.open(path: path, flags: flags))
                return openResult
            }
            io.close = { [weak self] fd in
                self?.events.append(.close(fd: fd))
                return closeResult
            }
            return io
        }
    }

    /// 成功路径：只读打开（flags 恰为 `O_RDONLY`，不写、不创建、不截断）→
    /// **立即**以同一 fd 关闭，两者之间无其他调用，判定为已授权。
    /// 替身没有 read 绑定，事件序列里只有 open/close 两步即证明不读内容。
    func test_probeOpensReadOnlyAndClosesImmediately() {
        let recorder = ProbeIORecorder()

        let granted = PermissionService.performFullDiskAccessProbe(path: "/protected/probe", io: recorder.io(openResult: 11))

        XCTAssertTrue(granted, "打开成功 → 已授权")
        XCTAssertEqual(recorder.events, [
            .open(path: "/protected/probe", flags: O_RDONLY),
            .close(fd: 11)
        ], "必须 open(O_RDONLY) 后立即 close(同一 fd)：被拒的真实访问才促发系统登记")
    }

    /// 被拒路径：open 返回 -1（未授权时的 EPERM）→ 返回 false，
    /// 且**不调用 close**（没有可关的描述符）。
    func test_probeReturnsFalseWithoutClosingWhenOpenDenied() {
        let recorder = ProbeIORecorder()

        let granted = PermissionService.performFullDiskAccessProbe(path: "/protected/probe", io: recorder.io(openResult: -1))

        XCTAssertFalse(granted, "打开被拒 → 未授权")
        XCTAssertEqual(recorder.events, [.open(path: "/protected/probe", flags: O_RDONLY)], "被拒时不得尝试 close")
    }

    /// 授权判定只看 open：close 的返回值（失败也好）不影响结果。
    func test_probeIgnoresCloseFailureAfterSuccessfulOpen() {
        let recorder = ProbeIORecorder()

        let granted = PermissionService.performFullDiskAccessProbe(path: "/protected/probe", io: recorder.io(openResult: 7, closeResult: -1))

        XCTAssertTrue(granted, "close 失败不改变「已授权」判定")
        XCTAssertEqual(recorder.events, [.open(path: "/protected/probe", flags: O_RDONLY), .close(fd: 7)])
    }

    /// 探测路径必须是仅受 FDA 保护的系统 TCC 库：它不在「文件与文件夹」的
    /// 逐目录授权范围（桌面/文稿/下载才走那个），被拒时只会记 EPERM，
    /// 不会触发逐文件夹授权弹窗——否则探测本身就制造弹窗了。
    func test_probeTargetsPathOutsidePerFolderPromptScope() {
        let recorder = ProbeIORecorder()

        _ = PermissionService.performFullDiskAccessProbe(io: recorder.io(openResult: -1))

        XCTAssertEqual(
            recorder.events.first,
            .open(path: PermissionService.fullDiskAccessProbePath, flags: O_RDONLY),
            "默认探测路径必须是注入常量"
        )
        XCTAssertEqual(
            PermissionService.fullDiskAccessProbePath,
            "/Library/Application Support/com.apple.TCC/TCC.db",
            "探测路径 = 系统 TCC 库（仅受完全磁盘访问保护）"
        )
        let perFolderRoots = ["Desktop", "Documents", "Downloads"]
        XCTAssertFalse(
            perFolderRoots.contains { PermissionService.fullDiskAccessProbePath.contains($0) },
            "探测路径不得落在逐文件夹授权范围（桌面/文稿/下载），否则探测会弹系统授权窗"
        )
    }

    // MARK: - ad-hoc 重启兜底的 FDA 扩展

    /// FDA 的 tccutil 服务名是 `AllFiles`（TCC 内部 kTCCServiceSystemPolicyAllFiles）。
    func test_tccResetArguments_supportsAllFilesService() {
        XCTAssertEqual(
            ScreenRecordingRecovery.tccResetArguments(
                service: FullDiskAccessGuidance.tccService,
                bundleID: "com.freeabyss.qingyu"
            ),
            ["reset", "AllFiles", "com.freeabyss.qingyu"]
        )
        XCTAssertEqual(
            ScreenRecordingRecovery.tccResetArguments(bundleID: "com.freeabyss.qingyu"),
            ["reset", "ScreenCapture", "com.freeabyss.qingyu"],
            "屏幕录制既有参数形式不得被服务名参数化改变"
        )
    }

    /// 执行器契约：FDA 清理按 `AllFiles` 服务透传给 tccutil，退出状态映射为返回值
    /// （与屏幕录制的 `resetScreenCaptureAuthorization` 同一套执行器）。
    func test_resetFullDiskAccessAuthorizationDelegatesToExecutorAndReportsResult() {
        let originalExecutor = PermissionService.tccResetExecutor
        defer { PermissionService.tccResetExecutor = originalExecutor }

        var receivedArguments: [String] = []
        PermissionService.tccResetExecutor = { arguments in
            receivedArguments = arguments
            return true
        }

        XCTAssertTrue(PermissionService.resetFullDiskAccessAuthorization(bundleID: "com.freeabyss.qingyu"))
        XCTAssertEqual(receivedArguments, ["reset", "AllFiles", "com.freeabyss.qingyu"])

        PermissionService.tccResetExecutor = { _ in false }
        XCTAssertFalse(PermissionService.resetFullDiskAccessAuthorization(bundleID: "com.freeabyss.qingyu"))
    }
}
