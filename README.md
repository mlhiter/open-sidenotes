<div align="center">

<img src="icon.png" alt="Open Sidenotes Icon" width="120" height="120">

# Open Sidenotes

**A minimal, local-first side panel for fast Markdown note-taking on macOS**

[![macOS](https://img.shields.io/badge/macOS-14.0+-black?style=flat-square&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5%20%2F%206-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)
[![Release](https://img.shields.io/github/v/release/mlhiter/open-sidenotes?style=flat-square)](https://github.com/mlhiter/open-sidenotes/releases)

</div>

---

## Preview

<div align="center">
<img src="screenshot.png" alt="Open Sidenotes Screenshot" width="800">
</div>

## Features

- **Unified Live Markdown Editor (`swift-markdown` AST)** — Typora-style live rendering that never mutates your underlying Markdown source:
  - Headings, bold, italic, strikethrough, quotes, horizontal rules, inline code, links, and syntax-highlighted fenced code blocks with one-click copy
  - Clickable `- [ ]` / `- [x]` checkboxes (or `⌘⇧T`), smart list/quote Enter continuation, `Tab` / `⇧Tab` indentation, and smart URL-on-selection paste
  - Full in-note Find & Replace (`⌘F`) with live match highlighting, jump-to-match scrolling, and undo-safe replacement
  - Paste (`⌘V`) or drag local images into `assets/` with inline previews and click-to-zoom lightbox
  - Native macOS Writing Tools support (macOS 15+)
- **Multi-Display & Flexible Side Panel** — Slides out on whichever display your pointer is on; switch between left/right docking, drag the inner edge to resize (340–760px, double-click edge to reset), pin the window open (`⌘⇧P`), or disable edge trigger to use shortcuts only
- **Full Light / Dark / System Appearance** — Editorial minimalism in warm paper light mode and low-glare charcoal dark mode
- **Local-First & Live Synced** — Plain `.md` files with YAML front matter, live directory watching so external edits (Obsidian, VS Code, Claude Code, Codex, git, iCloud) sync automatically, plus soft delete to macOS Trash
- **Fast Organization & Search** — Pin notes to top, filter by `#tags`, full-text search with contextual snippets in Drawer and Quick Open (`⌘J`), and one-key Daily Notes (`⌘D`)
- **Quick Capture & Automation** — `opensidenotes://` URL scheme (`open`, `new`, `daily`, `note`), menu bar "Append Clipboard to Today", and one-click Copy Markdown / Copy File Path / Reveal in Finder
- **In-App GitHub Release Updates** — Checks GitHub Releases with in-app DMG download progress and one-click installer launch, plus in-app Changelog viewer

## Installation

### Download

Download the latest release from [GitHub Releases](https://github.com/mlhiter/open-sidenotes/releases):

| Chip | Download |
|------|----------|
| Apple Silicon (M1/M2/M3/M4) | [open-sidenotes-arm64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-arm64.dmg) |
| Intel | [open-sidenotes-x86_64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-x86_64.dmg) |

### Build from Source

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
| `⌘⌃Space` | Toggle Window (customizable) |
| `⌘N` | New Note |
| `⌘J` | Quick Open |
| `⌘D` | Open or Create Today's Daily Note |
| `⌘F` | Find & Replace in Note |
| `⌘⇧T` | Toggle Task Checkbox on Current Line |
| `⌘⇧P` | Pin / Unpin Side Panel |
| `⌘,` | Open Settings |
| `/` | Open Slash Command & Template Menu |
| `Esc` | Dismiss Topmost Overlay, or Hide Window |

## URL Scheme

Automate quick capture from Raycast, Alfred, macOS Shortcuts, or terminal scripts:

```bash
open "opensidenotes://open"
open "opensidenotes://new?title=Scratchpad&content=Hello%20world"
open "opensidenotes://daily?append=-%20Follow%20up%20with%20design"
open "opensidenotes://note?title=Roadmap"
```

## Tech Stack

- **SwiftUI** + **AppKit (`NSTextView`)** for native macOS ergonomics
- **Swift Package Manager**: [`swift-markdown`](https://github.com/swiftlang/swift-markdown) (CommonMark + GFM AST) and [`HighlighterSwift`](https://github.com/smittytone/HighlighterSwift) (code syntax highlighting)
- Local `.md` storage with YAML front matter and live filesystem watching

## License

[MIT](LICENSE) © mlhiter
