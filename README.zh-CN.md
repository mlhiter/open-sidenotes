<div align="center">

<img src="icon.png" alt="Open Sidenotes Icon" width="112" height="112">

# Open Sidenotes

**克制、本地优先的 macOS 侧边 Markdown 笔记本**

[English](README.md) | 简体中文

[![macOS](https://img.shields.io/badge/macOS-14.0+-0F766E?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5%20%2F%206-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)](#开源协议)
[![Release](https://img.shields.io/github/v/release/mlhiter/open-sidenotes?style=flat-square&color=1E8C81)](https://github.com/mlhiter/open-sidenotes/releases)

</div>

---

Open Sidenotes 安静驻留在屏幕边缘，灵感闪现时贴边或按键即刻滑出。它采用单一实时 Markdown 编辑器与纯本地 `.md` 文件存储——无需账号、没有私有数据库，也没有多余的视觉噪音。

## 界面预览

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/preview-dark-zh.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/screenshots/preview-light-zh.png">
    <img src="assets/screenshots/preview-light-zh.png" alt="Open Sidenotes 界面预览" width="840">
  </picture>
  <p><em>支持暖纸浅色（Warm Paper）、深石板墨（Deep Slate）与跟随系统外观，并支持中英文界面实时切换。</em></p>
</div>

<details>
<summary>展开对比暖纸浅色与深石板墨深色主题</summary>
<br>
<table>
  <tr>
    <td align="center">
      <img src="assets/screenshots/preview-light-zh.png" alt="暖纸浅色主题" width="420"><br>
      <sub><b>暖纸浅色（Warm Paper）</b> · 温和低眩光纸感浅色</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/preview-dark-zh.png" alt="深石板墨深色主题" width="420"><br>
      <sub><b>深石板墨（Deep Slate）</b> · 沉静护眼深色</sub>
    </td>
  </tr>
</table>
</details>

## 核心特性

### 纸感实时 Markdown 编辑器（基于 `swift-markdown` AST）
- **阅读洁净、源码透明** — 非当前行自动折叠 `#`、`**`、`*`、`~~`、`` ` ``、`[label](url)`、`> ` 等语法标记，保持正文左边缘整齐对齐；光标移入该行即刻还原完整源码，绝不破坏底层 Markdown 文本。
- **原生矢量排版与表格** — 支持可点击圆角矢量任务复选框（`⌘⇧T`）、嵌套列表缩进引导竖线、圆角胶囊样式的行内代码与 `#标签`、一体化语法高亮代码块（带语言标签与一键复制按钮），以及实时渲染的 Markdown 表格（支持 `Tab` / `⇧Tab` 切格自动对齐、回车新增或退出行、右键调整对齐与插入行列）。
- **本地图片粘贴与灯箱预览** — 直接粘贴（`⌘V`）或拖入本地图片，自动保存至笔记目录下的相对路径 `assets/`，支持内联缩略图预览与点击放大灯箱。
- **顺手的写作细节** — 列表与引用回车自动续行、`Tab` / `⇧Tab` 缩进、选中文字粘贴 URL 自动生成 Markdown 链接、`/` 斜杠命令与模板菜单（支持中文检索）、支持撤销安全的笔记内查找替换（`⌘F`），以及 macOS 15+ 原生 Writing Tools 集成。

### 宽窄自适应侧边面板与原生 macOS 手感
- **从窄栏到双栏无缝切换** — 拖拽面板内侧边缘可在 `340–1080 px` 间自由调宽（双击边缘恢复默认）；宽度达到 `≥ 680 px` 时自动展开为左侧毛玻璃笔记流 + 右侧居中写作区的双栏工作台，并随时支持 `⌘\` 折叠或展开侧栏。设置中提供 **紧凑**（`440 px`）、**双栏**（`780 px`）、**宽屏**（`920 px`）一键预设。
- **多显示器外侧边缘智能呼出** — 在鼠标所在的任意显示器滑出面板，支持左 / 右侧停靠。边缘触发默认仅响应外侧物理屏幕边缘，自动忽略多屏拼接处以防跨屏误触；支持自定义移出隐藏延迟、固定窗口防隐藏（`⌘⇧P`），也可关闭边缘呼出仅通过快捷键触发。
- **低眩光双色美学与细腻动效** — 融合 Logseq 风格的低眩光视觉体系、macOS 原生毛玻璃（vibrancy）材质、统一原生弹簧动效（尊重系统「减弱动态效果」）、角落轻量字数胶囊，以及全新「松青暖纸（Pine & Paper）」应用图标与专属单色菜单栏图标。

### 本地优先存储、完整标签与高效工作流
- **标准 `.md` 文件 + YAML Front Matter** — 笔记保存在你指定的任意本地文件夹中；内置目录监听，支持与 Obsidian、VS Code、Claude Code、Codex、Git 或 iCloud Drive 的外部编辑实时热同步；删除笔记默认移至 macOS 废纸篓防误删。
- **完善的标签与检索体系** — 在标题下方点击 `+ 标签` 快速增删 YAML Front Matter 标签，同时兼容正文行内 `#标签`；在侧栏搜索框中输入 `#`（或点击 `#` 入口）即可弹出毛玻璃标签联想浮层，支持 `#标签` 与关键词组合检索；配合笔记置顶、时间分组信息流与 `⌘J` 快速跳转（自动清理预览摘要中的原始 Markdown 符号）。
- **快速记录与外部自动化** — 一键打开今日笔记（`⌘D`）、支持 `opensidenotes://` URL Scheme 对接 Raycast / Alfred / 快捷指令、菜单栏「将剪贴板追加到今日笔记」，以及一键复制 Markdown / 复制文件路径 / 在 Finder 中显示。
- **中英文实时切换与应用内更新** — 在「设置 → 外观与语言」中无需重启即可实时切换 **English / 简体中文** 界面；内置 GitHub Releases 版本检查（支持应用内直接下载 DMG 进度显示与一键打开安装）与内置更新日志查看器。

## 安装方式

### 直接下载

前往 [GitHub Releases](https://github.com/mlhiter/open-sidenotes/releases) 下载对应芯片架构的最新安装包：

| 芯片架构 | 下载链接 |
|----------|----------|
| Apple Silicon（M1 / M2 / M3 / M4） | [open-sidenotes-arm64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-arm64.dmg) |
| Intel（x86_64） | [open-sidenotes-x86_64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-x86_64.dmg) |

<details>
<summary>首次打开提示（macOS Gatekeeper）</summary>
<br>
Open Sidenotes 为未签名的开源免费构建版本。将 <code>open-sidenotes.app</code> 拖入「应用程序」文件夹后：
<ol>
  <li>在「应用程序」中<strong>右键点击</strong> <code>open-sidenotes</code>，选择<strong>打开</strong>并在弹窗中确认（或在<strong>系统设置 → 隐私与安全性</strong>中点击<strong>仍要打开</strong>）。</li>
  <li>若系统提示「应用已损坏，无法打开」，在终端执行以下命令清除隔离属性后再打开：
    <pre><code>xattr -cr /Applications/open-sidenotes.app</code></pre>
  </li>
</ol>
</details>

### 从源码构建

环境要求：macOS 14.0+、Xcode 15+。

```bash
git clone https://github.com/mlhiter/open-sidenotes.git
cd open-sidenotes
xcodebuild -project open-sidenotes.xcodeproj -scheme open-sidenotes build
```

运行测试：

```bash
xcodebuild test -project open-sidenotes.xcodeproj -scheme open-sidenotes -destination 'platform=macOS' -only-testing:open-sidenotesTests
node --test scripts/changelog.test.mjs scripts/release-changelog.test.mjs
```

## 快捷键

| 快捷键 | 功能 |
|--------|------|
| `⌘⌃Space` | 显示 / 隐藏侧边面板 *（可在设置中自定义）* |
| `⌘\` | 展开 / 折叠侧边栏与笔记抽屉 |
| `⌘J` | 快速打开（全局检索与跳转） |
| `⌘D` | 打开或创建今日笔记 |
| `⌘N` | 新建笔记 |
| `⌘F` | 笔记内查找与替换 |
| `⌘⇧T` | 切换当前行任务复选框 |
| `⌘⇧P` | 固定 / 取消固定侧边面板 |
| `⌘,` | 打开设置 |
| `/` | 唤起斜杠命令与模板菜单 |
| `Esc` | 关闭最上层浮层，或隐藏窗口 |

## URL Scheme 自动化

可通过 Raycast、Alfred、macOS 快捷指令或终端脚本快速联动：

```bash
# 显示侧边面板
open "opensidenotes://open"

# 新建笔记（支持指定标题与正文）
open "opensidenotes://new?title=灵感草稿&content=Hello%20world"

# 打开今日笔记，或直接追加一行内容
open "opensidenotes://daily?append=-%20整理下周迭代清单"

# 按标题或 UUID 直接跳转到指定笔记
open "opensidenotes://note?title=Roadmap"
```

## 技术栈

- **SwiftUI** + **AppKit（`NSTextView` / `NSVisualEffectView`）**，兼顾原生 macOS 性能与排版手感
- **Swift Package Manager**：[`swift-markdown`](https://github.com/swiftlang/swift-markdown)（CommonMark + GFM AST 解析）与 [`HighlighterSwift`](https://github.com/smittytone/HighlighterSwift)（代码语法高亮）
- 本地 `.md` + YAML Front Matter 存储与实时目录变更监听
- 视觉 Token、动效曲线与布局规范详见 [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)

## 开源协议

MIT © mlhiter
