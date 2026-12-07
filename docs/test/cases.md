# Mac Super Assistant（Assistant）v1.0.0 测试用例

> 本文件为 v1.0.0 迭代的测试用例与测试方案定义（测试目标、分层、用例定义：Case ID、前置条件、步骤、期望结果、优先级）。执行结果与统计见同目录 [report.md](report.md)。

## 版本记录

| 版本 | 上线日期 | 说明 |
|------|---------|------|
| v1.0.0 | 2026-07-02 | 首次上线，Mac Super Assistant MVP（22 个用户故事） |
| v1.2.0 | 2026-07-03（用例定稿；开发未开始） | 品牌改名清羽 Qingyu、文件搜索接入、全屏截图热键、Onboarding 单屏 + 辅助功能按需、关闭 Sandbox + Developer ID 签名公证、DesignToken 层、AppContainer DI、数据目录迁移、死代码清理、健壮性整改。用例见第 11 节。 |

> 命名说明：v1.2.0 起产品正式定名 **清羽 / Qingyu**（Bundle ID 保留 `com.freeabyss.qingyu`）。本文标题与第 1–10 节保留历史「Mac Super Assistant / Assistant / SnapVault」命名以体现追溯语境；第 11 节起一律使用清羽 Qingyu。

## 修订记录

| 日期 | 修改人 | 备注 |
| :--- | :--- | :--- |
| 2026-06-11 | Claude | 重写为当前 Mac Super Assistant / Assistant MVP 测试方案，对齐 `doc/prd.md` |
| 2026-07-02 | Claude | v1.0.1：新增 TC-U-001（常量断言）/TC-U-002（checkNow spy）2 条自动化用例 + TC-M-001/002/003 手工验收记录 |
| 2026-07-03 | Claude | v1.1.0：新增 +7 条自动化用例（协议 conformer / request 触发 / skipOnboarding / 7 步参数化 / hotkey 持久化）+6 条手工用例；+2 条回归基线更新（swift 134 / xcodebuild 125）；3 条端到端用例（TC-M-007/008/009）留待下一迭代。详见第 10 节「Onboarding 与权限（v1.1.0 起）」 |
| 2026-07-03 | Claude | v1.2.0：新增第 11 节「清羽 Qingyu v1.2 测试用例」，按模块新增 TC（TOK/BRAND/DATA/DI/SEARCH-F/SEARCH-E/SHOT-FS/SHOT-UI/ONB-V2/PERM-OD/CODE/DIST/UPD/SHORTCUT/SETNEW/REG/BUILD/ROBUST/ACC/I18N 前缀）；对第 5 节因 UI 重设计受影响的旧 TC 就地标注「v1.2 修订」并给出新步骤/预期；开发尚未开始，report.md v1.2.0 节仅为计划占位。 |
| 2026-09-13 | Claude | 下一阶段：新增第 12 节「截图会话生命周期回归」——针对反复复发的截图叠层「僵尸暗幕」缺陷（会话 ARC 提前释放 + borderless 窗口不可为 key）建立 SHOT-LIFE 用例组（3 自动化 + 1 手工）；新增 `scripts/verify.sh` 必跑门禁并写入 AGENTS.md「测试门禁」。 |
| 2026-09-13 | Claude | 1.0.0 隐藏截图入口（`FeatureGate.screenshotEnabled = false`：菜单项、搜索命令与空查询快捷操作、全局快捷键 F1、设置页截图插件、欢迎向导屏幕录制段均不暴露，代码保留），相关 TC（五页侧栏、F1、向导屏幕录制等截图入口类用例）暂缓执行，开关恢复后回归。 |
| 2026-10-13 | Claude | Task 011 放大镜：第 12 节新增 1 条自动化用例 SHOT-LIFE-004（取样取消后不回调 + 在途请求合并），原手工冒烟由 SHOT-LIFE-004 顺延为 SHOT-LIFE-005。放大镜取样在叠层窗口下方按需抓屏，涉及叠层生命周期，故纳入本节。 |
| 2026-10-13 | Claude | Task 012 窗口与控件识别：第 12 节新增 1 条自动化用例 SHOT-LIFE-005（控件探测取消后不回调 + 在途请求合并 + 关闭时零调用），手工冒烟顺延为 SHOT-LIFE-006。控件探测跑在后台队列且随会话取消，涉及叠层生命周期，故纳入本节。 |
| 2026-10-13 | Claude | Task 014/01 选区微调：第 12 节新增 1 条自动化用例 SHOT-LIFE-006（区域选区改为「松开进入可微调态 + Enter 确认」），手工冒烟顺延为 SHOT-LIFE-007。该改动改变截图会话状态机，涉及叠层与会话生命周期，故纳入本节。 |
| 2026-10-15 | Claude | **定位「明明授权了却仍提示未授权」的真实根因：ad-hoc 代码签名**。实测本机开发构建与已安装版均为 `Signature=adhoc`、`TeamIdentifier=not set`；ad-hoc 签名下 TCC 只能按**代码哈希（CDHash）**记录身份，每次重新编译都是「另一个 App」，旧授权立即失效，而系统设置里那条旧条目仍显示为已授权 —— 正是用户看到的现象。「之前是正常的」也有解释：在 `818bccc` 打开截图入口之前，屏幕录制权限根本不被需要（向导该段也隐藏），因此从未撞上。本轮不改判定逻辑（判定本身正确），而是**把原因直接讲给用户**：新增 `AppSignatureStatus`（用 `SecCodeCopySigningInformation` 读自身签名）+ 纯函数 `PermissionGuidance`，在**截图权限弹窗、设置页权限行、向导屏幕录制段**三处展示「ad-hoc 构建每次重编都要重新授权，必要时先移除系统设置里的旧条目」。新增 2 条用例。稳定的根治办法是用固定证书签名（本地自签代码签名证书即可），`scripts/verify.sh` 已优先使用可用签名身份，无需改脚本。 |
| 2026-10-15 | Claude | **修复「授权屏幕录制后仍提示未授权」**：① 截图入口在未授权时先调用一次 `CGRequestScreenCaptureAccess()` —— 未申请过的进程**不会出现在系统设置的屏幕录制列表里**，用户根本无从授权；② 新增「重新启动清羽」一键重启按钮（`PermissionService.relaunch()`）—— macOS 在**进程内缓存**屏幕录制授权判定，授权后当前实例通常必须重启才生效，此前只提示「退出并重新打开」而无可执行入口；③ 弹窗按钮顺序由 `ScreenRecordingRecovery.actions` 纯函数决定（去授权 → 让授权生效 → 取消），取消绑定 Esc。新增 `ScreenRecordingRecoveryTests` 5 条。同时记录两处工程问题：**（a）单测宿主此前共用生产 Core Data 库** —— 会与正在运行的正式 App 争抢 SQLite 锁并污染真实数据；现在 DEBUG 下检测到 XCTest 即改用进程内唯一临时目录的隔离数据栈。**（b）`QingyuTests/PermissionServiceProtocolConformanceTests.swift` 从未登记进测试目标**（孤儿文件，其 4 条用例一直未执行），本次新增用例已改放到已登记的 `OnboardingViewModelTests.swift`。另记录环境事实：本机交换区 4.57/5.1 GB、pageout 71 万次，`verify.sh` 偶发整体耗时十几分钟是**内存压力导致的换页**（测试本身仅约 8 秒），非代码缺陷。 |
| 2026-10-14 | Claude | **支持 JPEG 导出**：新增自动化用例 `ScreenshotImageFormatTests`（10 条：默认 PNG 保证行为不倒退、非法值回落、扩展名、PNG 逐字节原样、JPEG 魔数 SOI/EOI、像素尺寸不变、透明压平到白底而非黑边、垃圾数据返回 nil、编码失败回退原数据、本地化键）。设置页 PNG/JPG 分段控件由禁用占位改为可用（存储于 UserDefaults，默认 PNG）。范围界定：只作用于**落盘**；剪贴板始终 PNG，避免 JPEG 无 alpha 导致粘贴后出现白底方块。另记录一处实现坑：压平缓冲必须用标准 RGBA（`samplesPerPixel: 4`），`CGBitmapContextCreate` 不接受「RGB 无 alpha + 自动行宽」组合。 |
| 2026-10-14 | Claude | **撤销白板模式**（产品决策）：移除 `WhiteboardSession` / `WhiteboardBackground` / `WhiteboardWindowController`、设置分区、状态栏菜单项、`⌥⌘W` 快捷键、12 条本地化文案、`WhiteboardSessionTests`（24 条）与本节 **SHOT-LIFE-008**；12.2 手工冒烟中的白板与互斥步骤同步删除。为白板引入的跨会话互斥（`SessionCoordinator` / `SessionExclusion`）一并移除，截图入口改为自身防重入标记，避免叠出两套全屏叠层。测试总数 581 → 557。另修一条**语言相关的脆弱断言**：`PinInteractionTests.testHoverHintSkipsUnboundShortcuts` 原以本地化文案做子串匹配，中文下「复位缩放与不透明度」天然包含「缩放」「不透明度」导致假失败，改为断言键位符号（`⌃` / `Esc`）。 |
| 2026-10-14 | Claude | **修复测试门禁偶发失败**（`Collection <__NSCFSet> was mutated while being enumerated`，约每 3 次全量跑复现 1 次，命中位置随执行顺序漂移但都在 `PersistenceController.load()` 内）：根因是两处跨控制器共享的可变状态——`NSManagedObjectModel` 曾被做成 `static let` 共享实例（`NSPersistentContainer` 装载 store 期间会改写模型内部实体索引集合），以及 `.temporary` 配置让所有内存库共用同一个 `/dev/null` URL（Core Data 按 URL 归集 store）。改为按控制器构建模型 + 每个内存库唯一 URL 标识；随后连续 10 次全量跑全部通过（修复前约 1/3 失败）。该缺陷在生产路径上不易显现（正常进程只建一次数据栈），但会让「提交前必跑 verify」的门禁随机变红，故必须修。 |
| 2026-10-14 | Claude | 接通两个此前的哑开关（`screenshot.copyToClipboard` / `screenshot.playSound`）：新增自动化用例 `ScreenshotPostCapturePolicyTests`（6 条：默认关以保证行为不倒退、UserDefaults 读取与缺省、序列化往返、音效回退链取首个可用 / 全不可用返回 nil / 本机至少一个候选可用）。语义定为「保存成功后同时复制到剪贴板」与「截图成功时播放提示音」并写进设置项标题；默认值由 true 改为 false，因此**不加配置时行为与接通前完全一致**，发版前手工冒烟可按需开启这两项各验一次。 |
| 2026-10-14 | Claude | Task 014/04 取色落地入口：新增自动化用例 `ColorSamplingTests`（9 条：像素换算含 y 翻转 / Retina 2 倍 / 越界、取色与已知像素一致、三种色彩空间的复制形式、选项序列化往返）。取色采样自画布底图而不重新抓屏，因此不涉及权限与叠层生命周期；`C` / `⇧C` 由标注窗口与白板共用的隐藏按钮承担。本次同时记录一个测试环境的既有事实：`NSBitmapImageRep.setColor(_:atX:y:)` 在本环境下静默无效（`colorAt` 读回全 0），测试因此统一用 `NSGraphicsContext` 填充构造位图。 |
| 2026-10-14 | Claude | Task 016 白板模式：新增自动化用例 `WhiteboardSessionTests`（18 条：互斥判定与幂等、错配结束忽略、空白退出规则、默认纯色白底、非法颜色回落、序列化往返、目标屏解析含「指定屏不存在返回空」与上限、纯色底图像素与退化尺寸、冻结底图、底图本地化键）与 `WhiteboardLifecycleTests`（6 条生命周期回归）。第 12 节新增 **SHOT-LIFE-008：白板会话生命周期（开关 10 次无残留）**——白板新增了一类全屏窗口会话，属本节管辖范围，故补编号；12.2 手工冒烟同步加入白板与互斥验证步骤。 |
| 2026-10-14 | Claude | Task 014/07 屏幕四角热区：新增自动化用例 `HotCornerMonitorTests`（17 条：默认关闭、非法值回落与上限、四角命中与边界、停顿前后、停留不重复触发、离开再回来可再触发、换角重新计时、整体关闭 / 单角忽略、多屏按指针所在屏、序列化往返、监听器触发次数）。热区默认关闭，关闭时监听器保持停止、不产生轮询；启用后为 0.1 s 定时轮询（挂在 `.common` 模式）。本改动不涉及截图叠层与会话生命周期（监听器独立于会话，且关闭即停止），故第 12 节不新增 SHOT-LIFE 编号；启用状态下会在任意前台应用时轮询，属产品行为而非生命周期缺陷。 |
| 2026-10-14 | Claude | Task 014/05 鼠标动作可配置：新增自动化用例 `ScreenshotGestureBindingsTests`（12 条：默认值即当前行为、四种动作的分发矩阵、非法值与旧存档回退、序列化往返、事件分类含「工具条内点击不识别」与侧键不识别、本地化键齐备）。作用阶段定为预览阶段；Enter 走面板 keyDown，鼠标手势走仅在预览期存在的全局鼠标监听（只接收其它应用事件，天然不与按钮冲突）。本改动未触及叠层与会话生命周期，故第 12 节不新增 SHOT-LIFE 编号；预览期外的监听已在 `dismiss` 移除，无残留定时器或监听。 |
| 2026-10-14 | Claude | Task 015 预设区域与尺寸：新增自动化用例 `CapturePresetTests`（18 条：区域落位含相对偏移语义、断屏 / 越界分支、尺寸居中与可见区钳制、上限、排序与稳定性、持久化往返、Codable）与 `CaptureSessionControllerTests` 新增 11 条（套用区域预设进入可微调态且不结束会话、断屏 / 越界内联提示、尺寸预设居中且不越屏、清单打开 / 移动回卷 / 关闭、空集合不响应、套用高亮项、保存区域 / 尺寸预设、未框选与满额提示）。套用预设会改变截图会话状态（进入可微调态）并让叠层承载清单，涉及叠层与会话生命周期，故纳入本节记录；叠层未新增窗口 / 定时器，会话结束时随既有 `closeAllWindows` 一并销毁，未新增 SHOT-LIFE 编号。顺带修复两处：协议扩展方法对存在类型静态派发导致替身实现不生效、`switchActiveDisplay(notifyState: false)` 会重置会话状态。 |
| 2026-10-14 | Claude | Task 017/02–04 贴图交互增强：新增自动化用例 `PinInteractionTests`（14 条：光标命中取最前、有/无光标下贴图的穿透作用域、来回切换、穿透不持久化、缩放与不透明度上下限钳制、无目标时不响应、调整不改写原始图像数据、悬停提示未绑定项跳过/已绑定项出现/上限截断/开关关闭时不显示）。穿透态新增虚线描边标识；穿透键与三个显示参数键改为作用于光标下的贴图。本组只改贴图窗口的显示与命中行为，未改动窗口生命周期（新增的 `NSTrackingArea` 随视图销毁自然释放，无定时器/常驻监听），故第 12 节不新增 SHOT-LIFE 编号。 |
| 2026-10-14 | Claude | Task 017/01 贴图拖动吸附：新增自动化用例 `PinSnappingTests`（12 条：参照物组装、阈值边界与关闭、最近者优先、首尾相邻贴合、中对中、屏幕边缘优先、尺寸不变、CG→AppKit 坐标换算）。本子项只在鼠标松开后调整贴图窗口原点，未改动窗口生命周期（新增的移动通知监听与待办定时器在 close/destroy/destroyAll 统一摘除，代码已覆盖），故第 12 节不新增 SHOT-LIFE 编号。 |
| 2026-10-14 | Claude | Task 014/03 导出装饰（圆角/边框/阴影）：新增自动化用例 `ScreenshotFrameStyleTests`（13 条：钳制、几何含 2 倍屏折算、圆角透明/边框着色/阴影留白的像素断言、默认值读取、`decorated()` 的 id 与尺寸语义）与 `CaptureCompletionTests` 的 3 条挂载点用例（复制/保存套用装饰、贴图/打印不套用）。默认全关时导出结果逐字节不变，本改动不触及叠层与会话生命周期，故第 12 节不新增 SHOT-LIFE 编号；真实导出对比走既有 SHOT-LIFE-008 手工冒烟（其步骤已覆盖完成协调器）。 |
| 2026-10-14 | Claude | **截图入口恢复**（`FeatureGate.screenshotEnabled = true`）：菜单项、搜索命令、全局快捷键 F1、设置页截图分区、欢迎向导屏幕录制段全部恢复暴露。原先「暂缓执行」的截图入口类用例恢复为当前行为断言，并按开启后的语义改写：`GlobalShortcutManagerTests` / `HotkeyConflictDetectorTests` / `OnboardingViewModelTests`（改为「授权或跳过」二选一门槛）/ `SettingsNavigationTests`（侧栏含截图页）/ `SystemCommandSourceTests`（截图命令可搜可执行）。 |
| 2026-10-16 | Claude | **剪贴板默认开启 + 五语言界面 + 切语言即重启**：① 修掉「跳过设置」把剪贴板关掉的行为 —— 剪贴板历史本是产品默认开启的能力（`clipboard.enabled` 代码默认 `"true"`），而 `skipOnboarding()` 曾显式写 `false`，等于「跳过向导」反过来关掉默认能力；现在跳过只写热键与完成标记。② 语言从 2 种扩到 5 种：新增 **繁體中文（zh-Hant）/ 日本語（ja）/ Français（fr）**，`Localizable.xcstrings` 全量补齐（846 键，五种语言各 819 条），语言列表改为**用该语言自身的写法**展示（简体中文 / 繁體中文 / English / 日本語 / Français），不随界面语言翻译。③ 顺带清掉散落在代码里的硬编码中文（内置命令名、设置搜索路由、关键词启动前缀、反馈邮件正文、确认对话框默认按钮），全部改走本地化键；中英文别名保留为**搜索匹配别名**，保证双语/拼音搜索不随界面语言变化。④ **切换语言后自动重启**：写 `AppleLanguages` 后直接以 `createsNewApplicationInstance` 重启自身，不再弹「需要重启才能生效」提示（`SettingsViewModel` 的 `relaunch` 注入点让单测可替换空实现，避免测试真的重启宿主进程）。测试总数 557 → 575。 |
| 2026-10-17 | Claude | **修复三处截图叠层缺陷**（用户报告）：① **按 F1 后所有屏幕一起变暗** —— 暗幕对所有显示器一次性全亮，现改为只有指针所在屏变暗，指针跨屏时暗幕随上下文迁移；② **拖拽时有个变暗方块跟着鼠标变大** —— 那是放大镜：放大区域与选区无交集时，遮罩（`evenOdd` 填充）没有任何边界可指示，整块被压成一块看不清内容的暗方块；同时其位置判定写反（默认右上、越界翻左下），看起来就像「贴着鼠标的暗块」。现改为**固定 112 pt** 放大光标周围区域、默认贴光标**右下**（右下空间不足才翻到左上），无交集时**不遮罩**，遮罩透明度 `0.45 → 0.18`（遮罩是边界指示，不是内容屏蔽）；③ **框选成功后工具条不出现** —— 原先要按 `Enter` 才出工具条，现改为**松开即出**（草稿态工具条），动作（复制/保存/贴图/打印/关闭）在点击那一刻才按最新选区抓屏（**懒捕获**），避免微调后画面过期。第 12 节新增 1 条自动化用例 **SHOT-LIFE-007**（草稿工具条窗口契约：可见性、不夺 key、跟随选区不重建、懒捕获、失败收摊），原手工冒烟顺延为 **SHOT-LIFE-008**。同时修掉一个被本条暴露的既有缺陷：区域工具条窗口宽度写死 620 pt，而 17 个带文字按钮实需约 1304 pt，导致复制/保存/贴图/关闭被渲染在窗口外**不可点击**——现改为紧凑图标按钮并由内容 `fittingSize` 推导窗口尺寸（582×44）。另修两处跨屏缺陷：**副屏（原点为负，如主屏左侧的 `-2560`）快捷键提示整块看不见** —— `frame(in:)` 把显示器原点重复叠加了一次，算出屏外坐标；**拖拽跨屏时后续事件被丢弃** —— 视图层用本窗口的 `isMouseDown` 过滤，而抬起事件落在对侧窗口上，现改为不按窗口过滤、一律由会话状态机判定，并让非活动屏也上报 `pointerMoved`（否则指针移过去后无人上报，压暗与高亮卡在原屏）。 |
| 2026-10-17 | Claude | **测试门禁补第 2 步：测试文件登记检查（孤儿文件）**。本轮新增测试时再次撞上同一类缺陷 —— 文件放进 `QingyuTests/` 目录**不会**让它被执行，必须登记进 `Qingyu.xcodeproj` 的 `QingyuTests` 目标（`PBXFileReference` + 分组 children + Sources 阶段）。本轮新增的 `ScreenshotOverlayAppearanceTests`（6 条，压暗范围与选区透出的**画面**断言）起初也是孤儿；顺着查下去又发现 **4 个同类孤儿文件：`PermissionServiceProtocolConformanceTests`（4 条，此前已记录过却一直没修）、`ClipboardMonitorTests`（5 条）、`UpdateServiceTests`（2 条）、`UITestSupportTests`（22 条）**，合计 **33 条用例从未执行过**，而测试报告始终「全绿」——「全绿」因此具有欺骗性。已全部登记（登记后 631 项全绿，说明这些用例本身是对的，只是一直没跑），并把「测试目录里每个 `.swift` 都出现在 Sources 阶段」写进 `scripts/verify.sh` 硬门禁（按文件名匹配，容忍注释带不带 `QingyuTests/` 前缀两种写法），同步写入 `AGENTS.md`。测试总数 575 → 631。 |
| 2026-10-18 | Claude | **修复三处截图缺陷（用户装 0.3.68 复测报告）**：① **「出现两个弹出申请授权」** —— 上一轮新增的屏幕录制同意流程只等 `6×0.5 s = 3 秒`，用户还在读系统同意窗里的按钮，清羽自己的引导窗就先弹出来了。现把等待预算按**人的反应速度**提到 `40×0.5 s = 20 秒`（授权一到即放行），并让「等待期间**再次触发截图入口**」立即结束等待并进入引导（调用方取消该 `Task`），系统确实不弹窗时不必干等 20 秒；生产时序抽成 `ScreenRecordingConsentFlow.live()`，用例可直接对**生产配置**断言。② **「拖拽时还是有发暗的方块」** —— `MagnifierOverlayView` 先铺一层 78% 黑底板、再把取样图**内缩 6pt** 画上去：取样尚未到达（首次移动、系统抓屏往返）时视图已可见却只有底板，取样内容本身偏暗时又被 6pt 暗边带包住，两种情况下整块读起来都是「看不出内容的暗方块」。现**去掉底板**：镜面满幅绘制被放大的像素（最近邻），圆角用 `addClip()` 裁出，另加一圈**深/浅双描边**（浅色画面靠深描边分界、深色画面靠浅描边分界），镜体不再存在「无内容却可见」的状态。③ **「拖拽完毕后，点击截图工具时，截图缩小了」** —— `NSWindow.contentViewController` 的赋值会把窗口尺寸改成内容的**固有尺寸**：编辑器内容里画布是 `NSViewRepresentable`（没有固有尺寸），只有上下两条工具条有，于是区域标注窗被挤成约 `312×132` 的窄条，画布再把截图 `min(bounds/imageSize)` 缩放进去 —— 用户看到的就是「点标注后截图变小」。现在赋完 VC 立即 `setContentSize()` 把尺寸钉回目标矩形（区域入口 = 选区，截图 1:1 呈现；预览入口仍按 `computeWindowRect()`）。第 12 节新增 2 条自动化用例：**SHOT-LIFE-009**（放大镜无底板：纯白取样下四条边缘带亮度必须为 255，留底板时约 56）、**SHOT-LIFE-010**（标注编辑器窗口尺寸：区域入口与选区严丝合缝、预览入口不小于 `680×480`）；**PERM-OD-004** 补 3 条等待预算断言（预算 ≥ 15 秒、迟到授权仍被识别、取消后立即返回）并把预期改为「任何时刻用户只面对一个授权窗」。测试总数 642（本轮 +6：同意流程 3 条、标注窗 2 条、放大镜 1 条），`./scripts/verify.sh` 三步全绿。 |
| 2026-10-18 | Claude | **原地标注 + 修掉叠层重绘叠加压暗**（用户四条预期 + 四张参考图，以及复测报告「选中区域外边有一层暗色的方块，位于左上角」）。① **暗色方块（左上角）** —— 根因不是放大镜，而是 `CaptureOverlayContentView.draw` 直接 `dirtyRect.fill()` 铺 30% 黑：叠层是半透明窗口，合成结果留在 backing store 里，凡被重绘过的矩形（旧窗口高亮 / 旧选区所在的左上角）都会再叠一层，实测 alpha 0.30 → 0.514，画面上就是一块边界笔直的更黑方块。现改为每次重绘先 `bounds.fill(using: .copy)` 清成透明再铺一次；`SHOT-LIFE-012` 用**同一块画布连续渲染两次**锁住这条（撤回修复后实测 0.514，用例直接失败）。② **原地标注** —— 点工具不再另开 `AnnotationEditorWindow`（正是它让「拖拽区域外从暗色变成了常亮」、工具条也被换掉），改为在**已压暗的叠层**上直接编辑：新增 `InPlaceAnnotationSession`（形状坐标 = 选区局部点）+ `AnnotationToolCursor`（每个工具一套「十字准星 + 工具徽标」）+ `InPlaceAnnotationFlattener`（按「选区点 → 图像像素」整体缩放合成，Retina 不错位），叠层与工具条在标注期间**保持原样**，只有光标与选中高亮变化。工具条通过 `RegionAnnotationHost` 协议驱动标注，会话实现该协议；标注专用捕获**不隐藏叠层、不结束会话**（`captureRegionKeepingOverlay`），捕获前先收走放大镜（实测它会把选区亮度从 243 拉到 215）。`Esc` 退出标注回到可微调态，再 `Esc` 才取消。③ **放大镜位置** —— 改为贴光标**正下方**（`magnifierFrame` 横向与光标左对齐，下方不足翻上方），对应预期「在光标下方显示放大镜」；拖动时选区边界正好落在镜心，能看清正在圈的那条边。第 12 节新增 **SHOT-LIFE-011**（原地标注：点工具只换高亮与光标、不重新捕获、工具条 frame 不变、复制时烘进位图）、**SHOT-LIFE-012**（重绘不叠加压暗）、**SHOT-LIFE-013**（手工：标注期间叠层保持压暗、Esc 层级）。测试总数 654（本轮 +12：原地标注 8 条 + 工具条链路 3 条 + 重绘 1 条），`./scripts/verify.sh` 三步全绿，版本 0.3.70（构建 370）。 |
| 2026-10-18 | Claude | **修复「申请屏幕录制权限时系统设置里没有自动出现清羽」**。查 tccd 日志拿到确凿证据：`CGRequestScreenCaptureAccess()` 之后紧跟一行 `Service kTCCServiceScreenCapture does not allow prompting; returning denied`（`AUTHREQ_CTX ... preflight=no` → `AUTHREQ_RESULT authValue=0 authReason=5`），且系统 TCC 库里**始终没有** `com.freeabyss.qingyu` 的 `kTCCServiceScreenCapture` 行 —— **macOS 15 起系统不再为屏幕录制弹 TCC 授权窗**，该调用既不弹窗也不把 App 写进列表，用户去「系统设置 → 隐私与安全性 → 屏幕与系统录音」自然找不到清羽（旧版 macOS 与本文档此前的描述均已过时）。系统改为**在 App 真的尝试抓屏时**弹同意窗（Apple Sequoia release notes 把「继续用 `CGWindowListCreateImage` 等废弃 API 会反复弹窗」列为已知行为）。因此新增 `ScreenRecordingConsentFlow`：申请一次 → **真的抓一次屏** → 等用户回应（6×0.5 s，授权一到即放行）→ 仍未授权才展示引导；引导文案改为明确告知「点列表下方的「+」手动添加（附 App 路径）→ 授权后点「重新启动清羽」」。新增 5 条自动化用例（`ScreenRecordingConsentTests`）与 1 条手工 E2E（**PERM-OD-004**）。 |
| 2026-10-18 | Claude | **区域工具条改 AppKit 原生按钮 + 锁住「局部重绘叠出暗带」**（用户装 0.3.70 复测：「1. 还是有暗色区域」「2. 工具栏除了复制图片、贴到屏幕，其他工具栏都不能使用」）。① **工具条按钮只有复制/贴图能用** —— 日志显示点击确实落在按钮上（`Region toolbar sendEvent … hit=NSHostingView<RegionScreenshotToolbarView>`），但之后**没有任何动作**；进程内探针复现了这一点：SwiftUI `Button` 在**非 key** 窗口里只把按下当作「激活窗口」吃掉，而 AppKit `NSButton` 在同一条鼠标追踪路径下第一次点击就触发（探针 `panelKey=false` 时两个按钮都收到 action）。区域工具条又**必须**保持非 key（叠层要一直持着键盘：方向键微调 / `Tab` 辅助线 / `Enter` 确认 / `P`·`⌘S` 预设），所以不是「让它夺 key」，而是换控件：工具条内容改为 AppKit 的 `RegionToolbarView`，按钮为覆写 `acceptsFirstMouse → true` 的 `NSButton`。② **「还是有暗色区域」** —— 复核用户后续上传的截图：存在一条**贯穿全屏高度（连菜单栏都在内）的竖直接缝**，接缝左侧亮度恰为右侧的 0.7 倍，即该区域被压暗了两次；这正是 `draw` 直接用 `dirtyRect` 铺黑、合成结果留在 backing store 里的叠加特征。02befa0「先清成透明再铺一次」已消除该机制，本轮再补一条**局部重绘**用例把「只重绘一条竖带」也锁住。第 12 节新增 **SHOT-LIFE-014**（17 个按钮逐个断言 `acceptsFirstMouse == true` 且点击依次触发、窗口全程非 key）、**SHOT-LIFE-015**（局部重绘后竖带内外 alpha 必须相等）；`ScreenshotToolbarAction` 补 `Equatable` 供断言使用。 |
| 2026-10-18 | Claude | **修「选中方形后画不出方形」：协议签名不一致导致叠层从未真正进入标注**（用户复测同一条：「工具栏的工具不起作用。例如选中方形后，无法画出方形」）。根因用运行中的进程内 Mirror 坐实：点方形后日志有「In-place annotation started」，但叠层内容视图的 `isAnnotating == false`、`annotationSession == nil`。`CaptureOverlayWindow` 协议要求 `beginAnnotation(...) -> Bool`，而 `CaptureOverlayWindowController` 写成 `-> Void`；Swift 于是静默采用协议扩展里的默认实现（返回 false、不做事），会话却仍把 `isAnnotating` 置 true。结果是工具条一直以为在标注（点工具只换高亮、动作走「合成后复制」），画布却没有会话，所有落笔被忽略。① 让真实实现返回 `Bool` 并与协议签名完全一致；会话只在返回 true 时才置 `isAnnotating`，否则回滚并收摊。② 叠层内容视图补 `acceptsFirstMouse → true` 并在 `mouseDown` 重新 `makeKey`：工具条短暂成为 key 时，第一次落笔不再被「激活窗口」吃掉。③ 去掉每次指针移动都 `makeKeyAndOrderFront` 的窗口排序风暴（实测约 150 次/秒，仅切换活动屏时才需要），避免拖拽抖动与重合成。④ 暗色区域再加固：`draw` 先 `resetClip()` 再整屏清空重算（只清 dirtyRect 会把上一次选区的透明挖空留在画布外，变成边界笔直的亮/暗块），并让 `regionFrame` / `highlightFrame` 变化自身触发整屏重绘。第 12 节新增 **SHOT-LIFE-016**（真实叠层经协议进入标注并在选区内落出矩形）与 **SHOT-LIFE-017**（局部重绘必须把旧选区的挖空一起重算）。 |
| 2026-10-19 | Claude | **标注工具条：颜色/粗细 + 圆点笔刷 + 原地文字输入 + 放大镜不再压暗**（用户 2026-10-19 四条需求）。① **线工具（铅笔/箭头/直线/折线/矩形/椭圆）可选颜色与粗细** —— 区域工具条改为两行：上行 6 个颜色圆点（红/黄/蓝/绿/白/黑）+ 分隔线 + 3 档粗细（S/M/L），下行仍是原有动作/工具按钮；样式行常驻，工具条高度 46 → 65，不因选中工具而移动。样式通过 AnnotationStyle 传给原地标注会话，切工具时保留。② **圆点笔刷** —— 荧光笔、新增马克笔、橡皮擦、马赛克、高斯模糊统一为「圆点 + 直径」语义：光标是与实际笔刷等大的圆圈（不再固定十字准星），三档直径 14/24/40 pt；荧光笔半透明、马克笔不透明，沿轨迹涂抹；马赛克/模糊把整张源图过滤一次后裁到笔刷覆盖区，不再拖矩形框；橡皮擦按下/拖拽沿轨迹删除命中的标注（矢量模型，整条删除）。单击也留下一个圆点。③ **文字/提示框原地输入** —— 不再弹 NSAlert：落点处直接出现 NSTextField（跟随当前颜色/字号），回车提交、Esc 取消、点框外提交；提交时显式带上落笔那一刻的工具与样式，输入期间切换工具不会串色。④ **暗色区域** —— 放大镜的黑色半透明遮罩改为「一深一浅两条边界描边」（不再压暗任何画面），并在拖拽结束/进入标注后隐藏放大镜、后续鼠标移动也不再弹出；这正是用户描述「拖拽中以及拖拽结束后光标移到圈选区域就出现」的那块暗色区域。第 12 节新增 **SHOT-LIFE-018**（样式行改色/改粗只更新样式）、**SHOT-LIFE-019**（圆点笔刷：直径映射/单击圆点/模糊轨迹/橡皮沿轨迹删除）、**SHOT-LIFE-020**（原地文字提交保留工具与样式）、**SHOT-LIFE-021**（放大镜边界只描边不压暗）。 |
| 2026-10-19 | Claude | **工具条分组与按工具类型的样式选项**（用户第二轮细化四条）。① **分组** —— 主行改为「左侧全部标注工具｜右侧复制/保存/贴图/关闭」，中间一条竖向分隔线；工具条宽度按内容推导并取偶数（630pt），避免窗口居中时 0.5pt 偏移。② **样式行只在点击工具后出现** —— 草稿态（未选工具）只有一行；点击工具进入标注后才长出第二行，并按工具类型展示：线工具（铅笔/箭头/直线/折线/矩形/椭圆）颜色 + 粗细；荧光笔/马克笔颜色 + 大小；橡皮擦/马赛克/高斯模糊只有大小；文字/序号/提示框文字颜色 + 背景色。③ **文字类背景色** —— 新增 `AnnotationBackground`（透明 + 6 色），`AnnotationStyle.backgroundColor` 默认 `.clear`；文字/序号/提示框分别渲染背景（文字铺圆角底色、序号填充圆底、提示框填充气泡），默认仍是红字透明底。④ **输入框透明** —— 原地文字输入不再铺黑底，`drawsBackground = false`，直接叠在截图上输入。回归：**SHOT-LIFE-018** 改为「按工具类型出现样式行」、新增 **SHOT-LIFE-022**（工具条分组）、**SHOT-LIFE-023**（文字背景色 + 输入框透明）。测试总数 667，`./scripts/verify.sh` 全绿，版本 0.3.74（构建 374）。 |
| 2026-10-19 | Claude | **样式面板改为贴在选中工具下方的独立小窗（参考用户给的 Snipaste 式布局）**（用户第三轮三条）。① **颜色/粗细放到下方** —— 不再把工具条撑成两行：工具条回到**单行、位置固定**（630×38），选中工具后在**该按钮正下方**弹出一块独立样式面板（非 key、screenSaver+1）：线工具=颜色行 + 粗细行；荧光笔/马克笔=颜色行 + 大小行；橡皮擦/马赛克/模糊=只有大小行；文字/序号/提示框=文字颜色行 + 背景色行（含透明棋盘格）。面板下方放不下时自动翻到工具条上方，并夹在屏幕内。② **选中工具高亮** —— 选中按钮加主题色底（22% 主色）、1pt 主色描边、图标着主色；其余按钮保持原样，一眼可分。③ **选中后可切换别的工具** —— 换工具时只通知叠层换光标、移动高亮，**不重新捕获、不移动工具条**；样式面板跟着换成新工具的形态并重新贴到新按钮下方。新增 **SHOT-LIFE-024**（面板贴按钮 + 换工具高亮/面板跟随）。测试总数 669，`./scripts/verify.sh` 全绿，版本 0.3.75（构建 375）。 |
| 2026-10-19 | Claude | **色板缩小 + 自定义颜色/取色器 + 大小图标 + 文字字体字号 + 去掉折线**（用户第四轮四条）。① **色板缩小、支持取色器与自定义颜色** —— 色块 22pt 圆点改为 16pt 小方块；颜色行新增「自定义颜色」（打开系统 `NSColorPanel`，`showsAlpha = true`，支持不透明度/色轮/取色器）和「屏幕取色器」（`NSColorSampler`）；选中的自定义色会回填到自定义色块并优先于预设色（`AnnotationStyle.customColor` / `nsColor`）。② **去掉左起第四个工具** —— 区域工具条改用 `AnnotationTool.toolbarTools`，排除「折线」；老标注编辑器不受影响。③ **大小不再用 S/M/L** —— 线工具用「细/中/粗三条线」图标，笔刷用「小/中/大三个圆点」图标；文字字号用三个不同大小的「A」。④ **文字支持字体与字号** —— 新增 `AnnotationTextFont`（系统/圆体/衬线/等宽）与面板里的字体行、字号行；文字/提示框/序号与原地输入框统一按所选字体字号渲染。新增 **SHOT-LIFE-025**（自定义色/取色器入口、大小图标、字体字号、折线移除）。测试总数 669，`./scripts/verify.sh` 全绿，版本 0.3.76（构建 376）。 |
| 2026-11-20 | Claude | **可微调态支持鼠标调整选区（用户报告「选定区域之后没办法再做调整」）**：此前拖拽松开进入可微调态后只有方向键能微调，鼠标完全无效。现按 Snipaste 语义补齐——**选区内拖拽 = 移动**（钳制在显示器内）、**边/角命中带（8pt）拖拽 = 缩放**（对侧边固定、不小于最小选区、不越屏）、**选区外按下 = 重新圈选**（单击没拖起来或拖得太小时恢复旧选区，不把误触解释成锁定窗口/整屏）。纯几何抽成 `RegionAdjustment`（zone 命中判定 / hitRect 光标矩形 / apply 施加移动缩放），叠层据此画 8 个白色手柄并设置移动/缩放光标（角用十字光标——系统无公开斜向光标）；可微调交互不放出放大镜、不参与 ⇧ 长宽比锁定（两者只服务圈新选区）。该改动改变截图会话状态机（mouseDown/Dragged/Up 在 adjustingRegion 的行为），故纳入本节记录；叠层未新增窗口/定时器，未新增 SHOT-LIFE 编号。`CaptureSessionStateTests` 新增 12 条（命中判定角>边>内>外含带外延伸、移动钳制、缩放锚定/最小尺寸/越屏、状态机移动/缩放/原地点击保持/外部替换/外部单击恢复/外部微拖恢复、交互后 nudge+Enter 仍可用）。`./scripts/verify.sh` 全绿，版本 0.4.215（构建 615）。 |
| 2026-11-23 | Claude | **去掉开始向导 + 工具条动作图标逆转**（用户两条）。① 向导按 1.0.0 隐藏截图功能的同一惯例下线：`FeatureGate.onboardingEnabled = false`，首启视同已完成直接进入完整体验（设置默认值与向导写入值一致，无需迁移），`showOnboardingWindow()` 与 `--uitest-trigger openOnboarding` 一并 no-op；OnboardingUITests 全部与 TC-UI-024 以 XCTSkip 暂缓（UI 测试目标无法 import 应用模块，向导开关在测试侧镜像为 UITestOnboardingGate，与 FeatureGate 同步维护），工厂级注册保证仍有单测锁着。单测宿主例外处理：向导关闭若同样作用于宿主，会启动剪贴板轮询/同步登录项、FDA 引导窗 runModal 直接卡死测试会话（实测 CaptureSessionControllerTests 崩溃重启、本轮 verify 首跑失败），宿主在 XCTest 环境下保持旧行为（不启服务、不弹引导）。② 截图工具条右侧动作按钮由「复制/保存/贴图/关闭」逆转为「关闭/贴图/保存/复制」；RegionDraftToolbarTests 的顺序断言改为以 `RegionToolbarView.actionActions` 为准，顺序属产品决策不再在测试里抄写第二份。测试总数 745，`./scripts/verify.sh` 全绿。 |
| 2026-12-07 | Claude | **修「系统设置授权屏幕录制 → 系统弹「退出并重新打开」→ 应用退出后没有重启」**（用户报告，第 4 次复发类问题；前两次修复 `8e75766`/`2e175fc` 解决的是本应用按钮的重启，本轮用统一日志坐实剩余的失败路径在**系统侧**：System Settings 在授权翻转后 ~1.5 s 发 quit AppleEvent，应用退出后 LaunchServices 零拉起尝试，同会话内本应用按钮的重启则正常）。修复：`ScreenRecordingGrantWatch` + `ScreenRecordingGrantMonitor`（0.5 s 轮询 `CGPreflightScreenCaptureAccess()`，翻转即落时间戳）+ `applicationShouldTerminate`（翻转后 5 s 窗口内的退出请求先 spawn AppRelauncher 脱离 shell 再放行退出）。11.11 节新增 **PERM-OD-005**（10 条自动化：边沿判定、窗口边界、无时间戳/负间隔不放行、基线不误标、全链路复现、同意窗路径窗口过期、撤销不重启、重复授权重置时间戳）。 |
| 2026-12-07 | Claude | **完全磁盘访问改为「主动申请」**（用户诉求「像屏幕录制那样由应用发起：清羽自己出现在 FDA 列表」）：旧探测 `isReadableFile`（`access`/`stat` 类检查）不经过 tccd 授权判定，清羽从未被系统登记、FDA 列表里永远没有清羽（用户机器 tccd 日志零记录）。新探测对仅受 FDA 保护的系统 TCC 库做一次真实 `open(O_RDONLY)` + 立即 `close`（不读内容、不轮询，每轮启动约 2–3 次）——未授权时这次**被拒的访问**就是申请，系统据此把清羽写进列表（开关为关；macOS 13–15 行为，**macOS 26 未独立核实**）；「+」手动添加保留为兜底，文案改为「列表里有清羽就开开关、没有再 + 添加」（两种结果都成立），设置页 manualAdd 行补显示应用路径（此前文案指了「下面的应用路径」却没显示）。11.11 节新增 **PERM-OD-006**（4 条自动化 + 1 条手工 E2E，含不奏效时的 tccd 日志取证命令）。 |
| 2026-12-07 | Claude | **撤掉 FDA 引导窗「重新启动清羽」按钮上的授权条目清理**（0594a94 引入，负责人判断复核成立）：① FDA 没有预检接口，探测即真实访问，运行中的进程对刚翻转的授权可能仍读到「未授权」，据此 `tccutil reset AllFiles` 会把用户刚授予的授权清掉，重启后仍未授权、形成死循环（屏幕录制无此问题，`CGPreflightScreenCaptureAccess()` 运行中立刻翻转，其清理流程保留不动）；② `tccutil reset` 按 bundle id 匹配，会连带清掉同 bundle id 正式签名副本（/Applications 安装副本）的有效授权，失效条目只是列表观感问题，不值得这个代价。改动：恢复按钮为直接 `AppRelauncher.relaunch()`，删除 `resetFullDiskAccessAuthorization` / `FullDiskAccessGuidance.tccService`，`tccResetArguments` 还原为仅屏幕录制的硬编码形式；`FullDiskAccessProbeTests` 删除 2 条只针对 FDA 清理的用例（AllFiles 参数、FDA 清理执行器契约），探测用例 4 条全保留；PERM-OD-006 补「已知现状」（不做自动清理及上述原因）。0594a94 其余改动（真实 open 探测、文案、设置页显示应用路径）全部保留。版本 0.4.226（构建 626）。 |

