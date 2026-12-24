---
slug: architecture
title: System architecture
role: system architecture
updated: "2026-12-21T17:01:01"
---

# System architecture

Open Sidenotes 采用 **SwiftUI + AppKit 混合原生架构**：外层工作区布局、抽屉、设置与浮层使用 SwiftUI 声明式构建；核心侧边悬浮窗口管理、全局热键与实时 Markdown 文本编辑器直接下沉至 AppKit / Carbon，以保证 macOS 桌面级响应速度与精细交互控制。

## 系统分层总览

```mermaid
graph TD
    subgraph Entry["应用入口与系统集成"]
        App["open_sidenotesApp / AppDelegate"]
        MenuBar["NSStatusItem 菜单栏"]
        URLScheme["AppURLAction / Router (opensidenotes://)"]
        HotKey["ShortcutManager (Carbon HotKey)"]
        WinCtrl["SideNotesWindowController (多屏悬浮面板)"]
    end

    subgraph UI["SwiftUI 工作区与浮层"]
        Content["ContentView (草稿调度 / 自动保存 / 快捷键)"]
        EditorView["NoteEditorView + FindReplaceBar"]
        Drawer["NoteListDrawer (#tag / 置顶 / 搜索)"]
        QuickOpen["QuickOpenOverlay (⌘J)"]
        SubWin["Settings / Onboarding / Changelog 独立窗口"]
        OverlayCoord["WorkspaceOverlayCoordinator (Esc 优先栈)"]
    end

    subgraph EditorEngine["统一实时 Markdown 编辑器"]
        Wrapper["UnifiedMarkdownEditor (NSViewRepresentable)"]
        TextView["NoteTextView (NSTextView 子类)"]
        Renderer["MarkdownRenderer (swift-markdown AST + HighlighterSwift)"]
        Actions["MarkdownEditingActions (续行 / 缩进 / Todo / 链接粘贴)"]
        Images["NoteImages (assets/ 读写与缩略图)"]
    end

    subgraph Data["本地持久化与热同步"]
        Store["NoteStore (@MainActor 状态与全文/标签索引)"]
        Storage["FileStorageService (原子写盘 / Front Matter / ID↔URL 索引)"]
        Watcher["DirectoryWatcher (DispatchSource 文件监听)"]
        Search["QuickOpenSearchService (全文打分与摘要片段)"]
    end

    subgraph Support["基础设施与分发"]
        Theme["AppTheme (Light/Dark 动态语义 Token)"]
        Settings["ShortcutSettings (UserDefaults 配置中心)"]
        Updater["GitHubUpdateService (版本校验 + DMG 下载)"]
        Changelog["ChangelogStore + Resources/changelog.json"]
    end

    App --> MenuBar
    App --> URLScheme
    App --> HotKey
    App --> WinCtrl
    App --> SubWin
    HotKey --> WinCtrl
    WinCtrl --> Content
    WinCtrl --> OverlayCoord

    Content --> EditorView
    Content --> Drawer
    Content --> QuickOpen
    Content --> Store
    URLScheme --> Content

    EditorView --> Wrapper
    Wrapper --> TextView
    TextView --> Renderer
    TextView --> Actions
    TextView --> Images
    Wrapper --> OverlayCoord

    Store --> Storage
    Store --> Watcher
    Store --> Search
    Watcher -->|外部变更通知| Store
    Storage -->|磁盘 .md & assets/| Disk[("本地笔记目录")]
```

## 模块边界与核心职责

| 分层 | 核心模块 | 职责边界 | 相关设计 |
|---|---|---|---|
| **应用外壳与窗口** | `open_sidenotesApp.swift`, `SideNotesWindowController.swift`, `ShortcutManager.swift`, `AppURLAction.swift` | 菜单栏常驻、Dock 显隐切换、多显示器鼠标屏幕追踪、左/右边缘停靠与 340–760px 拖拽调宽、Pin 固定、全局快捷键与 `opensidenotes://` 动作路由 | [[non-sandbox-macos-panel-architecture]], [[overlay-escape-priority-routing]] |
| **工作区编排** | `ContentView.swift`, `WorkspaceOverlayCoordinator.swift`, `NoteListDrawer.swift`, `QuickOpenOverlay.swift` | 当前编辑草稿与 `0.9s` 防抖自动保存、切笔记/隐藏/退出时同步落盘、外部同步冲突规避、浮层 Esc 优先级栈 | [[overlay-escape-priority-routing]], [[notes-first-product-focus]] |
| **统一编辑器** | `UnifiedMarkdownEditor.swift`, `NoteImageView.swift` (`NoteTextView`), `MarkdownRenderer.swift`, `MarkdownEditingActions.swift`, `NoteImages.swift` | 单一 `NSTextView` 实时 AST 渲染（零源码变更）、UTF-8→UTF-16 映射、代码块卡片与一键复制、可点击任务复选框、IME 组合态保护、临时属性搜索高亮、本地图片内联预览与 Lightbox | [[unified-ast-markdown-editor]], [[portable-local-markdown-images]] |
| **存储与检索** | `NoteStore.swift`, `FileStorageService.swift`, `DirectoryWatcher.swift`, `QuickOpenSearchService.swift` | YAML Front Matter 编解码、双向内存索引、写盘去重、系统废纸篓软删除、外部文件热重载、不截断全文检索与 `#tag` 聚合 | [[local-first-markdown-storage]] |
| **主题与运维** | `Theme.swift`, `ShortcutSettings.swift`, `GitHubUpdateService.swift`, `ChangelogStore.swift` | 浅/深/跟随系统语义色系、用户偏好持久化、应用内 GitHub Release 检查与 DMG 进度下载、更新日志未读红点与发布说明单一来源 | [[editorial-minimalism-design-system]], [[changelog-single-source-of-truth]] |

## 关键架构不变量

1. **Markdown 纯文本是唯一事实源**：编辑器渲染、图片缩略图、搜索高亮、代码块卡片均不改写 `NSTextStorage` 字符串内容，保证撤销栈、选区与磁盘文件完全一致。
2. **线程与锁边界清晰**：UI 与 `NoteStore` 统一运行在 `@MainActor`；`FileStorageService` 使用内部 `NSLock` 保护索引与写盘操作；`DirectoryWatcher` 在独立 utility 队列防抖后回调主线程。
3. **写前兜底与静默宽限**：窗口隐藏（`hideWindow`）、应用退出（`applicationWillTerminate`）、切换笔记或切换目录前，必须先触发 `.flushActiveNoteDraft` 同步落盘；内部写盘后 `0.45s` 内忽略目录监听回弹。
