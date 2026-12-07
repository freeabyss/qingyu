import Foundation

// MARK: - System Settings panes

/// 「系统设置」里面板的稳定键：只出现在命令 ID 与本地化 key 里
/// （`openSystemSettingsPane.<key>`）。真正用来打开面板的是
/// `SystemSettingsPane.identifiers`，两者不要混用。
enum SystemSettingsPaneID: String, CaseIterable, Hashable {
    case appleAccount
    case wifi
    case bluetooth
    case network
    case battery
    case notifications
    case sound
    case focus
    case screenTime
    case general
    // 「通用」的二级页。
    case about
    case softwareUpdate
    case storage
    case airDrop
    case transferOrReset
    case startupDisk
    case languageRegion
    case dateTime
    case sharing
    case timeMachine
    case loginItems
    case appearance
    case accessibility
    case controlCenter
    case siri
    case spotlight
    case privacySecurity
    case desktopDock
    case displays
    case wallpaper
    case screenSaver
    case lockScreen
    case touchIdPassword
    case usersGroups
    case internetAccounts
    case gameCenter
    case walletApplePay
    case keyboard
    case mouse
    case trackpad
    case gameControllers
    case printersScanners
}

extension CommandID {
    /// 系统设置面板直达命令：`openSystemSettingsPane.<面板键>`。
    static func openSystemSettingsPane(_ pane: SystemSettingsPaneID) -> CommandID {
        CommandID(rawValue: "openSystemSettingsPane.\(pane.rawValue)")
    }

    /// 该命令对应的系统设置面板；内置命令返回 nil。
    var systemSettingsPaneID: SystemSettingsPaneID? {
        let prefix = "openSystemSettingsPane."
        guard rawValue.hasPrefix(prefix) else { return nil }
        return SystemSettingsPaneID(rawValue: String(rawValue.dropFirst(prefix.count)))
    }
}

/// 一个可直达的系统设置面板：既是搜索条目（中英文名、别名、图标），也是打开目标。
struct SystemSettingsPane: Identifiable, Hashable {
    let id: SystemSettingsPaneID
    /// 中文名：匹配与拼音的基准文本，**与界面语言无关**（同 `SettingsSearchRoute.title`）。
    let chineseName: String
    let englishName: String
    let chineseAliases: [String]
    let englishAliases: [String]
    let iconSystemName: String
    /// 面板标识，按优先级排列。同一个面板在不同系统版本里标识可能不同——「通用」在
    /// macOS 13–15 是 `com.apple.settings.about`，26 起换成
    /// `com.apple.systempreferences.GeneralSettings`——取第一个本机已安装的。
    let identifiers: [String]

    var commandID: CommandID { .openSystemSettingsPane(id) }

    /// 显示名本地化 key：`command.openSystemSettingsPane.<key>.name`。
    var titleKey: String { "command.\(commandID.rawValue).name" }

    /// 第一个本机已安装的标识；一个都没有时为 nil。
    func identifier(in installed: Set<String>) -> String? {
        identifiers.first { installed.contains($0) }
    }

    /// 直达 URL。本机没有任何已安装标识时为 nil——那种面板不该出现在搜索里。
    func url(in installed: Set<String> = SystemSettingsPaneCatalog.installedIdentifiers) -> URL? {
        identifier(in: installed).flatMap { URL(string: "x-apple.systempreferences:\($0)") }
    }

    /// 作为命令条目的定义：与内置命令同走搜索、确认、黑名单与用量统计链路。
    var command: AssistantCommandDefinition {
        AssistantCommandDefinition(
            id: commandID,
            chineseName: chineseName,
            englishName: englishName,
            nameKey: titleKey,
            chineseAliases: chineseAliases,
            englishAliases: englishAliases,
            pinyin: PinyinHelper.toPinyin(chineseName),
            initials: PinyinHelper.toInitials(chineseName),
            iconSystemName: iconSystemName,
            requiresConfirmation: false,
            kind: .systemSettingsPane
        )
    }
}

// MARK: - Catalog