---

## 1. 测试目标

Mac Super Assistant（工程内部代号：Assistant）是 macOS 原生效率工具，MVP 核心能力包括统一搜索入口、应用启动、剪贴板历史、截图与轻量标注、内置命令、计算/单位换算、设置与权限管理。

测试目标：

1. **验证核心用户路径可用**：首次 Onboarding 后，用户可以通过 `⌥ Space` 使用搜索、剪贴板、截图和内置命令。
2. **保护本地数据链路**：剪贴板监听、Core Data 持久化、文件系统大对象、内存索引、去重、清理策略必须稳定。
3. **验证搜索体验**：Provider 聚合、拼音搜索、排序评分、最近使用加权、黑名单过滤必须符合 PRD。
4. **验证权限和隐私边界**：屏幕录制和辅助功能权限必须强制完成；剪贴板默认开启但需用户确认知晓；数据默认仅本地保存。
5. **控制高风险操作**：内置命令只允许白名单；需要确认的命令必须弹确认；不执行任意 shell。
6. **支持发布级体验**：中英文、本地化、关于页、隐私政策、反馈邮件、检查更新、官网/项目主页信息完整。

---

## 2. 测试分层

| 层级 | 范围 | 策略 | 运行方式 |
| :--- | :--- | :--- | :--- |
| 单元测试 | 搜索评分、Provider、拼音、计算器、单位换算、hash、黑名单、使用统计 | 尽量抽离纯 Swift 逻辑测试 | XCTest / Swift Testing |
| 数据集成测试 | Core Data 模型、剪贴板记录、去重、置顶、保留时间、资源路径 | 使用临时 Core Data store 和临时文件目录 | XCTest |
| 服务集成测试 | 剪贴板监听、内存索引同步、Provider 聚合、设置持久化 | 使用 mock pasteboard / mock provider / mock filesystem | XCTest |
| UI 构建验证 | SwiftUI/AppKit 窗口、菜单栏、搜索框、管理中心、Onboarding | 构建验证 + 可测试 ViewModel | Xcode build/test |
| 手动验收 | 权限、真实截图、全局快捷键、菜单栏、系统设置跳转 | 按手动清单逐项验证 | 人工执行 |
| 发布验收 | 关于页、隐私政策、反馈邮件、检查更新、官网/项目主页 | 文档/链接/流程检查 | 人工执行 |

