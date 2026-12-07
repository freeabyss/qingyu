import AppKit
import Foundation
import os.log

// MARK: - Assistant MVP Command IDs

extension CommandID {
    static let openSystemSettings = CommandID(rawValue: "openSystemSettings")
    static let openAppSettings = CommandID(rawValue: "openAppSettings")
    static let openDownloads = CommandID(rawValue: "openDownloads")
    static let openApplications = CommandID(rawValue: "openApplications")
    static let openDesktop = CommandID(rawValue: "openDesktop")
    static let openFinder = CommandID(rawValue: "openFinder")
    static let captureScreenshot = CommandID(rawValue: "captureScreenshot")
    static let openClipboardHistory = CommandID(rawValue: "openClipboardHistory")
    static let clearClipboardHistory = CommandID(rawValue: "clearClipboardHistory")
    static let toggleClipboardRecording = CommandID(rawValue: "toggleClipboardRecording")
    static let checkPermissions = CommandID(rawValue: "checkPermissions")
    static let restartFinder = CommandID(rawValue: "restartFinder")
    static let restartDock = CommandID(rawValue: "restartDock")
    static let toggleAppearance = CommandID(rawValue: "toggleAppearance")
    static let lockScreen = CommandID(rawValue: "lockScreen")
    static let sleepComputer = CommandID(rawValue: "sleepComputer")
    static let restartComputer = CommandID(rawValue: "restartComputer")
    static let shutdownComputer = CommandID(rawValue: "shutdownComputer")
}

// MARK: - Command source domain

protocol CommandSourceProtocol: SearchSource {
    var commands: [AssistantCommandDefinition] { get }
}

protocol CommandExecutorProtocol {
    func execute(_ commandID: CommandID, confirmed: Bool) async throws
    func requiresConfirmation(_ commandID: CommandID) -> Bool
}

protocol CommandConfirmationProviding {
    func confirm(command: AssistantCommandDefinition) async -> Bool
}

/// 命令类别：决定结果行的类型标签与基础分。
enum AssistantCommandKind: Hashable {
    case systemCommand
    /// 系统设置面板直达条目。类型标签写「系统设置」而不是「命令」——裸的「通用 / General」
    /// 看不出会打开哪里；基础分与本应用的设置路由持平，同等情况排在其余命令之后。
    case systemSettingsPane

    var typeLabelKey: String {
        switch self {
        case .systemCommand: return "searchPanel.type.command"
        case .systemSettingsPane: return "searchPanel.type.systemSettings"
        }
    }

    var baseScore: Double {
        switch self {
        case .systemCommand: return SourcePriority.command
        case .systemSettingsPane: return SourcePriority.settings
        }
    }
}

struct AssistantCommandDefinition: Identifiable, Hashable {
    let id: CommandID
    /// 中文名。**只用于搜索匹配与拼音**，不再直接当显示名——界面语言可能是
    /// 日文或法文，直接把中文写进结果行会让界面语言失去意义。
    let chineseName: String
    let englishName: String
    /// 显示名本地化 key（`command.<id>.name`）。
    let nameKey: String
    let chineseAliases: [String]
    let englishAliases: [String]
    let pinyin: String
    let initials: String
    let iconSystemName: String
    let requiresConfirmation: Bool
    let kind: AssistantCommandKind

    /// 显示名，随界面语言变化。
    var title: String { L10n.localized(nameKey) }

    /// 副标题用英文名做对照；界面语言是英文时标题已等于英文名，不再重复一行。
    var subtitle: String? { title == englishName ? nil : englishName }

    /// 匹配别名同时包含中英文，因此「用哪种语言输入都能搜到」与界面语言无关。
    var aliases: [String] { chineseAliases + englishAliases + [chineseName, englishName] }

    func candidate() -> SearchTextCandidate {
        SearchTextCandidate(
            text: chineseName,
            aliases: aliases,
            pinyin: pinyin,
            initials: initials
        )
    }
}

enum AssistantCommandExecutionError: LocalizedError, Equatable {
    case unknownCommand(CommandID)
    case confirmationRequired(CommandID)
    case executionFailed(CommandID, String)

