import SwiftUI
import AppKit

/// 玻璃设计语言令牌（Modern Classic：玻璃只用于悬浮 HUD）。
///
/// **两条表面路径**（`jadeSurface` 按 `JadeSurfaceKind` 分派，调用方无感知）：
/// - `.solid`：管理窗口（设置、剪贴板历史、引导、放大预览）走**实底纸面**
///   `JadeColor.surface1` + 发丝线描边。Modern Classic 的主张：长时阅读表面
///   要安静、稳定、可预期，不透桌面。
/// - `.floating`：真正悬浮在桌面/其他窗口之上的短暂 HUD（命令栏、贴图文本面、
///   标注 toast）走玻璃，分两个后端：
///   - macOS 26+：系统级 Liquid Glass（`NSGlassEffectView`）。折射、明暗适配、
///     边缘高光、文字可读性全部由系统实时处理，`liquidTint` 只负责把玻璃染向品牌色相（低透明度）。
///   - macOS 12–25：`NSVisualEffectView(.hudWindow)` + `tint` 叠加层回退。
///     **为什么回退路径必须自带叠加层**：真实窗口背后是桌面内容（可能是纯白网页，也可能是
///     深色编辑器），不像设计稿里的固定彩色壁纸。只靠材质模糊，白字压在浅色桌面上会读不出来；
///     旧系统没有自适应玻璃，可读性只能由 `tint` 保证（深 0.62 / 浅 0.60）。
///
/// **历史教训（0.4.211 修复）**：曾把回退思路原样搬到唯一路径——tint 叠到 α0.78~0.90，
/// 四个界面全部变成实心深色面板，「玻璃化」名存实亡；且离屏截图（cacheDisplay）渲染不出
/// behind-window 模糊，当时的「双外观验证」全绿却看不到真实效果。玻璃本身必须透，
/// 可读性交给系统玻璃（26+）或适度 tint（回退），不得再用高不透明度叠加层把材质盖死。
public enum JadeGlass {

    private struct Pair {
        let light: NSColor
        let dark: NSColor
    }