enum SystemSettingsPaneCatalog {
    /// 全部面板，按系统设置侧栏顺序排列，「通用」的二级页紧跟其后。
    ///
    /// 名称取自系统自带的面板语言资源（macOS 26），保证与侧栏显示一致；系统改过名的
    /// 面板（「控制中心」→「菜单栏」）旧名留在别名里。别名里**不写「…设置」「… settings」**：
    /// 匹配器对别名做包含匹配，带了就会让裸查询「设置」召回全部面板。
    static let all: [SystemSettingsPane] = [
        .pane(.appleAccount, zh: "Apple账户", en: "Apple Account", zhAliases: ["苹果账户", "苹果账号", "Apple ID", "iCloud"], enAliases: ["apple id", "appleid", "icloud", "apple account"], icon: "person.crop.circle.fill", identifiers: ["com.apple.systempreferences.AppleIDSettings"]),
        .pane(.wifi, zh: "Wi-Fi", en: "Wi-Fi", zhAliases: ["无线网络", "无线局域网", "无线"], enAliases: ["wifi", "wireless", "airport"], icon: "wifi", identifiers: ["com.apple.wifi-settings-extension"]),
        .pane(.bluetooth, zh: "蓝牙", en: "Bluetooth", zhAliases: ["蓝牙连接"], enAliases: ["bluetooth device"], icon: "antenna.radiowaves.left.and.right", identifiers: ["com.apple.BluetoothSettings"]),
        .pane(.network, zh: "网络", en: "Network", zhAliases: ["网络连接", "以太网", "网线"], enAliases: ["ethernet", "vpn", "network connection"], icon: "network", identifiers: ["com.apple.Network-Settings.extension"]),
        .pane(.battery, zh: "电池", en: "Battery", zhAliases: ["电源", "能耗", "省电模式"], enAliases: ["power", "energy saver", "energysaver"], icon: "battery.100", identifiers: ["com.apple.Battery-Settings.extension"]),
        .pane(.notifications, zh: "通知", en: "Notifications", zhAliases: ["通知中心", "消息通知"], enAliases: ["notification center", "notification"], icon: "bell.badge", identifiers: ["com.apple.Notifications-Settings.extension"]),
        .pane(.sound, zh: "声音", en: "Sound", zhAliases: ["音量", "音效", "扬声器", "输出设备"], enAliases: ["volume", "audio", "speaker"], icon: "speaker.wave.2.fill", identifiers: ["com.apple.Sound-Settings.extension"]),
        .pane(.focus, zh: "专注模式", en: "Focus", zhAliases: ["勿扰模式", "免打扰", "勿扰"], enAliases: ["do not disturb", "dnd"], icon: "moon", identifiers: ["com.apple.Focus-Settings.extension"]),
        .pane(.screenTime, zh: "屏幕时间", en: "Screen Time", zhAliases: ["屏幕使用时间", "使用时间"], enAliases: ["screentime", "screen time"], icon: "hourglass", identifiers: ["com.apple.Screen-Time-Settings.extension"]),
        .pane(.general, zh: "通用", en: "General", zhAliases: ["系统通用"], enAliases: ["macos general"], icon: "gearshape.2", identifiers: ["com.apple.systempreferences.GeneralSettings", "com.apple.settings.about"]),
        .pane(.about, zh: "关于本机", en: "About", zhAliases: ["本机信息", "系统信息", "关于这台电脑", "机型"], enAliases: ["about this mac", "about this computer", "mac info"], icon: "info.circle", identifiers: ["com.apple.SystemProfiler.AboutExtension"]),
        .pane(.softwareUpdate, zh: "软件更新", en: "Software Update", zhAliases: ["系统更新", "更新系统", "检查更新", "macOS 更新"], enAliases: ["softwareupdate", "macos update", "system update", "os update"], icon: "arrow.down.circle.fill", identifiers: ["com.apple.Software-Update-Settings.extension"]),
        .pane(.storage, zh: "储存空间", en: "Storage", zhAliases: ["存储空间", "磁盘空间", "存储管理"], enAliases: ["disk space", "disk storage"], icon: "internaldrive", identifiers: ["com.apple.settings.Storage"]),
        .pane(.airDrop, zh: "隔空投送与连续互通", en: "AirDrop & Continuity", zhAliases: ["隔空投送", "接力", "连续互通"], enAliases: ["airdrop", "handoff", "continuity", "airdrop & handoff"], icon: "dot.radiowaves.left.and.right", identifiers: ["com.apple.AirDrop-Handoff-Settings.extension"]),
        .pane(.transferOrReset, zh: "传输或还原", en: "Transfer or Reset", zhAliases: ["迁移或还原", "还原系统", "抹掉所有内容", "传输数据"], enAliases: ["migration", "erase all content", "factory reset"], icon: "arrow.up.arrow.down.circle", identifiers: ["com.apple.Transfer-Reset-Settings.extension"]),
        .pane(.startupDisk, zh: "启动磁盘", en: "Startup Disk", zhAliases: ["启动盘", "系统盘"], enAliases: ["boot disk", "startupdisk"], icon: "externaldrive", identifiers: ["com.apple.Startup-Disk-Settings.extension"]),
        .pane(.languageRegion, zh: "语言与地区", en: "Language & Region", zhAliases: ["语言", "地区", "系统语言", "首选语言"], enAliases: ["language", "region", "locale"], icon: "globe", identifiers: ["com.apple.Localization-Settings.extension"]),
        .pane(.dateTime, zh: "日期与时间", en: "Date & Time", zhAliases: ["日期", "时间", "时区", "时钟"], enAliases: ["date", "time", "time zone", "clock"], icon: "clock", identifiers: ["com.apple.Date-Time-Settings.extension"]),
        .pane(.sharing, zh: "共享", en: "Sharing", zhAliases: ["文件共享", "屏幕共享", "远程登录"], enAliases: ["file sharing", "screen sharing", "remote login"], icon: "square.and.arrow.up", identifiers: ["com.apple.Sharing-Settings.extension"]),
        .pane(.timeMachine, zh: "时间机器", en: "Time Machine", zhAliases: ["备份"], enAliases: ["backup", "timemachine"], icon: "clock.arrow.circlepath", identifiers: ["com.apple.Time-Machine-Settings.extension"]),
        .pane(.loginItems, zh: "登录项", en: "Login Items", zhAliases: ["登录项与扩展", "启动项", "后台项目"], enAliases: ["login items & extensions", "startup items", "launch at login"], icon: "rectangle.portrait.and.arrow.right", identifiers: ["com.apple.LoginItems-Settings.extension"]),
        .pane(.appearance, zh: "外观", en: "Appearance", zhAliases: ["深色模式", "浅色模式", "主题色", "强调色"], enAliases: ["dark mode", "light mode", "theme", "accent color"], icon: "paintpalette", identifiers: ["com.apple.Appearance-Settings.extension"]),
        .pane(.accessibility, zh: "辅助功能", en: "Accessibility", zhAliases: ["无障碍", "旁白"], enAliases: ["voiceover", "zoom", "reduce motion"], icon: "accessibility", identifiers: ["com.apple.Accessibility-Settings.extension"]),
        .pane(.controlCenter, zh: "菜单栏", en: "Menu Bar", zhAliases: ["控制中心"], enAliases: ["control center", "menubar", "menu bar"], icon: "switch.2", identifiers: ["com.apple.ControlCenter-Settings.extension"]),
        .pane(.siri, zh: "Siri", en: "Siri", zhAliases: ["语音助手", "嘿Siri"], enAliases: ["hey siri", "voice assistant"], icon: "waveform.circle", identifiers: ["com.apple.Siri-Settings.extension"]),
        .pane(.spotlight, zh: "聚焦", en: "Spotlight", zhAliases: ["聚焦搜索"], enAliases: ["spotlight search"], icon: "magnifyingglass", identifiers: ["com.apple.Spotlight-Settings.extension"]),
        .pane(.privacySecurity, zh: "隐私与安全性", en: "Privacy & Security", zhAliases: ["安全性", "隐私和安全性"], enAliases: ["privacy", "security", "location services"], icon: "hand.raised", identifiers: ["com.apple.settings.PrivacySecurity.extension"]),
        .pane(.desktopDock, zh: "桌面与程序坞", en: "Desktop & Dock", zhAliases: ["程序坞", "桌面"], enAliases: ["dock", "desktop"], icon: "rectangle.bottomthird.inset.filled", identifiers: ["com.apple.Desktop-Settings.extension"]),
        .pane(.displays, zh: "显示器", en: "Displays", zhAliases: ["屏幕", "分辨率", "亮度", "夜览"], enAliases: ["display", "brightness", "resolution", "night shift"], icon: "display", identifiers: ["com.apple.Displays-Settings.extension"]),
        .pane(.wallpaper, zh: "墙纸", en: "Wallpaper", zhAliases: ["壁纸", "桌面壁纸", "桌面背景"], enAliases: ["desktop wallpaper", "background"], icon: "photo", identifiers: ["com.apple.Wallpaper-Settings.extension"]),
        // macOS 26 起并入「墙纸」，面板被移除后这条会被可用性检测自然过滤掉。
        .pane(.screenSaver, zh: "屏幕保护程序", en: "Screen Saver", zhAliases: ["屏保", "屏幕保护"], enAliases: ["screensaver", "screen saver"], icon: "sparkles.tv", identifiers: ["com.apple.ScreenSaver-Settings.extension"]),
        .pane(.lockScreen, zh: "锁定屏幕", en: "Lock Screen", zhAliases: ["锁定画面", "登录窗口", "锁屏界面"], enAliases: ["lockscreen"], icon: "lock.rectangle", identifiers: ["com.apple.Lock-Screen-Settings.extension"]),
        .pane(.touchIdPassword, zh: "触控ID与密码", en: "Touch ID & Password", zhAliases: ["触控ID", "指纹", "密码"], enAliases: ["touch id", "touchid", "fingerprint", "password"], icon: "touchid", identifiers: ["com.apple.Touch-ID-Settings.extension"]),
        .pane(.usersGroups, zh: "用户与群组", en: "Users & Groups", zhAliases: ["用户", "账户", "账号"], enAliases: ["users", "accounts", "user account"], icon: "person.2", identifiers: ["com.apple.Users-Groups-Settings.extension"]),
        .pane(.internetAccounts, zh: "互联网账户", en: "Internet Accounts", zhAliases: ["互联网账号", "邮箱账户", "邮件账户"], enAliases: ["email account", "mail account", "internetaccounts"], icon: "person.crop.circle.badge.checkmark", identifiers: ["com.apple.Internet-Accounts-Settings.extension"]),
        .pane(.gameCenter, zh: "Game Center", en: "Game Center", zhAliases: ["游戏中心"], enAliases: ["gamecenter"], icon: "gamecontroller", identifiers: ["com.apple.Game-Center-Settings.extension"]),
        .pane(.walletApplePay, zh: "钱包与Apple Pay", en: "Wallet & Apple Pay", zhAliases: ["钱包", "苹果支付"], enAliases: ["wallet", "apple pay", "applepay"], icon: "creditcard", identifiers: ["com.apple.WalletSettingsExtension"]),
        .pane(.keyboard, zh: "键盘", en: "Keyboard", zhAliases: ["输入法", "按键"], enAliases: ["input source", "keyboard shortcut"], icon: "keyboard", identifiers: ["com.apple.Keyboard-Settings.extension"]),
        .pane(.mouse, zh: "鼠标", en: "Mouse", zhAliases: ["鼠标指针", "指针速度"], enAliases: ["mouse pointer", "cursor"], icon: "computermouse", identifiers: ["com.apple.Mouse-Settings.extension"]),
        .pane(.trackpad, zh: "触控板", en: "Trackpad", zhAliases: ["手势", "触控板手势"], enAliases: ["trackpad gestures", "gestures"], icon: "hand.tap", identifiers: ["com.apple.Trackpad-Settings.extension"]),
        .pane(.gameControllers, zh: "游戏控制器", en: "Game Controllers", zhAliases: ["手柄", "游戏手柄"], enAliases: ["game controller", "gamepad", "controller"], icon: "gamecontroller.fill", identifiers: ["com.apple.Game-Controller-Settings.extension"]),
        .pane(.printersScanners, zh: "打印机与扫描仪", en: "Printers & Scanners", zhAliases: ["打印机", "扫描仪"], enAliases: ["printer", "scanner"], icon: "printer", identifiers: ["com.apple.Print-Scan-Settings.extension"])
    ]

