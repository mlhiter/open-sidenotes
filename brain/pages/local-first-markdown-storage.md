---
id: local-first-markdown-storage
title: "纯本地 Markdown + YAML Front Matter 存储与外部目录热同步机制"
category: decision
status: active
tags: [storage, sync, reliability]
created: "2026-12-21T17:01:48"
updated: "2026-12-21T17:01:49"
---

<!-- compiled_truth -->
## 决策结论

全部笔记以标准 `.md` 纯文本文件存储在用户可选的本地目录（默认 `~/Documents/OpenSidenotes`），使用 YAML Front Matter 保存轻量元数据，并通过 `DirectoryWatcher` 支持与外部编辑器实时双向同步。

## 关键实现约定

- **Front Matter 编码加固**：字段包含 `title`、`id`、`createdAt`、`updatedAt` 以及可选的 `pinned: true`。`title` 使用 JSON 字符串编解码（`encodeFrontMatterString` / `decodeFrontMatterString`），避免标题包含冒号 `:`、引号或特殊字符时破坏 YAML 往返解析。
- **双向内存索引（`NSLock` 保护）**：`FileStorageService` 维护 `noteFileIndex: [UUID: URL]` 与 `fileOwnerIndex: [URL: UUID]`，避免每次保存/重命名/删除全目录扫描，同时解决同名笔记和快速重命名产生重复文件的问题（自动递增 `Name 1.md` 后缀并在改名成功后清理旧文件）。
- **外部新建文件身份稳定**：对于外部工具直接放入目录且没有 Front Matter 的纯 `.md` 文件，`stableUUID(for:)` 基于标准化文件名做确定性哈希生成 UUID v5 风格标识，确保多次重载不会丢失选中状态或最近记录。
- **写盘去重与同步兜底**：
  - 编辑时采用 `0.9s` 防抖异步落盘，标题去首尾空白 + 正文 `\r\n` 归一化后若无实质变更则跳过磁盘写入。
  - 在切笔记、隐藏窗口、切换目录、应用退出（`applicationWillTerminate`）前，统一发送 `.flushActiveNoteDraft` 执行 `saveNoteImmediately` 同步原子落盘，消除草稿丢失与保存顺序竞态。
- **防误删策略**：常规存储目录删除优先调用 `FileManager.trashItem` 移入 macOS 废纸篓；仅在不支持废纸篓的卷或测试临时目录（`volatileStorageDirectory`）回退直接删除。
- **外部热同步与冲突保护**：`DirectoryWatcher`（`DispatchSource` `O_EVTONLY` + `0.25s` 防抖）感知目录变动；`FileStorageService` 提供 `0.45s` 内部写盘宽限期（`isWithinInternalWriteGraceWindow`）忽略自身回弹；若当前笔记存在未落盘本地草稿（`saveTask != nil`），`ContentView` 暂停覆盖编辑器缓冲区，保护用户输入。
- **统一全文索引**：`NoteStore` 在内存中统一维护 `searchIndex`（取消早期 2400 字截断）和 `allTags`（经 `MarkdownRenderer.extractTags` 跳过代码块与链接），使抽屉与 Quick Open 共享同一套排序与上下文摘要片段逻辑。


## Timeline

- time: 2026-12-21T17:01:48
  kind: decision
  summary: "Created this page: 纯本地 Markdown + YAML Front Matter 存储与外部目录热同步机制"
  source: FileStorageService.swift / NoteStore.swift / DirectoryWatcher.swift
  affects: [local-first-markdown-storage]

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "记录本地 .md 存储格式、索引、去重兜底及外部热同步的边界规则"
  source: "FileStorageService.swift, NoteStore.swift, DirectoryWatcher.swift, ContentView.swift"
  affects: [local-first-markdown-storage]
