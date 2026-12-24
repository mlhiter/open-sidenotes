---
slug: roadmap
title: Roadmap
role: milestones
updated: "2026-12-21T17:01:01"
---

# Roadmap

## 阶段演进总览（基于代码库、更新日志与实施清单）

```mermaid
gantt
    title Open Sidenotes 演进与规划
    dateFormat  YYYY-MM-DD
    axisFormat  %Y-%m

    section 已完成历史里程碑
    雏形、本地存储与设置体系 (v0.5-v0.12)      :done, m0, 2025-05-31, 2025-12-11
    视觉改版、Quick Open 与每日笔记            :done, m1, 2026-02-11, 2026-02-12
    回归笔记优先 & 保存可靠性/抽屉搜索加固     :done, m2, 2026-03-30, 2026-04-01
    本地 Markdown 图片粘贴/拖拽/内联预览       :done, m3, 2026-12-20, 2026-12-21
    统一 AST 编辑器、深色模式、多屏与热同步    :done, m4, 2026-12-21, 2026-12-21

    section 待确认后续方向（低置信度）
    版本发版收口与用户反馈打磨                 :active, f1, 2026-12-22, 14d
    发布签名公证 / 自动更新体验评估            :f2, after f1, 21d
```

## 已完成里程碑摘要

1. **基础成型期（2025-05 ~ 2025-12，v0.5 ~ v0.12）**
   - 确立右侧边缘悬浮窗、自定义全局快捷键、菜单栏入口、本地 `.md` 存储、首次引导、自动隐藏延迟、任务列表、`/` 斜杠命令、代码块与 GitHub 自动版本检查。
2. **工作流收敛期（2026-02 ~ 2026-03）**
   - 引入 `⌘J` Quick Open、`⌘D` 每日笔记、Editorial Minimalism 视觉改版；
   - 经由短暂实验后移除独立待办模块与多会话 AI Chat 工作区，正式确立 [[notes-first-product-focus]]；
   - 加固保存链路（Front Matter 特殊字符编码、内存索引、草稿同步兜底、去重写盘）。
3. **下一代重构与现代能力收口（2026-12）**
   - 完成 `docs/plans/2026-03-30-next-phase-implementation-checklist.md` 全部 P0/P1/P2 里程碑：
   - 支持本地图片粘贴/拖拽/内联缩略图与 Lightbox（[[portable-local-markdown-images]]）；
   - 引入 `swift-markdown` 重构统一实时编辑器并清理全部旧块编辑器代码（[[unified-ast-markdown-editor]]）；
   - 落地完整深色模式、多显示器与左/右停靠调宽、Pin 固定、`DirectoryWatcher` 热同步、置顶与 `#tag` 筛选、`opensidenotes://` URL Scheme、应用内 DMG 进度下载、更新日志模块与 GitHub Actions CI。

## 下一阶段候选方向（低置信度 / 待确认）

> `docs/plans/2026-03-30-next-phase-implementation-checklist.md` 所列全部里程碑均已收口，代码库内暂无新的正式计划文档。以下方向仅作为待确认候选，需由项目维护者定夺优先级：

- **新版本发布与合并收口**：将当前分支的大规模重构验证、提交并打 Tag 发布正式版。
- **分发信任度提升**：评估是否引入 Apple Developer ID 正式签名与公证（Notarization），消除首次安装 Gatekeeper 阻碍。
- **编辑器细节深化**：如 Markdown 表格渲染/编辑体验、超长文档按可视区域增量着色、或导出/备份辅助能力（需严格对照 [[notes-first-product-focus]] 护栏评估，避免功能膨胀）。
- **设计文档同步**：`DESIGN_SYSTEM.md` 仍主要反映早期浅色单栏/400px 规格，可按当前 `Theme.swift` 深浅双色与可调宽面板做一次对齐更新。
