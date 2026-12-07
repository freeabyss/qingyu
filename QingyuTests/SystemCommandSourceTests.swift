import XCTest
@testable import Qingyu

final class SystemCommandSourceTests: XCTestCase {
    /// 1.0.0 FeatureGate 关闭：截图命令不登记/不返回（统一搜索不再出现截图）。
    /// 截图入口已开放：「截图」命令出现在目录中并可按多种别名搜到。
    func testScreenshotCommandIsInCatalogAndSearchable() async {
        XCTAssertTrue(FeatureGate.screenshotEnabled, "截图入口已开放，本用例描述当前产品行为")

        let source = SystemCommandSource()
        XCTAssertTrue(source.commands.contains { $0.id == .captureScreenshot })
        XCTAssertTrue(AssistantCommandCatalog.allowedIDs.contains(.captureScreenshot))
        XCTAssertNotNil(AssistantCommandCatalog.byID[.captureScreenshot])

        for query in ["截图", "截屏", "screenshot", "capture window"] {
            let results = await source.search(query: query)
            XCTAssertTrue(
                results.containsCommand(.captureScreenshot),
                "查询 '\(query)' 应命中截图命令"
            )
        }
    }

    /// 0.4.219 回归（用户报告）：输入 "anti" 曾召回全部剪贴板命令——
    /// 它只是「剪贴板」拼音 j·anti·eban 的跨音节中段。拼音包含改为
    /// 音节起始对齐后，普通英文词不再误召回中文命令。
    func testMidSyllableQueryDoesNotRecallClipboardCommands() async {
        let source = SystemCommandSource()

        let results = await source.search(query: "anti")
        XCTAssertTrue(
            results.allSatisfy { !$0.title.contains("剪贴板") },
            "「anti」是跨音节中段，不应召回任何剪贴板命令，实际：\(results.map(\.title))"
        )

        // 对照：对齐音节起点的查询仍然召回。
        let aligned = await source.search(query: "tieban")
        XCTAssertTrue(aligned.containsCommand(.openClipboardHistory), "tieban 对齐「贴板」音节起点，应命中剪贴板命令")
    }

    func testAllMVPCommandsAreDefinedAndSearchable() async {
        let source = SystemCommandSource()
        let expectedIDs: [CommandID] = [
            .openSystemSettings,
            .openAppSettings,
            .openDownloads,
            .openApplications,
            .openDesktop,
            .openFinder,
            .openClipboardHistory,
            .clearClipboardHistory,
            .toggleClipboardRecording,
            .checkPermissions,
            .restartFinder,
            .restartDock,
            .toggleAppearance,
            .lockScreen,
            .sleepComputer,
            .restartComputer,
            .shutdownComputer,
            .captureScreenshot
        ]

        // 截图入口已开放：18 条内置命令全部暴露（系统设置面板直达命令另见
        // SystemSettingsPaneCatalogTests）。
        let builtInCommands = source.commands.filter { $0.kind == .systemCommand }
        XCTAssertEqual(builtInCommands.count, 18)
        XCTAssertEqual(Set(builtInCommands.map(\.id)), Set(expectedIDs))

        // 面板直达命令与内置命令走同一条链路：按英文名可搜，动作为 quick-launch 命令。
        for command in source.commands {
            let results = await source.search(query: command.englishName)
            XCTAssertTrue(results.contains { $0.id == SearchResultID(rawValue: "command:\(command.id.rawValue)") }, "Expected \(command.id.rawValue) to be searchable by English name")
            XCTAssertEqual(results.first { $0.id == SearchResultID(rawValue: "command:\(command.id.rawValue)") }?.primaryAction, .runPluginAction(.quickLaunchCommand(command.id)))
        }
    }

    func testPowerCommandsRequireConfirmationAndAreSearchable() async {
        let source = SystemCommandSource()
        let executor = SystemCommandExecutor()
        for id in [CommandID.lockScreen, .sleepComputer, .restartComputer, .shutdownComputer] {
            XCTAssertTrue(AssistantCommandCatalog.commands.contains { $0.id == id })
            XCTAssertTrue(executor.requiresConfirmation(id), "\(id.rawValue) must require confirmation")
        }

        let finder = await source.search(query: "访达")
        XCTAssertTrue(finder.containsCommand(.openFinder))
        XCTAssertFalse(executor.requiresConfirmation(.openFinder))

        for query in ["锁屏", "睡眠", "重启", "关机", "lock screen", "shut down"] {
            let results = await source.search(query: query)
            XCTAssertFalse(results.isEmpty, "Query '\(query)' should match a power/finder command")
        }
    }

