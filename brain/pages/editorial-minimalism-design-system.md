---
id: editorial-minimalism-design-system
title: "Editorial Minimalism 视觉体系与浅/深双色动态语义 Token"
category: concept
status: active
tags: [design, theme, ui]
created: "2026-12-21T17:01:49"
updated: "2026-12-23T17:12:30"
---

<!-- compiled_truth -->
## 设计哲学（2026-12-23 升级）

Open Sidenotes 采用 **Logseq 风格的低眩光书卷感 × 原生 macOS 毛玻璃工艺**：放弃刺眼纯白与冷硬纯黑，也摒弃堆叠横线与厚重底栏，让面板化作一张安静连续的写作纸面，服务于 [[notes-first-product-focus]] 与 [[bilingual-ui-localization]]。

## 配色与原生材质（`AppTheme` + `VibrantSurface`）

- **Deep Slate 深石板墨（深色模式）**：主画布 `#171B21`、侧栏 `#13171D`（84% 叠加 `NSVisualEffectView(.sidebar)`）、浮层 `#1B2028`（92% 叠加 `.popover`）、极细描边 `#E2E8F0` 7%–13% + `8%` 边缘内高光、主文字 `#E6E9EF`、松青单点强调 `#38BDB2`。
- **Warm Paper 暖纸浅色（浅色模式）**：主画布 `#FCFBF9`、侧栏 `#F4F1EB`（84% 叠加 `NSVisualEffectView(.sidebar)`）、浮层 `#FDFCFA`（92% 叠加 `.popover`）、暖石描边 `#1C1917` 7%–13% + `72%` 边缘内高光、主文字 `#1E1D1B`、深松青强调 `#0F766E`。
- 全界面统一 `.tint(AppTheme.accent)`，消除焦点输入框与主题色冲突的系统蓝光标。

## 无框线界面与排印工艺

- **44px 极简幽灵顶栏**：默认无底部分割线，收拢为 4 个高频幽灵按钮（`⌘J` 快速跳转 / `⌘D` 今日笔记 / `⌘⇧P` 固定面板 / `···` 更多与设置，含新建笔记与更新日志微点），侧边栏顶部 `+` 专责新建空白笔记 (`⌘N`)，避免双栏模式下新建按钮重复；仅在正文滚过标题后轻柔浮现 1px 细线与标题面包屑。
- **标题与正文一体滚动 + 角落微标**：文档标题与 `#tag` 元信息嵌入 `NoteTextView` 顶部随正文 1:1 滚动；移除 28px 底栏与侧栏快捷键条，改为右下角半透明保存/字数胶囊。
- **所见即所得排印（[[unified-ast-markdown-editor]]）**：非当前行自动折叠 `# `、`**`、`*`、`~~`、`` ` ``、`[label](url)`、`> ` 与围栏标记，保证左边缘笔直对齐；CoreGraphics 绘制可点击圆角矢量复选框、Logseq 风格圆点与嵌套缩进引导竖线、圆角行内代码/标签胶囊以及带一体化语言顶栏的代码块。
- **宽窄自适应双形态（阈值 `680 px`）**：窄屏滑出毛玻璃抽屉；宽屏自动展开 `240 px` 侧栏 + 居中最大 `640 px` 写作列；列表去除行间冗余分割线并彻底清洗预览摘要里的原始 Markdown 符号。


## Timeline

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "Created this page: Editorial Minimalism 视觉体系与浅/深双色动态语义 Token"
  source: DESIGN_SYSTEM.md / Theme.swift
  affects: [editorial-minimalism-design-system]

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "沉淀编辑极简主义设计哲学与当前 AppTheme 浅/深动态色系演进状态"
  source: "DESIGN_SYSTEM.md, open-sidenotes/Extensions/Theme.swift"
  affects: [editorial-minimalism-design-system]

- time: 2026-12-22T18:01:05
  kind: decision
  summary: "升级视觉体系为 Turbo Reader 风格的深邃石墨/纯净雪白双色体系、单层幽灵顶栏与 680px 宽窄自适应双栏布局"
  source: "user request + Theme.swift / ContentView.swift / SettingsView.swift"
  affects: [editorial-minimalism-design-system]

- time: 2026-12-23T15:53:57
  kind: decision
  summary: "升级为 Logseq 风格暖纸/深石板墨低眩光美学、原生毛玻璃侧栏、去框线一体滚动文档流与所见即所得排印"
  source: "user request + DESIGN_SYSTEM.md / Theme.swift / ContentView.swift / NoteImageView.swift"
  affects: [editorial-minimalism-design-system]

- time: 2026-12-23T17:12:30
  kind: decision
  summary: "顶栏 4 个高频幽灵按钮去重：保留侧栏 + 新建笔记，将顶栏对应按钮改为今日笔记 (⌘D)，并在 ··· 菜单保留新建笔记入口"
  source: "user feedback + ContentView.swift / DESIGN_SYSTEM.md"
  affects: [editorial-minimalism-design-system]
