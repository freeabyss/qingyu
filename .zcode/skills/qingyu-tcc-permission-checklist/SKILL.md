---
name: qingyu-tcc-permission-checklist
description: 清羽（Qingyu）TCC 权限相关代码改动前中后的检查清单。改动屏幕录制、完全磁盘访问（FDA）、辅助功能等权限的探测/授权判定、引导窗按钮、tccutil 清理、授权后重启逻辑时使用。触发词：「权限」「授权」「TCC」「屏幕录制」「完全磁盘访问 / FDA」「tccutil」「授权后重启」「重新启动清羽」。
---

# 清羽 TCC 权限改动检查清单

> 目标：改权限相关代码时不再踩已经踩过的坑。本清单的教训全部来自真实用户报告
> 与一次当天回退（`0594a94` → `9f54180`）：直觉做法（「FDA 也照屏幕录制那样在
> 重启前清一下授权条目」）恰恰是错的，而且原因不查证据看不出来。

## 适用 / 不适用

**适用**：改动 `Qingyu/Services/Permissions/` 下的探测或授权判定、任何 `tccutil`
调用、权限引导窗的文案与按钮、`AppRelauncher` 重启链路、
`ScreenRecordingGrantWatch`/`Monitor`，或新增一种系统权限类型。

**不适用**：权限窗纯样式调整；发布流程（用 `qingyu-release` skill）；测试登记
门禁与版本规则（AGENTS.md 已有硬性规定，本清单只引用不重复）。

## 改动前：先确认适用哪组 TCC 事实

权限行为因权限类型而异，**不能把一个权限的修复照搬到另一个**（`0594a94` 的教训）：

| 事实 | 屏幕录制 | 完全磁盘访问（FDA） | 来源 |
|---|---|---|---|
| 运行中进程能否立刻读到新授权 | 能：`CGPreflightScreenCaptureAccess()` 即时翻转 | 不能：无预检接口，探测本身就是真实访问，翻转后仍可能读旧值 | `9f54180`、PERM-OD-006 |
| 重启前 `tccutil reset` 是否安全 | 有条件安全（见坑 2） | **不安全，禁止自动清理** | `0594a94` → `9f54180` |
| 系统会不会主动弹授权窗/登记 | macOS 15+ 不弹也不登记：`CGRequestScreenCaptureAccess()` 是 no-op，必须真抓一次屏 | 被拒的真实 `open` 会促发登记（macOS 13–15；**macOS 26 未核实**） | PERM-OD-004、`0594a94` |

改动前扫一遍已验证结论的出处：

- `docs/test/cases.md` 11.11 节 PERM-OD-004/005/006（含已知残留风险与手工 E2E 步骤）
- 代码注释：`Qingyu/Services/Permissions/PermissionService.swift` 的
  `ScreenRecordingRecovery`、`FullDiskAccessProbeIO`；`Qingyu/App/AppDelegate.swift`
  的 `AppRelauncher`（v1–v3 演进史）与 `ScreenRecordingGrantWatch`
- 项目记忆 `qingyu-signing-and-tcc-reset`：用户实际安装的是**正式签名**副本
  （Team `454XB348PX`，非 ad-hoc）；`tccutil reset` 按 bundle id 清、不分签名

## 改动中：四条已踩过的坑

1. **不要信进程内缓存的授权状态**。用户可能已在系统设置里翻转开关，运行中的
   进程仍读到旧值。凡按「当前是否已授权」做决策（如重启前是否清理
   TCC 条目），必须在**点击那一刻**重新读取
   （`ScreenRecordingRecovery.shouldResetTCCBeforeRelaunch` 的调用契约，最早由
   `f8e5d03` 为屏幕录制的授权条目清理定下，`0594a94` 曾照抄到 FDA、`9f54180`
   撤销）。注意该契约**只对屏幕录制可靠**：它有预检接口，运行中的进程立刻能
   读到新授权；FDA 没有预检接口，点击时重读也可能读不到刚授予的授权——重读
   不足以保证安全，这才是 FDA 不做自动清理的根本原因（`9f54180`）。
2. **`tccutil reset` 按 bundle id 清，会连带误删正式签名副本的有效授权**。
   屏幕录制的清理仅在 `!isCurrentlyAuthorized && isAdhoc` 同时成立时执行
   （`f8e5d03` 起）；FDA 一律不做自动清理——失效条目只是系统设置列表里的观感
   问题，不值得误删代价（`9f54180`）。注意：`ScreenshotWindowController.swift`
   里屏幕录制旧清理路径至今仍有连带误删的副作用，动它之前先和负责人确认。
