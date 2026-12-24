---
slug: background
title: Project background
role: project background
updated: "2026-12-21T17:01:01"
---

# Project background

## 项目定位

**Open Sidenotes** 是一款面向 macOS（14.0+）的轻量级、本地优先（Local-First）悬浮侧边栏 Markdown 笔记应用。核心使命是提供极低摩擦的即时记录体验：**随时呼出、直接输入、自动落盘、用完即隐**，让笔记工具退居幕后而非成为新的负担。

核心产品原则沉淀在 [[notes-first-product-focus]] 中：始终以「笔记」作为唯一主模式，优雅极简优于功能堆砌。

## 核心目标

- **零摩擦即时捕获**：通过屏幕边缘悬停、自定义全局快捷键（默认 `⌘⌃Space`）、`opensidenotes://` URL Scheme 与菜单栏快捷操作（如「Append Clipboard to Today」），在任意工作上下文中瞬间记录想法。
- **所见即所得且不破坏源码**：基于 `swift-markdown` AST 的统一实时 Markdown 编辑器（[[unified-ast-markdown-editor]]），既提供杂志感的实时排版，又保持 100% 纯文本 Markdown 可编辑性与可移植性。
- **数据完全归用户所有**：每篇笔记都是带 YAML Front Matter 的普通 `.md` 文件，图片以相对路径存放在 `assets/` 下（[[local-first-markdown-storage]]、[[portable-local-markdown-images]]），天然兼容 Obsidian、VS Code、Git、iCloud 与各类 AI Coding Agent 的并发编辑。
- **克制的视觉体验**：采用「Editorial Minimalism（编辑极简主义）」设计语言（[[editorial-minimalism-design-system]]），提供暖纸浅色与低眩光炭黑深色模式，减少视觉噪音。

## 明确非目标（Non-Goals）

- **不做重型任务/项目管理工具**：不将独立待办清单或任务看板重新引入主流程（已于 2026-02 移除独立 Todo 模块）。
- **不做多工作区 / 内置 AI 对话助手**：已于 2026-03 主动剥离多会话 AI Chat 工作区，避免稀释笔记优先焦点（详见 [[notes-first-product-focus]]）。
- **不做云端锁定或私有数据库存储**：不引入专有数据库封装笔记正文，不强绑账号体系或云服务。
- **不针对 Mac App Store 沙盒妥协核心能力**：当前以非沙盒架构通过 GitHub Releases 直接分发 DMG（[[non-sandbox-macos-panel-architecture]]）。

## 目标用户与使用场景（低置信度 / 待确认）

> 以下画像基于现有 README、设计文档与自动化能力推断，具体对外定位与分发重点待项目维护者确认：

- **主要人群**：macOS 开发者、重度键盘用户与知识工作者，习惯使用 Markdown、纯文本文件库（如 Obsidian / Git / Agent 工作流）管理个人知识。
- **高频场景**：阅读文档或写代码时侧边速记、每日待办与流水账（`⌘D` Daily Note）、通过 Raycast / Alfred / Shortcuts 自动追加灵感片段、与外部编辑器双向协作。