    var errorDescription: String? {
        switch self {
        case .unknownCommand(let id):
            return "Unknown command: \(id.rawValue)"
        case .confirmationRequired(let id):
            return "Command requires confirmation: \(id.rawValue)"
        case .executionFailed(let id, let reason):
            return "Command \(id.rawValue) failed: \(reason)"
        }
    }
}

// MARK: - Command catalog

enum AssistantCommandCatalog {
    /// 全量命令定义（含截图命令）。定义永久保留，便于 FeatureGate 恢复后直接生效。
    private static let allCommands: [AssistantCommandDefinition] = [
        command(
            .openSystemSettings,
            zh: "打开系统设置",
            en: "Open System Settings",
            zhAliases: ["系统设置", "设置", "打开系统偏好设置", "系统偏好设置"],
            enAliases: ["system settings", "settings", "preferences", "open preferences"],
            icon: "gearshape"
        ),
        command(
            .openAppSettings,
            zh: "打开本应用设置",
            en: "Open App Settings",
            zhAliases: ["应用设置", "本应用设置", "助手设置", "偏好设置"],
            enAliases: ["app settings", "assistant settings", "preferences"],
            icon: "slider.horizontal.3"
        ),
        command(
            .openDownloads,
            zh: "打开下载目录",
            en: "Open Downloads",
            zhAliases: ["下载", "下载文件夹", "下载目录"],
            enAliases: ["downloads", "download folder", "open downloads"],
            icon: "arrow.down.circle"
        ),
        command(
            .openApplications,
            zh: "打开应用程序目录",
            en: "Open Applications",
            zhAliases: ["应用程序", "应用目录", "程序目录", "打开应用程序"],
            enAliases: ["applications", "apps folder", "open applications"],
            // "app" 符号本身就是一个空圆角方块，和开关/占位符太像；
            // 应用网格图标表意更明确。
            icon: "square.grid.2x2"
        ),
        command(
            .openDesktop,
            zh: "打开桌面目录",
            en: "Open Desktop",
            zhAliases: ["桌面", "桌面文件夹", "桌面目录"],
            enAliases: ["desktop", "desktop folder", "open desktop"],
            icon: "desktopcomputer"
        ),
        command(
            .openFinder,
            zh: "打开访达",
            en: "Open Finder",
            zhAliases: ["访达", "Finder", "打开 Finder", "文件管理器"],
            enAliases: ["finder", "open finder", "files"],
            icon: "folder"
        ),
        command(
            .captureScreenshot,
            zh: "截图",
            en: "Screenshot",
            zhAliases: ["截屏", "屏幕截图", "屏幕截屏", "区域截图", "区域截屏", "选择区域截图", "全屏截图", "全屏截屏", "截取全屏", "窗口截图", "窗口截屏", "截取窗口", "选窗口截图"],
            enAliases: ["capture screenshot", "take screenshot", "capture region", "region screenshot", "area screenshot", "capture full screen", "full screen screenshot", "screen capture", "capture window", "window screenshot"],
            icon: "camera.viewfinder"
        ),
        command(
            .openClipboardHistory,
            zh: "打开剪贴板历史",
            en: "Open Clipboard History",
            zhAliases: ["剪贴板历史", "剪切板历史", "打开剪贴板", "打开剪切板", "剪贴板", "剪切板"],
            enAliases: ["clipboard history", "open clipboard", "clipboard"],
            icon: "clipboard"
        ),
        command(
            .clearClipboardHistory,
            zh: "清空剪贴板历史",
            en: "Clear Clipboard History",
            zhAliases: ["清空历史", "清除剪贴板", "删除剪贴板历史"],
            enAliases: ["clear clipboard", "clear history", "clear clipboard history"],
            icon: "trash",
            requiresConfirmation: true
        ),
        command(
            .toggleClipboardRecording,
            zh: "暂停或恢复剪贴板记录",
            en: "Pause or Resume Clipboard Recording",
            zhAliases: ["暂停剪贴板", "恢复剪贴板", "切换剪贴板记录", "剪贴板记录"],
            enAliases: ["pause clipboard", "resume clipboard", "toggle clipboard", "clipboard recording"],
            icon: "pause.circle"
        ),
        command(
            .checkPermissions,
            zh: "检查权限状态",
            en: "Check Permissions",
            zhAliases: ["权限", "检查权限", "权限状态", "查看权限"],
            enAliases: ["permissions", "check permissions", "permission status"],
            icon: "checkmark.shield"
        ),
        command(
            .restartFinder,
            zh: "重启 Finder",
            en: "Restart Finder",
            zhAliases: ["重启访达", "重启 Finder", "重新启动 Finder", "重新启动访达"],
            enAliases: ["restart finder", "relaunch finder"],
            icon: "face.smiling",
            requiresConfirmation: true
        ),
        command(
            .restartDock,
            zh: "重启 Dock",
            en: "Restart Dock",
            zhAliases: ["重启程序坞", "重新启动 Dock", "重新启动程序坞"],
            enAliases: ["restart dock", "relaunch dock"],
            icon: "dock.rectangle",
            requiresConfirmation: true
        ),
        command(
            .toggleAppearance,
            zh: "切换深色或浅色模式",
            en: "Toggle Appearance",
            zhAliases: ["切换深色模式", "切换浅色模式", "深色模式", "浅色模式", "外观"],
            enAliases: ["toggle appearance", "dark mode", "light mode", "toggle dark mode"],
            icon: "circle.lefthalf.filled"
        ),
        command(
            .lockScreen,
            zh: "锁定屏幕",
            en: "Lock Screen",
            zhAliases: ["锁屏", "锁定", "立即锁屏", "锁住屏幕"],
            enAliases: ["lock screen", "lock", "lock mac", "screen lock"],
            icon: "lock",
            requiresConfirmation: true
        ),
        command(
            .sleepComputer,
            zh: "睡眠",
            en: "Sleep",
            zhAliases: ["休眠", "立即睡眠", "让电脑睡眠", "睡眠电脑"],
            enAliases: ["sleep", "sleep mac", "put mac to sleep"],
            icon: "moon.zzz",
            requiresConfirmation: true
        ),
        command(
            .restartComputer,
            zh: "重新启动 Mac",
            en: "Restart Mac",
            zhAliases: ["重启", "重新启动", "重启电脑", "重启系统", "重启 Mac", "Restart"],
            enAliases: ["restart", "restart mac", "reboot", "reboot mac"],
            icon: "arrow.triangle.2.circlepath",
            requiresConfirmation: true
        ),
        command(
            .shutdownComputer,
            zh: "关机",
            en: "Shut Down",
            zhAliases: ["关闭电脑", "关机电脑", "立即关机", "Shut Down"],
            enAliases: ["shutdown", "shut down", "power off", "turn off mac"],
            icon: "power",
            requiresConfirmation: true
        )
    ]