    /// 本机已安装的面板标识，只扫一次磁盘（见 `SystemSettingsPaneLocator`）。
    static let installedIdentifiers: Set<String> = SystemSettingsPaneLocator.scan()

    /// 本机可用的面板：至少有一个标识已安装的才列出。
    ///
    /// 面板在某个系统版本被移除后，直达它的 URL 只会让系统设置落回「通用」首页——
    /// 搜索里留着它等于给出一条打不开的结果。
    static var installedPanes: [SystemSettingsPane] {
        installedPanes(in: installedIdentifiers)
    }

    static func installedPanes(in installed: Set<String>) -> [SystemSettingsPane] {
        all.filter { $0.identifier(in: installed) != nil }
    }

    /// 按命令 ID 反查面板（不限本机是否安装）。
    static func pane(for commandID: CommandID) -> SystemSettingsPane? {
        commandID.systemSettingsPaneID.flatMap(pane(with:))
    }

    static func pane(with id: SystemSettingsPaneID) -> SystemSettingsPane? {
        all.first { $0.id == id }
    }
}

private extension SystemSettingsPane {
    static func pane(
        _ id: SystemSettingsPaneID,
        zh: String,
        en: String,
        zhAliases: [String],
        enAliases: [String],
        icon: String,
        identifiers: [String]
    ) -> SystemSettingsPane {
        SystemSettingsPane(
            id: id,
            chineseName: zh,
            englishName: en,
            chineseAliases: zhAliases,
            englishAliases: enAliases,
            iconSystemName: icon,
            identifiers: identifiers
        )
    }
}