---

## 3. 测试入口与基线命令

### 3.1 必跑自动化命令

| 命令 | 目的 | US-021 基线要求 |
| :--- | :--- | :--- |
| `swift test --skip-update` | SwiftPM 单元/集成测试入口，覆盖纯逻辑、Provider、Core Data 临时 store、文件资源临时目录、Repository 和内存索引 | 必须通过；如失败必须修复或按阻塞流程记录 |
| `xcodebuild -project /Users/abyss/workspace/abyss/assistant/SnapVault.xcodeproj -scheme SnapVault -configuration Debug build` | macOS App Debug 构建验证，覆盖 SwiftUI/AppKit/Xcode target 集成 | 环境允许时必须运行并通过 |
| `xcodebuild test -project /Users/abyss/workspace/abyss/assistant/SnapVault.xcodeproj -scheme SnapVault -configuration Debug` | Xcode XCTest 入口，验证 Xcode target 中测试文件和资源配置 | 环境允许时必须运行并通过 |

### 3.2 当前自动化测试目标映射

| 覆盖主题 | 测试文件 | 验证方式 |
| :--- | :--- | :--- |
| SearchSource Provider、触发规则、排序、总上限、执行后关闭 | `SnapVaultTests/SearchServiceCoreTests.swift` | mock sources 聚合测试；验证空输入、分来源 canSearch、`baseScore + matchScore + usageScore` 排序、12 条截断、主动作执行返回关闭搜索框 |
| AppSource 应用索引、拼音、黑名单、使用统计 | `SnapVaultTests/AppSearchSourceTests.swift` | 临时 `.app` bundle 目录；验证 MVP 三目录范围、中文应用拼音/首字母、黑名单隐藏/恢复、启动统计加权 |
| CommandSource 白名单、双语别名、拼音、确认、使用统计 | `QingyuTests/SystemCommandSourceTests.swift` | 验证 15 个内置命令（含打开剪贴板历史）、危险命令不可搜、确认门禁、中文/英文/拼音/首字母搜索和命令选择加权 |
| 系统设置面板直达（目录、可用性检测、搜索、执行） | `QingyuTests/SystemSettingsPaneCatalogTests.swift` | 临时 `.appex`/`Sidebar.plist` 验证扫描只认设置扩展点；验证仅暴露本机已安装的面板、「通用」按系统版本选标识、中文/英文/拼音/首字母搜索、「…设置」后缀匹配而裸查询「设置」不召回、执行打开对应面板 URL |
| SettingsSource 页面入口、拼音和设置源开关 | `SnapVaultTests/SettingsSourceTests.swift` | 验证设置/权限/剪贴板历史/搜索源/快捷键/截图/关于入口，且搜索结果只打开页面不直接切换设置 |
| 拼音工具与文本匹配 | `SnapVaultTests/PinyinHelperTests.swift`、`SnapVaultTests/SearchTextMatcherTests.swift` | 验证中文转拼音、首字母、混合中英文、英文别名和中文别名拼音匹配 |
| CalculatorSource 与单位换算 | `SnapVaultTests/CalculatorSourceTests.swift`、`SnapVaultTests/UnitConverterSourceTests.swift` | 验证四则、括号、小数、非法/除零/范围外输入拒绝；长度、重量、数据大小、温度换算；回车复制动作 |
| contentHash 去重策略 | `SnapVaultTests/AssistantClipboardRepositoryTests.swift` | 验证文本换行规范化、富文本格式参与 hash、图片二进制 hash、文件路径排序、重复复制只更新时间 |
| Core Data 临时 store 与模型 CRUD | `SnapVaultTests/PersistenceControllerTests.swift` | 使用 `.temporary` store；验证 ClipboardRecord/ClipboardResource/SearchBlacklistItem/UsageStat/AppSetting CRUD、唯一约束、级联删除、默认设置 |
| FileResourceStore 临时目录 | `SnapVaultTests/AssistantClipboardRepositoryTests.swift` | 使用临时 `AssistantFileSystem`；验证 Images/Thumbnails/RichText 写读删、UUID 相对路径、存储占用 |
| ClipboardRepository、置顶、保留时间、资源缺失 | `SnapVaultTests/AssistantClipboardRepositoryTests.swift` | 验证 upsert/fetch/history/delete/clearAll/togglePin/cleanupExpired/storageUsage，资源缺失和文件引用缺失 snapshot |
| InMemorySearchIndex 与剪贴板索引链路 | `SnapVaultTests/InMemorySearchIndexTests.swift` | 验证启动重建轻量字段、不加载图片/富文本大对象、upsert/delete/clear/pin 同步、索引命中后按需加载详情 |
| 搜索黑名单 Repository | `SnapVaultTests/SearchBlacklistRepositoryTests.swift` | 验证具体结果 add/list/contains/remove，以及 SearchService 过滤后移除恢复 |
| 设置服务、保留时间、语言、开机启动、截图目录 | `SnapVaultTests/SettingsServiceTests.swift` | 验证默认值、持久化、reset、语言 raw value 和截图保存目录 |
| Onboarding / 权限 / 快捷键 ViewModel | `SnapVaultTests/OnboardingViewModelTests.swift` | 使用 mock Permission/Hotkey/LaunchAtLogin，验证拒绝权限不能完成、重新检测、快捷键冲突和剪贴板知晓确认 |
| 搜索面板与剪贴板页面 ViewModel | `SnapVaultTests/SearchPanelViewModelTests.swift`、`SnapVaultTests/ClipboardListViewModelTests.swift` | 验证键盘选择、ESC/关闭、历史筛选、回车恢复、删除/清空确认等可自动化 ViewModel 行为 |
| 截图标注纯逻辑 | `SnapVaultTests/AnnotationTests.swift` | 验证标注模型、样式预设、撤销/重做等不依赖真实屏幕录制权限的逻辑 |

### 3.3 手动验收归档要求

P0/P1 手动用例执行时，应记录：执行日期、macOS 版本、构建方式、执行人、通过/失败、失败截图或日志、对应 Case ID。US-021 只建立可执行清单和自动化基线；US-022 才执行完整 MVP 集成验收并汇总所有手动结果。

---

## 4. 自动化测试范围

### 4.1 SearchSource / Provider

应覆盖：

- Provider 启用/禁用展示逻辑。
- AppSource 只索引 `/Applications`、`~/Applications`、`/System/Applications` 下的 `.app`。
- CommandSource 只返回内置白名单命令。
- CalculatorSource 只在表达式或单位模式时触发。
- SettingsSource 返回页面级和具体设置区块入口。
- 搜索黑名单过滤具体结果。
- SearchResult 支持 `primaryAction` 和 `secondaryActions`，但 MVP UI 只执行主动作。

### 4.2 搜索排序与触发规则

应覆盖：

- 空输入时不展示任何推荐、最近内容或剪贴板内容。
- 应用、命令、设置输入 1 个字符开始搜索。
- 剪贴板输入不少于 2 个字符开始搜索。
- 计算/换算仅在检测到表达式或单位模式时触发。
- 来源基础优先级：应用 100、命令 90、计算/换算 85、设置 80、剪贴板 70。
- 文本匹配分数参与综合排序。
- 应用和命令的使用次数、最后使用时间参与最近使用加权。
- 总结果上限为 12 条。
- 不显示分组标题，每条结果通过图标和类型标签标识来源。

### 4.3 拼音与中英文别名

应覆盖：

- 应用名称、命令名称、设置项名称支持拼音搜索。
- 应用名称、命令名称、设置项名称支持拼音首字母搜索。
- 剪贴板正文 MVP 不做拼音索引，只做原文搜索。
- 内置命令维护中英文别名。
- 无论当前界面语言，中文和英文关键词都能搜索到对应命令。

### 4.4 CalculatorSource / Unit Converter

应覆盖：

- 基础四则运算。
- 括号。
- 小数。
- 非法表达式不崩溃、不返回错误结果。
- 除零等非有限结果不返回。
- 长度、重量、数据大小、温度换算。
- 不支持货币换算、复杂函数、变量和计算历史。
- 回车主动作复制计算/换算结果到系统剪贴板。
- 计算/换算结果是否进入剪贴板历史遵循统一剪贴板监听与去重逻辑。
- CalculatorSource 表达式求值必须验证未使用 `NSExpression` 等可执行表达式机制；非法表达式、除零、NaN/Infinity、货币、复杂函数、变量、历史、体积/时长等范围外输入均返回空结果。

### 4.5 剪贴板数据模型与持久化

应覆盖：

- Core Data 存储结构化数据。
- 文件系统存储图片原图、缩略图、RTF/HTML 原始格式等大对象。
- 大对象目录至少包含：`Clipboard/Images/`、`Clipboard/Thumbnails/`、`Clipboard/RichText/`。
- 大对象文件名使用 UUID。
- Core Data 保存相对路径/资源标识和 contentHash。
- 文本、富文本、图片、文件引用均可保存。
- 富文本保存纯文本内容和 RTF/HTML 原始格式。
- 展示和搜索使用纯文本。
- 富文本复制回剪贴板时尽量恢复 RTF/HTML，失败则降级为纯文本。
- 文件剪贴板只保存引用/路径，不复制文件内容。
- 文件移动或删除后显示资源不可用提示。

### 4.6 剪贴板去重、置顶和清理

应覆盖：

- 基于 contentHash 去重。
- 重复复制相同文本、图片或文件引用时不新增记录，只更新时间。
- 去重后的记录按更新时间重新排序。
- 已置顶内容重复复制时更新时间但保持置顶。
- 支持置顶/取消置顶。
- 置顶项显示在列表顶部。
- 置顶项不受自动过期清理影响。
- 保留时间预设：7 天、30 天、90 天、永久。
- 默认保留 30 天。
- 只按时间淘汰，不按容量自动清理。
- 显示存储占用，并提供清空历史入口。
- 清空全部历史必须二次确认并提示不可撤销。
- 删除单条历史 MVP 可以不二次确认。

### 4.7 内存搜索索引

应覆盖：

- 启动时从 Core Data 全量加载轻量索引字段。
- 内存索引不加载图片原图、RTF/HTML 原始数据等大对象。
- 索引至少包含 id、纯文本摘要、内容类型、时间、置顶状态、hash、资源引用。
- 新增、更新、删除、置顶变化时同步更新内存索引。
- 剪贴板历史页面和统一搜索优先查询内存索引，再按需加载 Core Data 详情。

### 4.8 搜索黑名单

应覆盖：

- 只支持屏蔽具体搜索结果。
- 可隐藏某个 App、某条内置命令、某个设置入口。
- 不支持按关键词、路径、来源规则批量隐藏。
- MVP 只能通过设置页查看、添加、移除黑名单。
- 黑名单移除后对应结果重新展示。
- MVP 不实现搜索结果右键菜单或完整次级动作入口。

### 4.9 UpdateService（v1.0.1 起）

放置位置：`SnapVaultTests/UpdateServiceTests.swift`（`swift test` 覆盖）。

#### TC-U-001：UpdateService 启动期不主动启动 Sparkle updater

- **类型**：unit / P0
- **意图**：`UpdateService.setup()` 调用后，Sparkle updater 不在启动期主动 `startUpdater`，从代码级消除“无法启动更新程序”弹窗根因。
- **前置条件**：`UpdateService.swift` 采用 `startsUpdaterAutomatically = false` 常量并绑定 `SPUStandardUpdaterController(startingUpdater:)` 入参；测试目标 `@testable import SnapVault`。
- **步骤**：
  1. 读取 `UpdateService.startsUpdaterAutomatically` 常量。
  2. 断言其值为 `false`（该常量即 `SPUStandardUpdaterController(startingUpdater:)` 的唯一实参来源）。
- **预期结果**：启动策略常量为 `false`；测试进程内不弹出任何系统对话框。
- **通过判定**：断言通过，用例在 `swift test` 中 pass。

#### TC-U-002：checkNow() 仍触发 GitHub Releases 跳转

- **类型**：unit / P0
- **意图**：`UpdateService.checkNow()` 通过注入的 `UpdateCheckServiceProtocol` 打开 GitHub Releases 页（MVP“检查更新”跳转策略不被破坏）。
- **前置条件**：`UpdateService.init(updateCheckService:)` 支持注入；在测试文件内自建 spy（不复用其他文件内的 `private` spy 类型）。
- **步骤**：
  1. 构造 spy `UpdateCheckServiceProtocol`（记录 `openDownloadPage()` 调用次数）。
  2. 以注入方式构造 `UpdateService`。
  3. 调用 `checkNow()`。
  4. 断言 spy 记录到恰好一次跳转。
- **预期结果**：`openDownloadPage()` 被调用一次；不触发真实 `NSWorkspace.open`。
- **通过判定**：spy 断言通过（调用次数 == 1），用例在 `swift test` 中 pass。

---

## 5. 手动验收清单

### 5.1 首次 Onboarding

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| ONB-001 | 首次启动显示 Onboarding | 首次运行 App | 依次显示欢迎、搜索入口与快捷键、剪贴板说明、截图权限、辅助功能权限、开机启动、完成 | P0 |
| ONB-002 | 快捷键注册成功 | 默认 `⌥ Space` 未冲突 | Onboarding 尝试注册成功，可继续 | P0 |
| ONB-003 | 快捷键冲突处理 | 模拟默认快捷键注册失败 | 要求用户重新录制快捷键，直到成功后才能完成 | P0 |
| ONB-004 | 剪贴板默认开启确认 | 到剪贴板说明步骤 | 文案说明默认开启、仅本地保存、可暂停/清空；用户点击“我知道了，继续” | P0 |
| ONB-005 | 屏幕录制权限强制 | 拒绝屏幕录制权限 | 停留在权限页，不能完成 Onboarding | P0 |
| ONB-006 | 辅助功能权限强制 | 拒绝辅助功能权限 | 停留在权限页，不能完成 Onboarding，并解释用途边界与未来能力 | P0 |
| ONB-007 | 权限重新检测 | 授权后返回 App 点击重新检测 | 权限状态更新，可继续 | P0 |

> **v1.2 修订（Onboarding 单屏化，见 §7.8 / P-06 / D-116）**：v1.2 Onboarding 由 7 步向导改为**单屏**（720×520）。以下旧 TC 状态更新——
> - **ONB-001「多步依次显示」→ 作废/替换**：不再有多步流。由第 11 节 **ONB-V2-001（单屏布局）** 取代。
> - **ONB-005/ONB-006「拒绝权限停留在权限页且不能完成」→ 部分修订**：屏幕录制仍强制（ONB-005 语义保留，由 **ONB-V2-004** 承接单屏版预期）；**辅助功能不再强制**（ONB-006 作废，由 **ONB-V2-006 / PERM-OD-\*** 取代，辅助功能改为「稍后再说」+ 按需申请）。
> - **ONB-002/003/004/007 仍有效**（快捷键注册/冲突、剪贴板知晓、重新检测），但在单屏语境下执行，新版步骤见 ONB-V2 系列。

### 5.2 菜单栏 App

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| MENU-001 | 菜单栏常驻 | 启动 App | 菜单栏显示单色 template 图标，无 Dock 图标 | P0 |
| MENU-002 | 菜单项完整 | 点击菜单栏图标 | 显示打开搜索、剪贴板、截图、设置、关于、退出 | P0 |
| MENU-003 | 菜单栏截图 | 点击“截图” | 直接进入区域截图 | P0 |
| MENU-004 | 退出 App | 点击“退出” | App 完全退出，快捷键监听和剪贴板记录停止 | P0 |

> **v1.2 修订（品牌改名 + 死代码清理）**：MENU-001「菜单栏图标」预期更新为**清羽单色 template 图标**（见 BRAND-005）。`MenuBarView` 为 legacy 死代码将被删除（管理中心走独立 NSWindow，非菜单栏下拉承载复杂视图，见 D-114 / CODE-002），但菜单栏 statusItem 菜单项（打开搜索/剪贴板/截图/设置/关于/退出）本身**保留有效**。MENU-001~004 仍执行，图标断言以清羽图标为准。

### 5.3 统一搜索入口

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| SEARCH-001 | 快捷键打开搜索 | 按 `⌥ Space` 或自定义快捷键 | 居中搜索框出现，输入框聚焦 | P0 |
| SEARCH-002 | 空输入状态 | 打开搜索框但不输入 | 不显示推荐结果、最近内容或剪贴板内容，仅显示输入提示 | P0 |
| SEARCH-003 | 应用搜索 | 输入应用名或拼音 | 返回匹配 `.app`，可回车启动 | P0 |
| SEARCH-004 | 命令搜索 | 输入 `截图`、`screenshot`、`jt` | 返回对应内置命令 | P0 |
| SEARCH-005 | 剪贴板搜索触发 | 输入 1 个字符 | 不触发剪贴板结果 | P0 |
| SEARCH-006 | 剪贴板搜索结果 | 输入不少于 2 个字符且匹配历史 | 返回剪贴板结果 | P0 |
| SEARCH-007 | 计算器结果 | 输入 `1+2*3` | 显示结果 `7`，回车复制到剪贴板 | P0 |
| SEARCH-008 | 单位换算结果 | 输入 `10 cm to inch` | 显示长度换算结果，回车复制 | P1 |
| SEARCH-009 | 搜索关闭 | 点击外部、切换 App、按 ESC、再次按快捷键、执行结果 | 搜索框关闭 | P0 |
| SEARCH-010 | 总结果上限 | 输入广泛关键词 | 最多展示 12 条结果 | P1 |

> **v1.2 修订（命令栏重设计 + 文件搜索接入，见 §9.3/9.4 P-01、D-120/D-121/D-122）**：
> - **SEARCH-002「空输入不展示任何内容」→ 修订**：v1.2 空态改为显示「最近使用（≤5）+ 收藏（≤5）」，不再是纯占位提示（演进关系，见 D-120）。新预期由第 11 节 **SEARCH-E-001** 承接；旧「不显示推荐结果」语义收敛为「不显示搜索推荐结果，但显示最近/收藏入口」。
> - 新增文件搜索来源：广泛关键词场景（SEARCH-010）现可能命中文件结果，来源权重文件=75（高于剪贴板 70），排序断言见 **SEARCH-F-006**。
> - SEARCH-001/003/004/005/006/007/008/009 主流程**保留有效**，但 UI 走 DesignToken 重设计后的命令栏（P-01），选中态/圆角/材质断言见 TOK 系列；新增 ⌘1-6 切源、⌘K 清空、Tab 补全见 **SEARCH-E** 系列。

### 5.4 剪贴板历史页面

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| CLIP-001 | 文本记录 | 复制一段文本 | 历史中出现文本项 | P0 |
| CLIP-002 | 富文本记录 | 从网页/文档复制带格式文本 | 展示纯文本，复制回剪贴板时尽量保留格式 | P0 |
| CLIP-003 | 图片记录 | 复制图片 | 保存原图，生成缩略图，历史中可预览 | P0 |
| CLIP-004 | 文件引用记录 | Finder 中复制文件 | 历史中显示文件名、路径、类型、复制时间，不复制文件内容 | P0 |
| CLIP-005 | 文件丢失容错 | 复制文件后移动/删除原文件 | 历史项显示资源已丢失，恢复时提示失败原因 | P1 |
| CLIP-006 | 类型筛选 | 点击全部/文本/图片/文件 | 列表按类型过滤 | P0 |
| CLIP-007 | 独立搜索框 | 在剪贴板页面输入关键词 | 即时 debounce 搜索，仅搜索剪贴板历史 | P0 |
| CLIP-008 | 回车恢复 | 选择历史项按 Enter | 内容写入系统剪贴板，不自动粘贴到前台应用 | P0 |
| CLIP-009 | 置顶排序 | 置顶某条历史 | 置顶项在列表顶部，搜索时置顶匹配项优先 | P0 |
| CLIP-010 | 重复复制去重 | 重复复制相同内容 | 不新增记录，只更新时间并重新排序 | P0 |
| CLIP-011 | 存储占用 | 打开设置或剪贴板页面 | 显示剪贴板历史存储占用，并提供清空入口 | P1 |
| CLIP-012 | 清空确认 | 点击清空全部 | 显示二次确认，提示不可撤销 | P0 |
| CLIP-013 | Esc 关闭窗口 | 剪贴板历史窗口内按 `Esc` | 窗口关闭，应用保持运行，不执行复制 | P0 |

> **v1.2 修订（P-02 剪贴板窗口重设计）**：剪贴板历史改为**独立 NSWindow + 两栏 NavigationSplitView**（64px 行、hover 操作、预览 Sheet、swipe action、底部状态栏，见 §9.4 P-02）。CLIP-001~012 功能语义**全部保留有效**，但界面断言（行高、hover 4 按钮、预览 Sheet、swipe 收藏/删除）走新布局；数据链路（去重/置顶/保留/存储占用）不变。数据目录由 `Assistant/` 迁移到 `Qingyu/`，迁移后历史数据必须仍在（见 **DATA** 系列）。

### 5.5 截图与标注

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| SHOT-001 | 区域截图 | 搜索/菜单触发区域截图 | 可选择区域，完成后进入预览工具栏 | P0 |
| SHOT-002 | 全屏截图 | 搜索触发全屏截图 | 完成截图并进入预览工具栏 | P0 |
| SHOT-003 | 窗口截图 | 搜索触发窗口截图 | 可选择窗口并截图，进入预览工具栏 | P0 |
| SHOT-004 | 标注工具 | 使用矩形框、箭头、文字、马赛克/模糊 | 标注显示正确，可撤销/重做 | P0 |
| SHOT-005 | 标注样式预设 | 切换颜色、线宽、文字大小 | 预设生效：红/黄/蓝/绿/白/黑，细/中/粗，小/中/大 | P1 |
| SHOT-006 | 复制截图 | 点击复制 | 截图写入系统剪贴板，并进入剪贴板历史 | P0 |
| SHOT-007 | 保存截图 | 点击保存 | 保存为 PNG 到 `~/Pictures/Screenshots`，文件名为 `Screenshot yyyy-MM-dd HH.mm.ss.png`，显示轻提示 | P0 |
| SHOT-008 | 保存不进剪贴板 | 点击保存但不复制 | 不额外写入剪贴板历史 | P1 |
| SHOT-009 | ESC 取消 | 区域/窗口选择、预览、标注中按 ESC | 始终取消当前截图流程；预览阶段丢弃并关闭 | P0 |
| SHOT-010 | 副屏区域截图 | 将鼠标移到右侧、左侧或下方副屏并触发区域截图，框选可辨识内容 | 叠层只覆盖鼠标所在显示器，结果来自该显示器对应选区，不混入主屏内容；Retina 缩放下尺寸正确 | P0 |
| SHOT-011 | 区域选区原位锁定 | 完成有效框选后尝试再次拖动，并观察操作区 | 选区边框与遮罩保持原位且不可再次修改；选区下方显示复制、保存、标注、取消四按钮工具栏，不出现居中大图预览 | P0 |
| SHOT-012 | 区域工具栏边缘避让与关闭 | 分别在屏幕底边、左右边缘框选，并执行复制、保存、取消、ESC、标注 | 底边空间不足时工具栏移到选区上方，左右不越屏；前四种完成后选区和工具栏关闭，标注前也先关闭选区 | P0 |

