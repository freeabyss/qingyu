import AppKit
import Foundation

// MARK: - Assistant MVP Search Core Models

struct SearchResultID: RawRepresentable, Hashable, Codable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }
}

enum SearchResultIcon: Hashable {
    case systemSymbol(String)
    case appIcon(URL)
    case thumbnail(UUID)
    case none
}

struct ApplicationID: RawRepresentable, Hashable, Codable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }
}

struct CommandID: RawRepresentable, Hashable, Codable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// Task 004: five-page settings navigation. Old routes map as follows:
/// settings/permissions → general; searchSources/hotkey → quickLaunch;
/// clipboardHistory → clipboard; screenshot → screenshot; about → about.
enum SettingsRoute: String, Codable, Hashable {
    case general
    case quickLaunch
    case clipboard
    case screenshot
    case about
}

/// Sidebar page identity: two fixed pages (general/about) bracket the plugin
/// pages contributed via `PluginRegistry.settingsPages`.
enum SettingsPageID: Hashable {
    case general
    case plugin(PluginID)
    case about
}

enum SearchAction: Hashable {
    case openApplication(ApplicationID)
    case copyClipboardRecord(UUID)
    case copyText(String)
    case runCommand(CommandID)
    case openSettings(SettingsRoute)
    case openFile(URL)
    case revealInFinder(URL)
    /// 关键词触发的外部跳转：用默认浏览器打开网页（网页搜索 / AI 对话）。
    case openURL(URL)
    /// 站点不支持 URL 预填时：打开网页，同时把文字放进剪贴板供用户粘贴。
    case openURLWithClipboard(url: URL, text: String)
    /// Task 002: cross-feature actions route through `PluginRegistry.execute(_:)`
    /// by stable action ID instead of notification strings.
    case runPluginAction(PluginActionID)
}

struct SearchResult: Identifiable, Hashable {
    let id: SearchResultID
    let sourceID: SearchSourceID
    let title: String
    let subtitle: String?
    let icon: SearchResultIcon
    let typeLabel: String
    let baseScore: Double
    let matchScore: Double
    let usageScore: Double
    let primaryAction: SearchAction
    let secondaryActions: [SearchAction]

    var finalScore: Double {
        baseScore + matchScore + usageScore
    }
}

struct SearchResponse: Hashable {
    let query: String
    let results: [SearchResult]
    let elapsed: TimeInterval
    let shouldCloseSearchPanel: Bool

    init(query: String, results: [SearchResult], elapsed: TimeInterval, shouldCloseSearchPanel: Bool = false) {
        self.query = query
        self.results = results
        self.elapsed = elapsed
        self.shouldCloseSearchPanel = shouldCloseSearchPanel
    }
}

protocol SearchSource {
    var id: SearchSourceID { get }
    var displayName: String { get }
    var isEnabledInSearch: Bool { get }

    func canSearch(query: String) -> Bool
    func search(query: String) async -> [SearchResult]
}

protocol SearchServiceProtocol {
    func search(query: String) async -> SearchResponse
    func execute(_ action: SearchAction) async throws -> SearchResponse
    func recordSelection(_ result: SearchResult) async
}

extension SearchAction {
    /// The whitelisted system command this action targets, for actions that
    /// map to one (`runCommand` legacy / `runPluginAction` plugin-routed).
    var commandID: CommandID? {
        switch self {
        case .runCommand(let commandID):
            return commandID
        case .runPluginAction(let actionID):
            return actionID.quickLaunchCommandID
        case .openApplication, .copyClipboardRecord, .copyText, .openSettings, .openFile, .revealInFinder, .openURL,
             .openURLWithClipboard:
            return nil
        }
    }
}

protocol SearchActionExecutorProtocol {
    func execute(_ action: SearchAction) async throws
}

protocol SearchUsageStoreProtocol {
    func usageBoost(for resultID: SearchResultID, sourceID: SearchSourceID) async -> Double
    func recordSelection(resultID: SearchResultID, sourceID: SearchSourceID) async
}

protocol SearchBlacklistCheckingProtocol {
    func contains(sourceID: SearchSourceID, resultID: SearchResultID) async -> Bool
}

/// 惰性建索引的搜索源：报告索引是否已就绪。
///
/// 供命令栏判断「现在没有任何结果」到底是真没有，还是索引还在后台建——
/// 后者若显示「未找到匹配项」会误导用户。
protocol IndexReadinessReporting {
    var isIndexReady: Bool { get }
}

