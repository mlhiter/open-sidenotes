---
id: changelog-single-source-of-truth
title: "以 changelog.json 作为应用内更新日志与 GitHub Release 的单一事实来源"
category: decision
status: active
tags: [changelog, release, ci]
created: "2026-12-21T17:01:49"
updated: "2026-12-21T17:01:49"
---

<!-- compiled_truth -->
## 决策结论

使用随应用打包的 `open-sidenotes/Resources/changelog.json` 作为唯一事实源，同时驱动：
1. 应用内「更新日志」窗口（`ChangelogView` / `ChangelogStore`）及主面板顶部未读红点提示；
2. GitHub Releases 发布时由 `scripts/release-changelog.mjs` 自动抽取自上一正式 Tag 以来的增量中文发布说明。

## 强制不变量（CI 与单元测试双重守卫）

- **用户可见才记录**：仅新增/优化/修复用户可感知行为时更新，采用面向用户的简洁简体中文（`新增` / `优化` / `修复`），禁止直接粘贴原始 git commit 或内部类名。
- **日期倒序、每日一期**：按编辑日期（`YYYY-MM-DD`）严格倒序排列，`id` 必须以该期 `date` 开头且全局唯一。
- **历史不可变**：历史期次的 `date`、`id`、`title`、`changes` 不得删改或复制到新一期；UI 动态推导显示标签（仅首期展示 `本次更新 · YYYY.MM.DD`），数据中不存储 `dateLabel`。
- **同日修订刷新红点**：同一天继续补充用户可见改动时，合并进当期并递增 `id` 后缀（如 `-r2`、`-r3`），这样 `ChangelogStore`（对比 `UserDefaults` 的 `open-sidenotes:changelog:seen`）会自动重新点亮未读红点而无需清空用户存储。
- **强制校验命令**：每次修改后必须通过 `node --test scripts/changelog.test.mjs scripts/release-changelog.test.mjs` 及 Xcode `ChangelogTests`（已接入 `.github/workflows/ci.yml` 与 `release.yml`）。


## Timeline

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "Created this page: 以 changelog.json 作为应用内更新日志与 GitHub Release 的单一事实来源"
  source: AGENTS.md / scripts/release-changelog.mjs / release.yml
  affects: [changelog-single-source-of-truth]

- time: 2026-12-21T17:01:49
  kind: decision
  summary: "记录更新日志数据结构、历史不可变约束、未读红点与发布生成链路"
  source: "AGENTS.md, ChangelogStore.swift, scripts/release-changelog.mjs, .github/workflows/release.yml"
  affects: [changelog-single-source-of-truth]