    /// PRD「截图与贴图」规则 1：截图只提供一个“截图”命令（别名机制保留在目录定义中）。
    /// 1.0.0 FeatureGate 关闭期间：截图命令不返回；截图专属查询无任何结果。
    /// （注：'jt' 等极短模糊串同时命中剪贴板命令的拼音缩写，属匹配器既有行为，
    /// 与截图入口无关，故只断言其中不再出现 captureScreenshot。）
    /// 截图专属查询都应命中截图命令（中文 / 拼音 / 缩写 / 英文）。
    func testScreenshotQueriesSurfaceTheCommand() async {
        let source = SystemCommandSource()
        let queries = [
            "截图", "截屏", "区域截图", "全屏截图", "窗口截图",
            "jietu", "jt", "screen capture",
            "screenshot", "capture region", "capture full screen", "capture window"
        ]

        for query in queries {
            let results = await source.search(query: query)
            XCTAssertTrue(
                results.containsCommand(.captureScreenshot),
                "查询 '\(query)' 应命中截图命令"
            )
        }
    }

    func testCommandsHaveChineseEnglishAliasesPinyinAndInitials() {
        let source = SystemCommandSource()

        for command in source.commands {
            XCTAssertFalse(command.chineseName.isEmpty)
            XCTAssertFalse(command.englishName.isEmpty)
            XCTAssertFalse(command.chineseAliases.isEmpty, "\(command.id.rawValue) should have Chinese aliases")
            XCTAssertFalse(command.englishAliases.isEmpty, "\(command.id.rawValue) should have English aliases")
            XCTAssertFalse(command.pinyin.isEmpty, "\(command.id.rawValue) should have pinyin")
            XCTAssertFalse(command.initials.isEmpty, "\(command.id.rawValue) should have initials")
        }
    }

    func testChineseEnglishPinyinAndInitialsMatching() async {
        let source = SystemCommandSource()

        let chinese = await source.search(query: "下载")
        let english = await source.search(query: "downloads")
        let pinyin = await source.search(query: "dakaixiazai")
        let initials = await source.search(query: "dkxz")

        XCTAssertTrue(chinese.containsCommand(.openDownloads))
        XCTAssertTrue(english.containsCommand(.openDownloads))
        XCTAssertTrue(pinyin.containsCommand(.openDownloads))
        XCTAssertTrue(initials.containsCommand(.openDownloads))
    }

