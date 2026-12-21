<div align="center">

<img src="icon.png" alt="Open Sidenotes Icon" width="120" height="120">

# Open Sidenotes

**A minimal, elegant side panel for quick note-taking on macOS**

[![macOS](https://img.shields.io/badge/macOS-11.0+-black?style=flat-square&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)
[![Release](https://img.shields.io/github/v/release/mlhiter/open-sidenotes?style=flat-square)](https://github.com/mlhiter/open-sidenotes/releases)

</div>

---

## Preview

<div align="center">
<img src="screenshot.png" alt="Open Sidenotes Screenshot" width="800">
</div>

## Features

- **Edge Activation** — Move your mouse to the right edge of the screen to reveal the notes panel
- **Keyboard Shortcut** — Toggle window with customizable global shortcut (default: ⌘⌃Space)
- **Live Markdown** — Typora-style editing with real-time rendering while preserving source syntax
- **Auto Save** — Your notes are automatically saved as you type
- **Smart Auto-Hide** — Configurable auto-hide when mouse exits (0-3s delay)
- **Session Restore** — Automatically reopens your last note on launch
- **In-App Updates** — Automatic update checking with one-click download from GitHub Releases
- **Customizable Settings** — Control Dock icon, storage location, and window behavior
- **Lightweight** — Native SwiftUI app with minimal resource usage
- **Always Available** — Works across all spaces and during full-screen apps
- **Local Storage** — Notes stored as Markdown files in customizable directory

## Installation

### Download

Download the latest release from [GitHub Releases](https://github.com/mlhiter/open-sidenotes/releases):

| Chip | Download |
|------|----------|
| Apple Silicon (M1/M2/M3) | [open-sidenotes-arm64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-arm64.dmg) |
| Intel | [open-sidenotes-x86_64.dmg](https://github.com/mlhiter/open-sidenotes/releases/latest/download/open-sidenotes-x86_64.dmg) |

### Build from Source

```bash
git clone https://github.com/mlhiter/open-sidenotes.git
cd open-sidenotes
xcodebuild -project open-sidenotes.xcodeproj -scheme open-sidenotes build
```

## Usage

1. Launch the app — it runs as a menu bar utility
2. **Show panel**: Move mouse to the right edge OR press `⌘⌃Space`
3. Start writing in Markdown with live rendering
4. **Hide panel**: Move to edge again, press shortcut again, or let it auto-hide
5. Access settings from the menu bar icon

### Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| `⌘⌃Space` | Toggle Window (customizable) |
| `⌘ F` | Find & Replace |
| `⌘ N` | New Note |

### Settings

Access settings to customize:
- **Appearance**: Show/hide Dock icon (requires restart)
- **Storage Location**: Choose where notes are saved
- **Window Behavior**: Enable auto-hide with custom delay (0-3s)
- **Keyboard Shortcuts**: Record custom shortcut for window toggle
- **Software Updates**: Check for updates manually or automatically (daily)

### Images

Paste a screenshot with **⌘V** or drag image files from Finder into the note body.
Dropping files on empty space below the text appends them to the note.
Each image is copied into `assets/` in your notes folder. The editor inserts an
editable link such as `![Image](assets/example.png)` and shows a live preview
directly below each image link. Only local files directly inside `assets/` are previewed.

Keep `assets/` with your Markdown files when moving or backing up notes.
Removing a link leaves its file in place so undo and other notes can still use it.

### Markdown Support

```markdown
# Heading 1
## Heading 2

**bold** and *italic*

`inline code`

- List item
- Another item

1. Numbered
2. List

- [ ] Task list (uncompleted)
- [x] Task list (completed with strikethrough)
```

## Tech Stack

- **SwiftUI** + **AppKit** for native macOS experience
- **NSTextView** for rich text editing
- File-based storage with YAML front matter
- Zero external dependencies

## Contributing

Contributions are welcome! Feel free to:

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing`)
5. Open a Pull Request

## License

[MIT](LICENSE) © mlhiter

---

<div align="center">

**[Report Bug](https://github.com/mlhiter/open-sidenotes/issues)** · **[Request Feature](https://github.com/mlhiter/open-sidenotes/issues)**

</div>