struct EmptySearchBlacklistChecker: SearchBlacklistCheckingProtocol {
    func contains(sourceID: SearchSourceID, resultID: SearchResultID) async -> Bool {
        false
    }
}

protocol SearchScoringProtocol {
    func score(result: SearchResult, query: String) -> Double
}

struct SourcePriority {
    static let application: Double = 100
    static let command: Double = 90
    static let calculator: Double = 85
    static let settings: Double = 80
    static let file: Double = 75
    static let clipboard: Double = 70
    static let webSearch: Double = 95
    static let aiChat: Double = 95

    static func value(for sourceID: SearchSourceID) -> Double {
        switch sourceID {
        case .app:
            return application
        case .command:
            return command
        case .calculator:
            return calculator
        case .settings:
            return settings
        case .file:
            return file
        case .clipboard:
            return clipboard
        case .webSearch:
            return webSearch
        case .aiChat:
            return aiChat
        default:
            return 0
        }
    }
}

extension SearchSourceID {
    /// 关键词直接触发的外部跳转（网页搜索 / AI 对话）。命中关键词时它就是用户的本意，
    /// 必须排在「应用名命中」之前——否则输入 `google 天气` 会被 Google Chrome 抢走回车。
    var isIntentTrigger: Bool {
        self == .webSearch || self == .aiChat
    }
}

struct DefaultSearchScoring: SearchScoringProtocol {
    func score(result: SearchResult, query: String) -> Double {
        result.baseScore + textMatchScore(for: result, query: query) + result.usageScore
    }

    func textMatchScore(for result: SearchResult, query: String) -> Double {
        let normalizedQuery = normalize(query)
        guard !normalizedQuery.isEmpty else { return 0 }

        let title = normalize(result.title)
        let subtitle = normalize(result.subtitle ?? "")

        if title == normalizedQuery { return 30 }
        if title.hasPrefix(normalizedQuery) { return 24 }
        if title.hasSuffix(normalizedQuery) { return 20 }
        if SearchTextMatcher.isWordStartMatch(title, query: normalizedQuery) { return 16 }
        if title.contains(normalizedQuery) { return 12 }
        if subtitle.hasPrefix(normalizedQuery) { return 10 }
        if subtitle.contains(normalizedQuery) { return 8 }

        let terms = normalizedQuery.split(separator: " ").map(String.init)
        guard !terms.isEmpty else { return 0 }
        let combined = title + "\n" + subtitle
        let matched = terms.filter { combined.contains($0) }.count
        return Double(matched) / Double(terms.count) * 10
    }