> **v1.2 修订（全屏热键 + 悬浮 pill 标注 UI，见 §9.4 P-04/P-05、FR-SHOT-FULLSCREEN）**：
> - **SHOT-002「全屏截图」→ 修订**：v1.2 全屏截图新增独立全局热键 `⌃⌥⌘3`，不再只能走命令面板。新预期见 **SHOT-FS** 系列。
> - **SHOT-004「标注工具」→ 修订**：标注工具改为**顶部/底部悬浮 pill**；**blur 灰禁用**并 tooltip「v1.3 支持」，mosaic 保留（`CIPixellate` scale 10）。新预期见 **SHOT-UI** 系列。
> - SHOT-001/003/005/006/007/008/009 **保留有效**；保存默认目录 P-05 描述为「上次目录，默认 `~/Desktop`」，与 FR-SHOT-10「`~/Pictures/Screenshots`」存在文档差异，见评审 review.md 冲突记录（不阻塞，测试以 PRD FR-SHOT-10 为准，SHOT-007 保持 `~/Pictures/Screenshots`）。

### 5.6 内置命令

当前内置命令权威清单以 [architecture/api.md](../architecture/api.md) 为准，共 15 个命令（含“打开剪贴板历史”）。

| Case ID | 场景 | 覆盖 CommandID | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| CMD-001 | 打开系统设置 | `openSystemSettings` | 搜索并执行 | 打开系统设置 | P0 |
| CMD-002 | 打开本应用设置 | `openAppSettings` | 搜索并执行 | 打开管理中心设置页 | P0 |
| CMD-003 | 打开目录 | `openDownloads` / `openApplications` / `openDesktop` | 分别搜索下载、应用程序、桌面目录命令 | Finder 打开对应目录 | P1 |
| CMD-004 | 截图命令 | `captureRegion` / `captureFullScreen` / `captureWindow` | 分别搜索区域/全屏/窗口截图 | 进入对应截图流程 | P0 |
| CMD-005 | 清空剪贴板历史确认 | `clearClipboardHistory` | 搜索并执行清空历史 | 弹确认，取消不清空，确认后清空 | P0 |
| CMD-006 | 暂停/恢复剪贴板记录 | `toggleClipboardRecording` | 搜索并执行 | 剪贴板记录状态切换 | P0 |
| CMD-007 | 检查权限状态 | `checkPermissions` | 搜索并执行 | 打开权限页或显示权限状态 | P1 |
| CMD-008 | 重启 Finder/Dock 确认 | `restartFinder` / `restartDock` | 分别搜索并执行重启 Finder、重启 Dock | 弹确认，取消不执行；真实执行仅限人工安全环境 | P0 |
| CMD-009 | 切换深浅色模式 | `toggleAppearance` | 搜索并执行 | 不弹确认，系统外观切换 | P1 |
| CMD-010 | 禁止高风险命令和任意 shell | 禁止项 | 输入疑似 shell、sudo、关机、重启系统、注销、删除文件、杀进程命令 | 不执行，不返回可直接执行的危险结果 | P0 |

> **v1.2 修订（关闭 Sandbox 后 AppleEvents 命令可靠执行，见 §7.9 / D-103）**：CMD-008（重启 Finder/Dock）、CMD-009（切换外观）等 AppleEvents 类命令在 v1.2 关闭 App Sandbox 后应**真实可执行、不再静默失败**；首次控制其他 App 可能触发 Automation 授权。新增真实执行验收见 **DIST** / **REG** 系列（AC-CMD-SANDBOX）。当前命令白名单为 15 条（含“打开剪贴板历史”），确认门禁不变，CMD-001~010 全部保留有效。

### 5.7 设置、关于与发布信息

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| SET-001 | 搜索源开关 | 设置中关闭某搜索源展示 | 该来源结果不再出现在统一搜索中 | P0 |
| SET-002 | 剪贴板功能开关 | 关闭剪贴板记录 | 停止记录新剪贴板；重新开启后恢复 | P0 |
| SET-003 | 黑名单管理 | 设置页添加/移除具体结果 | 加入后不展示，移除后重新展示 | P1 |
| SET-004 | 开机启动 | 完成 Onboarding 后检查登录项 | 默认启用；设置中可关闭 | P1 |
| SET-005 | 语言切换 | 设置为简体中文/繁體中文/English/日本語/Français/跟随系统 | **App 自动重启**，重启后界面文案即切换；语言列表一律用该语言自身写法展示（见 L10N-005） | P1 |
| ABOUT-001 | 关于页信息 | 打开关于页 | 显示应用名称、版本号、构建号、官网/项目主页、隐私政策、检查更新、反馈入口、第三方许可、版权信息 | P0 |
| ABOUT-002 | 检查更新 | 点击检查更新 | 打开官网下载页或 GitHub Release 页面 | P1 |
| ABOUT-003 | 邮件反馈 | 点击反馈问题 | 打开邮件客户端，预填应用版本、macOS 版本、错误摘要和用户补充说明 | P1 |
| PRIV-001 | 隐私政策入口 | 关于页点击隐私政策 | 打开隐私政策，说明本地保存、不上传、不同步、不训练、关闭记录和清空方式 | P0 |

> **v1.2 修订（品牌/版本号/设置新页/更新策略）**：
> - **ABOUT-001「关于页信息」→ 修订**：应用名称改为**清羽 Qingyu**，版本号显示 **1.2.0**（三源一致，见 BRAND-006 / BRAND-007）。
> - **ABOUT-002「检查更新」→ 修订**：彻底移除 Sparkle，检查更新直接跳 GitHub Releases（见 UPD 系列）。
> - **ABOUT-003「邮件反馈」→ 修订**：反馈邮箱改为 **qingyu_freeabyss@163.com**（上线前校验，见 BRAND-004）。
> - **SET-001~005 保留有效**，新增「外观」「数据」页与快捷键冲突检测见 **SETNEW** 系列。
> - PRIV-001 保留，隐私政策数据目录路径更新为 `~/Library/Application Support/Qingyu/`（见 DATA-005）。

### 5.8 本地化

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| L10N-001 | 系统中文 | macOS 语言为简体中文 | App 默认显示简体中文 | P0 |
| L10N-002 | 系统英文 | macOS 语言为英文 | App 默认显示 English | P0 |
| L10N-003 | 手动切换语言 | 设置中选择简体中文 / 繁體中文 / English / 日本語 / Français | 改选后 App **自动重启**并生效；核心 UI、Onboarding、权限说明、隐私说明、错误提示、关于页语言一致 | P0 |
| L10N-004 | 双语命令搜索 | 任意界面语言下输入中文或英文命令 | 均能搜索到对应内置命令（内置命令的中英文名保留为**搜索别名**，搜索不随界面语言变化） | P1 |
| L10N-005 | 语言列表用自身写法 | 打开设置页语言选择器（分别用简体中文、English、日本語 界面查看） | 列表恒为 `跟随系统 / 简体中文 / 繁體中文 / English / 日本語 / Français`，条目名不随界面语言翻译 | P1 |
| L10N-006 | 繁体中文完整性 | 切换到繁體中文 | 术语用台湾用语（剪貼簿、螢幕、設定、選單列…），品牌写「清羽 Qingyu」而非裸 `Qingyu`，无简体残留 | P0 |
| L10N-007 | 日语 / 法语完整性 | 分别切换到 日本語 / Français | 核心路径文案完整、无未翻译英文残留、占位符（`%@`）数量与原语言一致 | P0 |
| L10N-008 | 跟随系统回落 | 系统语言为德语（未收录）时选「跟随系统」 | 回落到英文界面，不出现半截翻译或空文案 | P1 |
| L10N-009 | 语言切换不丢设置 | 切换语言前进设置改几项、切换语言触发重启 | 重启后此前设置（搜索源开关、剪贴板开关、快捷键、关键词表）全部保留 | P1 |

### 5.9 更新检查（v1.0.1 起）

| Case ID | 场景 | 步骤 | 预期结果 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| TC-M-001 | Debug 启动无 Sparkle 弹窗 | Debug 构建启动后观察 3 秒 | 不出现“无法启动更新程序”系统对话框 | P0 |
| TC-M-002 | Release 启动无 Sparkle 弹窗 | Release 构建启动后观察 3 秒 | 不出现“无法启动更新程序”系统对话框 | P0 |
| TC-M-003 | 检查更新跳转浏览器 | 点击“检查更新” | 默认浏览器打开 `https://github.com/abyss/assistant/releases`，不出现 Sparkle 更新 UI 或错误弹窗 | P0 |

> v1.0.1（2026-07-02）·TC-M-001/002/003 由 @user 亲自执行通过（Debug + Release + 检查更新跳转），详见 `iterations/v1.0.1/test/report.md`。

---

## 6. P0/P1 验证方式总表

| 能力域 | P0/P1 Case ID | 自动化验证 | 手动验证 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| Onboarding 与权限 | ONB-001 ~ ONB-007 | `OnboardingViewModelTests` 覆盖步骤流、权限拒绝/重新检测、快捷键冲突、剪贴板知晓确认 | 必须手动验证真实系统权限页、授权/拒绝后的系统状态变化 | 真实屏幕录制/辅助功能授权依赖 macOS 隐私数据库，不能只靠自动化替代 |
| 菜单栏 App | MENU-001 ~ MENU-004 | Xcode build 验证 App target、`LSUIElement`、菜单代码可编译 | 必须手动验证菜单栏图标、无 Dock 图标、菜单项和退出后后台服务停止 | 菜单栏与 Dock 状态属于系统 UI 行为 |
| 统一搜索入口 | SEARCH-001 ~ SEARCH-010 | `SearchServiceCoreTests`、`SearchPanelViewModelTests`、`AppSearchSourceTests`、`SystemCommandSourceTests`、`CalculatorSourceTests`、`UnitConverterSourceTests` | 必须手动验证全局快捷键唤起、失焦/切 App 关闭、真实 App 启动 | 核心排序/触发/上限自动化，系统快捷键和窗口行为人工验收 |
| 剪贴板历史 | CLIP-001 ~ CLIP-012 | `AssistantClipboardRepositoryTests`、`ClipboardMonitorTests`、`InMemorySearchIndexTests`、`ClipboardListViewModelTests` | 必须手动验证真实 NSPasteboard 文本/富文本/图片/Finder 文件复制恢复 | 数据层和 ViewModel 自动化，真实 pasteboard 格式兼容人工验收 |
| 截图与标注 | SHOT-001 ~ SHOT-012 | `AnnotationTests` 覆盖标注模型/样式/撤销重做，以及多屏裁剪和区域工具栏定位几何；Xcode build 覆盖截图 target 集成 | 必须手动验证区域/全屏/窗口截图、副屏真实内容、选区锁定、复制/保存 PNG、ESC | 真实截图依赖屏幕录制权限和多显示器环境 |
| 内置命令 | CMD-001 ~ CMD-010 | `SystemCommandSourceTests` 覆盖 15 个白名单（含打开剪贴板历史）、确认门禁、危险命令拒绝、双语/拼音和使用统计 | 必须手动验证打开目录/系统设置/截图命令；重启 Finder/Dock 仅安全环境确认 | 自动化不得真实执行中风险系统操作 |
| 设置、黑名单、关于与发布信息 | SET-001 ~ SET-005、ABOUT-001 ~ ABOUT-003、PRIV-001 | `SettingsServiceTests`、`SettingsSourceTests`、`SearchBlacklistRepositoryTests`、`ReleaseInfoServiceTests` | 必须手动验证真实关于页、隐私政策链接、邮件客户端、检查更新 URL | US-020 官网素材与链接最终准备不属于 US-021 |
| 本地化 | L10N-001 ~ L10N-009 | `SettingsServiceTests`（六种语言的 raw value、自身写法语言名、`AppleLanguages` 覆盖值与 `.lproj` 目录名一致）、`SettingsSourceTests`（切语言触发一次重启，且注入空实现使测试不重启宿主）、`SystemCommandSourceTests`（双语/拼音搜索不随界面语言变化） | 必须手动验证五种语言 UI 文案完整、繁體中文无简体残留与术语正确（L10N-006/007） | 自动化覆盖设置/搜索与重启触发，完整文案需人工走查；未收录语言回落英文由 L10N-008 人工确认 |
| 性能 | 冷启动、搜索响应、CPU、内存、剪贴板响应 | SearchService elapsed 和索引单测可作为回归信号 | 必须用 Activity Monitor/Instruments 和人工计时验收 | US-021 建立验收方式；US-022 执行完整性能记录 |

---

## 7. 性能验收

| 指标 | 目标 | 验收方式 |
| :--- | :--- | :--- |
| 冷启动 | ≤ 1 秒 | 本地多次启动取平均，排除首次系统缓存异常 |
| 搜索响应 | ≤ 100ms | 输入关键词到结果刷新，覆盖应用/命令/剪贴板/计算器 |
| 后台空闲 CPU | ≤ 1% | Activity Monitor 或 Instruments 观察常驻空闲状态 |
| 后台常驻内存 | ≤ 150MB，理想 ≤ 100MB | 常驻 30 分钟后观察内存占用 |
| 剪贴板监听响应 | 复制后 1 秒内进入历史 | 文本、图片、文件分别验证 |
| 截图交互 | 区域选择/预览/复制/保存无明显卡顿 | 手动验证 |

---

## 8. 明确不测 / 不自动执行范围

MVP 自动化测试不得执行：

- 关机、重启系统、注销、删除文件、杀进程、sudo、任意 shell。
- 真实重启 Finder / Dock，除非在人工安全环境下确认。
- 未经用户确认的崩溃日志或诊断信息上传。
- 静默访问网络反馈接口。

MVP 暂不覆盖：

- OCR。
- 录屏。
- 长截图。
- 截图历史页。
- 插件系统。
- 账号系统。
- 支付/授权/订阅。
- Mac App Store 审核流程。
- Developer ID 签名和 Apple Notarization 公证流程。

---

## 9. 后续测试改进

1. 为 SearchSource、剪贴板索引、Core Data repository、文件资源管理建立依赖注入接口，降低测试对真实系统状态的依赖。
2. 将截图坐标转换、标注图层模型、搜索评分、单位换算、拼音匹配等逻辑抽成纯函数，提升单元测试覆盖率。
3. 增加 UI 自动化测试，覆盖 Onboarding、管理中心和搜索框基础交互。
4. 后续引入签名/公证后，增加发布包安装、Gatekeeper、更新检查的端到端验收。
5. 后续引入右键菜单、Action Panel、快捷数字键后，补充对应交互测试。

---

## 10. Onboarding 与权限（v1.1.0 起）

> 本节用例来自 v1.1.0 迭代（Onboarding 死锁修复：屏幕录制权限申请 + 跳过向导，Issue #3、PR #4）。用例 ID 在本节内命名，与第 4/5 节 v1.0.1 的同号用例不冲突。追溯详见 `iterations/v1.1.0/test/cases.md`。

### 10.1 自动化用例

| 编号 | 标题 | 关联 AC / 需求 | 类型 | 优先级 |
|------|------|------|------|------|
| TC-U-001 | 协议扩展未破坏既有 conformer | AC-8 | unit | P0 |
| TC-U-002 | 进入 .screenRecording 调 request 恰一次 | AC-8 | unit | P0 |
| TC-U-003 | openPermissionSettings 先 request 后 openSettings | AC-8 | unit | P0 |
| TC-U-004 | skipOnboarding 写 flag、**不关闭剪贴板**、回调 onComplete | AC-5/6 | unit | P0 |
| TC-U-005 | skipOnboarding 遍历 7 步参数化均可跳 | AC-4/5 | unit | P0 |
| TC-U-006 | 跳过时 hotkey 持久化策略 | P-2.3 | unit | P1 |
| TC-U-007 | MockPermissionService spy 计数/返回值可配 | AC-8（基础设施） | unit | P0 |

- **TC-U-001**：`PermissionServiceProtocol` 新增 `requestScreenRecordingPrompt() -> Bool` 后，全部 conformer（真实 `PermissionService`、`MockPermissionService`、`StaticPermissionService`）均实现且可调用。判定：Mock 返回可配置 `true`、Static 返回固定 `true`、测试目标编译通过且不弹任何系统对话框。
- **TC-U-002**：`continueToNextStep()` 从 `.clipboardPrivacy` 进入 `.screenRecording` 时调用 `requestScreenRecordingPrompt()` 恰好一次。判定：`requestScreenRecordingCallCount == 1` 且 `step == .screenRecording`。
- **TC-U-003**：`openPermissionSettings(.screenRecording)` 在调 `openSystemSettings` 前先调 `requestScreenRecordingPrompt`。判定：`callLog == ["request", "openSettings"]` 且 `opened == [.screenRecording]`；`openPermissionSettings(.accessibility)` 不应调 request（`requestScreenRecordingCallCount == 0`）。
- **TC-U-004**（2026-10-16 改判定）：`skipOnboarding()` 只写热键与 `onboardingCompleted=true`、触发 `onComplete` 一次，**不得改动剪贴板开关**。判定：`XCTAssertTrue(onboardingCompleted)`、`XCTAssertTrue(clipboardEnabled)`、`XCTAssertTrue(didComplete)`。
  - **背景（原判定是缺陷）**：旧实现显式写 `clipboardEnabled=false`，理由是「`clipboard.enabled` 代码默认 `"true"`，所以必须显式写 false」。但剪贴板历史**本就是产品默认开启的能力**（`AssistantSettingDefaults["clipboard.enabled"] == "true"`，插件 `defaultEnabled: true`，见 `PersistenceController.swift:307`），「跳过设置」的语义是**不改设置**，反过来把默认开启的能力关掉，等于让「跳过」比「走完向导」得到一个更残缺的 App。
- **TC-U-005**：在 `OnboardingStep.allCases`（7 步）任意一步调 `skipOnboarding()` 均成功且行为一致。判定：每步 `onboardingCompleted == true` 且 `didComplete == true`，`allCases.count == 7`。
- **TC-U-006**：跳过时若 hotkey 已录入有效值则持久化其值，否则用默认 `option+space`，禁止写空串/非法值。判定：`searchHotkey == "option+space"`（或实现选择的默认键）。
- **TC-U-007**：`MockPermissionService.requestScreenRecordingPrompt()` 支持 spy 计数（`requestScreenRecordingCallCount`）与返回值可配（`requestScreenRecordingResult`）+ `callLog`。判定：返回值随配置变化、计数累加。

### 10.2 手工验收用例

| 编号 | 标题 | 关联 AC / 需求 | 优先级 | 结果 |
|------|------|------|------|------|
| TC-M-001 | 首启触发系统授权弹窗 | AC-1 | P0 | 通过 |
| TC-M-002 | app 出现在系统设置列表 | AC-2 | P0 | 通过 |
| TC-M-003 | 授权后可继续（含 Recheck 隐含验证） | AC-3 | P0 | 通过 |
| TC-M-004 | Skip Setup 按钮 7 步全可见 | AC-4 | P0 | 通过 |
| TC-M-005 | Skip 弹确认 Alert，Cancel 不改变 | P-2.2 | P0 | 通过 |
| TC-M-006 | Skip 确认后进主界面 | AC-5 | P0 | 通过 |

- **TC-M-001**：`tccutil reset ScreenCapture com.freeabyss.qingyu` 后 Clean 构建首启，进入 `.screenRecording` 步骤 5 秒内出现 macOS 系统屏幕录制授权弹窗。
- **TC-M-002**：TC-M-001 触发 request 后，「系统设置 → 隐私与安全 → 屏幕录制与系统录音」列表中出现本 App（Mac Super Assistant / Assistant）。
- **TC-M-003**：系统设置勾选授权后切回 app 点 Recheck，Continue 由禁用变可用、进入 accessibility 步骤（无 activation 自动检测、需手动 Recheck 是可接受降级）。
- **TC-M-004**：welcome/searchHotkey/clipboardPrivacy/screenRecording/accessibility/launchAtLogin/done 7 步 footer 左下角均可见 Skip Setup 按钮。
- **TC-M-005**：点 Skip Setup 弹含标题+内容+Skip/Cancel 两按钮的确认 Alert；点 Cancel 停留原步骤、无 settings 变化。
- **TC-M-006**：Alert 中点 Skip 后 onboarding 窗口关闭、状态栏图标出现、可打开搜索面板（2026-10-16 起跳过后剪贴板保持默认开启，见 TC-U-004 判定修订）。

- **待验证（v1.1.1+）**：TC-M-007 重启不重弹 / TC-M-008 hotkey 按需申请 Alert / TC-M-009 设置面板权限入口。代码层对称补齐（AppDelegate.ensureScreenRecordingPermission 补 request、`onboardingCompleted=true` 持久化由 TC-U-004 单测覆盖），端到端待下一迭代补验。详见 `iterations/v1.1.0/test/report.md`。

### 10.3 回归基线（v1.1.0 起）

| 编号 | 标题 | 基线 | 结果 |
|------|------|------|------|
| TC-R-001 | swift test 全绿 | ≥ 134（v1.0.1 基线 126 → 134） | 134/134 全绿 |
| TC-R-002 | xcodebuild test 全绿 | ≥ 125（v1.0.1 基线 119 → 125） | 125/125 TEST SUCCEEDED |

### 10.4 追溯矩阵（v1.1.0 AC → 用例）

| AC | 描述 | 覆盖用例 |
|----|------|---------|
| AC-1 | Clean 构建首启触发系统授权弹窗 | TC-M-001 |
| AC-2 | app 出现在系统设置列表 | TC-M-002 |
| AC-3 | 授权后可继续 | TC-M-003 |
| AC-4 | Skip 按钮全 7 步可见 | TC-M-004, TC-M-005, TC-U-005 |
| AC-5 | Skip 后进主界面 | TC-M-006 + TC-U-004/005 |
| AC-6 | 重启不重弹 | 待验证（TC-M-007 延期；代码层 TC-U-004 覆盖持久化，端到端未验） |
| AC-7 | 跳过后按需申请可用 | 待验证（TC-M-008/009 延期；code review 坐实复用同一 request API，端到端未验） |
| AC-8 | 既有测试全绿 + 新增单测覆盖 | TC-R-001, TC-R-002, TC-U-001~007 |

---

## 11. 清羽 Qingyu v1.2 测试用例

> 本节为 v1.2.0 迭代新增用例，累积式追加，不覆盖第 1–10 节历史。用例 ID 采用模块前缀（TOK/BRAND/DATA/DI/SEARCH-F/SEARCH-E/SHOT-FS/SHOT-UI/ONB-V2/PERM-OD/CODE/DIST/UPD/SHORTCUT/SETNEW/REG/BUILD/ROBUST/ACC/I18N），与第 1–10 节的 TC-U/TC-M/TC-R 及 ONB/SEARCH/CLIP 等前缀不冲突。追溯依据：`doc/prd.md`（清羽 v1.2）、`doc/architecture/design.md` v17、`api.md` v3、`db.md` v3、`doc/iterations/v1.2.0/architecture/review.md`（评审 6 个改善级问题 M-1~M-6）。
>
> **开发状态**：本用例集定稿时 v1.2 开发尚未开始（见 review.md §八 T-A~T-O 任务拆解）。用例只描述**外部可观察行为**，不锁定内部代码结构（死代码清理 CODE 系列、强制解包 ROBUST 系列除外，属明确要求的工程健康度校验）。
>
> **字段说明**：每条 TC 含 关联 FR/AC、前置条件、步骤、预期结果、优先级（P0/P1/P2）、自动化类型（swift = `swift test`；xcodebuild = `xcodebuild test`；手工 = 人工验收；E2E UI = 端到端 UI 走查）、对应测试文件（或「待建」）。测试模块随改名由 `SnapVaultTests` → `QingyuTests`，本节测试文件路径统一以 `QingyuTests/` 记（现物理目录 `SnapVaultTests/`，改名任务 T-A 落地后一致）。