// MARK: - Installed-pane detection

/// 扫描本机磁盘，找出「系统设置」能直达的面板标识。
///
/// 只认磁盘上确实存在的东西：面板标识写在各扩展包的 Info.plist 里，且会随系统版本
/// 增删（macOS 26 移除「屏幕保护程序」、改名「通用」）。按目录硬编码的话，换一个
/// 系统版本就会给出打不开的面板。
enum SystemSettingsPaneLocator {
    /// 设置面板扩展的扩展点（`EXAppExtensionAttributes.EXExtensionPointIdentifier`）。
    static let settingsExtensionPoint = "com.apple.Settings.extension.ui"
    static let defaultExtensionDirectories = [
        "/System/Library/ExtensionKit/Extensions",
        "/System/Applications/System Settings.app/Contents/PlugIns"
    ]
    static let defaultSidebarDefinitionURL = URL(
        fileURLWithPath: "/System/Applications/System Settings.app/Contents/Resources/Sidebar.plist"
    )

    static func scan() -> Set<String> {
        scan(
            extensionDirectories: defaultExtensionDirectories,
            sidebarDefinitionURL: defaultSidebarDefinitionURL
        )
    }

    static func scan(extensionDirectories: [String], sidebarDefinitionURL: URL?) -> Set<String> {
        var identifiers = Set<String>()
        for directory in extensionDirectories {
            let bundles = (try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: directory),
                includingPropertiesForKeys: nil
            )) ?? []
            for bundle in bundles where bundle.pathExtension == "appex" {
                guard let info = readInfoDictionary(of: bundle),
                      extensionPoint(of: info) == settingsExtensionPoint,
                      let identifier = info["CFBundleIdentifier"] as? String
                else { continue }
                identifiers.insert(identifier)
            }
        }
        // 内置于「系统设置」主程序的面板没有独立扩展包（macOS 13–15 的「通用」），
        // 只登记在侧栏定义的 content 列表里。
        if let sidebarDefinitionURL,
           let data = try? Data(contentsOf: sidebarDefinitionURL),
           let definition = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let sections = definition as? [[String: Any]] {
            identifiers.formUnion(sections.flatMap { strings(in: $0["content"]) })
        }
        return identifiers
    }

    private static func readInfoDictionary(of bundle: URL) -> [String: Any]? {
        let url = bundle.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
    }

    private static func extensionPoint(of info: [String: Any]) -> String? {
        (info["EXAppExtensionAttributes"] as? [String: Any])?["EXExtensionPointIdentifier"] as? String
    }

    /// 侧栏分组 `content` 里的面板标识（可能是字符串或嵌套数组）。
    private static func strings(in content: Any?) -> [String] {
        switch content {
        case let string as String:
            return [string]
        case let array as [Any]:
            return array.flatMap(strings(in:))
        default:
            return []
        }
    }
}
