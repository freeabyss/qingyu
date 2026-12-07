import AppKit
import XCTest
@testable import Qingyu

final class SystemSettingsPaneCatalogTests: XCTestCase {
    private let displaysURL = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")

    // MARK: - Catalog integrity

    func testEveryPaneIDHasExactlyOneDefinition() {
        let ids = SystemSettingsPaneCatalog.all.map(\.id)

        XCTAssertEqual(ids.count, SystemSettingsPaneID.allCases.count)
        XCTAssertEqual(Set(ids), Set(SystemSettingsPaneID.allCases))
    }

    func testPaneIdentifiersAreNotSharedBetweenPanes() {
        let identifiers = SystemSettingsPaneCatalog.all.flatMap(\.identifiers)

        XCTAssertEqual(identifiers.count, Set(identifiers).count)
    }

    func testPaneDefinitionsCarryBilingualNamesAliasesAndLocalizedTitles() {
        for pane in SystemSettingsPaneCatalog.all {
            XCTAssertFalse(pane.chineseName.isEmpty, "\(pane.id)")
            XCTAssertFalse(pane.englishName.isEmpty, "\(pane.id)")
            XCTAssertFalse(pane.chineseAliases.isEmpty, "\(pane.id) 应有中文别名")
            XCTAssertFalse(pane.englishAliases.isEmpty, "\(pane.id) 应有英文别名")
            XCTAssertFalse(pane.identifiers.isEmpty, "\(pane.id)")
            // 匹配器对别名做包含匹配：别名里带「设置」「settings」会让裸查询「设置」召回全部面板。
            XCTAssertTrue(pane.chineseAliases.allSatisfy { !$0.contains("设置") }, "\(pane.id) 的中文别名不得含「设置」")
            XCTAssertTrue(pane.englishAliases.allSatisfy { !$0.lowercased().contains("settings") }, "\(pane.id) 的英文别名不得含 settings")
            // 缺 key 时 NSLocalizedString 原样返回 key。
            XCTAssertNotEqual(L10n.localized(pane.titleKey), pane.titleKey, "\(pane.id) 缺显示名本地化")
        }
    }

    func testPaneIconsResolveAsSystemSymbols() {
        for pane in SystemSettingsPaneCatalog.all {
            XCTAssertNotNil(
                NSImage(systemSymbolName: pane.iconSystemName, accessibilityDescription: nil),
                "\(pane.id) 的图标 \(pane.iconSystemName) 不是有效的 SF Symbol"
            )
        }
    }

    func testCommandIDRoundTripsToItsPane() {
        for pane in SystemSettingsPaneCatalog.all {
            XCTAssertEqual(pane.command.id.systemSettingsPaneID, pane.id)
            XCTAssertEqual(SystemSettingsPaneCatalog.pane(for: pane.commandID)?.id, pane.id)
        }

        XCTAssertNil(CommandID.openSystemSettings.systemSettingsPaneID)
        XCTAssertNil(SystemSettingsPaneCatalog.pane(for: .openSystemSettings))
    }

    // MARK: - Installed-pane filtering

    func testOnlyPanesWithAnInstalledIdentifierAreExposed() {
        let installed: Set<String> = [
            "com.apple.wifi-settings-extension",
            "com.apple.Displays-Settings.extension",
            "com.apple.nonexistent.extension"
        ]

        XCTAssertEqual(SystemSettingsPaneCatalog.installedPanes(in: installed).map(\.id), [.wifi, .displays])
    }

    func testRemovedPaneIsHiddenOnceItsExtensionIsGone() {
        // macOS 26 把「屏幕保护程序」并入「墙纸」：磁盘上没有它的扩展，就不该出现在搜索里。
        var installed = Set(SystemSettingsPaneCatalog.all.flatMap(\.identifiers))
        installed.remove("com.apple.ScreenSaver-Settings.extension")

        XCTAssertFalse(SystemSettingsPaneCatalog.installedPanes(in: installed).map(\.id).contains(.screenSaver))
    }

    func testURLTargetsTheInstalledIdentifier() throws {
        let displays = try XCTUnwrap(SystemSettingsPaneCatalog.pane(with: .displays))

        XCTAssertEqual(displays.url(in: ["com.apple.Displays-Settings.extension"]), displaysURL)
        XCTAssertNil(displays.url(in: []))
    }

    func testGeneralPrefersTheNewestInstalledIdentifier() throws {
        let general = try XCTUnwrap(SystemSettingsPaneCatalog.pane(with: .general))

        XCTAssertEqual(
            general.url(in: ["com.apple.systempreferences.GeneralSettings", "com.apple.settings.about"])?.absoluteString,
            "x-apple.systempreferences:com.apple.systempreferences.GeneralSettings"
        )
        XCTAssertEqual(
            general.url(in: ["com.apple.settings.about"])?.absoluteString,
            "x-apple.systempreferences:com.apple.settings.about"
        )
    }