### 11.1 覆盖模块与前缀索引

| 前缀 | 模块 | 关联 FR / 决策 | 主要类型 |
|------|------|----------------|----------|
| TOK | Design Token 层 | FR-UI-DESIGN-TOKENS / §9.2 / D-118 | swift + 手工 |
| BRAND | 品牌改名一致性 | §2.0 / D-101/D-102 / FR-UI-8/30 | swift + 手工 |
| DATA | 数据目录迁移 | FR-DATA-EXPORT-BACKUP / db §8.4 / D-111 | swift + 手工 |
| DI | AppContainer 依赖注入 | design §2.5/§16 / api §17 / M-1 | swift + 手工 |
| SEARCH-F | 文件搜索接入 | FR-SEARCH-FILE / US-012 / D-105 / M-3 | swift + 手工 |
| SEARCH-E | 命令栏空态与增强 | §9.3 / D-120/D-122 / FR-SEARCH-14/25 | swift + 手工 |
| SHOT-FS | 全屏截图热键 | FR-SHOT-FULLSCREEN / US-013 / D-107 | swift + 手工 |
| SHOT-UI | 截图标注 UI | §9.4 P-05 / FR-SHOT-7 / D-117 | 手工 + swift |
| ONB-V2 | Onboarding 单屏 | FR-UI-ONBOARDING / P-06 / D-116 | swift + 手工 |
| PERM-OD | 权限按需申请 | FR-ONBOARD-ACCESSIBILITY-ONDEMAND / D-104 / AC-7 | swift + 手工 |
| CODE | 死代码清理 | §10.7 / D-106 / api §21 | swift/静态 |
| DIST | 分发签名 | FR-PERM-APPLE-EVENTS / §11.4 / D-103 / M-5 | 手工 + 脚本 |
| UPD | 更新（移除 Sparkle） | FR-UI-9~17 / §10.5 | swift + 手工 |
| SHORTCUT | 快捷键与冲突检测 | FR-UI-HOTKEYS / §9.6 / FR-ONBOARD-16 | swift + 手工 |
| SETNEW | 设置新页 | FR-UI-SETTINGS-WINDOW / P-03 | swift + 手工 |
| REG | 回归 | §12.1 / 全 MVP FR | swift + 手工 |
| BUILD | 构建脚本 | §10.7 | 脚本 + 手工 |
| ROBUST | 健壮性整改 | review M-6 / 强制解包点 | swift/静态 |
| ACC | 无障碍 | FR-UI-A11Y / §9.8 / §7.14 | 手工 |
| I18N | 中英双语 | FR-UI-I18N / §9.9 | swift + 手工 |

### 11.2 TOK —— Design Token 层

#### TOK-001：JadeColor 明暗双模式取值
- **关联**：FR-UI-DESIGN-TOKENS、§9.2.1、D-113 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：待建 `QingyuTests/DesignTokenTests.swift`
- **前置条件**：DesignToken 层已建立，`JadeColor` 暴露 Light/Dark 取值。
- **步骤**：1) 读取 `JadeColor.jade500` 在 light/dark 下的解析值；2) 断言 light ≈ `#0A9488`、dark ≈ `#2DD4BF`；3) 对 jade600/jade50 同理。
- **预期结果**：品牌主色明暗取值与 §9.2.1 表一致；语义色走系统色（`systemGreen` 等），不自定义。

#### TOK-002：JadeRadius 圆角档位统一
- **关联**：§9.2.3 ｜ **优先级**：P1 ｜ **类型**：swift ｜ **文件**：待建 `DesignTokenTests.swift`
- **步骤**：断言 `JadeRadius` sm=6/md=8/lg=12/xl=16/2xl=20，且圆角风格为 `.continuous`。
- **预期结果**：五档圆角值与规范一致，使用连续曲率。

#### TOK-003：JadeSpace 间距 4px 基准
- **关联**：§9.2.4 ｜ **优先级**：P2 ｜ **类型**：swift ｜ **文件**：待建
- **步骤**：断言 space 档位 1/2/3/4/6/8 = 4/8/12/16/24/32。
- **预期结果**：间距档位与规范一致。

#### TOK-004：JadeFont 字号档位
- **关联**：§9.2.5 ｜ **优先级**：P2 ｜ **类型**：swift ｜ **文件**：待建
- **步骤**：断言 display=40/title1=28/title2=22/title3=17/body=13/callout=12/subhead=11/caption=10/commandBarInput=20（pt）。
- **预期结果**：字号档位与规范一致；正文可跟随系统字体大小缩放（ACC-005 覆盖动态类型）。

#### TOK-005：JadeShadow / JadeMaterial 定义存在且被引用
- **关联**：§9.2.6/9.2.7、FR-UI-COMMAND-BAR ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：待建
- **步骤**：1) 断言 shadow sm/md/lg/xl 与 material（command bar=ultraThinMaterial、sheet=thinMaterial、遮罩 opacity 0.4）定义存在；2) 手工走查命令栏/工具条使用 `.ultraThinMaterial`。
- **预期结果**：阴影/材质 token 存在并在命令栏、pill、Sheet、遮罩正确应用。

#### TOK-006：UI 无散落硬编码颜色/圆角/间距/字号（走查）
- **关联**：FR-UI-DESIGN-TOKENS、D-118、review M-2 ｜ **优先级**：P1 ｜ **类型**：手工/静态走查 ｜ **文件**：code review 清单
- **前置条件**：核心页（命令栏/剪贴板/设置）Token 迁移完成。
- **步骤**：审查核心页 View 源码，检查是否仍存在 `Color(hex:)` 字面量、`cornerRadius(数字字面量)`、魔法 padding 数字、`.font(.system(size:数字))` 未走 token。
- **预期结果**：核心页颜色/圆角/间距/字号统一走 Jade* token；残留硬编码在 code review 记录并列入 v1.x 收尾（M-2 允许非核心页分批）。

### 11.3 BRAND —— 品牌改名一致性

#### BRAND-001：Bundle ID 保持 com.freeabyss.qingyu 不变
- **关联**：§2.0、D-102 ｜ **优先级**：P0 ｜ **类型**：swift/脚本 ｜ **文件**：待建 `QingyuTests/BrandingConsistencyTests.swift`
- **前置条件**：改名任务 T-A 完成。
- **步骤**：读取运行时 `Bundle.main.bundleIdentifier`（或解析 Info.plist `CFBundleIdentifier`）。
- **预期结果**：等于 `com.freeabyss.qingyu`（TCC/Keychain/数据目录绑定键不变，绝不能改）。

#### BRAND-002：CFBundleName / 显示名为 Qingyu
- **关联**：§2.0、FR-UI-30 ｜ **优先级**：P0 ｜ **类型**：swift/脚本 ｜ **文件**：`BrandingConsistencyTests.swift`
- **步骤**：断言 Info.plist `CFBundleName`（或 display name）为 `Qingyu`；产物为 `Qingyu.app`。
- **预期结果**：显示名/产物名改为清羽 Qingyu。

#### BRAND-003：无残留旧品牌串（SnapVault / Mac Super Assistant / Assistant 显示名）
- **关联**：§2.0、D-101 ｜ **优先级**：P1 ｜ **类型**：脚本/静态 ｜ **文件**：grep 检查（可入 CI）
- **步骤**：grep 用户可见文案（Localizable.xcstrings、关于页、Onboarding、隐私政策、菜单项）是否含 `SnapVault`/`Mac Super Assistant`/单独作为品牌名的 `Assistant`。
- **预期结果**：用户可见文案无旧品牌串；内部类型名 `Assistant*`→`Qingyu*`（api §2.1，领域名 Clipboard*/Search* 保留）；GitHub 仓库路径 `freeabyss/qingyu` 保留不算残留。

#### BRAND-004：反馈邮箱为 qingyu_freeabyss@163.com【上线前校验】
- **关联**：FR-UI-25、D-053 ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`BrandingConsistencyTests.swift` + 手工
- **步骤**：1) 断言反馈邮件 mailto 目标为 `qingyu_freeabyss@163.com`；2)【上线前校验】确认该邮箱真实可收件。
- **预期结果**：反馈入口指向 qingyu_freeabyss@163.com；**邮箱可用性上线前人工确认**。

#### BRAND-005：菜单栏图标为清羽单色 template
- **关联**：FR-UI-30b、§9.2.9 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：深/浅色模式下观察菜单栏 statusItem 图标。
- **预期结果**：单色 template 清羽 glyph，深浅色自适应，无 Dock 图标。

#### BRAND-006：关于页应用名与版本号一致（1.2.0）
- **关联**：FR-UI-8、FR-UI-ABOUT-VERSION、AC-VERSION、D-108 ｜ **优先级**：P0 ｜ **类型**：手工 + swift ｜ **文件**：手工 + `BrandingConsistencyTests.swift`
- **步骤**：1) 打开关于页；2) 断言名称=清羽 Qingyu、版本号=1.2.0；3) 与 `Bundle.main` 的 `CFBundleShortVersionString` 比对一致。
- **预期结果**：关于页显示 1.2.0，与工程版本源一致。

#### BRAND-007：版本号三源一致（MARKETING_VERSION / Info.plist / CHANGELOG）
- **关联**：FR-UI-36、AC-VERSION、D-108 ｜ **优先级**：P0 ｜ **类型**：脚本 ｜ **文件**：待建脚本（可入 CI）
- **步骤**：解析 pbxproj `MARKETING_VERSION`、Info.plist `CFBundleShortVersionString`、`docs/guides/changelog.md` 顶部版本；三者比对。
- **预期结果**：三源均为 `1.2.0`；CHANGELOG 补全 v1.0.0/v1.0.1/v1.1.0/v1.2.0 条目；任一不一致视为发布阻塞。

### 11.4 DATA —— 数据目录迁移

#### DATA-001：Assistant/ → Qingyu/ move 迁移成功
- **关联**：db §8.4、FR-DATA-EXPORT-BACKUP-2、D-111 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：待建 `QingyuTests/DataMigrationTests.swift`
- **前置条件**：临时 Application Support 目录下预置旧 `Assistant/`（含 store + `Clipboard/Images|Thumbnails|RichText`）。
- **步骤**：1) 触发迁移逻辑；2) 断言 `Qingyu/` 存在且含原数据；3) store 重命名正确、可打开。
- **预期结果**：旧目录内容 move 到 `Qingyu/`，历史剪贴板数据不丢失，store 可加载。

#### DATA-002：迁移失败 fallback 备份旧库 + 新建空库不阻塞启动
- **关联**：db §8.4、review 第二节 #4 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`DataMigrationTests.swift`
- **前置条件**：模拟 move/migration 失败（如目标已存在损坏文件或 IO 错误）。
- **步骤**：1) 触发迁移；2) 断言旧库被备份（保留副本）、新建空库、启动流程继续不崩溃。
- **预期结果**：迁移失败时降级为「备份旧库 + 新建空库」，App 仍能启动，不阻塞。

#### DATA-003：Core Data lightweight migration 跨版本保留数据
- **关联**：FR-DATA-EXPORT-BACKUP-2、db §3.3、FR-CLIP-45~59 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`DataMigrationTests.swift`
- **前置条件**：预置旧模型版本 store（含 ClipboardRecord 记录，含已删除的 ocrText 列场景）。
- **步骤**：1) 用新模型打开 store 触发 lightweight migration；2) 断言历史记录仍可读、ocrText 列移除不导致失败。
- **预期结果**：lightweight migration 成功，历史数据保留，删列不破坏迁移。

#### DATA-004：清空所有数据（设置数据页）
- **关联**：FR-UNINSTALL-2、db §11.5、FR-UI-SETTINGS-WINDOW ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`DataMigrationTests.swift` + 手工
- **前置条件**：存在剪贴板历史、使用统计、黑名单、大对象文件。
- **步骤**：1) 设置→数据→「清空所有数据」；2) 二次确认（不可撤销）；3) 断言 Core Data 记录、UsageStat、黑名单、`Clipboard/*` 大对象全部清除。
- **预期结果**：一键清空全部数据，二次确认拦截，清除后目录无残留大对象。

#### DATA-005：数据目录路径为 Qingyu/ 且 Time Machine 兼容
- **关联**：FR-DATA-EXPORT-BACKUP-1/3、§11.5、D-111 ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`DataMigrationTests.swift`
- **步骤**：1) 断言数据根目录解析为 `~/Library/Application Support/Qingyu/`；2) 断言未设置 Time Machine 排除标志（`isExcludedFromBackup=false`）。
- **预期结果**：数据存于 Qingyu/，随系统备份；隐私政策/FAQ 文案路径同步更新。

### 11.5 DI —— AppContainer 依赖注入

#### DI-001：AppContainer 组装根提供各服务依赖
- **关联**：design §2.5、api §17、M-1 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：待建 `QingyuTests/AppContainerTests.swift`
- **前置条件**：AppContainer 已建立为 DI 根。
- **步骤**：1) 构造 AppContainer（可注入 mock）；2) 断言其暴露的服务（Permission/Settings/Search/Clipboard/Hotkey 等）非空且类型正确；3) 单例服务同实例复用。
- **预期结果**：AppContainer 正确组装依赖，可注入替身用于测试。

#### DI-002：AppDelegate 瘦身（职责剥离到控制器）
- **关联**：design §2.5/§16、M-1 ｜ **优先级**：P1 ｜ **类型**：静态/走查 ｜ **文件**：code review 清单
- **前置条件**：拆分后（原 955 行）。
- **步骤**：审查 AppDelegate 是否将窗口/状态栏/快捷键逻辑迁至 StatusItemController + 窗口控制器群 + GlobalShortcutManager；AppDelegate 仅保留生命周期装配。
- **预期结果**：AppDelegate 显著瘦身，窗口/状态栏/快捷键职责归位；行为回归全套测试通过（REG 系列）。

#### DI-003：窗口控制器生命周期正确
- **关联**：design §16、api §17 ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`AppContainerTests.swift` + 手工
- **步骤**：1) 打开/关闭命令栏、剪贴板窗口、设置窗口、截图叠层；2) 断言重复打开不产生多实例泄漏、关闭正确释放；3) 手工验证多次开关无残留窗口。
- **预期结果**：各窗口控制器单实例复用、生命周期正确、无泄漏。

### 11.6 SEARCH-F —— 文件搜索接入

#### SEARCH-F-001：FileSearchSource 启动时实例化并注册
- **关联**：FR-SEARCH-FILE-1、US-012、D-105 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`QingyuTests/FileSearchSourceTests.swift`（现存文件转接线回归）
- **前置条件**：AppContainer 注册 FileSearchSource（修复此前 522 行从未实例化的问题）。
- **步骤**：1) 从 SearchService 获取已注册 source 列表；2) 断言包含 FileSearchSource 且启用。
- **预期结果**：文件搜索源被注册进搜索服务，`⌥ Space` 可返回文件结果。

#### SEARCH-F-002：默认索引三目录
- **关联**：FR-SEARCH-FILE-2/3、US-012 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`FileSearchSourceTests.swift`
- **前置条件**：注入临时目录替身覆盖 Desktop/Documents/Downloads。
- **步骤**：1) 断言默认索引范围为 `~/Desktop`、`~/Documents`、`~/Downloads`；2) 断言排除隐藏文件/目录、`~/Library`、系统缓存、`.app` 包内部。
- **预期结果**：只索引三目录，排除规则生效。

#### SEARCH-F-003：文件名/路径匹配（原名 + 拼音/首字母见备注）
- **关联**：FR-SEARCH-FILE-4、FR-SEARCH-13 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`FileSearchSourceTests.swift`
- **前置条件**：临时目录放置若干文件（含中文名文件）。
- **步骤**：1) 输入原文文件名片段，断言命中；2) 验证只做文件名/路径匹配，不做文件内容全文检索。
- **预期结果**：原文匹配命中。**备注（PRD 冲突，见 review）**：FR-SEARCH-13 明确「文件名暂不做拼音索引」，而任务指令提到「拼音/首字母匹配」——本 TC 以 PRD FR-SEARCH-13 为准：文件搜索**只做原文匹配**，拼音/首字母不作为 v1.2 断言项（如实现选择支持，另补 P2 用例，不作为 P0 门禁）。

#### SEARCH-F-004：输入 2 字符触发、异步不阻塞
- **关联**：FR-SEARCH-FILE-7、FR-SEARCH-17、§11.1 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`FileSearchSourceTests.swift`
- **步骤**：1) 输入 1 字符断言不触发文件搜索；2) 输入 ≥2 字符断言触发；3) 断言执行为异步（不阻塞其他来源结果返回）。
- **预期结果**：≥2 字符触发，异步执行。

#### SEARCH-F-005：文件结果展示与主/次动作
- **关联**：FR-SEARCH-FILE-5/6、§9.4 P-01 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`FileSearchSourceTests.swift` + 手工
- **步骤**：1) 断言 FileSearchResult 含文件名、路径、类型图标（P-01 另含大小/修改时间）；2) 主动作=打开文件（openFile）、次动作=在 Finder 中显示（revealInFinder）；3) 手工回车打开、次动作定位 Finder。
- **预期结果**：结果字段完整；主动作打开、次动作 Finder 定位（手工验收 AC-FILE）。

#### SEARCH-F-006：文件来源权重 75（高于剪贴板 70）
- **关联**：FR-SEARCH-11、D-121、design §7.4 ｜ **优先级**：P1 ｜ **类型**：swift ｜ **文件**：`QingyuTests/SearchServiceCoreTests.swift`
- **步骤**：构造同等文本匹配分的文件结果与剪贴板结果，断言文件排前（基础优先级 75 > 70）。
- **预期结果**：文件权重 75 生效，排序高于剪贴板。**备注**：架构已按 75 落地并标注与 FR-SEARCH-11 原 60 的差异（review 冲突 #1），测试以 75 为准。

#### SEARCH-F-007：无结果态
- **关联**：FR-SEARCH-FILE、§9.7 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：输入不存在的文件名。
- **预期结果**：显示「未找到匹配项」空态（magnifyingglass 图标），不崩溃、不阻塞其他来源。

#### SEARCH-F-008：大目录索引性能 ≤300ms 首批
- **关联**：§11.1、M-3 ｜ **优先级**：P1 ｜ **类型**：swift（性能信号）+ 手工 ｜ **文件**：`FileSearchSourceTests.swift` + Instruments
- **前置条件**：临时目录含大量文件（如数千项）。
- **步骤**：测量输入到首批文件结果返回耗时。
- **预期结果**：常用目录下 ≤300ms 返回首批，UI 不阻塞；选型（Spotlight/MDQuery 优先 + FileManager 降级，M-3）在开发前定案。

#### SEARCH-F-009：文件结果受搜索源开关和黑名单约束
- **关联**：FR-SEARCH-FILE-9、FR-SEARCH-8c ｜ **优先级**：P1 ｜ **类型**：swift ｜ **文件**：`FileSearchSourceTests.swift`
- **步骤**：1) 关闭文件搜索源开关，断言不返回文件结果；2) 将某文件结果加黑名单，断言不展示，移除后恢复。
- **预期结果**：开关与黑名单对文件结果生效。

### 11.7 SEARCH-E —— 命令栏空态与增强

#### SEARCH-E-001：空输入不展示任何内容区
- **关联**：FR-SEARCH-14 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`QingyuTests/SearchPanelViewModelTests.swift`
- **步骤**：1) 打开命令栏不输入；2) 断言 `hasQuery` 为假、`navigableResults` 为空；3) 断言此时回车不执行任何动作。
- **预期结果**：空态没有内容区，命令栏只有输入框（原「最近使用 ≤5 + 收藏 ≤5」随产品决策移除，见 Task 010 第 08 节）。

#### SEARCH-E-002：⌘1-6 切换搜索源
- **关联**：FR-SEARCH-25、§9.6、D-122 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`SearchPanelViewModelTests.swift`
- **步骤**：分别触发 ⌘1/2/3/4/5/6，断言搜索范围切换为 所有/应用/命令/剪贴板/文件/设置。
- **预期结果**：⌘1-6 正确切源；数字键用于切源、不直接执行结果（FR-SEARCH-26 保留扩展空间）。

#### SEARCH-E-003：⌘K 清空输入
- **关联**：§9.6 ｜ **优先级**：P1 ｜ **类型**：swift ｜ **文件**：`SearchPanelViewModelTests.swift`
- **步骤**：输入文本后触发 ⌘K，断言输入框清空、回到空态。
- **预期结果**：⌘K 清空输入。

#### SEARCH-E-004：计算器/换算命中时答案固定首行
- **关联**：§9.4 P-01、FR-PROVIDER-9 ｜ **优先级**：P1 ｜ **类型**：swift ｜ **文件**：`QingyuTests/CalculatorSourceTests.swift` + `SearchServiceCoreTests.swift`
- **步骤**：输入 `1+2*3`，断言结果列表第一行为答案 `7`，回车复制到剪贴板。
- **预期结果**：答案固定首行，回车复制。

#### SEARCH-E-005：Tab 补全（唯一匹配时）
- **关联**：§9.6 ｜ **优先级**：P2 ｜ **类型**：swift + 手工 ｜ **文件**：`SearchPanelViewModelTests.swift`
- **步骤**：输入前缀命中唯一文件/应用名，按 Tab，断言补全为完整名。
- **预期结果**：匹配唯一时 Tab 补全；多匹配不误补。

### 11.8 SHOT-FS —— 全屏截图热键

#### SHOT-FS-001：默认全屏截图热键 ⌃⌥⌘3
- **关联**：FR-SHOT-FULLSCREEN、US-013、D-107、§9.6 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：待建 `QingyuTests/GlobalShortcutTests.swift`
- **前置条件**：GlobalShortcutManager 提供 registerFullscreenCapture。
- **步骤**：断言全屏截图默认热键为 `⌃⌥⌘3`（与系统 `⇧⌘3` 错开）。
- **预期结果**：默认热键 ⌃⌥⌘3 注册。

#### SHOT-FS-002：全屏热键触发全屏截图流程（E2E）
- **关联**：FR-SHOT-2、FR-SHOT-FULLSCREEN、AC-FULLSCREEN ｜ **优先级**：P0 ｜ **类型**：手工 E2E ｜ **文件**：手工
- **前置条件**：已授予屏幕录制权限。
- **步骤**：按 `⌃⌥⌘3`。
- **预期结果**：直接进入全屏截图并进入预览工具栏（不需先开命令栏）。

#### SHOT-FS-003：全屏热键可重绑
- **关联**：FR-SHOT-FULLSCREEN、FR-UI-HOTKEYS ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`GlobalShortcutTests.swift` + 手工
- **步骤**：设置→快捷键→重绑全屏截图热键，断言新键持久化并生效。
- **预期结果**：重绑成功、重启后保持（与 SHORTCUT-004 联动）。

