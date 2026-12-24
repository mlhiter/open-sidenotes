---
id: portable-local-markdown-images
title: "基于 assets/ 相对路径的便携式 Markdown 本地图片方案"
category: decision
status: active
tags: [images, markdown, security]
created: "2026-12-21T17:01:49"
updated: "2026-12-21T17:01:49"
---

<!-- compiled_truth -->
## 决策结论

粘贴（`⌘V`）或拖入图片时，不采用内嵌二进制附件或 Base64，而是将图片校验后原子写入当前笔记目录下的 `assets/<UUID>.<ext>`，并在正文中插入标准相对路径语法 `![Image](assets/<filename>)`，确保笔记在任何外部 Markdown 工具中完全可移植（配合 [[local-first-markdown-storage]] 与 [[unified-ast-markdown-editor]]）。

## 关键边界与防护规则

1. **严格目录沙箱与防符号链接穿越**：
   - `NoteImages.fileURL(for:)` 仅接受 `assets/` 下的单层文件名（禁止 `/`、`.`、`..`）。
   - 同时检查 `assets/` 目录和目标文件本身均不能是 symlink，且必须是普通文件（`isRegularFile`），防止恶意 Markdown 诱导读取目录外敏感文件。
2. **图片内容真实性校验**：落盘前通过 `ImageIO` (`CGImageSourceCreateWithData`) 验证其 UTI 符合 `.image` 且可解码缩略图，拒绝伪造后缀或损坏数据；多文件批量导入失败时回滚已写入的临时文件。
3. **防止从 Finder 粘贴非图片文件误导入图标（commit `460d915`）**：macOS 从 Finder 复制普通文件时剪贴板会附带 `.tiff` 文件图标；`hasImportableImages` 与 `importImages` 必须先检查文件 URL 列表，若存在文件 URL 则仅接受其中的图片文件，绝不回退读取 Finder 附带的 TIFF 图标数据。
4. **跳过行内代码**：图片引用匹配正则会先吞掉 `` `...` `` 行内代码，避免 Markdown 示例语法被误渲染成缩略图。
5. **非破坏性内联预览与 Lightbox**：通过 `NSLayoutManager` 布局留白在图片链接行下方异步渲染缩略图（最大 1200px），不改变文本字符索引，保留完整撤销/重做，并支持点击打开大图 Lightbox（接入 [[overlay-escape-priority-routing]]）。


## Timeline

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "Created this page: 基于 assets/ 相对路径的便携式 Markdown 本地图片方案"
  source: "git log (ea58165, 460d915) / NoteImages.swift"
  affects: [portable-local-markdown-images]

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "记录本地图片落盘格式、安全边界与 Finder 粘贴防护规则"
  source: "NoteImages.swift, NoteImageView.swift, UnifiedMarkdownEditor.swift"
  affects: [portable-local-markdown-images]