    func testCatalogExposesExactlyTheInstalledPanesAsCommands() {
        let paneCommands = AssistantCommandCatalog.commands.filter { $0.kind == .systemSettingsPane }

        XCTAssertEqual(paneCommands.map(\.id), SystemSettingsPaneCatalog.installedPanes.map(\.commandID))
        XCTAssertTrue(AssistantCommandCatalog.builtInCommands.allSatisfy { $0.kind == .systemCommand })
        XCTAssertTrue(AssistantCommandCatalog.allowedIDs.isSuperset(of: paneCommands.map(\.id)))
    }

    // MARK: - Installed-pane scan

    func testScanKeepsOnlySettingsExtensionsAndSidebarEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SystemSettingsPaneLocatorTests-")
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let extensions = root.appendingPathComponent("Extensions", isDirectory: true)
        try makeExtension(
            at: extensions.appendingPathComponent("FakeDisplays.appex"),
            identifier: "test.displays",
            extensionPoint: SystemSettingsPaneLocator.settingsExtensionPoint
        )
        try makeExtension(
            at: extensions.appendingPathComponent("Unrelated.appex"),
            identifier: "test.unrelated",
            extensionPoint: "com.apple.other.extension"
        )
        // 没有扩展点声明的扩展包、没有 Info.plist 的目录、非 .appex 条目都不算面板。
        try makeExtension(
            at: extensions.appendingPathComponent("NoExtensionPoint.appex"),
            identifier: "test.no-extension-point",
            extensionPoint: nil
        )
        try FileManager.default.createDirectory(at: extensions.appendingPathComponent("Broken.appex"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: extensions.appendingPathComponent("Notes.txt"), withIntermediateDirectories: true)
        let sidebar = root.appendingPathComponent("Sidebar.plist")
        try PropertyListSerialization.data(
            fromPropertyList: [["content": ["test.general", "test.family"]], ["title": "SECTION_OTHERS"]],
            format: .xml,
            options: 0
        ).write(to: sidebar)

        // 侧栏定义只取各分组的 content；分组标题（SECTION_OTHERS）不是面板标识。
        let installed = SystemSettingsPaneLocator.scan(
            extensionDirectories: [extensions.path, root.appendingPathComponent("Missing").path],
            sidebarDefinitionURL: sidebar
        )

        XCTAssertEqual(installed, ["test.displays", "test.general", "test.family"])
    }

    func testScanToleratesMissingDirectoriesAndSidebarDefinition() {
        XCTAssertTrue(SystemSettingsPaneLocator.scan(extensionDirectories: [], sidebarDefinitionURL: nil).isEmpty)
    }

    func testRealScanFindsTheBuiltInSystemSettingsPanes() throws {
        guard FileManager.default.fileExists(atPath: "/System/Applications/System Settings.app") else {
            throw XCTSkip("本机没有「系统设置」（macOS 12 及更早），面板直达整体不可用")
        }

        XCTAssertTrue(SystemSettingsPaneCatalog.installedIdentifiers.contains("com.apple.Displays-Settings.extension"))
        XCTAssertTrue(SystemSettingsPaneCatalog.installedPanes.contains { $0.id == .displays })
        // 本机暴露的每个面板都必须解析得出直达 URL，否则搜索会给出打不开的结果。
        XCTAssertTrue(SystemSettingsPaneCatalog.installedPanes.allSatisfy { $0.url() != nil })
    }