#### SHOT-FS-004：全屏热键冲突提示
- **关联**：FR-SHOT-FULLSCREEN、FR-ONBOARD-16、§7.12 ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`GlobalShortcutTests.swift`
- **步骤**：将全屏热键绑到已占用组合，断言冲突检测提示并要求重录。
- **预期结果**：冲突时行内提示 + 一键替换（见 SHORTCUT-001）。

### 11.9 SHOT-UI —— 截图标注 UI

#### SHOT-UI-001：顶/底悬浮 pill 工具条
- **关联**：§9.4 P-05、FR-UI-SCREENSHOT-ANNOTATE ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：进入截图预览标注。
- **预期结果**：顶部工具 pill（rect/arrow/text/mosaic/blur禁用）+ 底部 pill（撤销/重做、六色 swatch、三档线宽、取消/复制/保存），居中悬浮、ultraThinMaterial。

#### SHOT-UI-002：mosaic 保留可用
- **关联**：FR-SHOT-7、§9.4 P-05、D-117 ｜ **优先级**：P0 ｜ **类型**：手工 + swift ｜ **文件**：手工 + `QingyuTests/AnnotationTests.swift`
- **步骤**：选 mosaic 工具在画布涂抹。
- **预期结果**：马赛克生效（`CIPixellate` scale 10），撤销/重做可用。

#### SHOT-UI-003：blur 灰禁用 + tooltip「v1.3 支持」
- **关联**：FR-ANNOTATE-BLUR、D-117、§9.4 P-05 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：hover blur 工具项。
- **预期结果**：blur 呈禁用态、不可选，tooltip 显示「v1.3 支持」；不声明「模糊」能力。

#### SHOT-UI-004：六色 swatch + 三档线宽
- **关联**：FR-SHOT-16~19、§9.4 P-05 ｜ **优先级**：P1 ｜ **类型**：手工 + swift ｜ **文件**：`AnnotationTests.swift`
- **步骤**：切换颜色（red/yellow/jade/green/white/black）与线宽（细2/中4/粗8）。
- **预期结果**：颜色/线宽预设生效并应用到后续标注。

#### SHOT-UI-005：标注编辑器快捷键（⌘Z/⇧⌘Z/⌘C/⌘S/⎋/1-4）
- **关联**：§9.6 标注编辑器表 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：逐一验证撤销/重做/复制/保存/取消/切工具数字键。
- **预期结果**：各快捷键行为符合总表；1-4 切换 矩形/箭头/文字/马赛克。

### 11.10 ONB-V2 —— Onboarding 单屏

#### ONB-V2-001：单屏布局（720×520）
- **关联**：FR-UI-ONBOARDING、§9.4 P-06、D-116 ｜ **优先级**：P0 ｜ **类型**：手工 ｜ **文件**：手工
- **前置条件**：清除 onboarding 完成标记后首启。
- **步骤**：观察 Onboarding 窗口。
- **预期结果**：单屏 720×520、24px 圆角、大图标 + 欢迎语 + slogan + 3 配置卡（热键/剪贴板/开机启动）+ 权限段 + 底部按钮，不再是多步向导。

#### ONB-V2-002：⌥ Space 默认热键录制
- **关联**：FR-ONBOARD-15、P-06 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`QingyuTests/OnboardingViewModelTests.swift`
- **步骤**：断言默认展示 `⌥ Space` 热键；可在卡内重录。
- **预期结果**：默认 ⌥ Space，成功注册后方可完成（FR-ONBOARD-17）。

#### ONB-V2-003：屏幕录制主按钮触发 TCC
- **关联**：FR-ONBOARD-3/10、P-06、AC-1 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`OnboardingViewModelTests.swift`（request 计数）+ 手工
- **步骤**：1) 单测断言点击「授予屏幕录制权限」调用 requestScreenRecordingPrompt 一次；2) 手工 `tccutil reset ScreenCapture com.freeabyss.qingyu` 后首启点击，5s 内弹系统授权。
- **预期结果**：主按钮触发 TCC 注册弹窗（复用 v1.1 request API）。

#### ONB-V2-004：屏幕录制未授权时「开始使用」禁用
- **关联**：FR-ONBOARD-11、P-06 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`OnboardingViewModelTests.swift`
- **步骤**：屏幕录制未授权时，断言「开始使用」按钮 disabled；授权后 enabled。
- **预期结果**：未授予屏幕录制不能完成（截图能力依赖）。

#### ONB-V2-005：辅助功能「稍后再说」不阻塞完成
- **关联**：FR-ONBOARD-ACCESSIBILITY-ONDEMAND、AC-ONBOARD-ACCESSIBILITY、D-104 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`OnboardingViewModelTests.swift`
- **步骤**：不授予辅助功能，点「稍后再说」，断言仍可完成 Onboarding（屏幕录制已授权前提下）。
- **预期结果**：辅助功能非强制；跳过它仍可完成。

#### ONB-V2-006：跳过设置入口 + 二次确认
- **关联**：FR-ONBOARD-18、P-06 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`OnboardingViewModelTests.swift`
- **步骤**：点左下「跳过设置」，断言弹确认 Alert，Cancel 不改变、Skip 进主界面。
- **预期结果**：跳过带二次确认；跳过只持久化热键与完成标记，**剪贴板历史保持默认开启**（2026-10-16 起；此前会显式写 clipboardEnabled=false，见 TC-U-004 判定修订）。

#### ONB-V2-007：隐私政策链接
- **关联**：FR-UI-20、P-06 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：点右下「隐私政策」link。
- **预期结果**：打开隐私政策，说明本地保存/不上传/清空方式，路径含 Qingyu/。

#### ONB-V2-008：完成/跳过后重启不重弹（AC-6）
- **关联**：FR-ONBOARD-19、AC-6、db §8.3（onboarding.completedAt 迁移）｜ **优先级**：P0 ｜ **类型**：swift + 手工 E2E ｜ **文件**：`OnboardingViewModelTests.swift`（持久化）+ 手工
- **步骤**：1) 单测断言完成/跳过写入 `onboarding.completedAt`（Date?，取代旧 Bool，旧 true→写非空时间戳）；2) 手工完成后重启 App，断言不再弹 Onboarding。
- **预期结果**：重启不重弹（v1.1 遗留 TC-M-007 在 v1.2 端到端闭环）。

### 11.11 PERM-OD —— 权限按需申请

#### PERM-OD-001：Onboarding 不主动弹辅助功能 TCC
- **关联**：FR-ONBOARD-ACCESSIBILITY-ONDEMAND、D-104 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`OnboardingViewModelTests.swift`
- **步骤**：走完 Onboarding，断言全程未调用辅助功能 request（仅屏幕录制会请求）。
- **预期结果**：Onboarding 不主动申请辅助功能。

#### PERM-OD-002：首次触发相关能力时才弹说明 Alert（AC-7）
- **关联**：FR-ONBOARD-20、AC-7、api §13 onDemandAccessibilityCheck ｜ **优先级**：P0 ｜ **类型**：swift + 手工 E2E ｜ **文件**：待建 `QingyuTests/OnDemandPermissionTests.swift` + 手工
- **步骤**：1) 单测断言首次触发需辅助功能能力时调用 onDemandAccessibilityCheck 弹说明 Alert、可打开系统设置；2) 手工端到端验证 Alert 弹出。
- **预期结果**：按需申请正确弹出并可跳系统设置（v1.1 遗留 TC-M-008 闭环）。

#### PERM-OD-003：onDemandAccessibilityCheck 两 conformer 补齐
- **关联**：review 第二节 #1、api §13、承接 v1.1 TC-U-001 教训 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`QingyuTests/PermissionServiceProtocolConformanceTests.swift`
- **步骤**：断言 `PermissionServiceProtocol.onDemandAccessibilityCheck()` 在真实 PermissionService、MockPermissionService、StaticPermissionService 三 conformer 均实现且可调用。
- **预期结果**：三 conformer 均实现（否则编译失败），Mock 可配返回/计数。

#### PERM-OD-004：屏幕录制同意流程（macOS 15 起系统不再自动弹窗）
- **关联**：用户报告 2026-10-18「打开截图申请屏幕权限时，系统设置里没有自动出现清羽」，同日追加「出现两个弹出申请授权」｜ **优先级**：P0 ｜ **类型**：swift + 手工 E2E ｜ **文件**：`QingyuTests/ScreenRecordingConsentTests.swift`
- **步骤**：断言 `ScreenRecordingConsentFlow` 的时序 —— 已授权时零调用；未授权时**申请一次 + 真的抓一次屏 + 等用户回应**，授权一到即放行；始终未授权则跑满复查次数后返回 false（由调用方展示「+ 手动添加」引导）。另断言**等待预算 ≥ 15 秒**（`testDefaultBudgetCoversAHumanAnsweringTheSystemDialog`：预算不足时用户还在读系统同意窗，我们自己的引导窗就会先弹出来，即「两个弹窗」）、**迟到但仍在预算内的授权必须被识别**（`testLateGrantWithinDefaultBudgetIsDetected`，第 24 次复查才授权）、**取消后立即返回而不跑满预算**（`testCancelledWaitReturnsWithoutRunningTheWholeBudget`，对应「再次触发截图入口即结束等待」）。
- **预期结果**：截图入口在未授权时不会只弹一次注定无效的系统申请就放弃；**任何时刻用户只面对一个授权窗**（系统同意窗回应期间不弹我们的引导窗）；引导文案明确告知用列表下方的「+」手动添加 App（附路径）并「重新启动清羽」。
- **手工 E2E**：全新安装（TCC 无记录）下按 F1 → 只应看到**一个**窗（系统同意窗）；在其上点「允许」后截图直接继续，**不得**再弹出清羽自己的引导窗。若系统未弹窗（例如此前已点过「不允许」），再按一次 F1 应立即出现引导窗并给出「+ 手动添加」路径，用户照做并重启后可正常截图。

#### PERM-OD-005：系统「退出并重新打开」不重启的自重启兜底（0.4.223）
- **关联**：用户报告 2026-12-07「给 qingyu 授权时，弹窗提示需要重启，点击重启后，qingyu 退出，但是没有重启」（第 4 次复发类问题；前两次修复 `8e75766`/`2e175fc` 解决的是本应用按钮的退出与启动并跑，本轮统一日志坐实剩余失败路径在**系统侧**：System Settings 在屏幕录制授权翻转后 ~1.5 s 发 quit AppleEvent，应用退出后 LaunchServices **零拉起尝试** 36 分钟；同会话内本应用按钮的重启正常——旧实例退出后 0.66 s 新实例 check-in）｜ **优先级**：P0 ｜ **类型**：swift + 手工 E2E ｜ **文件**：`QingyuTests/ScreenRecordingGrantWatchTests.swift`（10 条）
- **步骤**：断言决策纯逻辑与监视器全链路 —— ① 边沿判定只有「未授权 → 已授权」有效（首个采样只建基线，撤销授权不触发）；② 窗口边界（实测 1.5 s 间隔内的退出必须自重启、恰在 5 s 边界仍算、超窗口与负间隔放行为普通退出）；③ 无时间戳（监视器未启动/从未翻转）时任何退出都不自重启——否则普通 ⌘Q 会被错误重启；④ 监视器基线采样（启动时已授权）不得落下时间戳；⑤ 全链路复现用户时间线（未授权 → 翻转 → 1.5 s 后 quit → 自重启决策为真）；⑥ 截图同意窗路径（翻转后无系统退出，窗口过期后普通退出保持普通）；⑦ 撤销授权不落时间戳；⑧ 重复授权以最新翻转时间戳为准。
- **预期结果**：用户在系统设置里点开屏幕录制开关并确认「退出并重新打开」后，清羽必然在退出后约 1–4 s 内被自己的脱离 shell（`sleep 1.2 && open -n`）拉起，不再出现「退出后什么都没有」的死局；截图同意窗授权、普通 ⌘Q、撤销授权三条路径的行为完全不变。
- **手工 E2E**（自动化无法覆盖系统侧行为，需真实 TCC 交互）：1) 让清羽处于屏幕录制未授权状态（必要时 `tccutil reset ScreenCapture com.freeabyss.qingyu` 后重启清羽）；2) 在系统设置 → 隐私与安全性 → 屏幕录制里打开清羽；3) 在系统弹出的确认框上点「退出并重新打开」；4) 断言清羽退出后数秒内自动重新出现在菜单栏。回归信号：统一日志应有 Qingyu 的「Screen recording authorization flipped to granted…」与「Quit requested within screen-recording grant window…」两条，且随后有新实例 check-in。
- **已知残留风险**：若系统 quit AppleEvent 在翻转后 0.5 s 内就到达（快于监视器轮询间隔，实测人工点击最快 ~1.5 s），时间戳未及落下，本轮仍会复现旧缺陷；若系统改用 SIGKILL 直接杀进程，应用侧无从拦截（两种情况日志都会缺少「Quit requested…」行，可据此区分）。

#### PERM-OD-006：完全磁盘访问「主动申请」——被拒探测促发系统登记（0.4.225）
- **关联**：用户诉求 2026-12-07「像屏幕录制那样由应用发起：清羽自己出现在『系统设置 → 隐私与安全性 → 完全磁盘访问』列表里」｜ **优先级**：P0 ｜ **类型**：swift + 手工 E2E ｜ **文件**：`QingyuTests/FullDiskAccessProbeTests.swift`（4 条）
- **步骤**：断言探测的真实系统调用面 —— ① `open` 的 flags 恰为 `O_RDONLY`（不写、不创建、不截断）；② open 成功后**立即**以同一 fd 调用 `close`，事件序列里只有 open/close 两步（`FullDiskAccessProbeIO` 没有 read 绑定，「不读内容」由类型结构保证），判定为已授权；③ open 被拒（-1/EPERM）时返回 false 且不调用 close；④ 默认探测路径为系统 TCC 库 `/Library/Application Support/com.apple.TCC/TCC.db`（仅受 FDA 保护，不在「文件与文件夹」逐目录授权范围——用例断言路径不落 桌面/文稿/下载）；⑤ close 失败不影响「已授权」判定。
- **预期结果**：未授权时探测照旧返回 false（文件搜索仍不扫描三个目录、不触逐文件夹弹窗），但每次探测（启动引导判定 / 设置页刷新 / 索引构建，每轮启动约 2–3 次）同时是对受保护路径的一次**真实申请**——系统把清羽登记进 FDA 列表（开关为关；macOS 13–15 社区多源一致，**macOS 26 未独立核实**）。列表里出现清羽时开开关即可；列表里始终没有时「+」手动添加仍为兜底（设置页 manualAdd 行与启动引导窗都附应用路径）。任何时刻只有清羽自己的引导窗一个授权窗（macOS 13–15 被拒访问不弹系统窗；macOS 26 未核实）。
- **已知现状**：ad-hoc 开发构建可能在 FDA 列表里留下按旧构建（旧代码哈希）登记的失效条目，应用**不做自动清理**。原因有二：① FDA 没有预检接口，探测本身就是真实访问，运行中的进程对刚在系统设置里翻转的授权可能仍读到「未授权」，若据此在重启前 `tccutil reset` 会把用户刚授予的授权清掉，重启后仍未授权、形成反复授权的死循环（屏幕录制没有这个问题，`CGPreflightScreenCaptureAccess()` 在运行中的进程里会立刻翻转）；② `tccutil reset AllFiles <bundleID>` 按 bundle id 匹配，会连带清掉同 bundle id 正式签名副本（用户实际安装的 /Applications/Qingyu.app）的有效授权。失效条目只是系统设置列表里的观感问题，需要时可手动 `tccutil reset AllFiles com.freeabyss.qingyu`（代价是连同有效授权一起清掉、需重新授权）。
- **手工 E2E**（真实 TCC 行为，自动化无法覆盖）：1) 确保清羽未授权 FDA（若曾手动加过条目，先 `tccutil reset AllFiles com.freeabyss.qingyu` 清掉并完全退出清羽）；2) 启动清羽（启动探测即执行一次申请），等约 2 秒后打开「系统设置 → 隐私与安全性 → 完全磁盘访问」；3) **预期**：列表里出现「清羽」条目且开关为关 → 打开开关 → 点清羽引导窗的「重新启动清羽」→ 重启后设置页权限行变为「已授权」，文件搜索可索引 桌面/文稿/下载；4) 若列表里**没有**出现清羽（macOS 26 行为未核实，可能不登记），按引导窗/设置页文案点「+」选择应用路径添加后重启——兜底路径必须同样能走通。
- **不奏效时的取证**：`log show --last 10m --predicate 'process == "tccd"' --info | grep -i com.freeabyss.qingyu` —— 应能看到 `kTCCServiceSystemPolicyAllFiles` 相关的 AUTHREQ/deny 记录；完全没有则说明探测未执行（检查本条目启动时间）或系统未把该路径判定为受保护（记录 macOS 版本反馈负责人）。另可查 FDA 登记：`sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" 'SELECT client, auth_value FROM access WHERE service="kTCCServiceSystemPolicyAllFiles";'`（需在已授权 FDA 的终端里执行）。

### 11.12 CODE —— 死代码清理

#### CODE-001：无 UnifiedSearch* 残留
- **关联**：FR-PROVIDER-15、§10.7、D-106、api §21 ｜ **优先级**：P1 ｜ **类型**：静态/脚本 ｜ **文件**：grep 检查（可入 CI）
- **步骤**：grep 源码树无 `UnifiedSearchService`/`UnifiedSearchViewModel`/`UnifiedResultRow`/`ResultGroupView`/`UnifiedResultList`/`UnifiedSearchTypes` 定义或引用。
- **预期结果**：legacy 双搜索体系已删除，仅保留 SearchService + SearchPanelViewModel。

#### CODE-002：无 MenuBarView 残留
- **关联**：§10.7、D-106 ｜ **优先级**：P1 ｜ **类型**：静态/脚本 ｜ **文件**：grep 检查
- **步骤**：grep 无 `MenuBarView` 定义/引用。
- **预期结果**：MenuBarView 删除（管理中心走独立窗口）。

#### CODE-003：无 UnitConverterSource 残留（能力并入 CalculatorSource）
- **关联**：FR-PROVIDER-15、§10.7、D-106 ｜ **优先级**：P1 ｜ **类型**：静态 + swift ｜ **文件**：grep + `CalculatorSourceTests.swift`
- **步骤**：1) grep 无 `UnitConverterSource`；2) 断言单位换算（长度/重量/数据/温度）仍由 CalculatorSource 提供且回归通过。
- **预期结果**：独立换算源删除，换算能力并入 CalculatorSource 不丢失；`UnitConverterSourceTests.swift` 一并删除。

#### CODE-004：无 OCRService/ContentStore 接线点
- **关联**：§10.7、D-106/D-110、db 删 ocrText ｜ **优先级**：P1 ｜ **类型**：静态/脚本 ｜ **文件**：grep 检查
- **步骤**：grep 无 `OCRService`/`ContentStore`/`ContentRepository` 及 GRDB `ClipboardRepository`（GRDB 版）实例化/接线；确认 ClipboardRecord 无 `ocrText`。
- **预期结果**：OCR/内容仓库死代码删除，ocrText 字段与相关 UI 筛选移除（MVP 不含 OCR）。

#### CODE-005：统一 JadeToast（三套 Toast 收敛为一）
- **关联**：D-119、§9.5、design §3.7 ｜ **优先级**：P1 ｜ **类型**：静态 + 手工 ｜ **文件**：grep + 手工
- **步骤**：1) grep 确认仅存在单套 `JadeToast`，旧三套 Toast 类型删除；2) 手工验证保存截图/复制等场景 Toast 表现一致（jade/red 两态、底部居中 3s）。
- **预期结果**：Toast 收敛为单套 JadeToast，行为统一。

### 11.13 DIST —— 分发签名

#### DIST-001：关闭 App Sandbox
- **关联**：FR-PERM-APPLE-EVENTS-1、§11.4、D-103 ｜ **优先级**：P0 ｜ **类型**：脚本/静态 ｜ **文件**：entitlements 检查（可入 CI）
- **步骤**：解析 `.entitlements`，断言 `com.apple.security.app-sandbox` 移除或为 false。
- **预期结果**：App Sandbox 关闭。

#### DIST-002：apple-events entitlement 存在
- **关联**：FR-PERM-APPLE-EVENTS-1/4、api §15 ｜ **优先级**：P0 ｜ **类型**：脚本/静态 ｜ **文件**：entitlements 检查
- **步骤**：断言含 `com.apple.security.automation.apple-events`（或对应 AppleEvents 授权 entitlement），保留 Hardened Runtime。
- **预期结果**：AppleEvents entitlement 存在，Hardened Runtime 启用。

#### DIST-003：AppleEvents 命令真实可执行（AC-CMD-SANDBOX）
- **关联**：US-010、FR-PERM-APPLE-EVENTS、§8 命令 12-14 ｜ **优先级**：P0 ｜ **类型**：手工（安全环境）｜ **文件**：手工
- **前置条件**：安全人工环境。
- **步骤**：执行重启 Finder / 重启 Dock（确认后）/ 切换深浅色。
- **预期结果**：命令真实生效、不静默失败；首次控制其他 App 触发 Automation 授权并有说明文案。

#### DIST-004：Developer ID 签名可验证（spctl）
- **关联**：FR-UI-16、§11.4、D-103、AC-SIGN ｜ **优先级**：P0 ｜ **类型**：脚本/手工 ｜ **文件**：手工/脚本
- **步骤**：对候选产物运行 `codesign --verify --deep --strict` 与 `spctl --assess --type execute`。
- **预期结果**：Developer ID 签名有效，spctl 评估通过。

#### DIST-005：Notarization 公证 + staple 票钉
- **关联**：FR-UI-17、§11.4、D-103、AC-SIGN ｜ **优先级**：P0 ｜ **类型**：脚本/手工 ｜ **文件**：手工/脚本
- **步骤**：`notarytool` 提交公证后 `stapler validate`，并在 Gatekeeper 首次打开验证。
- **预期结果**：公证通过、票据 staple 成功、Gatekeeper 校验通过。

#### DIST-006：检查更新跳 GitHub Releases（无 Sparkle）
- **关联**：FR-UI-15、§10.5 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`QingyuTests/UpdateServiceTests.swift`（承接 TC-U-002）+ 手工
- **步骤**：点关于/更新页「检查更新」。
- **预期结果**：浏览器打开 `github.com/freeabyss/qingyu/releases`，无 Sparkle UI/错误弹窗（见 UPD 系列）。

### 11.14 UPD —— 更新（移除 Sparkle）

#### UPD-001：无 Sparkle 配置残留（SUPublicEDKey/SUFeedURL）
- **关联**：§10.5、design §3.8、api §21 ｜ **优先级**：P0 ｜ **类型**：脚本/静态 ｜ **文件**：Info.plist + 源码 grep（可入 CI）
- **步骤**：grep Info.plist 无 `SUFeedURL`/`SUPublicEDKey`/`SUEnableAutomaticChecks`；源码/依赖无 Sparkle framework、无 appcast.xml。
- **预期结果**：Sparkle 彻底移除，无配置/资源残留。

#### UPD-002：启动无「无法启动更新程序」弹窗
- **关联**：承接 v1.0.1 TC-M-001/002、§10.5 ｜ **优先级**：P0 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：Debug/Release 启动后观察 3s。
- **预期结果**：无 Sparkle 相关系统对话框。

