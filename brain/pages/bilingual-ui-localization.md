---
id: bilingual-ui-localization
title: "中英文实时界面切换（默认英文）"
category: decision
status: active
tags: [i18n, ui, settings]
created: "2026-12-23T15:53:57"
updated: "2026-12-23T15:53:57"
---

<!-- compiled_truth -->
## 决策内容

Open Sidenotes 界面支持 **English（默认）** 与 **简体中文（`zh-Hans`）** 实时切换，配置持久化于 `ShortcutSettings.shared.appLanguage`（`UserDefaults` 键 `appLanguage`），在「Settings → Appearance & Language」中一键切换并立即生效，无需重启应用。

## 实现边界

- **统一本地化工具（`AppLocalization.swift`）**：通过 `AppLanguage` 与 `L10n` 提供双语文案、相对时间、字数统计与笔记计数格式化，配合 [[editorial-minimalism-design-system]] 消除此前界面英文与更新日志中文混杂的问题。
- **SwiftUI 与 AppKit 同步**：SwiftUI 视图通过 `@ObservedObject ShortcutSettings.shared` 自动刷新；AppKit 组件（顶部菜单栏 `NSStatusItem`、右键菜单、快捷键录制器、`NoteTextView` 复制按钮）通过 `.languageChanged` 通知与实时读取 `appLanguage` 同步更新。
- **更新日志兼容**：保留 `ChangelogEdition.dateLabel(isLatest:)` 原签名与 `changelog.json` 单一事实来源（[[changelog-single-source-of-truth]]），并新增 `dateLabel(isLatest:language:)` 及变更类型标签本地化映射（`新增/优化/修复` ↔ `New/Improved/Fix`）。


## Timeline

- time: 2026-12-23T15:53:57
  kind: decision
  summary: "Created this page: 中英文实时界面切换（默认英文）"
  source: "user request + AppLocalization.swift / ShortcutSettings.swift"
  affects: [bilingual-ui-localization]

- time: 2026-12-23T15:53:57
  kind: decision
  summary: "确立全应用英文默认、支持在设置中实时切换简体中文的双语界面架构"
  source: "user request + AppLocalization.swift / SettingsView.swift / open_sidenotesApp.swift"
  affects: [bilingual-ui-localization]