    private func makeExtension(at url: URL, identifier: String, extensionPoint: String?) throws {
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundleIdentifier": identifier]
        if let extensionPoint {
            info["EXAppExtensionAttributes"] = ["EXExtensionPointIdentifier": extensionPoint]
        }
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: url.appendingPathComponent("Contents/Info.plist"))
    }

    // MARK: - Search

    private func paneSource(_ pane: SystemSettingsPaneID) -> SystemCommandSource {
        SystemCommandSource(commands: [SystemSettingsPaneCatalog.pane(with: pane)!.command])
    }

    func testPaneIsSearchableByChineseEnglishPinyinAndInitials() async {
        let source = paneSource(.displays)
        let expected = [SearchResultID(rawValue: "command:openSystemSettingsPane.displays")]

        for query in ["显示器", "显示", "xianshiqi", "xsq", "displays", "display", "屏幕"] {
            let results = await source.search(query: query)
            XCTAssertEqual(results.map(\.id), expected, "查询 '\(query)' 应只命中显示器面板")
        }
    }

    func testPaneResultIsANonDangerousCommandLabelledAsSystemSettings() async throws {
        let source = paneSource(.displays)

        let results = await source.search(query: "displays")
        let result = try XCTUnwrap(results.first)

        XCTAssertEqual(result.sourceID, .command)
        XCTAssertEqual(result.baseScore, SourcePriority.settings)
        XCTAssertEqual(result.typeLabel, L10n.localized("searchPanel.type.systemSettings"))
        XCTAssertNotEqual(result.typeLabel, L10n.localized("searchPanel.type.command"))
        XCTAssertEqual(result.primaryAction, .runPluginAction(.quickLaunchCommand(.openSystemSettingsPane(.displays))))
        XCTAssertTrue(result.secondaryActions.isEmpty)
        XCTAssertFalse(SystemCommandExecutor().requiresConfirmation(.openSystemSettingsPane(.displays)))
    }

    func testTrailingSettingsSuffixMatchesButBareSettingsDoesNot() async {
        let source = SystemCommandSource(commands: SystemSettingsPaneCatalog.all.map(\.command))
        let cases: [(query: String, pane: SystemSettingsPaneID)] = [
            ("显示设置", .displays),
            ("声音设置", .sound),
            ("通用设置", .general),
            ("display settings", .displays),
            ("sound settings", .sound),
            ("general settings", .general)
        ]
        for testCase in cases {
            let results = await source.search(query: testCase.query)
            XCTAssertTrue(
                results.contains { $0.id.rawValue == "command:openSystemSettingsPane.\(testCase.pane.rawValue)" },
                "查询 '\(testCase.query)' 应命中 \(testCase.pane.rawValue)"
            )
        }

        // 「设置」「settings」没有指向任何面板：上面的后缀写法不能靠带「设置」的别名来支持。
        let bareChinese = await source.search(query: "设置")
        XCTAssertTrue(bareChinese.isEmpty, "裸查询「设置」不应召回任何面板：\(bareChinese.map(\.title))")
        let bareEnglish = await source.search(query: "settings")
        XCTAssertTrue(bareEnglish.isEmpty, "裸查询 settings 不应召回任何面板：\(bareEnglish.map(\.title))")
    }

    func testBuiltInCommandStaysAheadOfTheSameNamedPane() async throws {
        try XCTSkipUnless(
            SystemSettingsPaneCatalog.installedPanes.contains { $0.id == .lockScreen },
            "本机未安装锁定屏幕面板"
        )
        let service = SearchService(sources: [SystemCommandSource()])

        // 「锁定屏幕」既是内置命令（立即锁屏，需确认）也是系统设置面板：
        // 回车落点不能因为多了面板而从命令变成面板。
        for query in ["lock screen", "锁屏", "锁定屏幕"] {
            let results = await service.search(query: query).results

            XCTAssertEqual(
                results.first?.primaryAction,
                .runPluginAction(.quickLaunchCommand(.lockScreen)),
                "查询 '\(query)' 的首条应是内置的锁定屏幕命令"
            )
            XCTAssertTrue(results.contains { $0.id.rawValue == "command:openSystemSettingsPane.lockScreen" }, "查询 '\(query)' 应同时给出锁定屏幕面板")
        }
    }

    func testAppAboutPageStaysAheadOfTheSystemAboutPane() async throws {
        try XCTSkipUnless(
            SystemSettingsPaneCatalog.installedPanes.contains { $0.id == .about },
            "本机未安装关于本机面板"
        )
        let service = SearchService(sources: [SystemCommandSource(), SettingsSource()])

        // 「About」既是本应用的关于页也是系统设置的关于本机面板：英文界面下两行标题、
        // 分数完全相同，先后不能取决于各搜索源返回的顺序，且本应用的页面在前。
        for _ in 0..<5 {
            let results = await service.search(query: "about").results
            XCTAssertEqual(results.first?.primaryAction, .openSettings(.about))
        }
    }

    // MARK: - Execution

    func testExecutingAPaneCommandOpensTheInstalledPaneURL() async throws {
        try XCTSkipUnless(SystemSettingsPaneCatalog.pane(with: .displays)?.url() != nil, "本机未安装显示器面板")
        let workspace = SpyWorkspace()
        let displays = try XCTUnwrap(SystemSettingsPaneCatalog.pane(with: .displays))
        let executor = SystemCommandExecutor(commands: [displays.command], workspace: workspace)

        try await executor.execute(displays.commandID)

        XCTAssertEqual(workspace.openedURLs, [displaysURL!])
    }

    func testPaneCommandFailsClearlyWhenWorkspaceRefusesToOpen() async throws {
        try XCTSkipUnless(SystemSettingsPaneCatalog.pane(with: .displays)?.url() != nil, "本机未安装显示器面板")
        let workspace = SpyWorkspace()
        workspace.openSucceeds = false
        let displays = try XCTUnwrap(SystemSettingsPaneCatalog.pane(with: .displays))
        let executor = SystemCommandExecutor(commands: [displays.command], workspace: workspace)

        do {
            try await executor.execute(displays.commandID)
            XCTFail("Expected executionFailed")
        } catch AssistantCommandExecutionError.executionFailed(let commandID, _) {
            XCTAssertEqual(commandID, displays.commandID)
        }
    }

    func testPaneCommandWithoutACatalogEntryIsRejected() async {
        let executor = SystemCommandExecutor(commands: [], workspace: SpyWorkspace())

        do {
            try await executor.execute(.openSystemSettingsPane(.displays))
            XCTFail("Expected unknownCommand")
        } catch {
            XCTAssertEqual(error as? AssistantCommandExecutionError, .unknownCommand(.openSystemSettingsPane(.displays)))
        }
    }
}

private final class SpyWorkspace: NSWorkspace {
    var openSucceeds = true
    private(set) var openedURLs: [URL] = []

    override func open(_ url: URL) -> Bool {
        openedURLs.append(url)
        return openSucceeds
    }
}
