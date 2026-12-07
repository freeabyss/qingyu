# Changelog

All notable changes to Qingyu (清羽) are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Public downloads are published on
[GitHub Releases](https://github.com/freeabyss/qingyu/releases).

## [Unreleased]

### Added

- **System Settings panes are searchable from the command bar.** Until now the
  only entry point was a single "Open System Settings" command that landed on
  the app's front page. Every pane in the System Settings sidebar (Displays,
  General, Wi-Fi, Battery, Keyboard …) and the General sub-pages (Software
  Update, Storage, Language & Region, Date & Time, Sharing, Time Machine,
  Login Items …) is now a command of its own: search it by Chinese or English
  name, pinyin or initials ("displays", "显示器", "xianshiqi", "xsq") and press
  ⏎ to jump straight to that pane. A trailing "设置" / "settings" is tolerated
  ("显示器设置", "display settings") without making the bare query "设置" recall
  every pane. Rows are labelled "System Settings" so a bare "General" is
  distinguishable from the app's own General Settings page. Built-in
  commands keep their Enter target when they share a name with a pane
  ("lock screen" still runs the lock command first); the one visible
  reordering is 外观, where the pane's exact name now outranks the
  Toggle Appearance command that merely aliases it.
- **Panes follow what the machine actually has.** The catalog is filtered
  against the settings extensions installed on disk, so a pane that a newer
  macOS removed or renamed never shows up as a dead result (Screen Saver was
  folded into Wallpaper on macOS 26; "General" uses a different identifier on
  macOS 13–15 than on 26). On macOS 12 and earlier there is no System Settings
  app and the pane entries are simply not offered.

### Changed

- **Qingyu now asks the system for Full Disk Access instead of only checking
  it.** The FDA probe used `isReadableFile` (an `access`/`stat` check), which
  never goes through tccd's authorization path — the system never learned that
  Qingyu wanted protected files, so Qingyu never appeared in 系统设置 → 隐私与
  安全性 → 完全磁盘访问 and could only be added by hand. The probe now performs
  a real read-only `open()` of a solely-FDA-protected file (the system TCC
  database) and closes it immediately, with no content read and no polling
  (still only a couple of times per launch). When access is denied, that denial
  is what registers Qingyu in the FDA list (toggle off) — established behavior
  on macOS 13–15; **on macOS 26 this registration is not independently
  verified**, so guidance copy in both the launch dialog and Settings now reads
  "switch Qingyu on if it appears in the list; otherwise add it via + with the
  app path shown underneath" (manual add stays as the fallback in both
  outcomes; the app path is now also shown in Settings). A denied open shows no
  system dialog (macOS 13–15), so the app's own guidance window remains the
  only authorization surface. The app performs no automatic TCC cleanup: the
  「重新启动清羽」button just relaunches, because `tccutil reset AllFiles
  <bundleID>` matches by bundle ID and would also wipe the valid grant of a
  properly signed copy sharing that ID, while the still-running process may
  read a freshly flipped grant as unauthorized (FDA has no preflight API) and
  clearing on that basis would delete what the user just granted. Stale
  per-build entries in ad-hoc dev builds are a cosmetic issue only.
- **Onboarding wizard removed.** First launch now goes straight into the full
  experience (settings defaults already match what the wizard wrote); permission
  guidance is carried by the Full Disk Access launch dialog, the
  screen-recording recovery dialog at the screenshot entry, and the Settings
  permissions section. The wizard code is retained behind
  `FeatureGate.onboardingEnabled = false` and returns by flipping the flag
  (its UI tests skip while disabled).
- **Reversed the four action icons on the capture toolbar's right side.**
  Order is now 关闭 / 贴图 / 保存 / 复制 (previously 复制 / 保存 / 贴图 / 关闭).
- **Pinyin substring matching now aligns to syllable starts.** Typing a plain
  English word no longer recalls unrelated Chinese entries: "anti" used to
  surface every 剪贴板 command because it sits mid-string inside
  j·anti·eban (剪贴板); a pinyin-contains hit now requires the query to start
  at a syllable's first letter ("tieban" / "ban" still match). Prefix and
  initials matching are unchanged.

### Fixed

