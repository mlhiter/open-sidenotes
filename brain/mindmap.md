---
slug: mindmap
title: Feature mindmap
role: feature mindmap
updated: "2026-12-21T17:01:01"
---

# Feature mindmap

```mermaid
mindmap
  root((Open Sidenotes))
    侧边悬浮面板
      多显示器跟随鼠标屏幕
      左/右边缘停靠与边缘触发开关
      拖拽内侧边缘调宽 340-760px
      窗口 Pin 固定防隐藏 ⌘⇧P
      自动隐藏延迟 0-3s
      菜单栏常驻与 Dock 显隐切换
      自定义全局快捷键 ⌘⌃Space
    统一实时 Markdown 编辑器
      swift-markdown AST 零源码改写渲染
      代码块卡片语法高亮与一键复制
      可点击 GFM 任务复选框 & ⌘⇧T
      智能列表/引用回车续行 & Tab 缩进
      选中文本粘贴 URL 自动生成链接
      斜杠命令 / 模板与语言选择器
      笔记内查找与撤销安全替换 ⌘F
      本地图片粘贴/拖拽/内联预览/Lightbox
      macOS 15+ 原生 Writing Tools
      中文 IME 组合态保护
    本地存储与热同步
      纯 .md 文件 + YAML Front Matter
      自定义存储目录
      DirectoryWatcher 外部修改热同步
      系统废纸篓软删除防误删
      草稿防抖与切笔记/退出同步兜底
      复制 Markdown / 复制路径 / Finder 定位
    组织、检索与快捕
      笔记置顶与按更新时间排序
      抽屉与 Quick Open ⌘J 统一全文索引
      #tag 自动提取与筛选
      每日笔记 ⌘D 自动模板
      opensidenotes:// URL Scheme
      菜单栏一键追加剪贴板到今日笔记
    外观、更新与运维
      Editorial Minimalism 浅/深/跟随系统外观
      应用内 GitHub Release 检查与 DMG 进度下载
      应用内更新日志与未读红点提示
      CI 自动测试与 Tag 自动发布双架构 DMG
```