#### UPD-003：检查更新按钮打开 Releases 页
- **关联**：FR-UI-15、承接 TC-M-003 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`UpdateServiceTests.swift` + 手工
- **步骤**：单测断言 checkNow 触发打开下载页一次；手工点击验证跳转。
- **预期结果**：跳 GitHub Releases 页，不触发自动更新流程。

### 11.15 SHORTCUT —— 快捷键与冲突检测

#### SHORTCUT-001：冲突检测（注册失败提示 + 一键替换）
- **关联**：FR-UI-HOTKEYS、FR-ONBOARD-16、§9.4 P-03 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：待建 `QingyuTests/HotkeyConflictDetectorTests.swift`
- **步骤**：将某全局热键绑到已占用组合，断言 HotkeyConflictDetector 报冲突、行内红色警告 + 一键替换按钮。
- **预期结果**：冲突可检测并提示重录/替换。

#### SHORTCUT-002：所有默认全局热键工作
- **关联**：§9.6 全局表、FR-SEARCH-2、FR-SHOT-FULLSCREEN ｜ **优先级**：P0 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：验证 ⌥Space（命令栏）、⇧⌃⌘4（区域）、⇧⌃⌘5（窗口）、⌃⌥⌘3（全屏）、⌥⌘C（剪贴板）、⌥⌘,（设置）。
- **预期结果**：各默认全局热键触发对应功能。**备注**：区域/窗口默认键 §9.6 表为 `⇧⌃⌘4/5`，而 §7.11/PRD 示例为 `⌃⌥⌘4/5`（review 冲突记录，不阻塞，以设置页展示为准）；本 TC 以 §9.6 总表值为断言基线。

#### SHORTCUT-003：热键可重绑
- **关联**：FR-SEARCH-3、§7.11 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：设置→快捷键页重绑各全局热键。
- **预期结果**：重绑生效。

#### SHORTCUT-004：重绑后持久化（重启保持）
- **关联**：FR-UI-HOTKEYS ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`QingyuTests/SettingsServiceTests.swift` + 手工
- **步骤**：重绑热键后重启 App，断言仍为新键。
- **预期结果**：重绑值持久化。

### 11.16 SETNEW —— 设置新页

#### SETNEW-001：外观页（跟随系统/浅/深）
- **关联**：FR-UI-SETTINGS-WINDOW、§9.1、§9.4 P-03、D-115 ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`SettingsServiceTests.swift` + 手工
- **步骤**：外观页切换 跟随系统/浅色/深色，断言 appearance.mode 持久化并即时生效。
- **预期结果**：外观切换生效并持久化，明暗 token 一一对应。

#### SETNEW-002：数据页 - 打开数据目录
- **关联**：§9.4 P-03、FR-UNINSTALL-3 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：数据页点「打开数据目录」。
- **预期结果**：Finder 打开 `~/Library/Application Support/Qingyu/`。

#### SETNEW-003：数据页 - 清空所有数据
- **关联**：FR-UNINSTALL-2、db §11.5 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`DataMigrationTests.swift`（同 DATA-004）+ 手工
- **步骤**：数据页「清空所有数据」→ 二次确认。
- **预期结果**：见 DATA-004；确认后清空、不可撤销。

#### SETNEW-004：数据页 - 导出灰禁用（v1.3）
- **关联**：FR-DATA-EXPORT-BACKUP-4、§9.4 P-03 ｜ **优先级**：P2 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：观察数据页「导出数据」项。
- **预期结果**：导出禁用/标注后续版本；v1.2 不提供导出本体（避免误以为已支持）。

#### SETNEW-005：设置侧栏分组完整
- **关联**：§9.4 P-03、FR-UI-SETTINGS-WINDOW ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：打开设置窗口。
- **预期结果**：侧栏含 概览/剪贴板/快捷键/截图/搜索源/外观/权限/数据/更新/关于/反馈；概览页含版本 + stat cards（含截图数，M-4 需数据层落点）。

### 11.17 REG —— 回归（既有核心功能在 v1.2 UI 下）

#### REG-001：剪贴板 4 类型记录与恢复
- **关联**：FR-CLIP-2~5、CLIP-001~004 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`QingyuTests/AssistantClipboardRepositoryTests.swift`（改名后 Clipboard*Tests）+ 手工
- **步骤**：复制文本/富文本/图片/文件，验证记录与回车恢复。
- **预期结果**：四类型在 P-02 新窗口下记录/恢复正常，去重/置顶/保留不变。

#### REG-002：应用启动
- **关联**：FR-APP-1~5、SEARCH-003 ｜ **优先级**：P0 ｜ **类型**：swift + 手工 ｜ **文件**：`QingyuTests/AppSearchSourceTests.swift`
- **步骤**：搜索并启动三目录下的 .app。
- **预期结果**：应用索引与启动正常。

#### REG-003：命令白名单 15 条 + 确认门禁
- **关联**：FR-CMD-1~10、CMD-001~010、§8 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`QingyuTests/SystemCommandSourceTests.swift`
- **步骤**：断言 15 条命令（含“打开剪贴板历史”）、确认门禁、危险命令拒绝、双语/拼音搜索、使用统计。
- **预期结果**：命令白名单回归通过。

#### REG-004：计算器/换算
- **关联**：FR-PROVIDER-6~10、SEARCH-007/008 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：`CalculatorSourceTests.swift`
- **步骤**：四则/括号/小数/长度/重量/数据/温度换算、非法输入拒绝。
- **预期结果**：计算/换算回归通过（换算能力已并入 CalculatorSource，见 CODE-003）。

#### REG-005：截图 region/window
- **关联**：FR-SHOT-1/3、SHOT-001/003 ｜ **优先级**：P0 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：区域/窗口截图 + 标注 + 复制/保存。
- **预期结果**：区域/窗口截图在 P-04/P-05 新 UI 下正常（全屏见 SHOT-FS）。

#### REG-006：权限设置页
- **关联**：FR-UI-11、§9.4 P-03 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：权限页查看状态/重新检测/打开系统设置。
- **预期结果**：权限页功能正常（屏幕录制状态 + 辅助功能按需说明）。

#### REG-007：swift test / xcodebuild test 全绿（基线更新）
- **关联**：US-021 基线、TC-R-001/002 ｜ **优先级**：P0 ｜ **类型**：swift + xcodebuild ｜ **文件**：全套
- **步骤**：`swift test --skip-update` 与 `xcodebuild test`。
- **预期结果**：全绿；基线在 v1.1（swift 134 / xcodebuild 125）基础上，删 UnitConverter/OCR 相关用例、增 v1.2 新用例后重新核定（开发完成时在 report.md 记录实际数）。

#### REG-008：剪贴板文件项「打开文件所在位置」文件缺失提示
- **关联**：CLIP-005、P-02「点击打开文件所在位置」反馈要求 ｜ **优先级**：P1 ｜ **类型**：swift + 手工 ｜ **文件**：`QingyuTests/ClipboardListViewModelTests.swift` + 手工
- **步骤**：1) 复制一个文件并在剪贴板历史中保留该项；2) 删除或移走原文件；3) 点击行内文件夹图标、右键菜单「在 Finder 中显示」或详情栏「在 Finder 中显示」；4) 断言 `ClipboardListViewModel.revealInFinder` 在路径缺失（含 `filePath` 为空）时置起 error 变体 toast（文案 `toast.fileMissing`），路径存在时才调用 `NSWorkspace.selectFile`。
- **预期结果**：文件不存在时必弹出提示（「文件已不存在，可能已被移动或删除」），不再出现点击无任何反应；文件存在时正常在 Finder 中定位。

### 11.18 BUILD —— 构建脚本

#### BUILD-001：build_and_run.sh pgrep -x Qingyu
- **关联**：§10.7、D-106 ｜ **优先级**：P1 ｜ **类型**：脚本/静态 ｜ **文件**：`build_and_run.sh` 检查
- **步骤**：检查脚本 `pgrep -x` 目标为 `Qingyu`（原 `SnapVault`），`APP_PATH` 指向 `Qingyu.app`。
- **预期结果**：脚本进程名/产物名改为 Qingyu。

#### BUILD-002：scheme / target 名 Qingyu
- **关联**：§10.7、api §2.1、T-A ｜ **优先级**：P1 ｜ **类型**：脚本/手工 ｜ **文件**：pbxproj/scheme 检查
- **步骤**：断言 Xcode target/scheme、PRODUCT_NAME、module 名为 Qingyu；测试 target QingyuTests。
- **预期结果**：工程命名改为 Qingyu（Bundle ID 仍 com.freeabyss.qingyu，见 BRAND-001）。

### 11.19 ROBUST —— 健壮性整改

#### ROBUST-001：无 try! / as! / 强解 !（Apple 样板除外）
- **关联**：review M-6、design §22 ｜ **优先级**：P1 ｜ **类型**：静态/脚本 ｜ **文件**：源码 grep（可入 CI）
- **步骤**：grep 源码强制解包点：`try!`、`as!`、结尾 `!` 强解（`URL(string:)!`、`localEventMonitor!` 等），排除 IB/Storyboard 生成与 Apple 样板允许项。
- **预期结果**：CalculatorSource `try! NSRegularExpression`→预编译常量/`try?`；PreviewPanel `as!`→`as?`+guard；AppDelegate `localEventMonitor!`→可选绑定；ReleaseInfoService `URL(string:)!`→静态合法 URL。无新增强解。

#### ROBUST-002：整改后行为不回归
- **关联**：review M-6 ｜ **优先级**：P0 ｜ **类型**：swift ｜ **文件**：相关既有测试
- **步骤**：整改强制解包后运行相关单测（Calculator regex、ReleaseInfo URL、预览面板逻辑可测部分）。
- **预期结果**：改安全写法后功能行为不变，测试全绿。

### 11.20 ACC —— 无障碍

#### ACC-001：核心控件有 accessibilityLabel
- **关联**：FR-A11Y-1、FR-UI-A11Y、§9.8 ｜ **优先级**：P1 ｜ **类型**：手工（Accessibility Inspector）｜ **文件**：手工
- **步骤**：用 Accessibility Inspector 检查搜索框/结果项/按钮/开关/列表项。
- **预期结果**：均有可读 label；装饰性 SF Symbol `.accessibilityHidden(true)`。

#### ACC-002：VoiceOver 可读完核心流程
- **关联**：FR-A11Y-1/2、§9.8 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：开 VoiceOver 走搜索→选择→执行→关闭、剪贴板复制回、设置切换。
- **预期结果**：VoiceOver 朗读角色/状态/结果类型，流程可完成。

#### ACC-003：键盘遍历（Tab）
- **关联**：FR-A11Y-2、§9.8 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：仅用键盘 Tab 遍历各窗口交互元素。
- **预期结果**：核心操作可全键盘完成。

#### ACC-004：对比度 WCAG AA
- **关联**：§9.8、TOK-001 ｜ **优先级**：P2 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：明暗模式下检查文本/背景对比度。
- **预期结果**：满足 WCAG AA；尊重「增强对比度」「降低透明度」。

#### ACC-005：减弱动态效果 + 动态字体
- **关联**：§9.2.8、§9.8 ｜ **优先级**：P2 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：开启系统「减弱动态效果」与调大字体。
- **预期结果**：动画降级为无位移淡入淡出；body 字号跟随系统缩放（到 15pt）不截断。

### 11.21 I18N —— 中英双语

#### I18N-001：所有新字符串走 Localizable.xcstrings
- **关联**：FR-UI-I18N、§9.9 ｜ **优先级**：P1 ｜ **类型**：静态 + swift ｜ **文件**：xcstrings 检查 + 走查
- **步骤**：检查 v1.2 新增 UI 文案（命令栏 placeholder、设置新页、Onboarding 单屏、tooltip「v1.3 支持」等）均有中英条目，无硬编码。
- **预期结果**：新字符串本地化齐备，简中 + 英文。

#### I18N-002：长英文不截断
- **关联**：§9.9 ｜ **优先级**：P1 ｜ **类型**：手工 ｜ **文件**：手工
- **步骤**：切英文，观察设置/Onboarding/关于/权限页布局。
- **预期结果**：长英文（约中文 1.5–2×）不截断、不溢出。

#### I18N-003：日期/数字本地化
- **关联**：§9.9 ｜ **优先级**：P2 ｜ **类型**：swift + 手工 ｜ **文件**：走查
- **步骤**：检查剪贴板时间、存储占用、统计数字用 DateFormatter/NumberFormatter 走 locale。
- **预期结果**：日期/数字按 locale 格式化。

#### I18N-004：双语命令搜索回归
- **关联**：FR-CMD-9、L10N-004 ｜ **优先级**：P1 ｜ **类型**：swift ｜ **文件**：`SystemCommandSourceTests.swift`
- **步骤**：中文界面输入英文命令、英文界面输入中文命令。
- **预期结果**：均命中对应内置命令（回归保持）。

### 11.22 v1.2 追溯矩阵（P0 FR / AC → TC）

| FR / AC | 描述 | 覆盖 TC |
|---------|------|---------|
| FR-SEARCH-FILE-1~9 / US-012 / AC-FILE | 文件搜索接入 | SEARCH-F-001~009 |
| FR-SHOT-FULLSCREEN / US-013 / AC-FULLSCREEN | 全屏截图热键 | SHOT-FS-001~004 |
| FR-UI-ONBOARDING / P-06 / D-116 | Onboarding 单屏 | ONB-V2-001~008 |
| FR-ONBOARD-ACCESSIBILITY-ONDEMAND / AC-7 / D-104 | 辅助功能按需 | ONB-V2-005, PERM-OD-001~003 |
| FR-ONBOARD-19 / AC-6 | 重启不重弹 | ONB-V2-008 |
| FR-UI-DESIGN-TOKENS / D-118 | Design Token | TOK-001~006 |
| FR-UI-COMMAND-BAR / D-120/D-122 | 命令栏空态/切源 | SEARCH-E-001~005 |
| FR-UI-ABOUT-VERSION / FR-UI-36 / AC-VERSION / D-108 | 版本号一致 | BRAND-006, BRAND-007 |
| §2.0 / D-101/D-102 | 品牌改名 / Bundle ID | BRAND-001~007 |
| FR-DATA-EXPORT-BACKUP / db §8.4 / D-111 | 数据迁移 | DATA-001~005 |
| FR-PERM-APPLE-EVENTS / D-103 / AC-CMD-SANDBOX / AC-SIGN | 关 Sandbox + 签名公证 | DIST-001~006 |
| §10.5（移除 Sparkle） | 更新策略 | UPD-001~003 |
| §10.7 / D-106（死代码） | 死代码清理 | CODE-001~005 |
| design §2.5/§16 / M-1 | AppContainer DI | DI-001~003 |
| FR-UI-HOTKEYS / FR-ONBOARD-16 | 快捷键冲突检测 | SHORTCUT-001~004 |
| FR-UI-SETTINGS-WINDOW / P-03 | 设置新页 | SETNEW-001~005 |
| review M-6（强制解包） | 健壮性整改 | ROBUST-001~002 |
| FR-UI-A11Y / §9.8 / §7.14 | 无障碍 | ACC-001~005 |
| FR-UI-I18N / §9.9 | 国际化 | I18N-001~004 |
| §12.1 全 MVP 回归 | 回归 | REG-001~007 |
| review M-2（Token 迁移残留） | 硬编码看护 | TOK-006 |
| review M-3（文件搜索选型/性能） | 性能看护 | SEARCH-F-008 |
| review M-4（截图数统计落点） | 概览统计 | SETNEW-005 |
| review M-5（关 Sandbox 安全） | entitlements 最小化 | DIST-001, DIST-002 |

### 11.23 v1.2 P0 用例统计

| 指标 | 数值 |
|------|------|
| v1.2 新增 TC 总数 | 98 |
| 其中 P0 | 49 |
| 其中 P1 | 42 |
| 其中 P2 | 7 |
| P0 中含 swift 自动化成分（纯 swift 或 swift+手工/脚本混合） | 37 |
| P0 中脚本/静态可自动化（entitlements/版本三源/grep 等，多可入 CI） | 6 |
| P0 中纯手工 / E2E（系统权限/签名公证/真机截图等） | 6 |

> 注：多数 TC 为「swift + 手工」混合（swift 覆盖逻辑层，手工覆盖系统交互），上表按是否含 swift 自动化成分归类，故三类之和大于「纯手工」列。确切通过数在开发完成后于 report.md v1.2.0 节记录。各模块 TC 数：TOK6 / BRAND7 / DATA5 / DI3 / SEARCH-F9 / SEARCH-E5 / SHOT-FS4 / SHOT-UI5 / ONB-V2 8 / PERM-OD4 / CODE5 / DIST6 / UPD3 / SHORTCUT4 / SETNEW5 / REG7 / BUILD2 / ROBUST2 / ACC5 / I18N4 = 99。

---

## 12. 截图会话生命周期回归（下一阶段起）

> **背景**：截图统一会话上线后多次出现同一缺陷：进入截图状态后屏幕压暗，但点击、拖拽、Esc 全部无效，会话永不退出且反复触发会叠层。根因有二——`CaptureSessionController` 作为调用方局部变量且全部回调为 `weak`，函数返回即被 ARC 释放，叠层窗口被 `NSApp.windows` 持有而事件闭包的 self 已为 nil（"僵尸暗幕"）；叠加 borderless 窗口默认 `canBecomeKey == false`，Esc/⌘A 键盘事件不可达。修复见提交 `7e02195`。本节用例防止该类缺陷复发；自动化部分已纳入 `scripts/verify.sh` 必跑门禁。

### 12.1 自动化用例（提交前必跑：`./scripts/verify.sh`）

#### SHOT-LIFE-001：会话激活期自持有，结束即释放
- **关联**：Task 005/006 会话生命周期 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/CaptureSessionControllerTests.swift`（`testSessionStaysAliveWhileActiveAndReleasesOnFinish` / `testSessionStaysAliveWhileActiveAndReleasesOnCancel`）
- **步骤**：创建会话 → `start()` → 释放全部外部引用 → 断言会话仍存活 → `finish()`（及对称的 `cancel()`）→ 断言会话释放。
- **预期结果**：激活期间会话自持有存活，调用方是否持有不影响生命周期；finish/cancel 严格配对解除自持有。

#### SHOT-LIFE-002：调用方释放引用后叠层事件仍驱动会话（僵尸复现）
- **关联**：生产 bug 复现场景 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：同上（`testOverlayEventsStillDriveSessionAfterCallerDropsReference`）
- **步骤**：`start()` 后丢弃调用方全部强引用，从叠层窗口的 `onEvent` 上抛 mouseDown/mouseDragged/mouseUp。
- **预期结果**：会话仍收到事件并锁定区域目标（`onLocked` 触发）；事件链不得因会话提前释放而中断。

#### SHOT-LIFE-003：borderless 叠层窗口可成为 key/main 窗口
- **关联**：键盘事件可达性 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：同上（`testOverlayWindowCanBecomeKeyAndMain`）
- **预期结果**：`CaptureOverlayNSWindow.canBecomeKey` / `canBecomeMain` 均为 true，保证 Esc/⌘A 可达叠层视图。

#### SHOT-LIFE-004：放大镜取样在会话结束后不再回调
- **关联**：Task 011 放大镜 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/MagnifierStateTests.swift`（`testCancelledSourceDropsInFlightSample` / `testInFlightRequestsAreCoalescedToLatest`）
- **步骤**：注入可控的抓屏替身（阻塞第一次调用）→ 请求取样 → 立即 `cancel()` → 放行 → 等待 → 断言无回调；另在途期间连发三次请求，断言只保留首末两次。
- **预期结果**：取消后迟到的取样结果被丢弃，不回调到已关闭的叠层视图；快速移动指针时请求合并、不积压。放大镜取样跑在后台队列，取消不得依赖主线程时序。

#### SHOT-LIFE-005：控件探测在会话结束后不再回调
- **关联**：Task 012 窗口与控件识别 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/CandidateProbeSchedulerTests.swift`（`testCancelDropsInFlightResult` / `testRequestsAreCoalescedToLatest` / `testDisabledOptionsNeverInvokeProvider`）
- **步骤**：注入可控控件探测替身（阻塞第一次调用）→ 请求探测 → 立即 `cancel()` → 放行 → 等待 → 断言无回调；另在途期间连发三次请求，断言只保留首末两次；关闭开关时断言零调用。
- **预期结果**：取消后迟到的探测结果被丢弃，不回调到已关闭的叠层；快速移动指针时请求合并、不积压；控件探测关闭时不触碰辅助功能接口（未授权亦不弹窗、不阻断截图）。

#### SHOT-LIFE-006：区域选区「可微调态」进入与确认
- **关联**：Task 014/01 选区微调 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/CaptureSessionStateTests.swift`（`testRegionDragEntersAdjustingThenConfirmLocks` / `testNudgeMovesRegionInsideDisplay` / `testNudgeWithResizeGrowsSymmetrically` / `testNudgeClampsAtDisplayBoundsAndMinimumSize` / `testNudgeIsIgnoredOutsideAdjustingPhase` / `testSelectFullDisplayWorksFromAdjustingPhase`）、`QingyuTests/CaptureSessionControllerTests.swift`（`testDraggedEntersAdjustingThenConfirmDeliversRegionTarget` / `testNudgeSelectionEventAdjustsRegion`）
- **步骤**：拖拽圈选 → 松开 → 断言进入 `adjustingRegion` 且**未**交付目标 → 方向键 / `⇧`+方向键调整 → `Enter` → 断言交付区域目标。
- **预期结果**：松开不再自动截取；方向键每次移动 1 物理像素，`⇧` 沿轴对称伸缩且中心不变；越界贴屏幕边缘、缩到最小尺寸即停住；非可微调态忽略方向键；可微调态下 `⌘A` 仍可切整屏。窗口/整屏单击仍即时锁定。松开同时触发 `onRegionAdjustable`（见 SHOT-LIFE-007），但**抓屏仍推迟到确认时**。

