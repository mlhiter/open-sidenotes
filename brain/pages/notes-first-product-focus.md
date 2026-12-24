---
id: notes-first-product-focus
title: "确立笔记优先（Notes-first）产品边界，移除独立待办与 AI Chat 工作区"
category: decision
status: active
tags: [product, ux, scope]
created: "2026-12-21T17:01:48"
updated: "2026-12-21T17:01:48"
---

<!-- compiled_truth -->
## 决策结论

Open Sidenotes 坚持 **Notes-first（笔记优先）** 原则，保持「笔记」为唯一主模式：

- 主流程必须维持极低摩擦的「呼出 → 输入 → 自动落盘 → 隐藏」，不引入二级工作区或深层导航。
- 明确拒绝将独立任务管理器（TodoStore/清单视图）或内置 AI Chat 对话面板重新带回主体验。
- 任务待办能力仅作为 Markdown 笔记内部的一等语法（`- [ ]` / `- [x]`、点击切换、`⌘⇧T`）存在，而非独立数据孤岛。
- 任何新特性引入前，必须验证其是否直接服务于「快速记录、检索、编辑与本地互通」核心闭环。

## 历史演进与备选方案

1. **2025-11（commit `2fef9cd`）**：曾新增独立待办清单模块（多清单、优先级、标签分组），结果引入第二套数据存储与导航切换，偏离侧边速记定位。
2. **2026-02（commit `be5099c` / `56bc31e`）**：移除了独立待办模块，但尝试引入多会话 AI Chat 侧滑工作区，造成顶部工具栏、设置项和交互复杂度膨胀。
3. **2026-03-30（commit `60c61cd`）**：彻底移除全部 AI Chat 组件，在 `AGENTS.md` 中固化长期产品护栏（Product Direction & Scope Guardrails）。

## 影响范围与约束

- **导航与设置**：常用操作保持一跳可达（`⌘N` 新建、`⌘J` 快开、`⌘D` 今日笔记、`⌘,` 设置），避免多层级子菜单。
- **视觉克制**：配合 [[editorial-minimalism-design-system]]，优先少量高信噪比控件而非密集工具栏。
- **扩展方式**：自动化与 AI 协作不内置为重型聊天区，而是通过 [[local-first-markdown-storage]] 的开放本地目录热同步和 `opensidenotes://` URL Scheme 与外部工具（Claude Code / Codex / Raycast / Obsidian）自然协同。


## Timeline

- time: 2026-12-21T17:01:48
  kind: decision
  summary: "Created this page: 确立笔记优先（Notes-first）产品边界，移除独立待办与 AI Chat 工作区"
  source: git log / AGENTS.md / changelog.json
  affects: [notes-first-product-focus]

- time: 2026-12-21T17:01:48
  kind: decision
  summary: "沉淀笔记优先产品定位与历次功能做减法的演进结论"
  source: "git log (60c61cd, 2fef9cd, be5099c) & AGENTS.md"
  affects: [notes-first-product-focus]
