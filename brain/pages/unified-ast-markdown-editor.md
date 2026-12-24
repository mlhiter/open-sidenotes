---
id: unified-ast-markdown-editor
title: "基于 swift-markdown AST 重构为单一 NSTextView 实时 Markdown 编辑器"
category: decision
status: active
tags: [editor, markdown, appkit]
created: "2026-12-21T17:01:48"
updated: "2026-12-21T17:01:48"
---

<!-- compiled_truth -->
## 决策结论

放弃早期的「多块拆分编辑器」（已删除 `BlockEditor`、`TextBlockEditor`、`CodeBlockEditor`、`BlockParser`、`ContentBlock`、`MarkdownEditor`、`MarkdownConverter`），重构为基于 **`swift-markdown` AST + 单一 `NSTextView`（`NoteTextView`）** 的统一实时 Markdown 编辑器。

## 放弃旧架构的原因

- **多块拆分导致体验割裂**：将普通文本与围栏代码块拆成多个独立编辑控件，引发跨块选区/复制困难、滚动跳动、输入区抖动、`⌘F` 全文查找高亮无法跨块同步等问题。
- **正则解析脆弱**：面对嵌套语法、代码块内的 `#` 符号、Emoji / 多字节 UTF-16 字符时容易出现偏移错位与误着色。

## 核心技术不变量（不可轻易破坏）

1. **绝不改写底层纯文本**：`applyLiveMarkdownStyling` 仅在 `NSTextStorage` 上原地 `setAttributes`，绝不增删字符；确保撤销/重做栈、光标选区、滚动位置和磁盘 `.md` 内容 100% 忠实于源码。
2. **精确坐标映射（`MarkdownSourceMapper`）**：`swift-markdown` 产出的是 1-based `(line, UTF-8 byte column)`，必须经由 `MarkdownSourceMapper` 转换为精确的 UTF-16 `NSRange`，防止含中文与 Emoji 时越界或样式错位。
3. **严格保护 IME 组合态**：凡 `textView.hasMarkedText() == true` 期间，禁止触发重渲染或同步覆盖文本，防止打断中文/日文输入法选词。
4. **搜索高亮与样式解耦**：`⌘F` 匹配高亮通过 `NSLayoutManager` 临时属性（`addTemporaryAttribute`）叠加，不污染文本属性和撤销栈；替换操作通过 `applyUndoableEdit` 走标准 `shouldChangeText` / `didChangeText` 链路保证可撤销。
5. **非文本视觉元素自绘**：围栏代码块卡片与一键复制按钮、引用竖线、分割线与本地图片缩略图（[[portable-local-markdown-images]]）在 `NoteTextView` 内绘制，保留单一文本流。
6. **大文档节流与高亮缓存**：代码高亮按 `(language, code, isDark)` 缓存（上限 200 条）；超过 12,000 UTF-16 字符的文档渲染防抖由 `25ms` 升至 `120ms`。
7. **纯逻辑抽离可测**：回车列表/引用续行、Tab/Shift-Tab 缩进、任务切换、选中文本粘贴 URL 自动生成 Markdown 链接、UTF-16 查找均沉淀在无 UI 依赖的 `MarkdownEditingActions` 中，便于单元测试覆盖。


## Timeline

- time: 2026-12-21T17:01:48
  kind: decision
  summary: "Created this page: 基于 swift-markdown AST 重构为单一 NSTextView 实时 Markdown 编辑器"
  source: code / checklist / changelog.json
  affects: [unified-ast-markdown-editor]

- time: 2026-12-21T17:01:48
  kind: decision
  summary: "记录从多块拆分编辑器迁移到 swift-markdown 统一实时编辑器的决策与核心不变量"
  source: "MarkdownRenderer.swift, NoteImageView.swift, UnifiedMarkdownEditor.swift"
  affects: [unified-ast-markdown-editor]