    /// 内置命令：1.0.0 截图入口整体隐藏（FeatureGate），
    /// `captureScreenshot` 不登记、不返回；定义保留在 `allCommands`。
    static let builtInCommands: [AssistantCommandDefinition] = allCommands.filter { command in
        FeatureGate.screenshotEnabled || command.id != .captureScreenshot
    }

    /// 当前生效的命令目录：内置命令 + 本机已安装的系统设置面板直达命令
    /// （`SystemSettingsPaneCatalog`）。
    static let commands: [AssistantCommandDefinition] =
        builtInCommands + SystemSettingsPaneCatalog.installedPanes.map(\.command)

    static let allowedIDs = Set(commands.map(\.id))
    static let byID = Dictionary(uniqueKeysWithValues: commands.map { ($0.id, $0) })

    private static func command(
        _ id: CommandID,
        zh: String,
        en: String,
        zhAliases: [String],
        enAliases: [String],
        icon: String,
        requiresConfirmation: Bool = false
    ) -> AssistantCommandDefinition {
        AssistantCommandDefinition(
            id: id,
            chineseName: zh,
            englishName: en,
            nameKey: "command.\(id.rawValue).name",
            chineseAliases: zhAliases,
            englishAliases: enAliases,
            pinyin: PinyinHelper.toPinyin(zh),
            initials: PinyinHelper.toInitials(zh),
            iconSystemName: icon,
            requiresConfirmation: requiresConfirmation,
            kind: .systemCommand
        )
    }
}

// MARK: - Assistant MVP command source