- **Granting Screen Recording in System Settings no longer kills the app
  forever.** When the toggle in 隐私与安全性 → 屏幕录制 is switched on, macOS
  shows its own「退出并重新打开」dialog and quits the app on confirm — but never
  reopens it. Unified-log forensics (macOS 26.6, 2026-12-07 13:56:34) show the
  quit AppleEvent from System Settings followed by zero LaunchServices launch
  attempts for the next 36 minutes, while a relaunch initiated by the app's own
  「重新启动清羽」button seconds earlier worked fine (v3 detached shell). The fix
  closes the gap from inside the app: a 0.5 s monitor watches
  `CGPreflightScreenCaptureAccess()` and stamps the moment the authorization
  flips from denied to granted; if a quit request lands within 5 s of that flip
  (`applicationShouldTerminate`), the app spawns its proven detached
  `sleep && open -n` shell before letting the quit proceed, so the app comes
  back regardless of who asked it to quit. The two-condition design keeps the
  screenshot consent-dialog path safe (granting there flips the same flag but
  never quits the app — no self-relaunch, no killed capture session), and plain
  ⌘Q stays a plain quit. Revoking the permission never triggers a relaunch.

## [0.4.217] - 2026-11-21

### Added

- **Content size on every clipboard history entry.** Rows and the detail
  pane now show a human-readable size for all content types (previously
  images and files only): text counts UTF-8 bytes, rich text sums its
  RTF+HTML resources (falling back to the plain-text size when resources
  are gone), images report the original file size, and files the recorded
  size — formatted with the system unit style (「12 KB」「1.4 MB」).
- **Copying an entry bumps it to the top of the history**, exactly like
  re-copying the content: the record's sort key is refreshed on every copy
  path (history window ⏎/⌘C, detail pane, command bar), pinned entries
  still float first, and the original first-copied timestamp is preserved.
- **Mouse-adjustable selection after drawing a region.** Once a capture region
  is selected it can now be fine-tuned with the mouse Snipaste-style: drag
  inside to move it, drag any edge or corner (8pt hit bands with visible
  white handles and resize cursors) to resize it — clamped to the display,
  never below the minimum size — and press outside it to redraw. An
  accidental outside click (or a too-small redraw) restores the previous
  region instead of discarding it; arrow-key nudging and Enter confirmation
  continue to work unchanged.

### Changed

- **Real Liquid Glass on macOS 26.** Every surface (clipboard history,
  command bar, settings, onboarding) previously sat under a near-opaque
  tint that covered the system material entirely (α 0.78–0.90 — the panel
  read as a flat dark rectangle, not glass). macOS 26+ now uses the system
  Liquid Glass (`NSGlassEffectView`) with a subtle brand tint, and older
  systems fall back to a rebalanced translucent material. A new
  verification tool (`--uitest-capture-live-png`, real composited pixels)
  closed the blind spot that let the flat look pass review.
- **Full Disk Access instead of per-folder permission prompts.** Qingyu no
  longer triggers macOS's separate "access Desktop / Documents / Downloads"
  dialogs: the file-search index simply does not scan those folders until
  Full Disk Access is granted (one grant replaces every folder prompt and
  also silences the screenshot-save-to-Desktop prompt). A one-per-version
  launch guidance dialog (open System Settings → relaunch, mirroring the
  screen-recording flow) and a new permissions row in Settings explain and
  route to the Full Disk Access pane; status is probed via the standard
  TCC-db readability heuristic since no system query API exists.

### Fixed

- **App relaunch after permission grant / language change.** Clicking
  「重新启动清羽」(or changing the interface language) quit the app but the
  new instance sometimes never appeared. Two failure generations were
  eliminated: terminating inside `NSWorkspace.openApplication`'s completion
  handler (interrupting LaunchServices registration and swallowing errors),
  then racing `open(1)` against our own termination. Relaunch now hands the
  job to a fully detached shell (`sleep > termination grace, then
  open -n`) — the new instance is only launched after the old one has
  fully exited, so the two phases can no longer overlap. Spawning the shell
  itself is the only remaining failure mode, and in that case the app stays
  alive instead of quitting into nothing.
- **Clipboard window "disabled by default" with a dead enable button.** When the
  clipboard-history window was opened before the built-in plugins were
  registered (e.g. via hotkey during first-run onboarding), the window fell
  into the disabled page and the「开启」button did nothing:
  `isPluginEnabled` reports `false` for plugins that were never registered
  (not their default), and `enablePlugin` is a silent no-op against an
  unregistered id — so the button could never recover, while recording kept
  running and the usage figure kept climbing. The window's `show()` (and the
  view-model factory) now call `registerBuiltInPlugins()` first, matching the
  settings window and the command-bar factory.

### Added

- **Automated release pipeline.** `.github/workflows/release.yml` builds a
  universal binary, signs and notarizes it, packages a `.dmg`, and uploads it to
  a GitHub Release when a `v*` tag is pushed (or via manual dispatch).
- **Local packaging script.** `scripts/package-release.sh` (also exposed as
  `./scripts/install.sh package`) produces a notarized universal `.dmg` and can
  upload it with `gh`.
