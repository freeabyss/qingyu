/// 产品特性开关。截图相关功能自本版起**开放**；如需临时下线，置为 false 即可隐藏全部入口。
///
/// 所有截图相关入口（菜单项、搜索命令、全局快捷键、设置页、欢迎向导屏幕录制段）
/// 均以 `FeatureGate.screenshotEnabled` 判断：关闭时代码保留不删，仅不再暴露入口。
enum FeatureGate {
    static let screenshotEnabled = true

    /// 开始向导（0.4.218 起关闭，用户要求去掉）。关闭时：首启直接进入完整体验
    /// （不再弹向导窗口），`--uitest-trigger openOnboarding` 与 `showOnboardingWindow()`
    /// 一并 no-op；权限引导由「完全磁盘访问启动弹窗 + 截图入口的屏幕录制恢复弹窗 +
    /// 设置页权限区」承担。代码保留不删，置回 true 即恢复（OnboardingUITests
    /// 与 TC-UI-024 在关闭期间 XCTSkip，开关恢复后自动回归）。
    static let onboardingEnabled = false
}
