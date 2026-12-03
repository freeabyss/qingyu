import AppKit
import SwiftUI
import XCTest
@testable import Qingyu

/// 真实窗口视觉 QA：把整窗 SwiftUI 内容装进**真 NSWindow**，用 `cacheDisplay`
/// 离屏自绘成 PNG。与 `DesignSnapshotTests`（ImageRenderer）互补：
/// ImageRenderer 画不了 AppKit 支撑的控件（TextField / Toggle / Picker 会变成黄色
/// 「不支持」占位块），而 NSHostingView.cacheDisplay 走真实 AppKit 显示管线，
/// 控件、材质回退路径、实底窗口全部按真实外观渲染。
///
/// 局限（与 ImageRenderer 相同）：macOS 26+ 的 `NSGlassEffectView` 真玻璃在离屏
/// 绘制中不产出像素——命令栏等 `.floating` 玻璃面的评审仍需真实窗口截图。
///
/// PNG 输出目录与 DesignSnapshotTests 一致：环境变量 `QINGYU_SNAPSHOT_DIR`，
/// 默认 `/tmp/qingyu-snapshots`。快照文件是评审证据，不进仓库。
@MainActor
final class LiveWindowSnapshotTests: XCTestCase {

    func testClipboardHistoryWindowLiveRendering() async throws {
        let queryService = LiveWindowQueryService(items: Self.sampleItems)
        let viewModel = ClipboardListViewModel(queryService: queryService)
        await viewModel.load()

        try renderBothSchemes(
            ClipboardHistoryView(viewModel: viewModel, autoLoadsOnAppear: false),
            size: CGSize(width: 900, height: 560),
            name: "live-clipboard-history"
        )
    }

    func testSettingsWindowLiveRendering() async throws {
        let viewModel = SettingsViewModel()
        await viewModel.load()

        try renderBothSchemes(
            ManagementCenterView(viewModel: viewModel),
            size: CGSize(width: 920, height: 640),
            name: "live-settings"
        )
    }

    func testOnboardingWindowLiveRendering() throws {
        try renderBothSchemes(
            OnboardingView(
                viewModel: OnboardingViewModel(
                    permissionService: PermissionService(),
                    hotkeyService: HotkeyValidationService(),
                    settingsService: SettingsService(persistence: .shared)
                )
            ),
            size: CGSize(width: 720, height: 620),
            name: "live-onboarding"
        )
    }

    // MARK: - 渲染管线

    /// 把视图装进真实 NSWindow（orderFront 让 AppKit 控件进入正常显示状态），
    /// 短暂跑 runloop 等一帧，再 `cacheDisplay` 自绘。
    private func render(_ view: some View, size: CGSize, scheme: ColorScheme, name: String) throws {
        let appearanceName: NSAppearance.Name = scheme == .dark ? .darkAqua : .aqua
        guard let appearance = NSAppearance(named: appearanceName) else {
            XCTFail("\(appearanceName.rawValue) 外观不可用")
            return
        }

        let canvas = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, scheme)

        let hostingView = NSHostingView(rootView: canvas)
        hostingView.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(x: 120, y: 120, width: size.width, height: size.height),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.contentView = hostingView
        window.orderFrontRegardless()