3. **macOS 15+ 屏幕录制「申请」既不弹窗也不登记**。只调
   `CGRequestScreenCaptureAccess()` 是 no-op（tccd 日志
   `does not allow prompting; returning denied`）；必须走
   `ScreenRecordingConsentFlow`：申请一次 → 真抓一次屏 → 等人回应，等待预算
   ≥ 15 s，保证任何时刻用户只面对一个授权窗。新增权限类型时先实测系统会不会
   主动弹窗/登记，不要假设。
4. **重启必须走 `AppRelauncher.relaunch()`**，不要手写 `NSWorkspace.openApplication`
   或裸 `open`：v1/v2 两代失败（0.4.212、0.4.216 用户报告「授权后没有重启」）
   证明启动注册与旧实例退出并跑有竞态。v3 形态 = 脱离 shell
   （`sleep 1.2 && exec open -n`，等退干净才拉起）+ `isRelaunchScheduled`
   一次性 guard 防双开。系统「退出并重新打开」路径由 `ScreenRecordingGrantMonitor`
   兜底，**两个条件缺一不可**：授权翻转 + 真有退出请求——只看翻转会误杀进行中
   的截图会话，只看退出会把普通 ⌘Q 也错误重启（`41d6394`）。**已知残留风险
   （未验证、待用户决定）**：自重启兜底假设系统「退出并重新打开」之后不会自己
   拉起应用（依据是用户机器 macOS 26.6 上的一次日志观测）。若某些机器上系统会
   正常重新打开，系统拉起一次、脱离 shell `open -n` 再拉起一次，就会同时跑两个
   实例；应用目前没有按自身 bundle id 的单实例保护（复核 2026-12-17：源码中
   `runningApplications`/`NSRunningApplication` 的使用均针对其他应用，无自身
   实例检查）。是否加固（如启动前先确认没有实例在跑）待用户决定，仓库暂无
   对应改动。

## 改动后：验证与同步

1. **自动化**：新决策逻辑落单测并登记进 `QingyuTests` 目标（登记是 AGENTS.md
   硬门禁）。时序/决策写成纯逻辑注入测试，单测绝不触真实 TCC——范式参考
   `ScreenRecordingGrantWatchTests`（10 条，`41d6394`）。`./scripts/verify.sh` 全绿。
2. **系统侧行为必须请用户手工验证**（agent shell 本身没有辅助功能/屏幕录制
   权限，无法代验）：按 cases.md 对应条目的「手工 E2E」一步步来——PERM-OD-005
   （重启兜底）、PERM-OD-006（FDA 登记）。复位用
   `tccutil reset ScreenCapture com.freeabyss.qingyu`。
3. **日志取证**（用户报告「还是不行」时先拿证据再改代码，`41d6394` 的定性就靠它）：

   ```bash
   /usr/bin/log show --last 10m --predicate 'process == "tccd"' --info | grep -i com.freeabyss.qingyu
   # FDA 登记查询（需在已授权 FDA 的终端里执行）：
   sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
     'SELECT client, auth_value FROM access WHERE service="kTCCServiceSystemPolicyAllFiles";'
   ```

   注意 zsh 里内置 `log` 会遮蔽 `/usr/bin/log`，务必写全路径。
4. **对外文档同步点**（权限能力或文案变化时，`54ee997` 先例）：`README.md` 与
   `README.zh-CN.md` 的权限清单、`docs/guides/privacy.md` 与 `privacy.zh-CN.md`、
   `website/qingyu.html`；对内 `docs/guides/changelog.md` 与 `docs/test/cases.md`
   的 PERM-OD 条目。

## 常见坑速查

- 「授权后提示重启、点了重启没起来」：先分清是本应用按钮路径（`AppRelauncher`
  管）还是系统 quit AppleEvent 路径（GrantWatch 管），用统一日志确认哪条链路
  没走通，不要直接改重启代码。
- 「授权后出现两个清羽」：先查统一日志确认是系统拉起还是脱离 shell 拉起，
  再决定是否处理双开：
  `/usr/bin/log show --last 10m --predicate 'process == "Qingyu"' --info`
  （zsh 里内置 `log` 会遮蔽 `/usr/bin/log`，务必写全路径）。
- FDA 列表里有失效旧条目：**现状就是不做自动清理**（原因见坑 2），需要时用户
  手动 `tccutil reset AllFiles com.freeabyss.qingyu`（代价：连同有效授权一起清，
  需重新授权）。
- macOS 26 上 FDA 的「被拒登记」与「被拒访问不弹系统窗」**未独立核实**
  （PERM-OD-006 已标注）：在这两个点附近写新逻辑时按未验证对待，先请用户实测。