    private static func dynamic(_ name: String, _ pair: Pair) -> NSColor {
        NSColor(name: NSColor.Name("JadeGlass.\(name)")) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? pair.dark : pair.light
        }
    }

    // MARK: - 面板（仅悬浮玻璃路径使用）

    /// 回退路径（macOS < 26）压在材质之上的叠加底色。
    /// 深色外观取深紫黑（偏冷，让材质里的蓝紫反光成立）；浅色外观取暖白（保留纸感）。
    public static let tintNS = dynamic("Tint", Pair(
        light: NSColor(srgbRed: 0.969, green: 0.961, blue: 0.945, alpha: 0.60),
        dark: NSColor(srgbRed: 0.051, green: 0.027, blue: 0.110, alpha: 0.62)
    ))
    public static let tint = Color(tintNS)

    /// macOS 26+ 真·Liquid Glass 的染色：玻璃自身负责折射/明暗/可读性，
    /// 这里只把色相拉向品牌（深色偏冷紫黑、浅色偏暖白），透明度必须保持低——
    /// 一旦叠高就把系统玻璃盖死，重蹈 0.4.211 之前的覆辙。
    public static let liquidTintNS = dynamic("LiquidTint", Pair(
        light: NSColor(srgbRed: 0.969, green: 0.961, blue: 0.945, alpha: 0.20),
        dark: NSColor(srgbRed: 0.051, green: 0.027, blue: 0.110, alpha: 0.18)
    ))


    /// 1pt 外描边（悬浮玻璃面板与实底纸面窗口共用）。
    public static let edge = Color(dynamic("Edge", Pair(
        light: NSColor(white: 0, alpha: 0.10),
        dark: NSColor(white: 1, alpha: 0.42)
    )))

    /// 顶部内高光：表达玻璃的厚度。
    public static let innerHighlight = Color(dynamic("InnerHighlight", Pair(
        light: NSColor(white: 1, alpha: 0.60),
        dark: NSColor(white: 1, alpha: 0.26)
    )))

    // MARK: - 分区与行

    /// 设置卡片底：实底卡片面（纸面上的白卡 / 暖炭上的抬升面），
    /// 配发丝线描边表达「这是从纸面上抬起来的内容组」。
    /// Modern Classic 不再让桌面从卡片里透出来。
    public static let cardFill = Color(dynamic("CardFill", Pair(
        light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
        dark: NSColor(srgbRed: 0x2A / 255.0, green: 0x28 / 255.0, blue: 0x25 / 255.0, alpha: 1)
    )))


    /// 分隔线。
    public static let separator = Color(dynamic("Separator", Pair(
        light: NSColor(white: 0, alpha: 0.08),
        dark: NSColor(white: 1, alpha: 0.14)
    )))

    /// 行悬停底色。
    public static let rowHover = Color(dynamic("RowHover", Pair(
        light: NSColor(white: 0, alpha: 0.045),
        dark: NSColor(white: 1, alpha: 0.06)
    )))

    /// 行选中底色。
    public static let rowSelected = Color(dynamic("RowSelected", Pair(
        light: NSColor(white: 0, alpha: 0.075),
        dark: NSColor(white: 1, alpha: 0.10)
    )))

    /// 选中行左侧竖条 / 分段选中实底。
    public static let selectionMark = Color(dynamic("SelectionMark", Pair(
        light: NSColor(srgbRed: 0.302, green: 0.392, blue: 0.529, alpha: 1),
        dark: NSColor(white: 1, alpha: 0.95)
    )))

    // MARK: - 控件

    /// 键位胶囊 / 输入井底。
    /// 深色从 0.20 收到 0.12：实底暖炭上 0.20 白会发灰发粉，键帽要「凹」不要「浮」。
    public static let keycapFill = Color(dynamic("KeycapFill", Pair(
        light: NSColor(white: 0, alpha: 0.055),
        dark: NSColor(white: 1, alpha: 0.12)
    )))

    /// 键位胶囊描边。
    public static let keycapBorder = Color(dynamic("KeycapBorder", Pair(
        light: NSColor(white: 0, alpha: 0.12),
        dark: NSColor(white: 1, alpha: 0.18)
    )))

    /// 图标按钮 / 胶囊切换的悬停底。
    public static let controlHover = Color(dynamic("ControlHover", Pair(
        light: NSColor(white: 0, alpha: 0.055),
        dark: NSColor(white: 1, alpha: 0.10)
    )))

    /// 图标按钮的激活底（已置顶等）。
    public static let controlActive = Color(dynamic("ControlActive", Pair(
        light: NSColor(white: 0, alpha: 0.09),
        dark: NSColor(white: 1, alpha: 0.14)
    )))
}

// MARK: - View 扩展

/// 表面用途，决定渲染路径：
/// - `.solid`：承载内容的管理窗口，实底纸面。
/// - `.floating`：悬浮在桌面/其他内容之上的短暂 HUD，玻璃。
public enum JadeSurfaceKind {
    case solid
    case floating
}

/// `jadeSurface` 实际使用的渲染后端。
/// 暴露出来是为了让测试能锁死「floating 在 macOS 26+ 必须走真玻璃、solid 永远实底」
/// 这条契约，防止后续改动悄悄退回材质叠加层路径。
public enum JadeSurfaceBackend: String, Equatable {
    case liquidGlass
    case materialFallback
    case solidPaper

    /// 按表面用途与系统版本解析后端。
    public static func resolve(kind: JadeSurfaceKind) -> JadeSurfaceBackend {
        switch kind {
        case .solid:
            return .solidPaper
        case .floating:
            if #available(macOS 26.0, *) {
                return .liquidGlass
            }
            return .materialFallback
        }
    }

    public static var current: JadeSurfaceBackend {
        resolve(kind: .floating)
    }
}

extension View {

    /// 铺窗口/HUD 表面：
    /// - `.solid`（默认参数 `kind:` 传入）：实底 `JadeColor.surface1` 纸面 + 1pt 发丝线描边；
    /// - `.floating`：macOS 26+ 走系统 Liquid Glass（`NSGlassEffectView`），
    ///   旧系统回退到「材质 + 叠加底 + 圆角裁剪」。
    public func jadeSurface(radius: JadeRadius?, kind: JadeSurfaceKind) -> some View {
        modifier(JadeSurfaceModifier(radius: radius, kind: kind))
    }

