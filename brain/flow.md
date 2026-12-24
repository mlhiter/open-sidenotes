---
slug: flow
title: Key flows
role: key flows
updated: "2026-12-21T17:01:01"
---

# Key flows

## 1. 呼出面板 → 编辑实时渲染 → 防抖落盘与同步兜底

```mermaid
sequenceDiagram
    actor User as 用户
    participant Win as SideNotesWindowController
    participant CV as ContentView
    participant Editor as NoteTextView / MarkdownRenderer
    participant Store as NoteStore
    participant FS as FileStorageService

    User->>Win: 鼠标触碰触发边缘 / ⌘⌃Space / opensidenotes://
    Win->>Win: 定位鼠标所在 NSScreen + 计算停靠几何
    Win-->>User: 0.2s 滑出悬浮面板并激活焦点

    User->>Editor: 输入 Markdown 文本或粘贴图片
    alt 处于 IME 输入法组合态 (hasMarkedText)
        Editor-->>Editor: 跳过重渲染，避免打断中文选词
    else 普通输入确认
        Editor->>CV: 同步纯文本 binding (editingContent)
        Editor->>Editor: 25ms/120ms 调度 swift-markdown AST 渲染
        Editor->>Editor: 原地 setAttributes（保留选区/滚动/Undo 栈）
        CV->>CV: 取消旧任务，启动 0.9s 防抖保存 Task
    end

    alt 0.9s 防抖到期
        CV->>Store: updateNote（归一化去重）
        Store->>FS: 原子写入 .md + 记录 lastInternalWriteDate
    else 切笔记 / 隐藏窗口 / 退出应用
        Win->>CV: 发送 .flushActiveNoteDraft
        CV->>Store: updateNoteImmediately（同步落盘）
        Store->>FS: saveNoteImmediately
    end
```

## 2. 本地目录外部修改 → 热同步与草稿保护

```mermaid
sequenceDiagram
    participant Ext as 外部工具 (Obsidian / VS Code / Agent / Git)
    participant Disk as 本地笔记目录
    participant DW as DirectoryWatcher
    participant Store as NoteStore
    participant CV as ContentView

    Ext->>Disk: 新增 / 修改 / 删除 .md 文件
    DW->>DW: DispatchSource 触发 + 0.25s 防抖
    DW->>Store: onChange 回调 (@MainActor)
    Store->>Store: 检查 isWithinInternalWriteGraceWindow (0.45s)
    alt 属于本应用刚刚写盘
        Store-->>Store: 忽略回弹事件
    else 确认为外部变更
        Store->>Disk: loadAllNotes（无 front matter 文件生成确定性 UUID）
        Store->>Store: 对比差异 → 更新 notes / searchIndex / allTags
        Store->>CV: externalSyncGeneration += 1
        CV->>CV: 检查当前笔记是否存在未落盘本地草稿 (saveTask != nil)
        alt 无本地未保存改动
            CV-->>CV: 热更新编辑器内容（isLoadingNote 护栏避免反向触发保存）
        else 存在未保存本地草稿
            CV-->>CV: 保留当前编辑缓冲区，避免覆盖用户输入
        end
    end
```

## 3. Escape 键浮层分层消解流

```mermaid
sequenceDiagram
    actor User as 用户
    participant Win as SideNotesWindowController
    participant Coord as WorkspaceOverlayCoordinator
    participant Overlay as 顶层活跃浮层

    User->>Win: 按下 Esc (keyCode 53, 无修饰键)
    Win->>Coord: handleEscape()
    Note over Coord: 优先级: imagePreview > languageSelector > slashMenu > quickOpen > drawer > findBar
    alt 存在活跃浮层
        Coord->>Overlay: 调用最高优先级浮层的 dismissHandler
        Coord-->>Win: 返回 true（消费事件，不隐藏主窗口）
    else 无任何活跃浮层
        Coord-->>Win: 返回 false
        Win->>Win: 发送 .flushActiveNoteDraft 并滑出隐藏主窗口
    end
```

## 4. 快捷捕获流（URL Scheme & 菜单栏）

```mermaid
sequenceDiagram
    actor Trigger as Raycast / 终端 / 菜单栏
    participant App as AppDelegate
    participant Router as AppURLActionRouter
    participant CV as ContentView
    participant Store as NoteStore

    Trigger->>App: opensidenotes://daily?append=... 或菜单栏「Append Clipboard to Today」
    App->>App: showWindow() 展开主面板
    App->>Router: dispatch(AppURLAction)
    Router->>CV: 发送 .openNoteByURLAction（若尚未 bootstrap 完成则暂存待消费）
    CV->>CV: flushPendingSaveNow()
    CV->>Store: 查找或按今日模板创建 "Daily yyyy-MM-dd" 并追加文本
    Store-->>CV: 落盘并选中目标笔记
```

## 5. 发布与更新链路

```mermaid
sequenceDiagram
    participant Dev as 维护者
    participant GH as GitHub Actions (release.yml / update-version.yml)
    participant Script as scripts/release-changelog.mjs
    participant App as GitHubUpdateService

    Dev->>GH: 推送 v* Tag
    GH->>GH: 自动同步 Xcode 版本号 + 并行构建 arm64 & x86_64 DMG (ad-hoc 签名)
    GH->>Script: 校验 changelog.json 并对比上一版发布提取增量中文说明
    GH->>GH: 创建 GitHub Release 并附带双架构 DMG
    App->>GH: 每日自动或手动查询 /releases/latest（Semver 对比）
    App->>App: 匹配本机架构 DMG → 应用内流式下载显示进度 → 一键打开安装包
```