/// Search source for the Assistant built-in command whitelist.
///
/// The catalog is intentionally closed: it exposes the built-in commands
/// registered with the quick-launch plugin (screenshot is a single "截图"
/// entry per PRD「截图与贴图」规则 1). It does not parse arbitrary user text
/// as shell. Power actions (sleep / restart / shut down / lock) require an
/// explicit confirmation before running.
final class SystemCommandSource: CommandSourceProtocol {
    let id: SearchSourceID = .command
    let displayName = "Commands"
    let isEnabledInSearch = true

    let commands: [AssistantCommandDefinition]
    private let logger = Logger.search

    init(commands: [AssistantCommandDefinition] = AssistantCommandCatalog.commands) {
        self.commands = commands
    }

    func canSearch(query: String) -> Bool {
        SearchTriggerRules.standardMinimumLength(sourceID: .command, query: query)
    }

    func search(query: String) async -> [SearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSearch(query: trimmed) else { return [] }

        let matches = matchedCommands(query: trimmed)
        logger.info("CommandSource search '\(trimmed, privacy: .public)': \(matches.count) results")
        return matches.map { match in
            SearchResult(
                id: SearchResultID(rawValue: "command:\(match.command.id.rawValue)"),
                sourceID: .command,
                title: match.command.title,
                subtitle: match.command.subtitle,
                icon: .systemSymbol(match.command.iconSystemName),
                typeLabel: L10n.localized(match.command.kind.typeLabelKey),
                baseScore: match.command.kind.baseScore,
                matchScore: match.kind.score,
                usageScore: 0,
                primaryAction: .runPluginAction(.quickLaunchCommand(match.command.id)),
                secondaryActions: []
            )
        }
    }

    private struct CommandMatch {
        let command: AssistantCommandDefinition
        let kind: SearchTextMatcher.MatchKind
    }

    private func matchedCommands(query: String) -> [CommandMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        return commands.compactMap { command -> CommandMatch? in
            guard let kind = Self.match(query: trimmed, command: command) else { return nil }
            return CommandMatch(command: command, kind: kind)
        }
        .sorted { lhs, rhs in
            if lhs.kind != rhs.kind { return lhs.kind < rhs.kind }
            return lhs.command.chineseName.localizedCaseInsensitiveCompare(rhs.command.chineseName) == .orderedAscending
        }
    }

    private static func match(query: String, command: AssistantCommandDefinition) -> SearchTextMatcher.MatchKind? {
        let kind = SearchTextMatcher.match(query: query, candidate: command.candidate())
        guard kind == nil, command.kind == .systemSettingsPane else { return kind }
        return settingsPaneMatchWithoutTrailingSettingsSuffix(query: query, candidate: command.candidate())
    }

    /// 「显示器设置」「display settings」：面板本身就是设置页，用户习惯带「设置」后缀输入，
    /// 剥掉后缀再匹配一次。不能改用带「设置」的别名——匹配器对别名做包含匹配，
    /// 那样裸查询「设置」会把全部面板都召回。
    private static func settingsPaneMatchWithoutTrailingSettingsSuffix(
        query: String,
        candidate: SearchTextCandidate
    ) -> SearchTextMatcher.MatchKind? {
        for suffix in ["设置", " settings"] where query.hasSuffix(suffix) {
            let stripped = query.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
            // 剥完只剩一个字符（或空串）时不再匹配：「设置」「a settings」没有指向任何面板。
            guard stripped.count >= 2 else { continue }
            if let kind = SearchTextMatcher.match(query: stripped, candidate: candidate) { return kind }
        }
        return nil
    }
}

// MARK: - Safe command execution

final class SystemCommandExecutor: CommandExecutorProtocol {
    private let commandLookup: [CommandID: AssistantCommandDefinition]
    private let clipboardHistoryService: ClipboardHistoryServiceProtocol?
    private let workspace: NSWorkspace
    private let notificationCenter: NotificationCenter
    private let userDefaults: UserDefaults

    init(
        commands: [AssistantCommandDefinition] = AssistantCommandCatalog.commands,
        clipboardHistoryService: ClipboardHistoryServiceProtocol? = nil,
        workspace: NSWorkspace = .shared,
        notificationCenter: NotificationCenter = .default,
        userDefaults: UserDefaults = .standard
    ) {
        self.commandLookup = Dictionary(uniqueKeysWithValues: commands.map { ($0.id, $0) })
        self.clipboardHistoryService = clipboardHistoryService
        self.workspace = workspace
        self.notificationCenter = notificationCenter
        self.userDefaults = userDefaults
    }