    /// 玻璃面板描边：1pt 外描边 + 顶部内高光。
    /// 仅悬浮路径需要手动调用；`.solid` 路径已在 `jadeSurface` 内自带描边。
    /// macOS 26+ 为 no-op：系统玻璃自带边缘高光，再叠一层就是双描边。
    public func jadeGlassEdge(radius: JadeRadius, lineWidth: CGFloat = 1) -> some View {
        modifier(JadeGlassEdgeModifier(radius: radius, lineWidth: lineWidth))
    }
}

private struct JadeSurfaceModifier: ViewModifier {
    let radius: JadeRadius?
    let kind: JadeSurfaceKind

    func body(content: Content) -> some View {
        switch JadeSurfaceBackend.resolve(kind: kind) {
        case .solidPaper:
            content
                .background(JadeColor.surface1)
                .modifier(JadeGlassClip(radius: radius))
                .overlay {
                    if let radius {
                        radius.shape.strokeBorder(JadeGlass.edge, lineWidth: 1)
                    }
                }
        case .liquidGlass:
            if #available(macOS 26.0, *) {
                content.background(
                    LiquidGlassView(
                        cornerRadius: radius?.value ?? 0,
                        tintColor: JadeGlass.liquidTintNS
                    )
                )
            } else {
                fallbackMaterial(content)
            }
        case .materialFallback:
            fallbackMaterial(content)
        }
    }

    private func fallbackMaterial(_ content: Content) -> some View {
        content.background {
            ZStack {
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                JadeGlass.tint
            }
            .modifier(JadeGlassClip(radius: radius))
        }
    }
}

/// macOS 26+ 系统 Liquid Glass 的 AppKit 桥接。
///
/// 作为 SwiftUI 内容的 `.background` 使用：玻璃在自身 bounds 内渲染完整效果
/// （含圆角与边缘高光），SwiftUI 内容绘制其上。`tintColor` 只染品牌色相，
/// 可读性由系统玻璃的明暗自适应处理。
@available(macOS 26.0, *)
private struct LiquidGlassView: NSViewRepresentable {
    var cornerRadius: CGFloat
    var tintColor: NSColor

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = .regular
        view.cornerRadius = cornerRadius
        view.tintColor = tintColor
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {
        view.cornerRadius = cornerRadius
        view.tintColor = tintColor
    }
}

private struct JadeGlassClip: ViewModifier {
    let radius: JadeRadius?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let radius {
            content.clipShape(radius.shape)
        } else {
            content
        }
    }
}

private struct JadeGlassEdgeModifier: ViewModifier {
    let radius: JadeRadius
    let lineWidth: CGFloat

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            // 系统 Liquid Glass 自带边缘高光与描边；手工再叠会双描边。
            content
        } else {
            content
                .overlay {
                    radius.shape.strokeBorder(JadeGlass.edge, lineWidth: lineWidth)
                }
                .overlay {
                    radius.shape
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: JadeGlass.innerHighlight, location: 0),
                                    .init(color: .clear, location: 0.32)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .allowsHitTesting(false)
                }
        }
    }
}

// MARK: - Preview

#Preview("JadeGlass") {
    ZStack {
        Image(systemName: "photo")
            .resizable()
            .scaledToFill()
            .ignoresSafeArea()

        VStack(spacing: JadeSpace.x4.value) {
            Text("悬浮 HUD · 玻璃")
                .font(JadeFont.title3)
                .foregroundStyle(JadeColor.textPrimary)
                .frame(width: 260, height: 88)
                .jadeSurface(radius: .xxl, kind: .floating)
                .jadeGlassEdge(radius: .xxl)

            Text("管理窗口 · 实底纸面")
                .font(JadeFont.title3)
                .foregroundStyle(JadeColor.textPrimary)
                .frame(width: 260, height: 88)
                .jadeSurface(radius: .xxl, kind: .solid)
        }
    }
    .frame(width: 360, height: 360)
}
