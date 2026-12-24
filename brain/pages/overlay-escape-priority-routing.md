---
id: overlay-escape-priority-routing
title: "浮层优先的 Escape 键分层路由机制（WorkspaceOverlayCoordinator）"
category: concept
status: active
tags: [ux, keyboard, window]
created: "2026-12-21T17:01:49"
updated: "2026-12-23T20:15:11"
---

<!-- compiled_truth -->
## 核心概念

在悬浮侧边面板应用中，`Esc` 承担「收起整个主窗口」的快捷职责；但当工作区内部打开了抽屉、搜索标签联想、搜索栏、斜杠菜单或图片预览时，用户按 `Esc` 的真实意图是关闭最上层浮层而非隐藏整个应用。

`WorkspaceOverlayCoordinator` 作为 `@MainActor` 单例集中追踪当前活跃的瞬态浮层，由 `SideNotesWindowController.handleLocalKeyDown` 在拦截裸 `Esc`（`keyCode == 53` 且无修饰键）时优先询问：

1. 若 `WorkspaceOverlayCoordinator.shared.handleEscape()` 返回 `true`：仅关闭最高优先级浮层并消费该按键事件。
2. 若返回 `false`（无活跃浮层）：才执行 `hideWindow()` 并触发草稿同步落盘。

## 固定优先级栈（由高到低）

1. `.imagePreview`（图片放大 Lightbox）
2. `.languageSelector`（代码块语言选择器）
3. `.slashMenu`（`/` 斜杠命令菜单）
4. `.quickOpen`（`⌘J` 快速打开面板）
5. `.tagPicker`（侧栏搜索框输入 `#` 触发的窗内毛玻璃标签联想浮层——采用窗内浮层而非系统 `NSPopover`，避免弹出窗超出 `window.frame` 误触自动隐藏）
6. `.drawer`（笔记列表侧滑抽屉）
7. `.findBar`（`⌘F` 笔记内查找替换栏）

## 维护约束

- 任何新增的工作区瞬态浮层都必须向 `WorkspaceOverlayCoordinator` 注册打开/关闭回调，并在 `.onDisappear` 时显式反注册（`setActive(..., active: false)`），防止残留幽灵状态导致主窗口无法按 `Esc` 隐藏。


## Timeline

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "Created this page: 浮层优先的 Escape 键分层路由机制（WorkspaceOverlayCoordinator）"
  source: WorkspaceOverlayCoordinator.swift / SideNotesWindowController.swift
  affects: [overlay-escape-priority-routing]

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "记录工作区瞬态浮层的 Esc 消解优先级与接入约定"
  source: "WorkspaceOverlayCoordinator.swift, SideNotesWindowController.swift"
  affects: [overlay-escape-priority-routing]

- time: 2026-12-23T16:57:57
  kind: decision
  summary: "新增 .tagPicker 侧栏标签选择器浮层优先级，避免窄屏下按 Esc 误关抽屉或主面板"
  source: WorkspaceOverlayCoordinator.swift / NoteListDrawer.swift
  affects: [overlay-escape-priority-routing]

- time: 2026-12-23T20:15:11
  kind: decision
  summary: "更新 .tagPicker 语义：侧栏取消独立标签筛选栏，改为搜索框输入 # 触发的毛玻璃标签联想浮层"
  source: NoteListDrawer.swift / WorkspaceOverlayCoordinator.swift
  affects: [overlay-escape-priority-routing]
