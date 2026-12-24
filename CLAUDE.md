# CLAUDE.md

This file provides guidance to coding agents working in this repository.

## Project Overview

Open Sidenotes is a native macOS menu bar & floating side panel application for fast, local-first Markdown note-taking.

- **Platform**: macOS 14.0+ (SwiftUI + AppKit)
- **Dependencies (SPM)**:
  - `swift-markdown` (`Markdown`) for CommonMark + GFM AST parsing
  - `HighlighterSwift` (`Highlighter`) for fenced code block syntax highlighting

## Build & Test Commands

```bash
# Build
xcodebuild -project open-sidenotes.xcodeproj -scheme open-sidenotes build

# Run unit tests
xcodebuild test -project open-sidenotes.xcodeproj -scheme open-sidenotes -destination 'platform=macOS' -only-testing:open-sidenotesTests

# Validate changelog history and release notes generator
node --test scripts/changelog.test.mjs scripts/release-changelog.test.mjs
```

## Architecture

### Core Components

- **Application Entry (`open_sidenotesApp.swift`)**:
  - Manages menu bar status item (including "Append Clipboard to Today"), Dock visibility, Settings/Changelog/Onboarding windows, appearance sync, and `opensidenotes://` URL scheme routing (`AppURLAction.swift`).
- **Window Management (`SideNotesWindowController.swift`)**:
  - Floating borderless panel supporting multi-display cursor-screen tracking, left/right docking, drag-to-resize inner edge (`340...760px`), pin mode (`isWindowPinned`), configurable edge activation and auto-hide delay, and overlay-first Escape routing via `WorkspaceOverlayCoordinator`.
- **Unified Live Markdown Editor**:
  - `MarkdownRenderer.swift`: `swift-markdown` AST walker with exact UTF-8 byte column → UTF-16 `NSRange` mapping (`MarkdownSourceMapper`), in-place non-mutating styling, syntax highlight color caching, and `#tag` extraction.
  - `NoteImageView.swift` (`NoteTextView`): Single unified `NSTextView` with live AST styling, IME marked-text protection, custom-drawn fenced code cards + copy buttons, clickable GFM task checkboxes, quote bars, horizontal rules, inline `assets/` image previews + lightbox trigger, temporary-attribute search highlights, smart URL paste, and macOS 15+ Writing Tools.
  - `UnifiedMarkdownEditor.swift`: SwiftUI wrapper managing Slash menu, language selector, Find & Replace undoable commands, and image lightbox overlay.
  - `MarkdownEditingActions.swift`: Pure-logic helpers for list/task/quote Enter continuation, Tab/Shift-Tab indentation, todo toggling, smart link paste, and UTF-16 search matching.
- **Storage, Live Sync & Search**:
  - `FileStorageService.swift`: Atomic `.md` persistence with YAML front matter (`title`, `id`, `createdAt`, `updatedAt`, `pinned`), in-memory ID↔URL index, stable deterministic IDs for externally added plain `.md` files, and macOS Trash soft deletion.
  - `DirectoryWatcher.swift` & `NoteStore.swift`: `DispatchSource` filesystem watcher with internal-write grace window, external hot-reload, pinned-first sorting, unified full-text search index, and `#tag` aggregation.
  - `QuickOpenSearchService.swift`: Full-text search (no character truncation), `#tag` filtering, recency + pin scoring, and match-centered preview snippets.
- **Theme, Settings, Updates & Changelog**:
  - `Theme.swift`: Semantic Light/Dark dynamic `Color` and `NSColor` tokens (`AppTheme`) + `AppAppearanceMode`.
  - `GitHubUpdateService.swift` & `UpdateAlertView.swift`: Semver + prerelease comparison, architecture asset selection, and in-app DMG download with live progress.
  - `ChangelogStore.swift` & `Resources/changelog.json`: Bundled editorial changelog with unread dot tracking and release notes generation.

<!-- BEGIN brain.md -->
## Project Brain

This project keeps a **Project Brain**: a persistent memory layer of its durable decisions, requirements, and constraints. Read `./BRAIN.md` for the full read/write contract.
@import ./BRAIN.md

Maintain the brain as part of normal coding work — not as a separate task. While discussing or implementing features:
- **Start of a task:** load relevant context with the `brain` CLI (`list-pages`, `read-page`, `read-root`). Prefer a narrow read over scanning everything.
- **When a decision, requirement, constraint, or durable insight settles** (in chat or while coding): capture it immediately via the `brain` CLI. Do not wait to be asked and do not batch it for later.
- **Pure implementation with no new decision:** do not write to the brain.
- **When overturning a prior conclusion:** update the page (`update-truth` and/or `append-timeline` with `kind: reversal`, or `archive-page`).
- Only store what will still matter in six months and is hard to reconstruct from the code alone.
- All reads and writes go through the `brain` CLI — never hand-edit brain files.

The brain skills (`brain-setup`, `brain-page`, `brain-ingest`, `brain-bootstrap`) are installed in your global skills directory. Prefer `brain init` to scaffold a new project.
<!-- END brain.md -->