    func requiresConfirmation(_ commandID: CommandID) -> Bool {
        commandLookup[commandID]?.requiresConfirmation ?? false
    }

    func execute(_ commandID: CommandID, confirmed: Bool = false) async throws {
        guard let command = commandLookup[commandID] else {
            throw AssistantCommandExecutionError.unknownCommand(commandID)
        }
        guard !command.requiresConfirmation || confirmed else {
            throw AssistantCommandExecutionError.confirmationRequired(commandID)
        }

        switch commandID {
        case .openSystemSettings:
            guard let settingsURL = URL(string: "x-apple.systempreferences:") else {
                throw AssistantCommandExecutionError.executionFailed(commandID, "Invalid system settings URL")
            }
            try openURL(settingsURL, commandID: commandID)
        case .openAppSettings:
            await postOnMainActor(name: .openManagementCenter, object: SettingsRoute.general)
        case .openDownloads:
            workspace.open(FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads"))
        case .openApplications:
            workspace.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
        case .openDesktop:
            workspace.open(FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop"))
        case .openFinder:
            openFinder(commandID: commandID)
        case .captureScreenshot:
            await postOnMainActor(name: .commandCaptureScreenshot)
        case .openClipboardHistory:
            await postOnMainActor(name: .commandOpenClipboardHistory)
        case .clearClipboardHistory:
            guard let clipboardHistoryService else { return }
            try await clipboardHistoryService.clearAll(confirmed: true)
        case .toggleClipboardRecording:
            await postOnMainActor(name: .commandToggleClipboardRecording)
        case .checkPermissions:
            await postOnMainActor(name: .openManagementCenter, object: SettingsRoute.general)
        case .restartFinder:
            restartRunningApplication(bundleIdentifier: "com.apple.finder")
            if let finderURL = workspace.urlForApplication(withBundleIdentifier: "com.apple.finder") {
                workspace.open(finderURL)
            }
        case .restartDock:
            restartRunningApplication(bundleIdentifier: "com.apple.dock")
        case .toggleAppearance:
            toggleAppearance()
        case .lockScreen:
            // CGSession was removed on recent macOS; try known lock helpers in order.
            let lockCandidates = [
                "/System/Library/CoreServices/RemoteManagement/AppleVNCServer.bundle/Contents/Support/LockScreen.app",
                "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession",
                "/System/Library/CoreServices/User Management/CGSession"
            ]
            if let appURL = lockCandidates
                .map({ URL(fileURLWithPath: $0) })
                .first(where: { FileManager.default.fileExists(atPath: $0.path) })
            {
                if appURL.pathExtension == "app" {
                    workspace.open(appURL)
                } else {
                    try runProcess(launchPath: appURL.path, arguments: ["-suspend"], commandID: commandID)
                }
            } else {
                // Ctrl+Cmd+Q is the system lock shortcut.
                try runAppleScript(
                    "tell application \"System Events\" to keystroke \"q\" using {command down, control down}",
                    commandID: commandID
                )
            }
        case .sleepComputer:
            // `pmset sleepnow` does not require Automation permission.
            try runProcess(launchPath: "/usr/bin/pmset", arguments: ["sleepnow"], commandID: commandID)
        case .restartComputer:
            try runAppleScript("tell application \"System Events\" to restart", commandID: commandID)
        case .shutdownComputer:
            try runAppleScript("tell application \"System Events\" to shut down", commandID: commandID)
        default:
            // 面板直达命令没有逐条 case：按命令 ID 回查目录，用本机已安装的标识打开。
            guard let pane = SystemSettingsPaneCatalog.pane(for: commandID) else {
                throw AssistantCommandExecutionError.unknownCommand(commandID)
            }
            guard let url = pane.url() else {
                throw AssistantCommandExecutionError.executionFailed(commandID, "System Settings pane is not installed")
            }
            try openURL(url, commandID: commandID)
        }
    }

    private func openFinder(commandID: CommandID) {
        if let finderURL = workspace.urlForApplication(withBundleIdentifier: "com.apple.finder") {
            workspace.openApplication(at: finderURL, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        workspace.open(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app", isDirectory: true))
    }

    /// Fixed-path / fixed-argument launch — no shell interpolation.
    /// Waits for exit and surfaces stderr so failures are visible in the toast.
    private func runProcess(
        launchPath: String,
        arguments: [String],
        commandID: CommandID
    ) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let stderr = Pipe()
        process.standardError = stderr
        process.standardOutput = Pipe()

        do {
            try process.run()
        } catch {
            throw AssistantCommandExecutionError.executionFailed(commandID, error.localizedDescription)
        }
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let data = stderr.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw AssistantCommandExecutionError.executionFailed(
                commandID,
                message?.isEmpty == false ? message! : "exit \(process.terminationStatus)"
            )
        }
    }

    private func runAppleScript(_ source: String, commandID: CommandID) throws {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            throw AssistantCommandExecutionError.executionFailed(commandID, "Unable to create AppleScript")
        }
        script.executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String
                ?? error[NSAppleScript.errorBriefMessage] as? String
                ?? "AppleScript failed"
            Logger.search.error("Power command \(commandID.rawValue, privacy: .public) AppleScript error: \(message, privacy: .public)")
            throw AssistantCommandExecutionError.executionFailed(commandID, message)
        }
    }

    private func openURL(_ url: URL, commandID: CommandID) throws {
        if workspace.open(url) { return }
        // -600 procNotFound can still mean the folder/document was handed off;
        // double-check via file existence + a second open, then fail clearly.
        if FileManager.default.fileExists(atPath: url.path), workspace.open(url) {
            return
        }
        throw AssistantCommandExecutionError.executionFailed(
            commandID,
            "NSWorkspace refused to open URL: \(url.path)"
        )
    }

    /// NotificationCenter delivers synchronously on the posting thread. These
    /// notifications are consumed by AppKit window controllers, so posting from
    /// a search task's cooperative executor would make them touch NSWindow off
    /// the main thread and trip AppKit's queue precondition.
    private func postOnMainActor(name: Notification.Name, object: Any? = nil) async {
        await MainActor.run {
            notificationCenter.post(name: name, object: object)
        }
    }

    private func restartRunningApplication(bundleIdentifier: String) {
        workspace.runningApplications
            .filter { $0.bundleIdentifier == bundleIdentifier }
            .forEach { app in
                if !app.terminate() {
                    app.forceTerminate()
                }
            }
    }

    private func toggleAppearance() {
        Task { @MainActor in
            NSApp.effectiveAppearance.name == .darkAqua
                ? NSApp.appearance = NSAppearance(named: .aqua)
                : (NSApp.appearance = NSAppearance(named: .darkAqua))
        }
    }
}

final class CommandSearchActionExecutor: SearchActionExecutorProtocol {
    private let commandExecutor: CommandExecutorProtocol
    private let confirmationProvider: CommandConfirmationProviding?