    func testBilingualCommandSearchDoesNotDependOnInterfaceLanguage() async {
        let source = SystemCommandSource()
        let savedLanguages = UserDefaults.standard.array(forKey: "AppleLanguages")
        defer {
            if let savedLanguages {
                UserDefaults.standard.set(savedLanguages, forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            }
        }

        UserDefaults.standard.set(["zh-Hans"], forKey: "AppleLanguages")
        let englishQueryInChineseUI = await source.search(query: "clipboard")

        UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
        let chineseQueryInEnglishUI = await source.search(query: "剪贴板历史")

        XCTAssertTrue(englishQueryInChineseUI.containsCommand(.openClipboardHistory))
        XCTAssertTrue(chineseQueryInEnglishUI.containsCommand(.openClipboardHistory))
    }

    func testConfirmationFlagsMatchMVPRequirements() {
        let source = SystemCommandSource()
        let confirmationRequired = Set(source.commands.filter(\.requiresConfirmation).map(\.id))

        XCTAssertEqual(
            confirmationRequired,
            [
                .clearClipboardHistory,
                .restartFinder,
                .restartDock,
                .lockScreen,
                .sleepComputer,
                .restartComputer,
                .shutdownComputer
            ]
        )
        XCTAssertFalse(source.commands.first { $0.id == .toggleAppearance }?.requiresConfirmation ?? true)
        XCTAssertFalse(source.commands.first { $0.id == .openFinder }?.requiresConfirmation ?? true)
    }

    func testArbitraryShellIsNotSearchable() async {
        let source = SystemCommandSource()
        let dangerousQueries = [
            "logout",
            "注销",
            "sudo rm -rf /",
            "rm -rf",
            "killall Finder",
            "kill process",
            "osascript -e",
            "任意 shell"
        ]

        for query in dangerousQueries {
            let results = await source.search(query: query)
            XCTAssertTrue(results.isEmpty, "Arbitrary shell query should not return executable command: \(query)")
        }
    }

    func testPowerCommandsAreSearchableButRequireConfirmation() async {
        let source = SystemCommandSource()
        let executor = SystemCommandExecutor()
        let pairs: [(query: String, id: CommandID)] = [
            ("shutdown", .shutdownComputer),
            ("关机", .shutdownComputer),
            ("reboot", .restartComputer),
            ("重启系统", .restartComputer),
            ("lock screen", .lockScreen),
            ("sleep", .sleepComputer),
            ("访达", .openFinder),
            ("finder", .openFinder)
        ]

        for pair in pairs {
            let results = await source.search(query: pair.query)
            XCTAssertTrue(
                results.containsCommand(pair.id),
                "Query '\(pair.query)' should surface \(pair.id.rawValue)"
            )
        }

        XCTAssertTrue(executor.requiresConfirmation(.shutdownComputer))
        XCTAssertTrue(executor.requiresConfirmation(.restartComputer))
        XCTAssertTrue(executor.requiresConfirmation(.sleepComputer))
        XCTAssertTrue(executor.requiresConfirmation(.lockScreen))
        XCTAssertFalse(executor.requiresConfirmation(.openFinder))
    }

    func testSearchReturnsOnlyWhitelistCommands() async throws {
        let source = SystemCommandSource()
        // 截图入口已开放：截图查询应返回命令，其命令 ID 也必须在白名单内。
        let screenshotResults = await source.search(query: "截图")
        XCTAssertTrue(screenshotResults.containsCommand(.captureScreenshot))

        let results = await source.search(query: "剪贴板")

        XCTAssertFalse(results.isEmpty)
        for result in results {
            guard let commandID = result.primaryAction.commandID else {
                XCTFail("Command result should route to a quick-launch command action")
                continue
            }
            XCTAssertTrue(AssistantCommandCatalog.allowedIDs.contains(commandID))
            XCTAssertNotEqual(commandID.rawValue, "shutdown")
            XCTAssertNotEqual(commandID.rawValue, "restart")
        }
    }

    func testExecutorRequiresConfirmationBeforeMediumRiskCommands() async throws {
        let spy = SpyClipboardHistoryService()
        let executor = SystemCommandExecutor(clipboardHistoryService: spy)

        XCTAssertTrue(executor.requiresConfirmation(.clearClipboardHistory))
        XCTAssertTrue(executor.requiresConfirmation(.restartFinder))
        XCTAssertTrue(executor.requiresConfirmation(.restartDock))
        XCTAssertFalse(executor.requiresConfirmation(.toggleAppearance))

        do {
            try await executor.execute(.clearClipboardHistory, confirmed: false)
            XCTFail("Expected confirmationRequired error")
        } catch AssistantCommandExecutionError.confirmationRequired(let id) {
            XCTAssertEqual(id, .clearClipboardHistory)
        }
        XCTAssertFalse(spy.didClear)

        try await executor.execute(.clearClipboardHistory, confirmed: true)
        XCTAssertTrue(spy.didClear)
    }

    func testOpenClipboardHistoryPostsDedicatedNotification() async throws {
        let center = NotificationCenter()
        let executor = SystemCommandExecutor(notificationCenter: center)
        let expectation = expectation(
            forNotification: .commandOpenClipboardHistory,
            object: nil,
            notificationCenter: center
        ) { _ in
            XCTAssertTrue(Thread.isMainThread)
            return true
        }

        try await executor.execute(.openClipboardHistory)

        await fulfillment(of: [expectation], timeout: 0.1)
    }

    /// 1.0.0 FeatureGate 关闭：截图命令不登记到执行器，执行应报 unknownCommand
    /// （唯一入口 ScreenshotWindowController.startCapture() 另有守卫兜底）。
    /// 截图入口已开放：执行「截图」命令应广播截图通知，而不是报未知命令。
    func testCaptureScreenshotExecutionPostsNotification() async throws {
        let center = NotificationCenter()
        let executor = SystemCommandExecutor(notificationCenter: center)
        let expectation = expectation(description: "captureScreenshot notification")
        let token = center.addObserver(forName: .commandCaptureScreenshot, object: nil, queue: .main) { _ in
            expectation.fulfill()
        }
        defer { center.removeObserver(token) }

        try await executor.execute(.captureScreenshot)
        await fulfillment(of: [expectation], timeout: 2)
    }

    func testCommandSearchActionExecutorCancelsWhenConfirmationDenied() async throws {
        let commandExecutor = SpyCommandExecutor(requiresConfirmationIDs: [.restartDock])
        let confirmation = StubConfirmationProvider(result: false)
        let executor = CommandSearchActionExecutor(commandExecutor: commandExecutor, confirmationProvider: confirmation)

        try await executor.execute(.runCommand(.restartDock))

        XCTAssertTrue(confirmation.requestedCommands.map(\.id).contains(.restartDock))
        XCTAssertTrue(commandExecutor.executions.isEmpty)
    }

    func testCommandSearchActionExecutorRecordsConfirmedExecution() async throws {
        let commandExecutor = SpyCommandExecutor(requiresConfirmationIDs: [.restartDock])
        let confirmation = StubConfirmationProvider(result: true)
        let executor = CommandSearchActionExecutor(commandExecutor: commandExecutor, confirmationProvider: confirmation)

        try await executor.execute(.runCommand(.restartDock))

        XCTAssertEqual(commandExecutor.executions.count, 1)
        XCTAssertEqual(commandExecutor.executions.first?.0, .restartDock)
        XCTAssertEqual(commandExecutor.executions.first?.1, true)
    }

    func testSearchServiceUsageStatsBoostCommandsAfterSelection() async {
        let source = SystemCommandSource()
        let usage = InMemorySearchUsageStore(now: { Date(timeIntervalSince1970: 1_000) })
        let service = SearchService(sources: [source], usageStore: usage)

        let before = await service.search(query: "权限")
        guard let result = before.results.first(where: { $0.primaryAction == .runPluginAction(.quickLaunchCommand(.checkPermissions)) }) else {
            XCTFail("Expected check permissions command")
            return
        }

        await service.recordSelection(result)
        let after = await service.search(query: "权限")
        let boosted = after.results.first { $0.id == result.id }

        XCTAssertGreaterThan(boosted?.usageScore ?? 0, result.usageScore)
    }
}

private extension Array where Element == SearchResult {
    func containsCommand(_ id: CommandID) -> Bool {
        contains { $0.primaryAction == .runPluginAction(.quickLaunchCommand(id)) }
    }
}

private final class SpyClipboardHistoryService: ClipboardHistoryServiceProtocol {
    private(set) var didClear = false

