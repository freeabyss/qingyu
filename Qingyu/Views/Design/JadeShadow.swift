import SwiftUI

/// 纸墨阴影：控件仅有接触阴影，浮窗使用「近距接触 + 远距扩散」的双层阴影。
/// 双层是大面板「浮在桌面上」的关键：单层大模糊要么边缘发虚、要么贴不住表面。
/// 普通分组不使用投影；浮窗保留细轮廓以区分桌面背景。
public enum JadeShadow: CaseIterable {
    case sm
    case md
    case lg
    case xl

    /// 阴影分层（由近及远）：颜色（黑色 + 透明度）、模糊半径、Y 偏移。
    /// SwiftUI radius 语义近似 CSS blur 的一半。
    fileprivate var layers: [(color: Color, radius: CGFloat, y: CGFloat)] {
        switch self {
        case .sm:
            return [(Color.black.opacity(0.06), 1, 1)]
        case .md:
            return [(Color.black.opacity(0.07), 3, 1)]
        case .lg:
            return [(Color.black.opacity(0.05), 2, 1), (Color.black.opacity(0.08), 10, 4)]
        case .xl:
            return [(Color.black.opacity(0.06), 3, 2), (Color.black.opacity(0.16), 28, 10)]
        }
    }

    /// lg / xl 需要附加 1px Border 描边
    fileprivate var hasBorder: Bool {
        switch self {
        case .sm, .md: return false
        case .lg, .xl: return true
        }
    }
}

// MARK: - View 扩展

extension View {
    /// 应用阴影 token。lg / xl 会附加 1px Border 描边（沿指定圆角）。
    ///
    /// ```swift
    /// panel.jadeShadow(.xl, radius: .xxl)
    /// ```
    public func jadeShadow(_ shadow: JadeShadow,
                           radius: JadeRadius = .lg) -> some View {
        modifier(JadeShadowModifier(shadow: shadow, cornerRadius: radius))
    }
}

private struct JadeShadowModifier: ViewModifier {
    let shadow: JadeShadow
    let cornerRadius: JadeRadius

    func body(content: Content) -> some View {
        content
            // Treat the panel as one surface; do not cast shadows from each child.
            .compositingGroup()
            .modifier(ShadowLayers(layers: shadow.layers))
            .modifier(BorderIfNeeded(shadow: shadow, cornerRadius: cornerRadius))
    }
}

private struct ShadowLayers: ViewModifier {
    let layers: [(color: Color, radius: CGFloat, y: CGFloat)]

    func body(content: Content) -> some View {
        var applied: AnyView = AnyView(content)
        for layer in layers.reversed() {
            applied = AnyView(applied.shadow(color: layer.color, radius: layer.radius, x: 0, y: layer.y))
        }
        return applied
    }
}

private struct BorderIfNeeded: ViewModifier {
    let shadow: JadeShadow
    let cornerRadius: JadeRadius

    func body(content: Content) -> some View {
        if shadow.hasBorder {
            content.overlay(
                cornerRadius.shape.strokeBorder(JadeColor.border, lineWidth: 1)
            )
        } else {
            content
        }
    }
}

// MARK: - Preview

#Preview("JadeShadow") {
    VStack(spacing: 28) {
        ForEach(JadeShadow.allCases, id: \.self) { s in
            JadeColor.surface1
                .frame(width: 180, height: 60)
                .jadeRadius(.lg)
                .jadeShadow(s, radius: .lg)
                .overlay(
                    Text(String(describing: s))
                        .font(JadeFont.subhead)
                        .foregroundStyle(JadeColor.textSecondary)
                )
        }
    }
    .padding(48)
    .frame(width: 300, height: 460)
    .background(JadeColor.surface2)
}
