---
slug: stack
title: Tech stack
role: tech-stack choices
updated: "2026-12-21T17:01:01"
---

# Tech stack

## 技术选型总览

| 领域 | 当前选型 | 备选方案 | 选型理由 | 相关决策 |
|---|---|---|---|---|
| **目标平台与语言** | macOS 14.0+ / Swift 5 & 6 | Electron / Tauri / WebView | 极致启动速度、低内存占用、原生窗口动画、系统字体与 Writing Tools 集成 | [[non-sandbox-macos-panel-architecture]] |
| **UI 框架** | SwiftUI + AppKit (`NSWindow` / `NSTextView` / `NSStatusItem`) | 纯 SwiftUI | SwiftUI 负责声明式面板、设置与浮层；AppKit 解决无边框悬浮窗多屏控制、自定义光标区域与高性能富文本编辑 | [[unified-ast-markdown-editor]] |
| **Markdown 解析** | `swift-markdown` 0.9.0 (`swift-cmark` 0.9.0) | 自研正则 / WebView 渲染器 / 多块拆分 | 完整 CommonMark + GFM AST、准确源码行列范围，支撑非破坏性就地样式渲染与 `#tag` 准确提取 | [[unified-ast-markdown-editor]] |
| **代码语法高亮** | `HighlighterSwift` 2.0.0 | Tree-sitter / 正则高亮 | 轻量 SPM 依赖、内置 `xcode`（浅色）与 `atom-one-dark`（深色）双主题，配合内存颜色缓存避免重复着色 | [[unified-ast-markdown-editor]], [[editorial-minimalism-design-system]] |
| **本地存储与同步** | `.md` + YAML Front Matter + `DispatchSource` 文件监听 | SQLite / CoreData / SwiftData / 私有包 | 开放纯文本无厂商锁定，天然兼容 Obsidian / VS Code / Git / iCloud / AI Agent；JSON 编解码单行字符串规避 YAML 特殊字符陷阱 | [[local-first-markdown-storage]] |
| **图片处理** | `ImageIO` (`CGImageSource`) + `UniformTypeIdentifiers` + 相对路径 `assets/` | 富文本附件 `NSAttributedString` 嵌入 / Base64 | 保持 Markdown 可移植且轻量，异步生成缩略图避免阻塞主线程，同时通过 symlink 检查保障本地安全 | [[portable-local-markdown-images]] |
| **全局快捷键** | Carbon `RegisterEventHotKey` + `NSEvent` 全局/本地监听 | 仅 SwiftUI 快捷键 / 第三方封装库 | 系统级全局呼出无外部依赖，配合非沙盒权限直接支持边缘触发与外部点击感知 | [[non-sandbox-macos-panel-architecture]] |
| **配置持久化** | `UserDefaults` (`ShortcutSettings` / `ChangelogStore` / `RecentNotesManager`) | JSON 配置文件 / SwiftData | 轻量偏好与最近访问记录读写零延迟、与 AppKit 生命周期无缝衔接 | — |
| **测试与发布工程** | `XCTest` + Node.js (`node --test`, Node 22) + GitHub Actions | Fastlane / Xcode Cloud | 零第三方构建依赖；Node 脚本校验并复用 `changelog.json` 生成中文 Release Notes；`hdiutil` 打包 `arm64` / `x86_64` 双架构 DMG | [[changelog-single-source-of-truth]] |

## 依赖清单（SPM）

来自 `open-sidenotes.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`：
- `swift-markdown` (`0.9.0`) → 依赖 `swift-cmark` (`0.9.0`)
- `HighlighterSwift` (`2.0.0`)

## 待评估 / 开放技术项（低置信度 / 待确认）

- **代码签名与公证（Developer ID + Notarization）**：当前 Release 工作流使用 ad-hoc 签名（`codesign --sign -`），用户首次安装需通过 `INSTALL.txt` 绕过 Gatekeeper；后续是否接入 Apple Developer ID 签名与公证待确认。
- **AppKit/SwiftUI 性能边界**：当前对超过 12,000 UTF-16 字符的长文档使用 `0.12s` 延迟节流渲染；若未来面向超长文档（数万字级），是否需要可视区域局部渲染（Viewport Styling）待观察。