        // 等待 AppKit 完成一帧布局与绘制（两次 runloop，覆盖异步布局）。
        for _ in 0..<2 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        }

        guard let rep = hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds) else {
            XCTFail("\(name) 无法创建离屏位图")
            window.orderOut(nil)
            return
        }
        appearance.performAsCurrentDrawingAppearance {
            hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        }

        window.orderOut(nil)

        guard let cgImage = rep.cgImage else {
            XCTFail("\(name) 自绘失败：未产出位图")
            return
        }
        XCTAssertGreaterThan(
            distinctColorCount(of: cgImage), 3,
            "\(name) [\(scheme == .dark ? "dark" : "light")] 画面接近单色，疑似空渲染"
        )
        try writePNG(cgImage, name: "\(name)-\(scheme == .dark ? "dark" : "light")")
    }

    private func renderBothSchemes(_ view: some View, size: CGSize, name: String) throws {
        for scheme in [ColorScheme.light, .dark] {
            try render(view, size: size, scheme: scheme, name: name)
        }
    }

    private func writePNG(_ image: CGImage, name: String) throws {
        let directory = Self.outputDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            XCTFail("\(name) PNG 编码失败")
            return
        }
        let url = directory.appendingPathComponent("\(name).png")
        try data.write(to: url)
        print("[live-window-snapshot] \(url.path)")
    }

    private static var outputDirectory: URL {
        if let dir = ProcessInfo.processInfo.environment["QINGYU_SNAPSHOT_DIR"], !dir.isEmpty {
            return URL(fileURLWithPath: dir, isDirectory: true)
        }
        return URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("qingyu-snapshots", isDirectory: true)
    }

    /// 网格采样判断画面是否接近单色（空渲染检测，与 DesignSnapshotTests 同法）。
    private func distinctColorCount(of image: CGImage) -> Int {
        guard let data = image.dataProvider?.data, let pointer = CFDataGetBytePtr(data) else { return 0 }
        let bytesPerPixel = image.bitsPerPixel / 8
        guard bytesPerPixel >= 3 else { return 0 }
        let bytesPerRow = image.bytesPerRow
        var seen = Set<UInt32>()
        let columns = 32
        let rows = 32
        for row in 0..<rows {
            let y = min(image.height - 1, row * max(1, image.height / rows))
            for column in 0..<columns {
                let x = min(image.width - 1, column * max(1, image.width / columns))
                let offset = y * bytesPerRow + x * bytesPerPixel
                let key = UInt32(pointer[offset]) << 16
                    | UInt32(pointer[offset + 1]) << 8
                    | UInt32(pointer[offset + 2])
                seen.insert(key)
            }
        }
        return seen.count
    }

    // MARK: - 数据

    private static let sampleItems: [SearchIndexItem] = [
        SearchIndexItem(
            id: UUID(), sourceID: .clipboard, recordID: UUID(),
            title: "会议纪要 · Q4 路线图评审与优先级排序",
            plainText: "会议纪要 · Q4 路线图评审与优先级排序",
            summary: "会议纪要 · Q4 路线图评审与优先级排序",
            contentType: .text, pinyin: nil, initials: nil,
            updatedAt: Date(timeIntervalSince1970: 1_760_000_000),
            isPinned: true, isFavorite: false, contentHash: "hash-1",
            resourceReferences: [], usageCount: 0, lastUsedAt: nil
        ),
        SearchIndexItem(
            id: UUID(), sourceID: .clipboard, recordID: UUID(),
            title: "https://developer.apple.com/design/human-interface-guidelines",
            plainText: "https://developer.apple.com/design/human-interface-guidelines",
            summary: "https://developer.apple.com/design/human-interface-guidelines",
            contentType: .text, pinyin: nil, initials: nil,
            updatedAt: Date(timeIntervalSince1970: 1_760_000_000 - 2400),
            isPinned: false, isFavorite: true, contentHash: "hash-2",
            resourceReferences: [], usageCount: 0, lastUsedAt: nil
        ),
        SearchIndexItem(
            id: UUID(), sourceID: .clipboard, recordID: UUID(),
            title: "Q4 路线图.pdf",
            plainText: "Q4 路线图.pdf",
            summary: "Q4 路线图.pdf",
            contentType: .file, pinyin: nil, initials: nil,
            updatedAt: Date(timeIntervalSince1970: 1_760_000_000 - 7200),
            isPinned: false, isFavorite: false, contentHash: "hash-3",
            resourceReferences: [], usageCount: 0, lastUsedAt: nil
        ),
    ]
}

/// 真实窗口渲染专用的可注入查询服务：条目固定、不触磁盘。
private final class LiveWindowQueryService: ClipboardIndexQueryServiceProtocol, @unchecked Sendable {
    private let items: [SearchIndexItem]
    private let snapshots: [UUID: ClipboardRecordSnapshot]

    init(items: [SearchIndexItem], snapshots: [UUID: ClipboardRecordSnapshot] = [:]) {
        self.items = items
        self.snapshots = snapshots
    }

    func searchIndex(query: String, filter: ClipboardContentType?, limit: Int?) -> [SearchIndexItem] {
        items
    }

    func historyIndex(filter: ClipboardContentType?, limit: Int?, offset: Int) -> [SearchIndexItem] {
        items
    }

    func loadDetails(for indexItem: SearchIndexItem) async throws -> ClipboardRecordSnapshot? {
        snapshots[indexItem.clipboardRecordID ?? indexItem.id]
    }
}