    init(commandExecutor: CommandExecutorProtocol, confirmationProvider: CommandConfirmationProviding? = nil) {
        self.commandExecutor = commandExecutor
        self.confirmationProvider = confirmationProvider
    }

    func execute(_ action: SearchAction) async throws {
        guard case .runCommand(let commandID) = action else { return }
        let confirmed: Bool
        if commandExecutor.requiresConfirmation(commandID) {
            guard let command = AssistantCommandCatalog.byID[commandID] else {
                throw AssistantCommandExecutionError.unknownCommand(commandID)
            }
            confirmed = await confirmationProvider?.confirm(command: command) ?? false
            guard confirmed else { return }
        } else {
            confirmed = false
        }
        try await commandExecutor.execute(commandID, confirmed: confirmed)
    }
}

extension Notification.Name {
    static let commandCaptureScreenshot = Notification.Name("com.freeabyss.qingyu.command.captureScreenshot")
    static let commandOpenClipboardHistory = Notification.Name("com.freeabyss.qingyu.command.openClipboardHistory")
    static let commandToggleClipboardRecording = Notification.Name("com.freeabyss.qingyu.command.toggleClipboardRecording")
    static let commandCheckPermissions = Notification.Name("com.freeabyss.qingyu.command.checkPermissions")
}
