---
id: non-sandbox-macos-panel-architecture
title: "非沙盒原生 AppKit 架构与 GitHub Releases 双架构 DMG 分发"
category: decision
status: active
tags: [macos, distribution, architecture]
created: "2026-12-21T17:01:49"
updated: "2026-12-23T16:49:40"
---

<!-- compiled_truth -->
## 决策结论

Open Sidenotes 显式关闭 macOS App Sandbox（`com.apple.security.app-sandbox = false`），采用原生 AppKit + Carbon 热键实现系统级侧边栏交互，并通过 GitHub Releases 直接分发 `arm64` / `x86_64` 双架构 DMG 与应用内更新下载。

## 为什么选择非沙盒

- **全局事件监听**：屏幕边缘触发（`NSEvent.addGlobalMonitorForEvents(.mouseMoved)`）与点击外部自动收起（`.leftMouseDown`）需要无障碍级全局指针感知。
- **任意本地目录自由读写与热监听**：用户可直接指向 Obsidian 库、Git 仓库或 iCloud 目录（[[local-first-markdown-storage]]），无需反复受限或管理复杂的 Security-Scoped Bookmarks 失效问题。
- **Carbon 全局热键**：`ShortcutManager` 通过 `RegisterEventHotKey` 直接注册系统级呼出快捷键，无第三方依赖。

## 窗口几何与多屏行为约束

- 悬浮面板基于无边框 `KeyableWindow`（`level = .floating`，`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`），并配合 1x1 隐形 `dummyWindow` 辅助窗口栈管理。
- 呼出时动态检测鼠标所在 `NSScreen`，支持左/右侧停靠（`EdgeDockSide`）、内侧 7px 拖拽把手无级调宽（`340...760px`，双击复位 `440px`）、Pin 固定（`⌘⇧P`）以及关闭边缘触发仅保留快捷键模式。
- **多屏拼接边防误触策略（整边禁用）**：鼠标贴边自动呼出仅在**外侧物理边缘**生效；只要屏幕在停靠侧与另一块屏幕存在纵向重叠相邻（含高低错位拼屏），整条共享拼接边禁用鼠标触发，避免跨屏移动光标时误弹。快捷键与菜单栏触发仍跟随光标当前所在屏；若该屏停靠侧为共享拼接边，呼出与隐藏改用原地淡入淡出而非屏幕外滑入滑出，防止动画短暂溢出到隔壁屏幕。

## 分发与更新权衡

- **无 Mac App Store 上架资格**：非沙盒决定了当前仅通过 GitHub Releases 独立分发。
- **当前为 ad-hoc 签名**：`release.yml` 使用 `codesign --deep --force --sign -` 打包 `open-sidenotes-arm64.dmg` 与 `open-sidenotes-x86_64.dmg`，首次打开需参考 `INSTALL.txt` 处理 Gatekeeper；后续若需更平滑的安装体验，可考虑引入 Apple Developer ID 签名与公证。
- **应用内更新体验**：`GitHubUpdateService` 每日自动（或手动）拉取 `/releases/latest`，执行完整 Semver（含预发布版本）比较，按本机架构自动挑选对应 DMG，并支持应用内流式下载、实时进度条、取消与一键打开安装包。


## Timeline

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "Created this page: 非沙盒原生 AppKit 架构与 GitHub Releases 双架构 DMG 分发"
  source: open_sidenotes.entitlements / SideNotesWindowController.swift / release.yml / GitHubUpdateService.swift
  affects: [non-sandbox-macos-panel-architecture]

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "记录关闭 App Sandbox 的原因、多屏窗口能力以及双架构 DMG 更新分发权衡"
  source: "open_sidenotes.entitlements, ShortcutManager.swift, GitHubUpdateService.swift, release.yml"
  affects: [non-sandbox-macos-panel-architecture]

- time: 2026-12-23T16:49:40
  kind: decision
  summary: "确立多屏拼接边整边禁用鼠标边缘呼出策略，并在拼接边改用原地淡入淡出避免跨屏动画溢出"
  source: "SideNotesWindowController.swift, SettingsView.swift, 用户讨论决策"
  affects: [non-sandbox-macos-panel-architecture]