    private func normalize(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

actor InMemorySearchUsageStore: SearchUsageStoreProtocol {
    private var counts: [SearchResultID: Int] = [:]
    private var lastUsed: [SearchResultID: Date] = [:]
    private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    func usageBoost(for resultID: SearchResultID, sourceID: SearchSourceID) async -> Double {
        guard sourceID == .app || sourceID == .command else { return 0 }
        let count = counts[resultID] ?? 0
        let frequencyBoost = min(12.0, log(Double(count) + 1.0) / log(21.0) * 12.0)

        guard let last = lastUsed[resultID] else { return frequencyBoost }
        let age = max(0, now().timeIntervalSince(last))
        let day: TimeInterval = 24 * 60 * 60
        let recencyBoost: Double
        if age <= day {
            recencyBoost = 8
        } else if age <= 7 * day {
            recencyBoost = 5
        } else if age <= 30 * day {
            recencyBoost = 2
        } else {
            recencyBoost = 0
        }
        return frequencyBoost + recencyBoost
    }

    func recordSelection(resultID: SearchResultID, sourceID: SearchSourceID) async {
        guard sourceID == .app || sourceID == .command else { return }
        counts[resultID, default: 0] += 1
        lastUsed[resultID] = now()
    }
}

final class DefaultSearchActionExecutor: SearchActionExecutorProtocol {
    func execute(_ action: SearchAction) async throws {
        switch action {
        case .copyText(let text):
            await MainActor.run {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
            }
        case .openFile(let url):
            await MainActor.run {
                _ = NSWorkspace.shared.open(url)
            }
        case .openURL(let url):
            await MainActor.run {
                _ = NSWorkspace.shared.open(url)
            }
        case .openURLWithClipboard(let url, let text):
            await MainActor.run {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                _ = NSWorkspace.shared.open(url)
            }
        case .revealInFinder(let url):
            await MainActor.run {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        case .openApplication, .copyClipboardRecord, .runCommand, .openSettings, .runPluginAction:
            // The UI/system integration layer supplies concrete handlers for non-copy actions in later tasks.
            break
        }
    }
}

typealias NoopSearchActionExecutor = DefaultSearchActionExecutor

final class SettingsBackedSearchSource: SearchSource {
    let id: SearchSourceID
    let displayName: String
    let isEnabledInSearch: Bool = true

    private let source: SearchSource
    private let settingsService: SettingsServiceProtocol
    private let settingKey: SettingKey

    init(source: SearchSource, settingsService: SettingsServiceProtocol, settingKey: SettingKey) {
        self.source = source
        self.settingsService = settingsService
        self.settingKey = settingKey
        self.id = source.id
        self.displayName = source.displayName
    }

    func canSearch(query: String) -> Bool {
        source.canSearch(query: query)
    }

    func search(query: String) async -> [SearchResult] {
        let enabled = (try? await settingsService.value(for: settingKey, as: Bool.self)) ?? true
        guard enabled else { return [] }
        return await source.search(query: query)
    }
}

final class SearchService: SearchServiceProtocol {
    static let defaultResultLimit = 12

    /// 可变：插件被启用/停用时，贡献的搜索源要在本会话内立即生效，
    /// 否则会出现「侧栏里页面已消失、命令栏却还在返回该插件结果」的矛盾。
    private var sources: [SearchSource]
    private let resultLimit: Int
    private let scorer: SearchScoringProtocol
    private let usageStore: SearchUsageStoreProtocol
    private let blacklistChecker: SearchBlacklistCheckingProtocol
    private let actionExecutor: SearchActionExecutorProtocol

    init(
        sources: [SearchSource],
        resultLimit: Int = SearchService.defaultResultLimit,
        scorer: SearchScoringProtocol = DefaultSearchScoring(),
        usageStore: SearchUsageStoreProtocol = InMemorySearchUsageStore(),
        blacklistChecker: SearchBlacklistCheckingProtocol = EmptySearchBlacklistChecker(),
        actionExecutor: SearchActionExecutorProtocol = NoopSearchActionExecutor()
    ) {
        self.sources = sources
        self.resultLimit = resultLimit
        self.scorer = scorer
        self.usageStore = usageStore
        self.blacklistChecker = blacklistChecker
        self.actionExecutor = actionExecutor
    }

    /// 是否还有可用的搜索源。全部关闭时，「未找到匹配项」会误导用户去改关键词。
    var hasEnabledSources: Bool {
        sources.contains { $0.isEnabledInSearch }
    }

    /// 替换搜索源集合（插件启停后调用）。
    func updateSources(_ newSources: [SearchSource]) {
        sources = newSources
    }

    /// 是否有惰性索引源仍在后台建索引。
    ///
    /// 用于命令栏：此时「搜索返回空」不等于「真的没有匹配」，
    /// 不该显示「未找到匹配项」——那会误导用户以为功能坏了。
    var isIndexWarmingUp: Bool {
        sources.contains { source in
            guard let lazy = source as? IndexReadinessReporting else { return false }
            return !lazy.isIndexReady
        }
    }

    func search(query: String) async -> SearchResponse {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return SearchResponse(query: trimmed, results: [], elapsed: 0)
        }

        let start = CFAbsoluteTimeGetCurrent()
        let eligibleSources = sources.filter { $0.isEnabledInSearch && $0.canSearch(query: trimmed) }
        let rawResults = await collectResults(from: eligibleSources, query: trimmed)
        let visibleResults = await filterBlacklisted(rawResults)
        let ranked = await rank(visibleResults, query: trimmed)
        // Drop unusable rows: empty titles render as blank list entries.
        var seenIDs = Set<SearchResultID>()
        let cleaned = ranked.filter { result in
            let titleOK = !result.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return titleOK && seenIDs.insert(result.id).inserted
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        return SearchResponse(query: trimmed, results: Array(cleaned.prefix(resultLimit)), elapsed: elapsed)
    }

    func execute(_ action: SearchAction) async throws -> SearchResponse {
        try await actionExecutor.execute(action)
        return SearchResponse(query: "", results: [], elapsed: 0, shouldCloseSearchPanel: true)
    }

    func recordSelection(_ result: SearchResult) async {
        await usageStore.recordSelection(resultID: result.id, sourceID: result.sourceID)
    }

    private func collectResults(from sources: [SearchSource], query: String) async -> [SearchResult] {
        await withTaskGroup(of: [SearchResult].self) { group in
            for source in sources {
                group.addTask {
                    await source.search(query: query)
                }
            }

            var all: [SearchResult] = []
            for await results in group {
                all.append(contentsOf: results)
            }
            return all
        }
    }

    private func filterBlacklisted(_ results: [SearchResult]) async -> [SearchResult] {
        var visible: [SearchResult] = []
        visible.reserveCapacity(results.count)
        for result in results {
            let isHidden = await blacklistChecker.contains(sourceID: result.sourceID, resultID: result.id)
            if !isHidden {
                visible.append(result)
            }
        }
        return visible
    }

    private func rank(_ results: [SearchResult], query: String) async -> [SearchResult] {
        var adjusted: [SearchResult] = []
        adjusted.reserveCapacity(results.count)

        for result in results {
            let sourceBase = SourcePriority.value(for: result.sourceID)
            let base = result.baseScore > 0 ? result.baseScore : sourceBase
            let match = result.matchScore > 0 ? result.matchScore : scorer.score(result: result, query: query) - result.baseScore - result.usageScore
            let usage = result.usageScore + (await usageStore.usageBoost(for: result.id, sourceID: result.sourceID))
            adjusted.append(SearchResult(
                id: result.id,
                sourceID: result.sourceID,
                title: result.title,
                subtitle: result.subtitle,
                icon: result.icon,
                typeLabel: result.typeLabel,
                baseScore: base,
                matchScore: max(0, match),
                usageScore: usage,
                primaryAction: result.primaryAction,
                secondaryActions: result.secondaryActions
            ))
        }

        return adjusted.sorted { lhs, rhs in
            // 关键词触发的外部动作优先于应用名命中（见 `SearchSourceID.isIntentTrigger`）。
            if lhs.sourceID.isIntentTrigger, !rhs.sourceID.isIntentTrigger { return true }
            if !lhs.sourceID.isIntentTrigger, rhs.sourceID.isIntentTrigger { return false }
            // Application-name matches are the command bar's primary intent.
            // Keep them ahead of other sources even when a command/file has a
            // larger accumulated match or usage score.
            if lhs.sourceID == .app, rhs.sourceID != .app { return true }
            if lhs.sourceID != .app, rhs.sourceID == .app { return false }
            if lhs.finalScore != rhs.finalScore { return lhs.finalScore > rhs.finalScore }
            if lhs.baseScore != rhs.baseScore { return lhs.baseScore > rhs.baseScore }
            let titleOrder = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
            if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
            // 标题完全相同时（英文界面下「About」既是本应用的关于页，也是系统设置的关于本机面板），
            // 先后原本取决于各搜索源返回的顺序。类型标签让本应用设置排在系统设置之前，
            // 再以 ID 兜底，顺序才是确定的。
            let typeOrder = lhs.typeLabel.localizedCaseInsensitiveCompare(rhs.typeLabel)
            if typeOrder != .orderedSame { return typeOrder == .orderedAscending }
            return lhs.id.rawValue < rhs.id.rawValue
        }
    }
}

// MARK: - Default trigger rule helpers

extension SearchSource where Self: AnyObject {
    func isNonEmptyQuery(_ query: String) -> Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum SearchTriggerRules {
    static func standardMinimumLength(sourceID: SearchSourceID, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        switch sourceID {
        case .app, .command, .settings:
            return trimmed.count >= 1
        case .clipboard:
            return trimmed.count >= 2
        default:
            return false
        }
    }
}

// MARK: - Pinyin / alias matching helpers

struct SearchTextCandidate: Hashable {
    let text: String
    let aliases: [String]
    let pinyin: String?
    let initials: String?

    init(text: String, aliases: [String] = [], pinyin: String? = nil, initials: String? = nil) {
        self.text = text
        self.aliases = aliases
        self.pinyin = pinyin
        self.initials = initials
    }
}

struct SearchTextMatcher {
    /// Match quality. Lower raw value = better. Position ranking for the
    /// primary text is **left (prefix) > right (suffix) > middle (contains)**.
    enum MatchKind: Int, Comparable, Hashable {
        case exact = 0
        case prefix = 1
        case suffix = 2
        case alias = 3
        case pinyinPrefix = 4
        case initials = 5
        case wordStart = 6
        case contains = 7
        case aliasContains = 8
        case pinyinContains = 9

        static func < (lhs: MatchKind, rhs: MatchKind) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var score: Double {
            switch self {
            case .exact: return 30
            case .prefix: return 24
            case .suffix: return 20
            case .alias: return 18
            case .pinyinPrefix: return 17
            case .initials: return 15
            case .wordStart: return 16
            case .contains: return 12
            case .aliasContains: return 8
            case .pinyinContains: return 6
            }
        }
    }

    static func match(query: String, candidate: SearchTextCandidate) -> MatchKind? {
        let normalizedQuery = normalize(query)
        guard !normalizedQuery.isEmpty else { return nil }

        let normalizedText = normalize(candidate.text)
        if normalizedText == normalizedQuery { return .exact }
        if normalizedText.hasPrefix(normalizedQuery) { return .prefix }

        // Strong alias hits: exact or left-aligned. Substring-only alias matches
        // (e.g. "work" inside bundle id `com.apple.iWork.Keynote`) are weak and
        // must not outrank a real name contains match.
        var aliasContainsOnly = false
        for alias in candidate.aliases {
            let normalizedAlias = normalize(alias)
            if normalizedAlias == normalizedQuery || normalizedAlias.hasPrefix(normalizedQuery) {
                return .alias
            }
            if normalizedAlias.contains(normalizedQuery) {
                aliasContainsOnly = true
            }
        }

        // Position on the primary display text: left already handled; right,
        // then word-start, then middle. Evaluated before pinyin so English
        // names ("homework") do not collapse into a weaker pinyin-contains hit.
        if normalizedText.hasSuffix(normalizedQuery) { return .suffix }
        if isWordStartMatch(normalizedText, query: normalizedQuery) { return .wordStart }
        if normalizedText.contains(normalizedQuery) { return .contains }

        if isASCII(normalizedQuery) {
            let pinyin = candidate.pinyin ?? PinyinHelper.toPinyin(candidate.text)
            let initials = candidate.initials ?? PinyinHelper.toInitials(candidate.text)
            if !pinyin.isEmpty, pinyin.hasPrefix(normalizedQuery) { return .pinyinPrefix }
            if !initials.isEmpty, initials.hasPrefix(normalizedQuery) { return .initials }
            // Avoid re-matching the original Latin letters via pinyin identity.
            if !pinyin.isEmpty,
               pinyin != normalizedText,
               pinyinStartsSyllable(normalizedQuery, in: pinyin, of: candidate.text) { return .pinyinContains }

            for alias in candidate.aliases {
                let aliasPinyin = PinyinHelper.toPinyin(alias)
                let aliasInitials = PinyinHelper.toInitials(alias)
                if !aliasPinyin.isEmpty, aliasPinyin.hasPrefix(normalizedQuery) { return .pinyinPrefix }
                if !aliasInitials.isEmpty, aliasInitials.hasPrefix(normalizedQuery) { return .initials }
                if !aliasPinyin.isEmpty,
                   normalize(aliasPinyin) != normalize(alias),
                   pinyinStartsSyllable(normalizedQuery, in: aliasPinyin, of: alias) { return .pinyinContains }
            }
        }

        if aliasContainsOnly { return .aliasContains }
        return nil
    }

    /// 拼音「包含」只认音节起始（0.4.219）：查询必须从某个音节的第一个字母
    /// 开始命中。跨音节中段的字母串是噪声——用户报告输入 "anti" 召回全部
    /// 「剪贴板」命令，而它只是 j·anti·eban 的中段；"tieban" / "ban" 仍命中
    /// （对齐 tie / ban 的音节起点），前缀与首字母路径不受影响。
    private static func pinyinStartsSyllable(_ query: String, in pinyin: String, of sourceText: String) -> Bool {
        guard pinyin.contains(query) else { return false }
        let offsets = PinyinHelper.toSyllableStartOffsets(sourceText)
        for offset in offsets {
            guard offset <= pinyin.count,
                  let start = pinyin.index(pinyin.startIndex, offsetBy: offset, limitedBy: pinyin.endIndex)
            else { continue }
            if pinyin.suffix(from: start).hasPrefix(query) { return true }
        }
        return false
    }

    /// True when `query` starts a whitespace/hyphen-separated segment
    /// (e.g. "work" in "mysql workbench").
    static func isWordStartMatch(_ text: String, query: String) -> Bool {
        guard query.count >= 2 else { return false }
        let separators = CharacterSet(charactersIn: " -_./")
        let segments = text.components(separatedBy: separators)
        return segments.contains { $0.hasPrefix(query) }
    }

    static func normalize(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isASCII(_ value: String) -> Bool {
        for scalar in value.unicodeScalars where scalar.value > 127 {
            return false
        }
        return !value.isEmpty
    }
}