- **Installer self-cleanup.** After the app is installed under `/Applications`,
  the first launch moves a downloaded `Qingyu-*.dmg` from `~/Downloads` /
  `~/Desktop` to the Trash (recoverable), at most once per version.
- **First real-device screenshot.** `assets/product/command-bar.png` (the
  `⌥ Space` command bar) is wired into the READMEs and the product page.
- **Three more interface languages: 繁體中文, 日本語, Français.** The app now ships
  five languages (简体中文 / 繁體中文 / English / 日本語 / Français). The string
  catalog is fully populated for each — 819 translated entries apiece, no
  untranslated or placeholder-mismatched strings — and the language picker lists
  every language **in its own script**, so it reads the same no matter which
  interface language you are currently in.

### Changed

- **Distribution is now a universal-binary `.dmg`.** The minimum system
  requirement is lowered from macOS 13 Ventura to **macOS 12 Monterey**, and the
  release binary now contains both `arm64` (Apple Silicon) and `x86_64` (Intel)
  slices. `LaunchAtLoginService` degrades gracefully on macOS 12, where
  `SMAppService` is unavailable. Until Developer ID credentials are available,
  releases are **ad-hoc signed and not notarized** (built with
  `./scripts/package-release.sh --adhoc`); the first launch must be approved
  under **System Settings → Privacy & Security**.
- **Marketing copy.** The "没有账号，没有云同步，没有埋点" slogan is replaced by
  the simpler "无需账号" / "No account required" across the README and website.
- **Switching the interface language now restarts the app for you.** `AppleLanguages`
  is only read by `Bundle` when the process starts, so the language cannot change
  under a running app. Instead of the old "restart required" alert — which asked
  you to do the work and explain the mechanism to yourself — picking a language now
  relaunches Qingyu immediately in that language. Nothing else about your setup
  changes across the relaunch, and re-picking the language you are already using
  does not restart anything.

### Fixed

- **Clipboard history is on by default for everyone, including when you skip
  onboarding.** The "Skip Setup" path used to write `clipboard.enabled = false`
  on the way out — the opposite of its own intent, since the clipboard is a
  feature the product ships **on** by default. Skipping the wizard now means
  "leave my settings alone": it persists your hotkey and the onboarding-completed
  flag and touches nothing else. Users who skipped setup previously and want
  clipboard history back can enable it in **Settings → Clipboard**.
- **Hardcoded Chinese text is gone from the interface.** Built-in command names,
  settings-search routes, keyword-launch titles, feedback-email subjects and
  bodies, and the default cancel button of confirmation dialogs were still
  Chinese-only literals in code, so they stayed Chinese in every language. They
  now resolve through the string catalog. Command and settings search keeps both
  the Chinese and English names as **matching aliases**, so searching "截图" from
  an English interface (or "screenshot" from a Chinese one) still works.
- **Clipboard "Show in Finder" no longer fails silently.** When a file or folder
  copied earlier has since been moved or deleted, the row icon, the context menu
  item, the detail-pane button and the preview sheet now report it with an error
  toast ("文件已不存在，可能已被移动或删除" / "File or folder no longer exists…")
  instead of doing nothing. The toast auto-dismisses after a short delay.

### Changed

- **Product rename: 青鸟 Qingniao → 清羽 Qingyu.** App display name, module,
  Xcode project/targets/scheme, source directories, data directory
  (`~/Library/Application Support/Qingyu/`), Bundle Identifier
  (`com.freeabyss.qingyu`), feedback address (`qingyu_freeabyss@163.com`), GitHub
  repository (`freeabyss/qingyu`), website, docs, and scripts are updated.
  Launch-time migration still moves an existing `Qingniao/` (or older
  `Assistant/`) data directory into `Qingyu/` and renames the Core Data store.

## [1.2.1] - 2026-08-11

