<div align="center">

<img src="icon.png" alt="Open Sidenotes Icon" width="112" height="112">

# Open Sidenotes

**A calm, local-first Markdown side panel for macOS**

English | [简体中文](README.zh-CN.md)

[![macOS](https://img.shields.io/badge/macOS-14.0+-0F766E?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5%20%2F%206-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)](#license)
[![Release](https://img.shields.io/github/v/release/mlhiter/open-sidenotes?style=flat-square&color=1E8C81)](https://github.com/mlhiter/open-sidenotes/releases)

</div>

---

Open Sidenotes lives quietly at the edge of your screen and slides out whenever a thought strikes. Write in a unified live Markdown editor backed by plain local `.md` files — no proprietary database, no account, and zero clutter.

## Preview

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/preview-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/screenshots/preview-light.png">
    <img src="screenshot.png" alt="Open Sidenotes Preview" width="840">
  </picture>
  <p><em>Automatically adapts to Warm Paper (Light), Deep Slate (Dark), or System appearance — with instant English &amp; Simplified Chinese UI switching.</em></p>
</div>

<details>
<summary>Compare Warm Paper (Light) and Deep Slate (Dark) side by side</summary>
<br>
<table>
  <tr>
    <td align="center">
      <img src="assets/screenshots/preview-light.png" alt="Warm Paper Light Theme" width="420"><br>
      <sub><b>Warm Paper</b> · Low-glare cotton light mode</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/preview-dark.png" alt="Deep Slate Dark Theme" width="420"><br>
      <sub><b>Deep Slate</b> · Calm ink charcoal dark mode</sub>
    </td>
  </tr>
</table>
</details>

## Features

### Editorial Live Markdown Editor (`swift-markdown` AST)
- **Clean Reading, Transparent Editing** — Syntax markers (`#`, `**`, `*`, `~~`, `` ` ``, `[label](url)`, `>`) collapse cleanly on inactive lines so prose stays razor-aligned, and reappear the moment your caret enters the line without ever mutating the underlying Markdown.
- **Rich Native Blocks & Controls** — Clickable rounded vector checkboxes (`⌘⇧T`), nested list indent guide lines, pill-styled inline code and `#tags`, syntax-highlighted fenced code blocks with an integrated language bar and one-click copy, plus live Markdown tables (`Tab` / `⇧Tab` cell navigation, auto-alignment, `Return` to add/exit rows, and right-click row/column actions).
- **Local Images & Lightbox** — Paste (`⌘V`) or drag local images directly into a note; files are saved into a portable relative `assets/` folder with inline previews and click-to-zoom lightbox.
- **Fast Writing Ergonomics** — Smart list/quote continuation on `Return`, `Tab` / `⇧Tab` indentation, smart URL-on-selection paste, `/` slash command & template menu, undo-safe in-note Find & Replace (`⌘F`), and native macOS Writing Tools (macOS 15+).

### Adaptive Side Panel & Native macOS Craft
- **Compact to Split View** — Drag the inner panel edge to resize freely (`340–1080 px`, double-click to reset). At `≥ 680 px`, the panel smoothly expands into a two-column workspace with a vibrant sidebar and centered reading column, toggleable anytime with `⌘\`. Includes one-click width presets (**Compact** `440 px`, **Split** `780 px`, **Wide** `920 px`).
- **Multi-Display Outer Edge Trigger** — Slides out on whichever display holds your pointer, docking left or right. Edge activation targets outer physical screen edges and automatically ignores shared multi-display seams to prevent accidental triggers. Supports customizable auto-hide delay, pinning (`⌘⇧P`), or shortcut-only mode.
- **Warm Paper & Deep Slate Themes** — Logseq-inspired low-glare typography paired with native macOS vibrancy, unified spring motion (respecting *Reduce Motion*), a floating glass word-count capsule, and a dedicated Pine & Paper app icon + monochrome menu bar template icon.

### Local-First Storage, Tags & Workflow
- **Plain `.md` + YAML Front Matter** — Store notes in any local folder you choose. Built-in directory watching live-syncs external edits from Obsidian, VS Code, Claude Code, Codex, Git, or iCloud Drive, and soft-deletes removed notes to the macOS Trash.
- **First-Class Tagging & Search** — Add or remove YAML front matter tags right under the note title (`+ Tag`) alongside inline `#tags`. Type `#` (or click `#`) in the sidebar search box for a vibrant tag autocomplete popover supporting `#tag` + keyword filtering, alongside pinned notes, time-grouped note streams, and `⌘J` Quick Open with clean Markdown-stripped snippets.
- **Quick Capture & Automation** — One-key Today's Daily Note (`⌘D`), `opensidenotes://` URL scheme for Raycast / Alfred / Shortcuts, menu bar **"Append Clipboard to Today"**, and one-click Copy Markdown, Copy File Path, or Reveal in Finder.
- **Bilingual UI & In-App Updates** — Live **English / 简体中文** interface switching in *Settings → Appearance & Language*, built-in GitHub Releases updater with in-app DMG download progress, and an integrated Changelog viewer.

## Installation

### Download

Download the latest release from [GitHub Releases](https://github.com/mlhiter/open-sidenotes/releases):

| Architecture | Download |
|--------------|----------|
| Apple Silicon (M1 / M2 / M3 / M4) | [open-sidenotes-arm64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-arm64.dmg) |
| Intel (x86_64) | [open-sidenotes-x86_64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-x86_64.dmg) |

<details>
<summary>First launch note (macOS Gatekeeper)</summary>
<br>
Open Sidenotes is distributed as an unsigned open-source build. After dragging <code>open-sidenotes.app</code> to <b>Applications</b>:
<ol>
  <li>Right-click <b>open-sidenotes</b> in Applications and choose <b>Open</b>, then confirm in the dialog (or allow it under <b>System Settings → Privacy &amp; Security → Open Anyway</b>).</li>
  <li>If macOS reports that the app is damaged, clear the quarantine attribute and launch again:
    <pre><code>xattr -cr /Applications/open-sidenotes.app</code></pre>
  </li>
</ol>
</details>

### Build from Source

Requires macOS 14.0+ and Xcode 15+.

```bash
git clone https://github.com/mlhiter/open-sidenotes.git
cd open-sidenotes
xcodebuild -project open-sidenotes.xcodeproj -scheme open-sidenotes build
```

Run tests:

```bash
xcodebuild test -project open-sidenotes.xcodeproj -scheme open-sidenotes -destination 'platform=macOS' -only-testing:open-sidenotesTests
node --test scripts/changelog.test.mjs scripts/release-changelog.test.mjs
```

## Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| `⌘⌃Space` | Toggle Window *(customizable in Settings)* |
| `⌘\` | Toggle Sidebar / Notes Drawer |
| `⌘J` | Quick Open |
| `⌘D` | Open or Create Today's Daily Note |
| `⌘N` | New Note |
| `⌘F` | Find & Replace in Note |
| `⌘⇧T` | Toggle Task Checkbox on Current Line |
| `⌘⇧P` | Pin / Unpin Side Panel |
| `⌘,` | Open Settings |
| `/` | Open Slash Command & Template Menu |
| `Esc` | Dismiss Topmost Overlay, or Hide Window |

## URL Scheme

Integrate Open Sidenotes with Raycast, Alfred, Apple Shortcuts, or shell scripts:

```bash
# Show the side panel
open "opensidenotes://open"

# Create a new note with optional title and content
open "opensidenotes://new?title=Scratchpad&content=Hello%20world"

# Open today's daily note or append a line to it
open "opensidenotes://daily?append=-%20Follow%20up%20with%20design"

# Jump directly to a note by title or UUID
open "opensidenotes://note?title=Roadmap"
```

## Tech Stack

- **SwiftUI** + **AppKit (`NSTextView` / `NSVisualEffectView`)** for native macOS speed and ergonomics
- **Swift Package Manager**: [`swift-markdown`](https://github.com/swiftlang/swift-markdown) (CommonMark + GFM AST) and [`HighlighterSwift`](https://github.com/smittytone/HighlighterSwift) (code syntax highlighting)
- Local `.md` storage with YAML front matter and live filesystem watching
- Visual tokens, motion curves, and layout rules are documented in [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)

## License

MIT © mlhiter
