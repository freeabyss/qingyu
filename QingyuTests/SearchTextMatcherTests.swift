import XCTest
@testable import Qingyu

final class SearchTextMatcherTests: XCTestCase {
    func testPinyinPrefixMatchesChineseCandidate() {
        let candidate = SearchTextCandidate(text: "微信", aliases: [])

        XCTAssertEqual(SearchTextMatcher.match(query: "weix", candidate: candidate), .pinyinPrefix)
    }

    func testInitialsMatchChineseCandidate() {
        let candidate = SearchTextCandidate(text: "快捷键设置", aliases: [])

        XCTAssertEqual(SearchTextMatcher.match(query: "kjj", candidate: candidate), .initials)
    }

    func testEnglishAliasMatchesChineseCandidate() {
        let candidate = SearchTextCandidate(text: "权限", aliases: ["Permissions", "privacy"])

        XCTAssertEqual(SearchTextMatcher.match(query: "privacy", candidate: candidate), .alias)
    }

    func testChineseAliasPinyinMatches() {
        let candidate = SearchTextCandidate(text: "Settings", aliases: ["剪贴板历史"])

        XCTAssertEqual(SearchTextMatcher.match(query: "jtb", candidate: candidate), .initials)
    }

    // MARK: - 拼音包含只认音节起始（0.4.219 回归）

    /// 用户报告：输入 "anti" 召回全部「剪贴板」命令——它只是 j·anti·eban
    /// 的跨音节中段。音节对齐后必须不再命中。
    func testMidSyllablePinyinSubstringDoesNotMatch() {
        let candidate = SearchTextCandidate(text: "清空剪贴板历史", aliases: [])

        XCTAssertNil(SearchTextMatcher.match(query: "anti", candidate: candidate), "\"anti\" 跨 jian/tie 音节边界，不得命中")
    }

    /// 对齐音节起点的包含仍然命中：tieban（贴板）、ban（板）。
    func testSyllableAlignedPinyinContainsStillMatches() {
        let candidate = SearchTextCandidate(text: "清空剪贴板历史", aliases: [])

        XCTAssertEqual(SearchTextMatcher.match(query: "tieban", candidate: candidate), .pinyinContains)
        XCTAssertEqual(SearchTextMatcher.match(query: "ban", candidate: candidate), .pinyinContains)
    }

    /// 前缀与首字母路径不受影响；词中音节起的查询归入对齐包含。
    func testPinyinPrefixAndInitialsUnchangedBySyllableAlignment() {
        let candidate = SearchTextCandidate(text: "清空剪贴板历史", aliases: [])
        XCTAssertEqual(SearchTextMatcher.match(query: "qingkong", candidate: candidate), .pinyinPrefix, "整串开头的拼音前缀路径不变")
        XCTAssertEqual(SearchTextMatcher.match(query: "jiantie", candidate: candidate), .pinyinContains, "贴板在词中：从「剪」音节起的对齐包含")

        let settingsCandidate = SearchTextCandidate(text: "Settings", aliases: ["剪贴板历史"])
        XCTAssertEqual(SearchTextMatcher.match(query: "jtb", candidate: settingsCandidate), .initials)
        XCTAssertEqual(SearchTextMatcher.match(query: "banlishi", candidate: settingsCandidate), .pinyinContains, "别名拼音的音节对齐包含同样生效")
    }

    // MARK: - Position ranking (left > right > middle)

    func testLeftMatchBeatsRightMatchBeatsMiddleMatch() {
        let left = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(text: "Workbench")
        )
        let right = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(text: "homework")
        )
        let middle = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(text: "mysqlworkbench")
        )

        XCTAssertEqual(left, .prefix)
        XCTAssertEqual(right, .suffix)
        XCTAssertEqual(middle, .contains)
        XCTAssertGreaterThan(left!.score, right!.score)
        XCTAssertGreaterThan(right!.score, middle!.score)
    }

    func testWordStartMatchRanksBetweenSuffixAndMiddle() {
        let wordStart = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(text: "mysql workbench")
        )
        XCTAssertEqual(wordStart, .wordStart)
        let suffixScore = SearchTextMatcher.MatchKind.suffix.score
        let middleScore = SearchTextMatcher.MatchKind.contains.score
        XCTAssertLessThan(wordStart!.score, suffixScore)
        XCTAssertGreaterThan(wordStart!.score, middleScore)
    }

    /// Regression: `work` used to match Keynote via bundle id
    /// `com.apple.iWork.Keynote`. Bundle ids are indexed by their **last
    /// segment only**, so `work` must not hit Keynote at all through the id.
    func testBundleIdentifierMatchesOnlyLastComponent() {
        XCTAssertEqual(AppSearchSource.lastBundleIdentifierComponent("com.apple.iWork.Keynote"), "Keynote")
        XCTAssertEqual(AppSearchSource.lastBundleIdentifierComponent("com.mysql.workbench"), "workbench")
        XCTAssertEqual(AppSearchSource.lastBundleIdentifierComponent("single"), "single")

        // Last-segment alias matching still works (e.g. "keynote" finds Keynote).
        let byLastSegment = SearchTextMatcher.match(
            query: "keynote",
            candidate: SearchTextCandidate(
                text: "Keynote",
                aliases: [AppSearchSource.lastBundleIdentifierComponent("com.apple.iWork.Keynote")]
            )
        )
        XCTAssertEqual(byLastSegment, .exact)

        // `work` must not match Keynote via its bundle id.
        let workViaBundleID = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(
                text: "Keynote",
                aliases: [AppSearchSource.lastBundleIdentifierComponent("com.apple.iWork.Keynote")]
            )
        )
        XCTAssertNil(workViaBundleID)

        let workbench = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(text: "MySQLWorkbench")
        )
        XCTAssertEqual(workbench, .contains)
    }

    /// Full reverse-DNS as an alias is still weakly searchable, but must not
    /// outrank a name contains match (kept for matcher-level safety).
    func testAliasContainsDoesNotOutrankNameContains() {
        let keynote = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(
                text: "Keynote",
                aliases: ["com.apple.iWork.Keynote"]
            )
        )
        let workbench = SearchTextMatcher.match(
            query: "work",
            candidate: SearchTextCandidate(text: "MySQLWorkbench")
        )

        XCTAssertEqual(keynote, .aliasContains)
        XCTAssertEqual(workbench, .contains)
        XCTAssertGreaterThan(workbench!.score, keynote!.score)
    }
}
