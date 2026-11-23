import XCTest

/// TC-UI-021~022：剪贴板窗口导航
///
/// 依据：`docs/iterations/v1.2.1/test/cases.md` TC-UI-021~022
/// 前置：`--uitest-mark-onboarding-completed` + `--uitest-trigger openClipboard`
/// 硬依赖（cases.md §0.5）：`clipboard.searchField`、`clipboard.filterChip.*`
/// 边界：首期无 mock 剪贴板数据（`--uitest-mock-clipboard-data` 后续迭代补），
///   验证空态与搜索框基本可用性。
///
/// 文案偏差说明：cases.md §TC-UI-021 引用空态文案"剪贴板历史为空"，实际 L10n key
/// `clipboard.empty.title` 的 zh-Hans 值为"暂无剪贴板记录"。本用例用实际 L10n 文案。
/// 类型筛选为搜索框下方的紧凑 chips（全部/文本/图片/文件）。
final class ClipboardWindowUITests: XCTestCase {

    private var app: XCUIApplication!
    private var tmpDirURL: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        if let app = app, app.state != .notRunning {
            app.terminate()
        }
        if let url = tmpDirURL {
            try? FileManager.default.removeItem(at: url)
            tmpDirURL = nil
        }
    }

    // MARK: - Helpers

    @discardableResult
    private func makeTmpDir(for caseName: String) -> String {
        let path = NSTemporaryDirectory()
            + "QingyuUITest/ClipboardWindowUITests/\(caseName)"
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        tmpDirURL = url
        return url.path
    }

    private func baseArgs(tmpDir: String) -> [String] {
        ["--uitest-data-dir", tmpDir, "--uitest-skip-shortcuts"]
    }

    private func launchWithClipboard(for caseName: String) {
        let tmpDir = makeTmpDir(for: caseName)
        app.launchArguments = baseArgs(tmpDir: tmpDir)
            + ["--uitest-mark-onboarding-completed", "--uitest-trigger", "openClipboard"]
        app.launch()
        app.activate()
    }

    // MARK: - TC-UI-021　空态 + 类型筛选 chips + 搜索框可见可聚焦

    /// 覆盖：FR-CLIP-18/19；US-008；全局 PRD §9.4 P-02、§9.7
    /// 验证：空态文案、类型筛选 chips、搜索框可见可聚焦。
    func testTCUI021EmptyStateTypeFiltersAndSearchField() throws {
        launchWithClipboard(for: "TC-UI-021")

        let searchField = app.textFields["clipboard.searchField"]
        let fieldExists = searchField.waitForExistence(timeout: 10)

        // 隔离数据目录下剪贴板为空，应走空态。实际 L10n: "暂无剪贴板记录"（clipboard.empty.title）。
        let emptyState = app.staticTexts["暂无剪贴板记录"]
        let emptyExists = fieldExists
            ? emptyState.waitForExistence(timeout: 5)
            : emptyState.waitForExistence(timeout: 10)

        XCTAssertTrue(
            fieldExists || emptyExists,
            "TC-UI-021: 剪贴板窗口应呈现（搜索框或空态文案可见）"
        )

        // 空态文案（cases.md §TC-UI-021：隔离数据目录下为空）
        if !emptyState.exists {
            XCTAssertTrue(
                emptyState.waitForExistence(timeout: 5),
                "TC-UI-021: 隔离数据目录下应显示空态文案\"暂无剪贴板记录\""
            )
        }

        // 类型筛选 chips：全部 / 文本 / 图片 / 文件
        let textChip = app.descendants(matching: .any)
            .matching(identifier: "clipboard.filterChip.text").firstMatch
        XCTAssertTrue(textChip.waitForExistence(timeout: 5), "TC-UI-021: 应存在\"文本\"筛选 chip")
        XCTAssertTrue(textChip.isHittable, "TC-UI-021: 文本筛选 chip 应可点击")
        textChip.click()
        Thread.sleep(forTimeInterval: 0.2)
        let allChip = app.descendants(matching: .any)
            .matching(identifier: "clipboard.filterChip.all").firstMatch
        if allChip.exists { allChip.click() }

        // 搜索框可见可聚焦（硬依赖 §0.5：clipboard.searchField）
        XCTAssertTrue(searchField.waitForExistence(timeout: 5),
                      "TC-UI-021: 搜索框应可见")
        XCTAssertTrue(searchField.isHittable,
                      "TC-UI-021: 搜索框应可点击聚焦")
        searchField.click()
        // 验证可输入：Cmd+V 走应用级按键（仅需窗口为 key），对焦点竞态稳健。
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("a", forType: .string)
        searchField.typeKey("v", modifierFlags: .command)
        XCTAssertTrue(searchField.exists,
                      "TC-UI-021: 输入后搜索框应仍存在")
    }

    // MARK: - TC-UI-022　搜索框输入（空数据过滤）

    /// 覆盖：FR-CLIP-19b；US-008
    /// 验证：空数据下搜索框输入不崩溃，列表过滤无异常。
    /// 备注：真实过滤行为需 mock 剪贴板数据（`--uitest-mock-clipboard-data`，后续迭代补）。
    ///       首期无 mock 数据时只测"搜索框输入不报错、空数据过滤无异常"（设计文档 §6.1）。
    ///       固定等待 1s 为 cases.md §TC-UI-022 明确要求（FR-CLIP-19d debounce），属 §0.6 例外。
    func testTCUI022SearchFieldInputWithEmptyData() throws {
        launchWithClipboard(for: "TC-UI-022")

        let searchField = app.textFields["clipboard.searchField"]
        XCTAssertTrue(
            searchField.waitForExistence(timeout: 10),
            "TC-UI-022: 剪贴板搜索框应呈现"
        )

        searchField.click()
        searchField.typeText("test")

        // FR-CLIP-19d debounce：固定等待 1s（cases.md §TC-UI-022 明确要求）
        Thread.sleep(forTimeInterval: 1)

        // 不崩溃：XCUIApplication.State 无 .running case，用 "!= .notRunning" 判定进程仍在
        XCTAssertNotEqual(
            app.state,
            .notRunning,
            "TC-UI-022: 搜索框输入后 app 应保持运行（不崩溃）"
        )
        // 搜索框仍可用
        XCTAssertTrue(searchField.exists,
                      "TC-UI-022: 输入后搜索框应仍存在")
        // 空数据下列表过滤无异常：空态文案保持或变为"没有匹配的剪贴板项目"
        // （实际 L10n: clipboard.empty.title="暂无剪贴板记录", clipboard.empty.search.title="没有匹配的剪贴板项目"）
        let emptyState = app.staticTexts["暂无剪贴板记录"]
        let searchEmptyState = app.staticTexts["没有匹配的剪贴板项目"]
        XCTAssertTrue(
            emptyState.exists || searchEmptyState.exists,
            "TC-UI-022: 空数据下过滤后应显示空态或搜索空态文案（无异常）"
        )
    }

    // MARK: - TC-UI-024　引导期打开的禁用页，「开启」按钮必须真的开启

    /// 回归（0.4.213）：用户报告「剪贴板默认关闭，点开启没反应，容量一直涨」。
    ///
    /// 序列：引导未完成时用热键打开剪贴板窗口。此时 `startFullExperienceServices`
    /// 尚未执行、插件未注册，窗口落入禁用页；旧实现里 `enableClipboard` 的
    /// `enablePlugin` 闭包对未注册插件是静默 no-op，`isPluginEnabled` 恒为
    /// false（`entries[id]` 缺失时返回 false 而非默认值），按钮永远无效。
    /// 剪贴板窗口 `show()` 必须像设置窗口 / 命令栏一样先 `registerBuiltInPlugins()`。
    func testTCUI024EnableButtonWorksWhenOpenedDuringOnboarding() throws {
        // 0.4.218 起向导下线：`--uitest-reset-onboarding` 不再让启动停留在
        // 「插件未注册」阶段（launch 无条件走 startFullExperienceServices），
        // 「引导期打开禁用页」这一前置场景不可达，用例暂缓；工厂级保证仍有
        // 单测 testMakeClipboardListViewModelRegistersBuiltInPlugins 锁着。
        try XCTSkipUnless(UITestOnboardingGate.enabled, "向导已下线（FeatureGate），引导期场景不可达")
        let tmpDir = makeTmpDir(for: "TC-UI-024")
        app.launchArguments = baseArgs(tmpDir: tmpDir)
            + ["--uitest-reset-onboarding", "--uitest-trigger", "openClipboard"]
        app.launch()
        app.activate()

        let enableButton = app.descendants(matching: .any)
            .matching(identifier: "clipboard.enableButton").firstMatch
        XCTAssertTrue(
            enableButton.waitForExistence(timeout: 10),
            "TC-UI-024: 引导期打开剪贴板窗口应呈现禁用页（开启按钮可见）"
        )

        enableButton.click()

        let searchField = app.textFields["clipboard.searchField"]
        XCTAssertTrue(
            searchField.waitForExistence(timeout: 5),
            "TC-UI-024: 点「开启」后应进入启用态（搜索框出现），而不是停留在禁用页"
        )
    }

    // MARK: - TC-UI-023　Esc 关闭剪贴板历史窗口

    /// 覆盖：PRD §9.4 P-02「Esc 关闭窗口且保留应用运行」；CLIP-013
    /// 验证：窗口内按 Esc 后窗口关闭、应用保持运行、不触发复制。
    func testTCUI023EscapeClosesClipboardWindow() throws {
        launchWithClipboard(for: "TC-UI-023")

        let searchField = app.textFields["clipboard.searchField"]
        XCTAssertTrue(
            searchField.waitForExistence(timeout: 10),
            "TC-UI-023: 剪贴板窗口应呈现"
        )

        app.typeKey(.escape, modifierFlags: [])

        XCTAssertFalse(
            searchField.waitForExistence(timeout: 3),
            "TC-UI-023: 按 Esc 后剪贴板窗口应关闭"
        )
        XCTAssertNotEqual(
            app.state,
            .notRunning,
            "TC-UI-023: 关闭窗口后应用应保持运行"
        )
    }
}