Patch release fixing two first-run onboarding bugs that blocked all app entry
points for new users (issue #7).

### Fixed

- **All feature entry points no longer redirect to onboarding.** Removed the
  onboarding gate that hijacked the search / clipboard / screenshot / settings /
  about menu items and forced the onboarding window back on screen whenever setup
  was incomplete. Entry points now route to their own panels; onboarding shows
  only on first launch or when explicitly opened from the menu.
- **Onboarding footer buttons are always visible.** The first-run view's fixed
  520pt height clipped the "开始使用" / "跳过设置" buttons out of the viewport on
  the default and enlarged font sizes. The middle content is now wrapped in a
  `ScrollView` with the header and footer pinned, so the buttons stay reachable
  at any font size and in both appearances.
- Closing the onboarding window (including the title-bar close button) now clears
  its reference, so it cannot be resurrected as a zombie window; re-opening it
  from the menu no longer changes the completed state.
- Full-experience service startup (clipboard monitor, cleanup, global shortcuts)
  is now idempotent, so completing onboarding a second time via the menu does not
  double-start them.

### Added

- A "欢迎向导" menu item that re-opens the onboarding guide without resetting
  completion state.
- XCUITest infrastructure: a `QingyuUITests` target, DEBUG-only launch-argument
  hooks (`--uitest-reset-onboarding`, `--uitest-mock-screen-recording-*`,
  `--uitest-trigger`, `--uitest-data-dir`, `--uitest-large-text`,
  `--uitest-skip-shortcuts` / `--uitest-skip-screenshot-capture`), and
  `accessibilityIdentifier` on key onboarding, menu, command-bar, clipboard and
  settings controls. 22 UI test cases (TC-UI-001~022) are implemented and
  compile; running them is gated behind a one-time macOS UI automation
  authorization in System Settings.

## [1.2.0] - 2026-07-06

Public release of **Qingyu (清羽)** — a full product review and brand rename from the
earlier SnapVault/Assistant MVP.

### Added

- File search across `~/Desktop`, `~/Documents`, and `~/Downloads` in the command bar
  (open with `⏎`, reveal in Finder with `⌘R`, copy path with `⌘C`).
- Full-screen screenshot hotkey `⌃⌥⌘3`.
- Single-screen onboarding with per-permission, on-demand requests.
- `⌘1`–`⌘6` source switching in the command bar (all / apps / commands / clipboard / files / settings).
- "Clear all data" and "Open data folder" actions in Settings.
- Jade design system (color / radius / spacing / font / shadow / material tokens) and a
  unified Jade component library.
- Redesigned 11-page settings center.
- New shortcuts: `⌥⌘C` (clipboard history) and `⌥⌘,` (settings).
- `AppContainer` dependency-injection container and dedicated window controllers.

### Changed

- Brand name is now **Qingyu (清羽)**; project renamed SnapVault → Qingyu.
- Default screenshot directory changed to `~/Desktop`.
- Region / window screenshot hotkeys changed to `⇧⌃⌘4` / `⇧⌃⌘5`.
- Accessibility permission is now requested on demand instead of during onboarding.
- UI fully migrated to Jade design tokens.

### Fixed

- Refactored `AppDelegate` from 955 lines down to ~150 by extracting window controllers.
- Removed force-unwraps in favor of safe unwrapping.
- Version number unified to `1.2.0` across all three sources (Info.plist / project / about page).
- Restarting the app no longer re-triggers onboarding.
- Hotkey conflict detection with in-line warnings in Settings.
- Consolidated duplicate clipboard, search, and toast implementations.

### Removed

- App Sandbox (now distributed via Developer ID signing + notarization).
- Sparkle auto-update placeholder.
- OCR (deferred to a future V2.x release).
- Dead code: `UnifiedSearch*`, `MenuBarView`, `UnitConverterSource`, GRDB `ContentRepository`.
- Screenshot blur tool (deferred to v1.3).

### Security

- With the sandbox disabled, the `apple-events` entitlement is enabled to support the
  14 whitelisted built-in commands.

## [1.1.0] - 2026-07-03

### Fixed

- Resolved an onboarding deadlock when requesting Screen Recording permission
  (now uses `CGRequestScreenCaptureAccess`).
- Added a "Skip setup" entry point to onboarding.

## [1.0.1] - 2026-07-02

### Fixed

- Removed the "Cannot launch the update program" alert shown on startup.

## [1.0.0] - 2026-07-02

### Added

- MVP release: menu bar app, `⌥Space` search, clipboard history (text / rich text / image / file),
  screenshot capture with mosaic annotation, 14 whitelisted built-in commands,
  calculator / unit conversion, settings center, and an onboarding wizard.

---

## Early drafts

### 0.1.0-mvp — Public beta preparation (superseded by 1.0.0)

- Added menu bar app shell with Spotlight-style unified search entry.
- Added application launch search for standard macOS app directories.
- Added local clipboard history for text, rich text, images, and Finder file references.
- Added clipboard history management with search, type filter, pinning, delete, clear-all, retention, and storage usage.
- Added region, full-screen, and window screenshot capture with preview toolbar.
- Added lightweight screenshot annotation tools: rectangle, arrow, text, mosaic, undo, and redo.
- Added safe built-in command source with confirmation for medium-risk actions.
- Added calculator and unit conversion search results.
- Added onboarding, permission gate, settings, language selection, privacy policy, feedback email, about page, and update link.
