# Open Sidenotes Design System

## Design Philosophy: Logseq-Inspired Calm Editorial × Native macOS Craft

Open Sidenotes combines the **low-glare, bookish serenity of Logseq** with **native macOS vibrancy and borderless typography**. Instead of stark pure-white/pure-black surfaces or IDE-like horizontal divider stacks, the panel acts as a calm, continuous writing sheet where chrome recedes until needed and Markdown syntax stays out of the way while reading.

---

## Color Palette (`AppTheme`)

All tokens are dynamic `NSColor` / `SwiftUI.Color` pairs responding automatically to **System / Warm Paper (Light) / Deep Slate (Dark)**.

### Dark Mode (Deep Slate Ink)
- **Canvas / Editor**: `#171B21` — Low-glare deep slate charcoal with subtle ink warmth
- **Sidebar / Drawer**: `#13171D` at `84%` over macOS `NSVisualEffectView` (`.sidebar`)
- **Elevated Popovers**: `#1B2028` at `92%` over `NSVisualEffectView` (`.popover`) — Quick Open (`⌘J`), Slash Menu, Language Selector, Find Bar
- **Selected Row**: `#38BDB2` at `12.5%` tint with a `2.5px` seafoam-teal leading indicator
- **Hairline Borders & Dividers**: `#E2E8F0` at `7%–13%` opacity + `8%` white inner rim highlight
- **Text Hierarchy**: `#E6E9EF` (primary), `#9CA6B5` (secondary), `#6C7787` (muted), `#4A5463` (placeholder)
- **Accent**: Calm Seafoam Teal `#38BDB2` (strong `#63D6CB`, soft `13%` tint)

### Light Mode (Warm Paper)
- **Canvas / Editor**: `#FCFBF9` — Soft cotton paper off-white with zero screen glare
- **Sidebar / Drawer**: `#F4F1EB` at `84%` over macOS `NSVisualEffectView` (`.sidebar`)
- **Elevated Popovers**: `#FDFCFA` at `92%` over `NSVisualEffectView` (`.popover`)
- **Selected Row**: `#0F766E` at `9.5%` tint with a `2.5px` pine-teal leading indicator
- **Hairline Borders & Dividers**: `#1C1917` at `7%–13%` opacity + `72%` white inner rim highlight
- **Text Hierarchy**: `#1E1D1B` (primary), `#5B5750` (secondary), `#8B867D` (muted), `#B5AFA5` (placeholder)
- **Accent**: Deep Pine Teal `#0F766E` (strong `#0B5E58`, soft `9.5%` tint)

---

## Layout & Borderless Workspace Architecture

### Minimal Ghost Top Bar (`44px`)
- Borderless at rest (no full-width divider line); a delicate `1px` hairline and title breadcrumb fade in smoothly only once the user scrolls past the document title.
- Left: Sidebar toggle (`⌘\`) + scroll-aware breadcrumb / transient accent toast.
- Right: Just **4 serene ghost icons** (`Quick Open ⌘J`, `Today's Daily Note ⌘D`, `Pin Panel ⌘⇧P`, `More & Settings ···` with subtle unread dot for Changelog).

### Unified Scrolling Document Flow
- Document title (`26pt bold`, `-0.4` tracking) and inline metadata (`Edited … · #tags`) live inside the editor scroll view so title and body scroll seamlessly as one sheet.
- Heavy 28px bottom status bar and sidebar shortcut footer are replaced by a whisper-quiet floating glass capsule at the bottom-right corner (`Saved · N chars`).

### Responsive Split View (`ShortcutSettings.splitViewThreshold = 680 px`)
- **Compact Mode (`< 680 px`, default `440 px`)**: Focused single-column canvas; sidebar slides over with native vibrancy and a soft scrim.
- **Split Mode (`≥ 680 px`, up to `1080 px`)**: Seamless two-column workspace (`240 px` vibrant `NotesSidebarView` + `1px` divider + centered `640 px` max reading column), toggleable via `⌘\`.

---

## Editorial Markdown Craft (`MarkdownRenderer` & `NoteTextView`)

- **Clean Reading / Transparent Editing**: Inactive lines fold `# `, `**`, `*`, `~~`, `` ` ``, `[label](url)`, and `> ` syntax markers so headings and prose stay razor-aligned; moving the caret onto any line immediately reveals its exact Markdown source.
- **Vector Elements**: Clickable `14.5×14.5` rounded task checkboxes, circular Logseq-style bullet dots, and `1.25px` vertical **indent guide lines** for nested lists.
- **Capsules & Surfaces**: CoreGraphics-drawn rounded pill capsules for inline code and `#tags`; soft tinted blockquote cards with `2.5px` teal bars; rounded code blocks with integrated top language bar and localized `Copy` / `Copied` button.
- **Clean Previews**: `QuickOpenSearchService.cleanMarkdownPreview` strips headings, task markers, quotes, links, and formatting tokens before rendering sidebar/palette snippets.

---

## Motion System (`AppMotion`)

All transitions follow a calm, responsive macOS spring vocabulary defined in `Theme.swift`, honoring `accessibilityReduceMotion` / `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`:

- **`AppMotion.quick`** (`easeOut 0.14s`): Hover fills, focus rings, icon tints, clear buttons, and numeric counters.
- **`AppMotion.standard`** (`spring 0.24s, bounce 0`): Gliding sidebar/settings selection indicators (`matchedGeometryEffect`), list reflow on filter/pin/delete, tag chips, and toasts.
- **`AppMotion.panel`** (`spring 0.28s, bounce 0`): Split sidebar collapse/expand (`⌘\`), narrow drawer slide, and Find & Replace bar (`⌘F`).
- **`AppMotion.popover`** (`spring 0.22s, bounce 0.06`): Quick Open (`⌘J`), Tag Picker, Slash Command Menu, Language Selector, and Image Lightbox (`0.95–0.96` subtle scale + opacity).
- **`AppMotion.contentSwitch`** (`easeOut 0.17s`): Glitch-free note switch and Settings tab crossfade with a `4–6px` vertical micro-settle that never creates overlapping `NSTextView` instances or delays typing.

---

## Bilingual Localization (`AppLanguage` / `L10n`)

- Supports live **English** (default) and **Simplified Chinese (`简体中文`)** switching in **Settings → Appearance & Language**.
- Updates all SwiftUI views, AppKit menu bar items, context menus, shortcut recorder prompts, and Changelog UI badges instantaneously without restart.

---

## Brand Icon & Menu Bar Identity

- **App Icon (`assets/brand/app-icon.svg` + `AppIcon.appiconset` + `icon.png`)**: Follows Apple's macOS squircle geometry (`824×824` inside a `1024×1024` canvas) in the **Pine & Paper** palette — a deep Pine Teal (`#1E8C81` → `#083F3B`) frosted-glass backdrop with a floating Warm Paper (`#FFFDF9` → `#EFE9DC`) sidenote sheet, tactile inner resize handle, and Logseq-style bullet hierarchy.
- **Small-Size Optical Cut (`assets/brand/app-icon-small.svg`)**: Dedicated bold-stroke geometry exported for `16×16` and `32×32` slots so Dock/Finder micro-icons stay crisp without hairline mud.
- **Menu Bar Template Icon (`assets/brand/menubar-icon.svg` + `MenuBarIcon.imageset`)**: Custom `18×18pt` (`@1x`/`@2x`) monochrome template image echoing the host-window + elevated floating-sheet silhouette so Open Sidenotes is immediately distinguishable from generic system symbols in both light and dark macOS menu bars.
