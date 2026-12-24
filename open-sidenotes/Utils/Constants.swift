import Foundation

enum Constants {
    static let appName = "OpenSidenotes"
    static let defaultWelcomeTitle = "Welcome to Open Sidenotes"
    static let defaultWelcomeTags = ["#welcome", "#guide", "#markdown"]

    static let defaultWelcomeContent = """
A calm, local-first Markdown scratchpad docked at the edge of your Mac. Every note is a plain `.md` file — move your cursor into any line to edit the raw syntax, and move away to enjoy clean typography. #welcome #guide

## Priorities & Checklists
- [x] Click any checkbox or press `⌘⇧T` to toggle completion
- [ ] Try typing `/` on a new line to open the **Slash Command** menu
- [ ] Press `⌘J` to jump across notes or `⌘D` to open today's Daily Note
  - [ ] Press `Tab` / `Shift-Tab` to indent nested subtasks

## Nested Outliner & Formatting
- **Content is the interface** — syntax markers fold automatically when you aren't editing the line.
  - Nested bullet points display Logseq-style vertical indent guides for effortless scanning.
    - Supports **bold**, *italic*, ~~strikethrough~~, `inline code`, and [clickable links](https://github.com/mlhiter/open-sidenotes).
  - Add tags inline like #design or click **+ Tag** under the title to organize notes.

1. First ordered step — press `Return` to continue numbering automatically
2. Second step — press `Return` on an empty item to exit the list

> A great capture tool should feel like calm paper: immediate on entry, invisible while thinking.

## Code Blocks & Tables

```swift
// Warm Paper & Deep Slate Ink semantic canvas
static let canvas = AppTheme.dynamicColor(
    lightHex: "FCFBF9",
    darkHex:  "171B21"
)
```

| Shortcut | Action | Notes |
| -------- | ------ | ----- |
| `⌘⌃Space` | Toggle Panel | Or slide to screen edge |
| `⌘J` | Quick Open | Search notes & `#tags` |
| `⌘D` | Daily Note | Opens or creates today |
| `⌘\\` | Toggle Sidebar | Split View at `≥ 680 px` |
| `⌘⇧P` | Pin Panel | Keeps panel open on blur |

---

### Local Images & Portability
Paste a screenshot (`⌘V`) or drag any image directly into a note — it saves automatically under `assets/` with a relative Markdown link and inline preview.
"""

    static let defaultNotesDirectoryName = "OpenSidenotes"

    static func defaultNotesDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(defaultNotesDirectoryName, isDirectory: true)
    }
}