#### SHOT-LIFE-007：区域草稿工具条（松开即出 / 不夺 key / 懒捕获）
- **关联**：Task 014/01 选区微调（产品决策 2026-10-17：框选松开即出工具条）｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionDraftToolbarTests.swift`（7 条）、`QingyuTests/CaptureSessionControllerTests.swift`（`testDragReleaseNotifiesRegionAdjustableOnce` / `testClickLockDoesNotNotifyRegionAdjustable` / `testNudgeNotifiesRegionAdjustableWithMovedRect` / `testApplyingPresetNotifiesRegionAdjustable` / `testRebuildEndsRegionAdjustable` / `testRegionAdjustableNotNotifiedAfterSessionEnds`）
- **步骤**：拖拽圈选 → 松开 → 断言立刻建出并**显示**工具条、位置贴选区下方居中、且捕获替身调用数为 0（未预捕获）；方向键微调 → 断言窗口实例不变、仅位置更新；断言草稿态 `becomesKeyOnlyIfNeeded == true`（已捕获态为 false）；点动作 → 断言此刻抓屏一次、动作走通（复制写入剪贴板）、工具条收起；捕获抛错 → 断言工具条收起而非留在「点了没反应」状态；选区作废（显示器拓扑变化重建叠层）→ 断言工具条收起但**不**结束会话；会话结束后 → 断言不再回调。
- **预期结果**：用户报告过的「框选成功后没有工具栏」不再复现；工具条**绝不夺 key**，否则方向键微调 / `Tab` 辅助线 / `Enter` 确认 / `P`·`⌘S` 预设全部失效；微调只挪位置不重建窗口（重建会闪）；抓屏推迟到点动作那一刻，微调后画面不过期；窗口宽度由内容 `fittingSize` 推导，全部动作按钮可见可点。

#### SHOT-LIFE-009：放大镜无暗色底板（拖拽期画面）
- **关联**：用户报告 2026-10-18「进入截图，拖拽时，还是有发暗的方块，应该去掉暗色方块」｜ **优先级**：P0 ｜ **类型**：XCTest（离屏渲染）｜ **文件**：`QingyuTests/ScreenshotOverlayAppearanceTests.swift`（`testMagnifierHasNoDarkPlateAroundTheSample` / `testMagnifierDoesNotDimWhenSelectionIsEntirelyOutsideSample` / `testMagnifierDimsOnlySlightlyOutsideSelection`）
- **步骤**：把 112 pt 放大镜离屏渲染到 `NSBitmapImageRep`，喂入纯白 14×14 取样位图（无遮罩、无网格），逐点读四条边缘带的亮度。
- **预期结果**：镜面**满幅**即取样画面本身 —— 四条边缘带亮度等于 255（留 78% 黑底板时约 56，用例直接失败）。遮罩只在「选区边界确实落在取样窗口内」时轻微压暗（≥180），与选区无交集时不遮罩。
- **手工**：拖拽时放大镜必须始终能读出光标周围的真实像素（含深色窗口上）；镜体只有一圈描边，**不得**出现任何「没有画面内容却可见的暗块」。

#### SHOT-LIFE-010：标注编辑器窗口尺寸（区域入口 = 选区）
- **关联**：用户报告 2026-10-18「拖拽完毕后，点击截图工具时，截图缩小了，应该保持不变」｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/AnnotationEditorWindowTests.swift`（`testRegionEditorWindowMatchesTheSelection` / `testPreviewEditorWindowKeepsItsComputedSize`）
- **步骤**：以 `presentationFrame = 选区矩形` 构造并 `present()` 标注编辑器，断言窗口 frame 与选区完全一致（尺寸与原点）；另以 `presentationFrame = nil`（预览入口）构造，断言窗口不小于 `680×480`。
- **预期结果**：区域截图进入标注时窗口与选区严丝合缝，截图按 1:1 呈现，**不得**被内容尺寸（`NSWindow.contentViewController` 赋值会改成内容的固有尺寸，而画布 `NSViewRepresentable` 没有固有尺寸、只有上下工具条有）挤成约 `312×132` 的窄条；预览入口窗口仍按 `computeWindowRect()` 开。

#### SHOT-LIFE-011：原地标注（点工具后除光标外画面无变化）
- **关联**：用户预期 2026-10-18（四条逐条给出 + 四张参考图）｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionAnnotationFlowTests.swift`（`testPickingAToolEntersInPlaceAnnotationWithoutEndingTheSession` / `testSwitchingToolsDoesNotRecaptureOrMoveTheToolbar` / `testFinishingAnnotatedCopyFlattensThenCopies`）、`QingyuTests/InPlaceAnnotationTests.swift`（8 条：局部坐标与钳制、进入标注前后逐点 alpha 不变、形状落在选区内、切工具不清空、每个工具独立光标、游标边界=选区、导出按像素缩放、空形状原样返回）
- **步骤**：草稿工具条上点任一标注工具 → 断言进入标注态、选区未变、**未**触发收尾闭包（会话继续）、只捕获一次、工具条 `becomesKeyOnlyIfNeeded` 仍为 true 且 frame 与进入前完全一致；再换另一个工具 → 断言只调用 `updateAnnotationTool`、不重新捕获、窗口实例与位置均不变；点「复制」→ 断言标注被合成进位图后临时画布收起、剪贴板拿到 PNG。
- **预期结果**：点工具之后**只有**「选中工具高亮 + 光标形状」两项变化；选区、选区外的压暗、工具条窗口一律不动。旧的「另开标注编辑窗」实现会移除选区外的压暗（用户原话：「拖拽区域外从暗色变成了常亮」），本用例会直接失败。光标只在选区内变化（选区外为箭头），导出时形状坐标按「选区点 → 图像像素」整体缩放（Retina 屏不换算会只画到左上四分之一）。

#### SHOT-LIFE-012：叠层重绘不叠加压暗
- **关联**：用户报告 2026-10-18「在选中区域外边有一层暗色的方块，位于左上角」｜ **优先级**：P0 ｜ **类型**：XCTest（离屏渲染）｜ **文件**：`QingyuTests/ScreenshotOverlayAppearanceTests.swift`（`testRedrawingDoesNotDeepenTheDimLayer`）
- **步骤**：在同一块缓存画布上连续 `cacheDisplay` 两次（第二次前把选区挪到别处），读原选区位置处的 alpha。
- **预期结果**：两次都必须是 0.30。此前 `draw` 直接 `dirtyRect.fill()` 铺 30% 黑，而叠层是半透明窗口、合成结果留在 backing store 里，凡被重绘过的矩形（旧窗口高亮 / 旧选区所在的左上角）会再叠一层，实测 alpha 0.514 —— 画面上就是一块边界笔直、比周围更黑的方块。现在每次重绘先 `bounds.fill(using: .copy)` 清成透明再铺一次。

#### SHOT-LIFE-013：原地标注期间叠层保持压暗（不隐藏、不结束会话）
- **关联**：用户预期 2026-10-18 第 2、4 条（「选中区域亮度恢复正常，周围依然是暗的」「选中区域之外没有变化」）｜ **优先级**：P0 ｜ **类型**：手工（需要真实屏幕录制权限）
- **步骤**：F1 进入截图 → 悬停窗口（默认选中 + 光标下方放大镜）→ 拖拽圈选（放大镜保留、选区内亮、周围暗）→ 松开（工具条出现）→ 点任一标注工具 → 在选区内拖动画一个图形 → 把指针移到选区外。
- **预期结果**：进入标注前后，选区外的压暗、选区边框、尺寸徽标**完全不变**；工具条留在原位，仅被选中的工具高亮；光标在选区内变成「十字准星 + 工具徽标」，移出选区恢复箭头；画出图形后不再触发任何全屏变化。`Esc` 退出标注回到可微调态（工具条取消高亮，会话继续），再 `Esc` 才取消截图。
- **已知限制**：标注期间的 `CGDisplayCreateImage` 在叠层仍上屏的情况下完成，实测选区未被暗幕污染（243.66 vs 基线 243.13），但**放大镜与工具条必须先在调用前收走**（放大镜会让选区亮度掉到 215）。

#### SHOT-LIFE-014：区域工具条每个按钮首次点击即生效（且仍不夺 key）
- **关联**：用户报告 2026-10-18「工具栏除了复制图片、贴到屏幕，其他工具栏都不能使用」｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionDraftToolbarTests.swift`（`testEveryToolbarButtonFiresOnFirstClickWhileWindowStaysNonKey`）
- **步骤**：建立草稿工具条 → 遍历全部 17 个按钮（复制 / 保存 / 贴图 / 13 个标注工具 / 关闭）→ 断言每个按钮 `acceptsFirstMouse(for:) == true`；再逐个走 `mouseDown`（期间用 `NSApp.postEvent` 预置抬起事件，复现真实点击的「按下 → 追踪 → 抬起」）→ 断言动作队列与按钮顺序逐项相等 → 断言窗口全程不是 key。
- **预期结果**：非 key 窗口的**第一次**点击就进入按钮追踪并触发 action，不需要「先点一下激活窗口、再点一下执行」。根因是 SwiftUI `Button` 在非 key 窗口里只把点击当作激活窗口吃掉（日志里只有 `acceptsFirstMouse asked`、没有任何动作）；区域工具条又**必须**保持非 key（键盘留在叠层上，方向键微调 / `Tab` / `Enter` / `P`·`⌘S` 才能用）。因此工具条内容改为 AppKit `RegionToolbarView` + 覆写 `acceptsFirstMouse` 的 `NSButton`，两条要求才能同时成立。

#### SHOT-LIFE-015：局部重绘不得叠出更暗的竖带
- **关联**：用户报告 2026-10-18「还是有暗色区域」（其后上传的截图里有一条贯穿全屏高度、连菜单栏都覆盖的竖直接缝，接缝左侧亮度恰为右侧的 0.7 倍）｜ **优先级**：P0 ｜ **类型**：XCTest（离屏渲染）｜ **文件**：`QingyuTests/ScreenshotOverlayAppearanceTests.swift`（`testPartialRedrawDoesNotDeepenTheDimLayer`）
- **步骤**：整屏渲染一次后，只把中间一条 40 pt 竖带标记为待重绘并单独 `cacheDisplay`，读该竖带内与带外的 alpha。
- **预期结果**：带内外的 alpha 必须相等（都是 0.30）。修复前压暗的合成结果留在 backing store 里，**被重绘两次的那条竖带会更黑**，画面上就是一条边界笔直、贯穿全屏的暗色区域（用户报告的现象）；现在每次都先 `bounds.fill(using: .copy)` 清成透明，局部重绘与整屏重绘结果一致。

#### SHOT-LIFE-016：真实叠层经协议进入标注并在选区内落出矩形
- **关联**：用户报告 2026-10-18「工具栏的工具不起作用。例如选中方形后，无法画出方形」｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionAnnotationFlowTests.swift`（`testConcreteOverlayStartsAnnotationThroughProtocolAndAcceptsDrawing`）
- **步骤**：用真实 `CaptureOverlayWindowController`（800×600 虚拟显示器）以**协议类型** `CaptureOverlayWindow` 调用 `beginAnnotation(image:regionGlobal:tool:.rectangle,style:)`，断言返回 true、`overlay.isAnnotating == true`；再构造 leftMouseDown/Dragged/Up 三个事件直接交给内容视图的鼠标方法，断言 `annotationShapes` 里落下一个矩形；同时断言内容视图 `acceptsFirstMouse(for:) == true`。
- **预期结果**：协议派发必须到达真实叠层（不能落到扩展默认实现的 false）。此前 `CaptureOverlayWindowController.beginAnnotation` 写成 `-> Void`，与协议要求的 `-> Bool` 不一致，Swift 静默采用默认实现：会话置 `isAnnotating = true`、日志照常打印「In-place annotation started」，但内容视图 `annotationSession` 始终为 nil、所有落笔被忽略，用户看到的就是「选中方形后一笔也画不出来」。首次点击也必须能落笔（工具条短暂成为 key 时不再被「激活窗口」吃掉）。

#### SHOT-LIFE-017：局部重绘必须把旧选区的挖空一起重算
- **关联**：用户报告 2026-10-18「在选中区域外边有一层暗色的方块」「还是有暗色区域」｜ **优先级**：P0 ｜ **类型**：XCTest（离屏渲染）｜ **文件**：`QingyuTests/ScreenshotOverlayAppearanceTests.swift`（`testPartialRedrawRefreshesHolesFromPreviousRegion`）
- **步骤**：先整屏渲染（选区在中央，中心为透明挖空），把选区挪到左上角，然后**只**对中间一条 40 pt 竖带调用 `cacheDisplay`；读取旧选区中心的 alpha。
- **预期结果**：旧选区中心必须变成 0.30（被重新压暗）。只清 AppKit 给的 dirtyRect 时，不在这次重绘范围内的旧挖空会一直保持透明；等它应当压暗时就成了一块边界笔直的亮/暗区域。现在 `draw` 先 `resetClip()` 再整屏清空重算，且选区/高亮 frame 变化自身就触发整屏重绘。

#### SHOT-LIFE-018：样式面板按工具类型展示，工具条保持单行
- **关联**：用户需求 2026-10-19「只有点击工具栏中的工具时，才出现颜色和线条粗细的选项；颜色和粗细放在下方」｜ **优先级**：P1 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionDraftToolbarTests.swift`（`testStylePaletteIsContextualToTheSelectedTool`）、`QingyuTests/RegionAnnotationFlowTests.swift`（`testPickingAToolEntersInPlaceAnnotationWithoutEndingTheSession`）
- **步骤**：断言工具条在选中工具前后高度一致（始终单行）；分别构造 `.line` / `.coloredBrush` / `.sizeOnlyBrush` / `.text` 四种形态的 `RegionStylePaletteView`，断言颜色 / 粗细 / 大小 / 背景色按钮的存在性；点线工具颜色第 3 项与大小第 3 项，断言 `AnnotationStyle` 更新并通过 `onStyleChange` 发出；真实标注流程中点工具后断言样式面板视图存在、形态为 `.line`，改颜色后宿主收到新 style。
- **预期结果**：草稿态没有样式面板；点工具后工具条位置与高度都不变，按钮下方出现**该工具适用**的面板 —— 线工具：颜色 + 粗细；荧光笔/马克笔：颜色 + 大小；橡皮擦/马赛克/模糊：只有大小（面板更矮）；文字/序号/提示框：文字颜色 + 背景色 + 字体 + 字号。色块为 16pt 小方块；线工具粗细用「不同粗细的线」图标、笔刷大小用「不同大小的圆点」图标，不再出现 S/M/L 文字；颜色行带自定义颜色与屏幕取色器入口。

#### SHOT-LIFE-019：圆点笔刷（直径/单击/轨迹/橡皮）
- **关联**：用户需求 2026-10-19「高亮笔、马克笔、橡皮擦、高斯模糊，选中之后出现圆点，支持圆点大小，通过圆点涂抹而不是框选」｜ **优先级**：P1 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/InPlaceAnnotationTests.swift`（`testBrushDiameterMapsThreeSizes` / `testBrushSingleClickLeavesADot` / `testBlurBrushRecordsStrokeInsteadOfRect` / `testEraserBrushDeletesShapesAlongTheStroke`）、`QingyuTests/AnnotationHitTestTests.swift`（单点圆点可命中、铅笔单点不可命中）
- **步骤**：断言三档直径 14/24/40；荧光笔单击一次 → 形状只有 1 个采样点；高斯模糊拖拽 → 记录为带轨迹点的形状而不是矩形；画一个矩形后用橡皮擦在起点按下 → 命中标注被删除；马克笔/模糊属于笔刷/自由手绘工具。
- **预期结果**：笔刷工具不再要求拖出矩形；光标是与实际笔刷等大的圆圈；单击留下圆点；橡皮沿轨迹擦除；笔刷命中按笔刷半径放宽。

#### SHOT-LIFE-020：原地文字输入保留落笔工具与样式
- **关联**：用户需求 2026-10-19「文字、提示框，在光标位置处直接输入，不要弹窗」｜ **优先级**：P1 ｜ **类型**：XCTest + 手工 ｜ **文件**：`QingyuTests/InPlaceAnnotationTests.swift`（`testAppendTextUsesExplicitToolAndStyle`）
- **步骤**：在选区上以文字工具落点 → 断言落点处出现输入框（不是 NSAlert）→ 输入后回车；输入期间切到别的工具再提交；再以提示框工具重复一次。
- **预期结果**：输入框直接出现在光标落点、跟随当前颜色/字号；回车提交、Esc 取消、点框外提交；提交的文字保留**落笔那一刻**的工具与样式，不会因输入期间切工具而串色。

#### SHOT-LIFE-021：放大镜边界只描边不压暗
- **关联**：用户报告 2026-10-19「暗色的区域在拖拽过程中，以及拖拽结束后，光标移到圈选区域时，会出现」｜ **优先级**：P0 ｜ **类型**：XCTest（离屏渲染）｜ **文件**：`QingyuTests/ScreenshotOverlayAppearanceTests.swift`（`testMagnifierMarksBoundaryWithoutDimmingContent`）
- **步骤**：给纯白取样位图设置一个横跨镜面的选区遮罩，分别读取选区内/外两侧的亮度；同时在真实会话里拖拽结束后把鼠标移回选区。
- **预期结果**：遮罩只画一深一浅两条边界描边，选区内外都保持 255（不得再出现 0.18 黑填充）；拖拽结束/进入标注后放大镜隐藏，后续鼠标移动不再弹出，用户不会再看到跟着光标的暗色区域。

#### SHOT-LIFE-022：工具条分组（左侧工具 / 右侧动作 / 中间分隔）
- **关联**：用户需求 2026-10-19「工具栏分组，把复制、保存、贴图、关闭放到右侧；其余放左侧，中间用｜隔开」｜ **优先级**：P1 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionDraftToolbarTests.swift`（`testEveryToolbarButtonFiresOnFirstClickWhileWindowStaysNonKey`）
- **步骤**：建立区域工具条 → 按顺序取按钮 → 断言动作顺序为全部标注工具 + 复制/保存/贴图/关闭；断言最后一个工具按钮的 `maxX` 小于第一个动作按钮的 `minX`（动作全部在工具右侧），两者之间留出分隔线宽度。
- **预期结果**：左侧是全部工具，右侧是复制/保存/贴图/关闭；中间有竖向分隔线；不改变任何按钮首次点击即生效的行为。

#### SHOT-LIFE-023：文字/序号/提示框的文字色与背景色（输入框透明）
- **关联**：用户需求 2026-10-19「文字、序号、提示框要有背景色和文字颜色选项，默认红色、背景色默认透明」「输入的时候输入框是透明的」｜ **优先级**：P1 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/InPlaceAnnotationTests.swift`（`testTextBackgroundDefaultsToClearAndCanBeFilled`）、`QingyuTests/RegionAnnotationFlowTests.swift`（`testInlineTextAppearsAtCursorAndCommitsOnReturn`）
- **步骤**：断言 `AnnotationStyle()` 默认 `color == .red`、`backgroundColor == .clear`；用灰色源图分别以透明/黄色背景合成一条文字标注，统计“黄色像素”数量；打开原地文字输入框后断言 `drawsBackground == false`。
- **预期结果**：默认红字透明底；设置黄色背景后文字下方铺满黄色；输入框本身透明（不遮挡截图），文字仍按所选颜色显示。

#### SHOT-LIFE-024：样式面板贴住选中工具按钮，并可随换工具移动
- **关联**：用户需求 2026-10-19「工具栏参考如图所示，颜色和粗细放在下方」「选中工具后要高亮该工具栏」「选中之后可以切换别的工具栏」｜ **优先级**：P1 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionAnnotationFlowTests.swift`（`testPickingAToolEntersInPlaceAnnotationWithoutEndingTheSession` / `testSwitchingToolsMovesHighlightAndStylePalette`）
- **步骤**：进入标注后取样式面板窗口与工具条窗口，断言面板 `minX` 等于工具条 `minX + 矩形按钮.minX`、面板 `maxY` 等于按钮 `minY - 6`（贴在按钮正下方）；随后切到橡皮擦 → 断言面板形态变为 `.sizeOnlyBrush`、没有颜色按钮、有大小按钮，橡皮擦按钮高亮（背景 alpha > 0.1）、矩形的旧高亮已撤掉。
- **预期结果**：颜色/粗细确实在选中工具**下方**的独立小窗里；选中的工具按钮有主题色高亮；换工具时高亮跟着走、面板换形态并重新贴到新按钮下方，工具条本身不移动。

#### SHOT-LIFE-025：自定义颜色/取色器、大小图标、文字字体字号、去掉折线
- **关联**：用户需求 2026-10-19「颜色做的小一点，支持取色器，可以自定义颜色」「左起第四个工具去掉」「不要用 SML 表示大小，改成不同大小的图标」「文字支持字体、字号大小的选中」｜ **优先级**：P1 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionDraftToolbarTests.swift`（`testStylePaletteIsContextualToTheSelectedTool`）、`QingyuTests/InPlaceAnnotationTests.swift`（`testCustomColorOverridesPresetAndToolbarExcludesPolyline`）
- **步骤**：断言线工具面板有自定义颜色与取色器按钮，且粗细按钮带图标（不是 S/M/L 标题）；断言文字面板有字体按钮与字号按钮，点第 2 个字体、第 3 个字号后 `AnnotationStyle` 分别更新；断言 `AnnotationTool.toolbarTools` 不含 `.polyline` 且数量比 `allCases` 少 1；给 `style.customColor` 设置带 alpha 的颜色后断言 `nsColor` 使用自定义色并保留 alpha。
- **预期结果**：色块缩小为小方块；颜色可自定义（系统颜色面板含不透明度）或用屏幕取色器拾取；大小用线条/圆点图标表达；文字可选字体与字号；区域工具条不再出现折线工具。

#### SHOT-LIFE-026：标注态捕获失败必须有用户可见反馈
- **关联**：用户反馈截图动作失败后工具条悄悄消失、无任何说明 ｜ **优先级**：P0 ｜ **类型**：XCTest ｜ **文件**：`QingyuTests/RegionAnnotationFlowTests.swift`（`testAnnotatedActionFailureReportsThroughOnCaptureFailure` / `testDraftAnnotationFailureReportsThroughOnCaptureFailure`）
- **步骤**：给工具条设置失败回调并传入会抛错的 annotationCapture，分别驱动标注态复制动作与进入原地标注；断言回调恰好触发一次、工具条收起；生产路径中该回调接到 ScreenshotWindowController.handleCaptureError，走与普通捕获失败一致的弹窗与命令条恢复，且用户取消时不弹窗。
- **预期结果**：标注后点复制、保存、贴图失败时不再静默消失；进入标注时捕获失败同样有反馈；草稿路径仍由 performCapture 弹窗，不重复弹窗；未设置回调的测试宿主保持原有仅记日志行为。
#### SHOT-LIFE-008：真实交互冒烟
- **优先级**：P0 ｜ **类型**：手工
- **时机**：发版前，以及任何截图链路（叠层、会话、完成协调器）改动之后。
- **步骤**：F1 或菜单「截图」进入截图状态，依次验证：**只有指针所在屏压暗**（把指针移到另一块屏，暗幕随之迁移、原屏恢复正常）；悬停窗口出现高亮框；单击截取窗口；拖拽圈选时**放大镜固定大小、跟在光标右下角**（右下空间不足时翻到左上角），拖拽不再出现随选区增大的变暗方块，且**放大镜内始终是真实画面**（满幅、无暗色底板）；**松开即出工具条**，且此时方向键仍能微调选区、工具条跟着走；点工具条「复制」后剪贴板有图（懒捕获在点击时发生）；点标注工具后**标注窗与选区严丝合缝、截图不缩小**；`⌘A` 截当前屏；悬停菜单栏/桌面空白出现整屏提示框且单击截全屏；`Esc` 随时退出；连续多次触发后取消不残留暗幕。
- **预期结果**：以上全部可用；任何一步无响应即为本节回归缺陷复发。

### 12.3 必跑门禁

- 每次代码修改完毕、提交之前运行 `./scripts/verify.sh`，失败必须修复后提交；该要求已写入根目录 `AGENTS.md`「测试门禁」。门禁四步：
  1. `git diff --check`（空白错误 / 冲突标记）；
  2. `Localizable.xcstrings` JSON 有效性检查 —— 文件不进测试包编译，无效 JSON 也能让测试全绿（第 44 轮尾逗号教训）；
  3. **测试文件登记检查** —— `QingyuTests/` 下每个 `.swift` 都必须出现在 `Qingyu.xcodeproj` 的 Sources 阶段，否则直接失败（防「孤儿文件」：文件在仓库里、测试全绿，用例却一条也没跑过；已发生过两次，共 33 条用例长期未执行）；
  4. 全量单元测试 `QingyuTests`。

---