    func clearAllConfirmation() -> ClipboardClearAllConfirmation {
        ClipboardClearAllConfirmation(
            title: "Clear",
            message: "Cannot undo",
            destructiveButtonTitle: "Clear",
            requiresExplicitConfirmation: true
        )
    }

    func clearAll(confirmed: Bool) async throws {
        guard confirmed else { throw AssistantClipboardRepositoryError.confirmationRequired }
        didClear = true
    }
}

private final class SpyCommandExecutor: CommandExecutorProtocol {
    let requiresConfirmationIDs: Set<CommandID>
    private(set) var executions: [(CommandID, Bool)] = []

    init(requiresConfirmationIDs: Set<CommandID>) {
        self.requiresConfirmationIDs = requiresConfirmationIDs
    }

    func execute(_ commandID: CommandID, confirmed: Bool) async throws {
        executions.append((commandID, confirmed))
    }

    func requiresConfirmation(_ commandID: CommandID) -> Bool {
        requiresConfirmationIDs.contains(commandID)
    }
}

private final class StubConfirmationProvider: CommandConfirmationProviding {
    let result: Bool
    private(set) var requestedCommands: [AssistantCommandDefinition] = []

    init(result: Bool) {
        self.result = result
    }

    func confirm(command: AssistantCommandDefinition) async -> Bool {
        requestedCommands.append(command)
        return result
    }
}
