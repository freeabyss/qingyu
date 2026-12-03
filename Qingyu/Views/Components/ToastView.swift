import SwiftUI

/// Jade 风格 Toast。契约来源：PRD §9.5 通用组件规范。
///
/// v1.2 T-007 将旧 `ToastView` 重写为统一 `JadeToast`：
/// - 位置：`.bottom` / `.center`。
/// - 变体：`.info` / `.success` / `.error`，各自图标 + 语义色。
/// - 进出动画：slide + fade。
/// - 自动消失：3s(error 变体不自动消失,需外部置空)。
///
/// 兼容性：保留旧 `.toast(message:isShowing:)` modifier 签名,现有调用无需改动,
/// 底层已切换到 `JadeToast`(`.info` / `.bottom`)。
///
/// 全部颜色 / 圆角 / 字号 / 阴影走 Jade token,禁止硬编码。
public struct JadeToast: View {

    public enum Variant: Equatable {
        case info
        case success
        case error

        var tint: Color {
            switch self {
            case .info: return JadeColor.infoText
            case .success: return JadeColor.successText
            case .error: return JadeColor.danger
            }
        }

        var systemImage: String {
            switch self {
            case .info: return "info.circle.fill"
            case .success: return "checkmark.circle.fill"
            case .error: return "exclamationmark.triangle.fill"
            }
        }

        /// error 不自动消失。
        var autoDismiss: Bool { self != .error }
    }

    public enum Position {
        case bottom
        case center
    }

    private let message: String
    private let variant: Variant

    public init(_ message: String, variant: Variant = .info) {
        self.message = message
        self.variant = variant
    }

    public var body: some View {
        HStack(spacing: JadeSpace.x2.value) {
            Image(systemName: variant.systemImage)
                .font(JadeFont.body)
                .foregroundStyle(variant.tint)
            Text(message)
                .font(JadeFont.callout.weight(.medium))
                .foregroundStyle(JadeColor.textPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
        }
        .jadePadding(.horizontal, .x4)
        .jadePadding(.vertical, .x3)
        // 实底抬升面 + 发丝线 + 接触阴影：压在纸面内容上仍清晰，且不再依赖窗口材质。
        .background(JadeGlass.cardFill, in: JadeRadius.lg.shape)
        .overlay(JadeRadius.lg.shape.strokeBorder(JadeGlass.separator, lineWidth: 1))
        .jadeShadow(.lg, radius: .lg)
    }
}

// MARK: - Modifier

/// 完整版 Toast modifier,支持位置 / 变体 / 自动消失。
public struct JadeToastModifier: ViewModifier {
    @Binding var isShowing: Bool
    let message: String
    let variant: JadeToast.Variant
    let position: JadeToast.Position
    /// 额外的底部内缩：宿主视图底部有常驻条（如剪贴板窗口的 36pt 状态栏）时，
    /// 用它把 toast 顶到状态栏之上，而不是压着分隔线。
    let bottomInset: CGFloat

    @State private var dismissTask: DispatchWorkItem?

    public func body(content: Content) -> some View {
        ZStack {
            content

            VStack {
                Spacer()
                if isShowing {
                    JadeToast(message, variant: variant)
                        .transition(
                            .move(edge: position == .bottom ? .bottom : .top)
                                .combined(with: .opacity)
                        )
                        .padding(.bottom, position == .bottom ? JadeSpace.x8.value + bottomInset : 0)
                }
                if position == .center { Spacer() }
            }
            .allowsHitTesting(false)
            .jadeAnimation(.spring(response: 0.35, dampingFraction: 0.8), value: isShowing)
        }
        .onChange(of: isShowing) { showing in
            dismissTask?.cancel()
            guard showing, variant.autoDismiss else { return }
            let task = DispatchWorkItem { isShowing = false }
            dismissTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: task)
        }
    }
}

extension View {
    /// 完整版 Jade Toast:可指定变体与位置,自动消失(error 除外)。
    public func jadeToast(
        _ message: String,
        isShowing: Binding<Bool>,
        variant: JadeToast.Variant = .info,
        position: JadeToast.Position = .bottom,
        bottomInset: CGFloat = 0
    ) -> some View {
        modifier(JadeToastModifier(
            isShowing: isShowing,
            message: message,
            variant: variant,
            position: position,
            bottomInset: bottomInset
        ))
    }

    /// 兼容旧签名:底部、info 变体。现有调用无需修改。
    func toast(message: String, isShowing: Bool) -> some View {
        modifier(JadeToastModifier(
            isShowing: .constant(isShowing),
            message: message,
            variant: .info,
            position: .bottom,
            bottomInset: 0
        ))
    }
}

// MARK: - Preview

private struct JadeToastGallery: View {
    var body: some View {
        VStack(spacing: JadeSpace.x4.value) {
            JadeToast("已复制到剪贴板", variant: .info)
            JadeToast("保存成功", variant: .success)
            JadeToast("操作失败,请重试", variant: .error)
        }
        .jadePadding(.x6)
        .frame(width: 320, height: 260)
        .background(JadeColor.surface1)
    }
}

#Preview("JadeToast · Light") {
    JadeToastGallery()
        .preferredColorScheme(.light)
}

#Preview("JadeToast · Dark") {
    JadeToastGallery()
        .preferredColorScheme(.dark)
}
