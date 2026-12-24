import AppKit
import Testing
@testable import open_sidenotes

struct MarkdownRendererASTTests {
    @Test func preservesExactSourceWithEmojiChineseAndCodeBlocks() throws {
        let source = """
        # 🚀 标题 Heading

        普通文本 **加粗** 和 *斜体* 以及 ~~删除线~~ 还有 `inline` 和 [链接](https://example.com)

        > 引用文字 📷

        - [ ] 未完成任务 #work
        - [x] 已完成任务 #个人

        ---

        ```swift
        // #not-a-tag
        let greeting = "你好 🌍"
        ```
        """

        let rendered = MarkdownRenderer.shared.renderDocument(source, isDarkMode: false)

        #expect(rendered.attributedString.string == source)
        #expect(rendered.codeBlocks.count == 1)
        #expect(rendered.codeBlocks[0].language == "swift")
        #expect(rendered.codeBlocks[0].code.contains("你好 🌍"))
        #expect(rendered.taskItems.count == 2)
        #expect(rendered.taskItems[0].isChecked == false)
        #expect(rendered.taskItems[1].isChecked == true)
        #expect(rendered.quoteRanges.count == 1)
        #expect(rendered.horizontalRuleRanges.count == 1)

        // Verify checkbox state range points to exact space / 'x' character in UTF-16.
        let nsSource = source as NSString
        #expect(nsSource.substring(with: rendered.taskItems[0].stateCharacterRange) == " ")
        #expect(nsSource.substring(with: rendered.taskItems[1].stateCharacterRange) == "x")

        // Verify tags ignore code blocks and heading hashes.
        let tags = MarkdownRenderer.extractTags(from: source)
        #expect(tags == ["#work", "#个人"])
    }

    @Test func darkModeRenderingPreservesSourceAndStyles() {
        let source = "## Title\n\n`code` and **bold**"
        let rendered = MarkdownRenderer.shared.renderDocument(source, activeLineRange: NSRange(location: 0, length: 8), isDarkMode: true)
        #expect(rendered.attributedString.string == source)
    }

    @MainActor
    @Test func liveStylingPreservesSelectionAndTextInNoteTextView() {
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 400))
        let text = "# Hello 🌍\n\n- [ ] First task\n- [x] Done task"
        view.string = text
        let cursor = NSRange(location: 12, length: 0)
        view.setSelectedRange(cursor)
        view.applyLiveMarkdownStyling(activeLineRange: view.currentActiveLineRange())

        #expect(view.string == text)
        #expect(view.selectedRange() == cursor)
        #expect(view.renderedTaskItems.count == 2)
    }

    @Test func rendersMarkdownTablesAndPreservesSource() throws {
        let source = """
        | 名称 | 类型 | 说明 |
        | --- | :---: | ---: |
        | **Swift** | `lang` | 快速 |
        | Rust | lang | 安全 |
        """

        let rendered = MarkdownRenderer.shared.renderDocument(source, isDarkMode: false)
        #expect(rendered.attributedString.string == source)
        #expect(rendered.tables.count == 1)

        let table = try #require(rendered.tables.first)
        #expect(table.columnCount == 3)
        #expect(table.rows.count == 4)
        #expect(table.rows[0].isHeader == true)
        #expect(table.rows[1].isDelimiter == true)
        #expect(table.rows[2].isHeader == false && table.rows[2].isDelimiter == false)
        #expect(table.rows[0].pipeRanges.count == 4)
    }

    @Test func normalizesCodeLanguageAliasesAndHighlightsIncompleteCode() throws {
        #expect(MarkdownRenderer.normalizedHighlightLanguage("ts") == "typescript")
        #expect(MarkdownRenderer.normalizedHighlightLanguage("py") == "python")
        #expect(MarkdownRenderer.normalizedHighlightLanguage("sh") == "bash")
        #expect(MarkdownRenderer.normalizedHighlightLanguage("plain") == "")

        let source = """
          ```ts
          const greeting = "hello"
          func incomplete(
          ```
        """
        let rendered = MarkdownRenderer.shared.renderDocument(source, isDarkMode: false)
        #expect(rendered.attributedString.string == source)
        #expect(rendered.codeBlocks.count == 1)
        #expect(rendered.codeBlocks[0].language == "ts")
    }

    @MainActor
    @Test func typingAttributesMatchCodeBlockAndTableContext() throws {
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 360, height: 400))
        let source = """
        Intro

        ```swift
        let a = 1
        ```

        | Col 1 | Col 2 |
        | ----- | ----- |
        | A     | B     |
        """
        view.string = source
        let nsSource = source as NSString

        // Cursor inside code block body -> monospaced 13pt
        let codeRange = nsSource.range(of: "let a = 1")
        view.setSelectedRange(NSRange(location: codeRange.location + 2, length: 0))
        view.applyLiveMarkdownStyling(activeLineRange: view.currentActiveLineRange())
        let codeFont = try #require(view.typingAttributes[.font] as? NSFont)
        #expect(codeFont.isFixedPitch)

        // Cursor inside table -> monospaced 13pt
        let tableRange = nsSource.range(of: "| A")
        view.setSelectedRange(NSRange(location: tableRange.location + 2, length: 0))
        view.updateTypingAttributesForCurrentSelection()
        let tableFont = try #require(view.typingAttributes[.font] as? NSFont)
        #expect(tableFont.isFixedPitch)
        #expect(view.renderedTables.count == 1)
    }
}

struct MarkdownEditingActionsTests {
    @Test func smartNewlineContinuesTaskBulletOrderedAndQuoteLines() throws {
        // Task item
        let taskText = "- [x] Ship release"
        let taskEdit = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: taskText,
                selection: NSRange(location: (taskText as NSString).length, length: 0)
            )
        )
        #expect(taskEdit.replacementText == "\n- [ ] ")

        // Ordered list increments number
        let orderedText = "  3. Third item"
        let orderedEdit = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: orderedText,
                selection: NSRange(location: (orderedText as NSString).length, length: 0)
            )
        )
        #expect(orderedEdit.replacementText == "\n  4. ")

        // Empty list exits list by clearing line prefix
        let emptyBullet = "- "
        let exitEdit = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: emptyBullet,
                selection: NSRange(location: (emptyBullet as NSString).length, length: 0)
            )
        )
        #expect(exitEdit.replacementText == "")
        #expect(exitEdit.replacementRange == NSRange(location: 0, length: 2))

        // Quote continues
        let quoteText = "> Thought"
        let quoteEdit = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: quoteText,
                selection: NSRange(location: (quoteText as NSString).length, length: 0)
            )
        )
        #expect(quoteEdit.replacementText == "\n> ")
    }

    @Test func listIndentAndOutdentWorkSafely() throws {
        let line = "- item"
        let indentEdit = try #require(
            MarkdownEditingActions.listIndentEdit(in: line, selection: NSRange(location: 4, length: 0), outdent: false)
        )
        #expect(indentEdit.replacementText == "  ")
        #expect(indentEdit.newSelection == NSRange(location: 6, length: 0))

        let indented = "  - item"
        let outdentEdit = try #require(
            MarkdownEditingActions.listIndentEdit(in: indented, selection: NSRange(location: 6, length: 0), outdent: true)
        )
        #expect(outdentEdit.replacementRange == NSRange(location: 0, length: 2))
        #expect(outdentEdit.replacementText == "")
        #expect(outdentEdit.newSelection == NSRange(location: 4, length: 0))
    }

    @Test func toggleTaskSwitchesStateOrPromotesPlainLine() throws {
        let unchecked = "- [ ] Buy milk"
        let checkEdit = try #require(
            MarkdownEditingActions.toggleTaskOnCurrentLine(in: unchecked, selection: NSRange(location: 8, length: 0))
        )
        #expect(checkEdit.replacementText == "x")
        #expect((unchecked as NSString).substring(with: checkEdit.replacementRange) == " ")

        let plain = "Write tests"
        let promoteEdit = try #require(
            MarkdownEditingActions.toggleTaskOnCurrentLine(in: plain, selection: NSRange(location: 0, length: 0))
        )
        #expect(promoteEdit.replacementText == "- [ ] ")
    }

    @Test func smartLinkPasteWrapsSelectedTextWithURL() throws {
        let text = "Visit OpenAI today"
        let selection = (text as NSString).range(of: "OpenAI")
        let edit = try #require(
            MarkdownEditingActions.smartLinkPasteEdit(
                in: text,
                selection: selection,
                pastedString: "https://openai.com"
            )
        )
        #expect(edit.replacementText == "[OpenAI](https://openai.com)")

        // Non-URL paste does not hijack standard paste
        let nonURLEdit = MarkdownEditingActions.smartLinkPasteEdit(
            in: text,
            selection: selection,
            pastedString: "just plain words"
        )
        #expect(nonURLEdit == nil)
    }

    @Test func findMatchesHandlesEmojiUTF16OffsetsCaseInsensitively() {
        let text = "🚀 Alpha alpha ALPHA"
        let matches = MarkdownEditingActions.findMatches(of: "alpha", in: text)
        #expect(matches.count == 3)
        let nsText = text as NSString
        #expect(nsText.substring(with: matches[0]) == "Alpha")
        #expect(nsText.substring(with: matches[1]) == "alpha")
        #expect(nsText.substring(with: matches[2]) == "ALPHA")
    }

    @Test func codeBlockAutoCloseAutoIndentAndTabIndentation() throws {
        // Unclosed opening fence + Return auto-closes fence and places cursor inside
        let opening = "```swift"
        let autoClose = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: opening,
                selection: NSRange(location: (opening as NSString).length, length: 0)
            )
        )
        #expect(autoClose.replacementText == "\n\n```")
        #expect(autoClose.newSelection == NSRange(location: 9, length: 0))

        // Inside fenced code block: Return preserves indentation and does NOT continue Markdown lists
        let insideCode = "```swift\n  - not a list"
        let codeReturn = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: insideCode,
                selection: NSRange(location: (insideCode as NSString).length, length: 0)
            )
        )
        #expect(codeReturn.replacementText == "\n  ")
        #expect(MarkdownEditingActions.isInsideFencedCodeBlock(in: insideCode, at: (insideCode as NSString).length))

        // Tab & Shift-Tab inside code block indent/outdent by 2 spaces
        let indent = try #require(
            MarkdownEditingActions.codeBlockIndentEdit(
                in: insideCode,
                selection: NSRange(location: (insideCode as NSString).length, length: 0),
                outdent: false
            )
        )
        #expect(indent.replacementText == "  ")

        let outdent = try #require(
            MarkdownEditingActions.codeBlockIndentEdit(
                in: insideCode,
                selection: NSRange(location: (insideCode as NSString).length, length: 0),
                outdent: true
            )
        )
        #expect(outdent.replacementText == "- not a list")
    }

    @Test func tableTabNavigationAlignmentReturnAndRowColumnEdits() throws {
        let rawTable = """
        | 名称 | Value |
        | --- | ---: |
        | 中文 | 123 |
        """
        let nsRaw = rawTable as NSString

        // Tab from first header cell aligns table and moves to second header cell ("Value")
        let firstCellLoc = nsRaw.range(of: "名称").location
        let tab1 = try #require(
            MarkdownEditingActions.tableTabEdit(
                in: rawTable,
                selection: NSRange(location: firstCellLoc, length: 0),
                backward: false
            )
        )
        #expect(tab1.replacementText.contains("| 名称 | Value |"))
        #expect(tab1.replacementText.contains("| ---- | ----: |"))
        #expect((tab1.replacementText as NSString).substring(with: tab1.newSelection) == "Value")

        // Tab from last cell of last row appends a new row automatically
        let lastCellLoc = nsRaw.range(of: "123").location
        let tabAppend = try #require(
            MarkdownEditingActions.tableTabEdit(
                in: rawTable,
                selection: NSRange(location: lastCellLoc, length: 0),
                backward: false
            )
        )
        let appendedLines = tabAppend.replacementText.components(separatedBy: "\n")
        #expect(appendedLines.count == 4)
        #expect(appendedLines[3].hasPrefix("| "))

        // Return on an empty last row exits the table cleanly
        let emptyTailTable = """
        | A | B |
        | --- | --- |
        |   |   |
        """
        let exitEdit = try #require(
            MarkdownEditingActions.smartNewlineEdit(
                in: emptyTailTable,
                selection: NSRange(location: (emptyTailTable as NSString).length - 2, length: 0)
            )
        )
        let afterExit = (emptyTailTable as NSString).replacingCharacters(in: exitEdit.replacementRange, with: exitEdit.replacementText)
        #expect(afterExit == "| A | B |\n| --- | --- |\n\n")

        // Insert column right adds a new column across all rows
        let addCol = try #require(
            MarkdownEditingActions.insertTableColumnEdit(
                in: rawTable,
                selection: NSRange(location: firstCellLoc, length: 0)
            )
        )
        #expect(addCol.replacementText.contains("Column 3"))
    }

    @MainActor
    @Test func slashCommandCodeBlockAndTableInsertionsReplaceRangeAccurately() throws {
        let codeEdit = UnifiedMarkdownCoordinator.codeBlockEdit(
            replacing: NSRange(location: 0, length: 5),
            language: .swift
        )
        #expect(codeEdit.replacementText == "```swift\n\n```")
        #expect(codeEdit.newSelection == NSRange(location: 9, length: 0))

        let tableCmd = try #require(SlashCommand.allCommands.first { $0.trigger == "table" })
        let resolved = UnifiedMarkdownCoordinator.resolveTemplateAndCursorOffset(for: tableCmd)
        #expect(!resolved.template.contains(SlashCommand.cursorMarker))
        #expect(resolved.template.contains("| Column 1 | Column 2 | Column 3 |"))
        #expect(resolved.cursorOffsetUTF16 > 0)
        #expect(resolved.cursorOffsetUTF16 < (resolved.template as NSString).length)
    }
}

@MainActor
struct WorkspaceAndWindowTests {
    @Test func escapeDismissesOverlaysInPriorityOrderBeforeHidingWindow() {
        let coordinator = WorkspaceOverlayCoordinator.shared
        coordinator.reset()
        defer { coordinator.reset() }

        var dismissed: [String] = []
        coordinator.setActive(.findBar, active: true) {
            dismissed.append("findBar")
            coordinator.setActive(.findBar, active: false)
        }
        coordinator.setActive(.drawer, active: true) {
            dismissed.append("drawer")
            coordinator.setActive(.drawer, active: false)
        }
        coordinator.setActive(.tagPicker, active: true) {
            dismissed.append("tagPicker")
            coordinator.setActive(.tagPicker, active: false)
        }
        coordinator.setActive(.quickOpen, active: true) {
            dismissed.append("quickOpen")
            coordinator.setActive(.quickOpen, active: false)
        }
        coordinator.setActive(.slashMenu, active: true) {
            dismissed.append("slashMenu")
            coordinator.setActive(.slashMenu, active: false)
        }

        #expect(coordinator.handleEscape() == true)
        #expect(coordinator.handleEscape() == true)
        #expect(coordinator.handleEscape() == true)
        #expect(coordinator.handleEscape() == true)
        #expect(coordinator.handleEscape() == true)
        #expect(coordinator.handleEscape() == false)
        #expect(dismissed == ["slashMenu", "quickOpen", "tagPicker", "drawer", "findBar"])
    }

    @Test func multiDisplayFramesSupportBothDockSides() {
        let secondaryDisplay = NSRect(x: -1920, y: 0, width: 1920, height: 1080)

        let rightShown = SideNotesWindowController.shownFrame(in: secondaryDisplay, width: 440, side: .right)
        let rightHidden = SideNotesWindowController.hiddenFrame(in: secondaryDisplay, width: 440, side: .right)
        #expect(rightShown.maxX == secondaryDisplay.maxX)
        #expect(rightHidden.minX == secondaryDisplay.maxX)
        #expect(rightShown.minY == secondaryDisplay.minY + SideNotesWindowController.verticalScreenInset)
        #expect(rightShown.maxY == secondaryDisplay.maxY - SideNotesWindowController.verticalScreenInset)

        let leftShown = SideNotesWindowController.shownFrame(in: secondaryDisplay, width: 440, side: .left)
        let leftHidden = SideNotesWindowController.hiddenFrame(in: secondaryDisplay, width: 440, side: .left)
        #expect(leftShown.minX == secondaryDisplay.minX)
        #expect(leftHidden.maxX == secondaryDisplay.minX)
        #expect(leftShown.height == secondaryDisplay.height - SideNotesWindowController.verticalScreenInset * 2)
    }

    @Test func edgeActivationIgnoresSharedMultiDisplaySeamsAcrossEntireEdge() {
        let leftDisplay = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let rightDisplay = NSRect(x: 1440, y: 0, width: 2560, height: 1440)
        let displays = [leftDisplay, rightDisplay]

        // Shared seam: left display's right edge and right display's left edge are disabled
        // across the entire edge, including the taller display's protruding top segment.
        #expect(SideNotesWindowController.hasAdjacentScreen(to: leftDisplay, in: displays, on: .right) == true)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: rightDisplay, in: displays, on: .left) == true)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 1439, y: 450), in: leftDisplay, allScreenFrames: displays, dockSide: .right) == false)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 1441, y: 450), in: rightDisplay, allScreenFrames: displays, dockSide: .left) == false)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 1441, y: 1200), in: rightDisplay, allScreenFrames: displays, dockSide: .left) == false)

        // Outer physical edges still trigger normally.
        #expect(SideNotesWindowController.hasAdjacentScreen(to: rightDisplay, in: displays, on: .right) == false)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: leftDisplay, in: displays, on: .left) == false)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 3999, y: 600), in: rightDisplay, allScreenFrames: displays, dockSide: .right) == true)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 1, y: 450), in: leftDisplay, allScreenFrames: displays, dockSide: .left) == true)

        // Exact inclusive boundary on rightmost screen still maps to the right display.
        #expect(SideNotesWindowController.screenFrameContaining(point: NSPoint(x: 4000, y: 600), in: displays) == rightDisplay)
    }

    @Test func verticallyStackedAndCornerTouchingDisplaysKeepOuterHorizontalEdgesActive() {
        let bottomDisplay = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let topDisplay = NSRect(x: 0, y: 900, width: 2560, height: 1440)
        let stacked = [bottomDisplay, topDisplay]

        #expect(SideNotesWindowController.hasAdjacentScreen(to: bottomDisplay, in: stacked, on: .right) == false)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: bottomDisplay, in: stacked, on: .left) == false)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: topDisplay, in: stacked, on: .right) == false)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: topDisplay, in: stacked, on: .left) == false)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 1439, y: 450), in: bottomDisplay, allScreenFrames: stacked, dockSide: .right) == true)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 2559, y: 1400), in: topDisplay, allScreenFrames: stacked, dockSide: .right) == true)

        // Diagonal corner touch (zero vertical overlap) is not a shared horizontal seam.
        let cornerDisplay = NSRect(x: 1440, y: 900, width: 1920, height: 1080)
        let diagonal = [bottomDisplay, cornerDisplay]
        #expect(SideNotesWindowController.hasAdjacentScreen(to: bottomDisplay, in: diagonal, on: .right) == false)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: cornerDisplay, in: diagonal, on: .left) == false)
    }

    @Test func tripleHorizontalDisplaysOnlyTriggerOnOutermostEdges() {
        let left = NSRect(x: -1920, y: 0, width: 1920, height: 1080)
        let center = NSRect(x: 0, y: 0, width: 2560, height: 1440)
        let right = NSRect(x: 2560, y: 0, width: 1920, height: 1080)
        let displays = [left, center, right]

        #expect(SideNotesWindowController.hasAdjacentScreen(to: center, in: displays, on: .left) == true)
        #expect(SideNotesWindowController.hasAdjacentScreen(to: center, in: displays, on: .right) == true)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 1, y: 500), in: center, allScreenFrames: displays, dockSide: .left) == false)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 2559, y: 500), in: center, allScreenFrames: displays, dockSide: .right) == false)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: -1919, y: 500), in: left, allScreenFrames: displays, dockSide: .left) == true)
        #expect(SideNotesWindowController.isPointAtTriggerEdge(NSPoint(x: 4479, y: 500), in: right, allScreenFrames: displays, dockSide: .right) == true)
    }

    @Test func panelWidthClampsToSupportedRange() {
        #expect(ShortcutSettings.clampPanelWidth(120) == ShortcutSettings.minPanelWidth)
        #expect(ShortcutSettings.clampPanelWidth(1200) == ShortcutSettings.maxPanelWidth)
        #expect(ShortcutSettings.clampPanelWidth(500) == 500)
    }
}

struct StorageSyncAndSearchExtendedTests {
    @Test func pinnedNotesPersistAndSortFirst() async throws {
        try await StorageTestLock.shared.run {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("open-sidenotes-pin-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }

            let storage = FileStorageService(volatileStorageDirectory: dir)
            let olderPinned = Note(
                title: "Pinned",
                content: "important",
                createdAt: Date(timeIntervalSince1970: 100),
                updatedAt: Date(timeIntervalSince1970: 100),
                isPinned: true
            )
            let newerRegular = Note(
                title: "Regular",
                content: "recent",
                createdAt: Date(timeIntervalSince1970: 500),
                updatedAt: Date(timeIntervalSince1970: 500),
                isPinned: false
            )

            try await storage.saveNote(newerRegular)
            try await storage.saveNote(olderPinned)

            let reloaded = try await FileStorageService(volatileStorageDirectory: dir).loadAllNotes()
            #expect(reloaded.first?.id == olderPinned.id)
            #expect(reloaded.first?.isPinned == true)
            #expect(reloaded.last?.isPinned == false)
        }
    }

    @Test func externalPlainMarkdownFileUsesFilenameTitleAndStableIdentity() async throws {
        try await StorageTestLock.shared.run {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("open-sidenotes-ext-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }

            let externalFile = dir.appendingPathComponent("Meeting Sync.md")
            try "# Notes\nExternal edit #project".write(to: externalFile, atomically: true, encoding: .utf8)

            let storage = FileStorageService(volatileStorageDirectory: dir)
            let firstLoad = try await storage.loadAllNotes()
            let secondLoad = try await storage.loadAllNotes()

            let first = try #require(firstLoad.first)
            let second = try #require(secondLoad.first)
            #expect(first.title == "Meeting Sync")
            #expect(first.id == second.id)
        }
    }

    @MainActor
    @Test func noteStoreReloadsExternalFileChangesAndImmediateFlushPersistsBeforeSwitch() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("open-sidenotes-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let storage = FileStorageService(volatileStorageDirectory: dir)
        let store = NoteStore(fileStorage: storage, enableFileWatching: false)
        await store.loadNotes()

        let noteA = await store.addNote(title: "Note A", content: "initial")
        store.updateNoteImmediately(noteID: noteA.id, title: "Note A", content: "flushed before switch #alpha")

        // Simulate external agent creating a new markdown file directly in the folder
        let externalURL = dir.appendingPathComponent("Agent Scratchpad.md")
        try "Generated by CLI #agent".write(to: externalURL, atomically: true, encoding: .utf8)

        let beforeGen = store.externalSyncGeneration
        await store.reloadFromExternalChanges()

        #expect(store.externalSyncGeneration == beforeGen + 1)
        #expect(store.notes.contains(where: { $0.title == "Agent Scratchpad" }))
        #expect(store.getNote(by: noteA.id)?.content == "flushed before switch #alpha")
        #expect(store.allTags.contains("#alpha"))
        #expect(store.allTags.contains("#agent"))
        #expect(store.tagSummaries.contains(TagSummary(name: "#alpha", noteCount: 1)))
        #expect(store.tagSummaries.contains(TagSummary(name: "#agent", noteCount: 1)))
    }

    @Test func tagSummariesSortByFrequencyAndFilterWithSmartRanking() {
        let notes = [
            Note(title: "One", content: "Body #work #Work #design", tags: ["#work", "#swift"]),
            Note(title: "Two", content: "Body #work #workflow", tags: ["#design"]),
            Note(title: "Three", content: "Body #个人 #alpha", tags: ["#work"])
        ]

        let indexed = QuickOpenSearchService.buildIndex(from: notes)
        let summaries = TagSummary.build(from: indexed)

        // #work appears in 3 notes (deduplicated within Note One despite front-matter + inline + casing)
        #expect(summaries.first == TagSummary(name: "#work", noteCount: 3))
        #expect(summaries[1] == TagSummary(name: "#design", noteCount: 2))

        // Remaining tags have count 1 and tie-break by localizedCaseInsensitiveCompare
        let singleCountNames = summaries.dropFirst(2).map(\.name)
        let expectedTieBreakOrder = ["#alpha", "#swift", "#workflow", "#个人"].sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
        #expect(singleCountNames == expectedTieBreakOrder)

        // Filtering strips leading '#' and ranks exact > prefix > contains > subsequence
        let workMatches = TagSummary.filter(summaries, query: "#work")
        #expect(workMatches.map(\.name) == ["#work", "#workflow"])

        let bareMatches = TagSummary.filter(summaries, query: "dsg")
        #expect(bareMatches.map(\.name) == ["#design"])

        let chineseMatches = TagSummary.filter(summaries, query: "个人")
        #expect(chineseMatches.map(\.name) == ["#个人"])

        #expect(TagSummary.filter(summaries, query: "   ") == summaries)
        #expect(TagSummary.filter(summaries, query: "#") == summaries)
    }

    @Test func hashSearchHelpersAndCombinedTagKeywordFilteringWork() throws {
        let bare = try #require(QuickOpenSearchService.activeHashToken(in: "#"))
        #expect(bare.query == "")

        let prefix = try #require(QuickOpenSearchService.activeHashToken(in: "meeting #de"))
        #expect(prefix.query == "de")
        #expect(QuickOpenSearchService.replacingActiveHashToken(in: "meeting #de", with: "#design") == "meeting #design ")

        // Trailing space ends active tag autocomplete; mid-word '#' and '##' do not trigger
        #expect(QuickOpenSearchService.activeHashToken(in: "#design ") == nil)
        #expect(QuickOpenSearchService.activeHashToken(in: "https://example.com#anchor") == nil)
        #expect(QuickOpenSearchService.activeHashToken(in: "##heading") == nil)

        #expect(QuickOpenSearchService.textQueryWithoutTags(from: "#design sidebar layout") == "sidebar layout")
        #expect(QuickOpenSearchService.hashTagTokens(from: "#Design # sidebar #work") == ["#design", "#work"])

        let designNote = Note(title: "Sidebar Polish", content: "Clean spacing", tags: ["#design"])
        let devNote = Note(title: "Sidebar Build", content: "Compile scripts", tags: ["#dev"])
        let untaggedNote = Note(title: "Scratch", content: "# Heading without tags")

        // Prefix #des matches front-matter #design note before full tag is typed
        let prefixResults = QuickOpenSearchService.sidebarNotes(
            from: [designNote, devNote, untaggedNote],
            query: "#des"
        )
        #expect(prefixResults.map(\.id) == [designNote.id])

        // Combined #tag + prose keyword requires both to match
        let combinedResults = QuickOpenSearchService.sidebarNotes(
            from: [designNote, devNote, untaggedNote],
            query: "#design Sidebar"
        )
        #expect(combinedResults.map(\.id) == [designNote.id])

        let mismatchedCombined = QuickOpenSearchService.sidebarNotes(
            from: [designNote, devNote, untaggedNote],
            query: "#design Compile"
        )
        #expect(mismatchedCombined.isEmpty)

        // Bare '#' surfaces only notes that have tags (ignoring Markdown '# Heading')
        let bareHashResults = QuickOpenSearchService.sidebarNotes(
            from: [designNote, devNote, untaggedNote],
            query: "#"
        )
        #expect(Set(bareHashResults.map(\.id)) == Set([designNote.id, devNote.id]))
    }

    @Test func fullTextSearchFindsMatchPast2400CharsAndExtractsSnippet() {
        let filler = String(repeating: "lorem ipsum dolor sit amet ", count: 140) // > 3700 chars
        let longNote = Note(title: "Long Doc", content: filler + "NEEDLE_AT_THE_END #deep")
        let otherNote = Note(title: "Short", content: "nothing relevant")

        let results = QuickOpenSearchService.rankedNotes(
            from: [otherNote, longNote],
            query: "NEEDLE_AT_THE_END",
            recentNoteIDs: []
        )
        #expect(results.first?.id == longNote.id)

        let tagResults = QuickOpenSearchService.rankedNotes(
            from: [otherNote, longNote],
            query: "",
            recentNoteIDs: [],
            tagFilter: "#deep"
        )
        #expect(tagResults.map(\.id) == [longNote.id])

        let snippet = QuickOpenSearchService.previewSnippet(for: longNote, query: "NEEDLE_AT_THE_END")
        #expect(snippet.hasPrefix("…"))
        #expect(snippet.contains("NEEDLE_AT_THE_END"))
    }

    @Test func previewSnippetStripsRawMarkdownMarkers() {
        let note = Note(
            title: "Daily",
            content: """
            # Daily Note 2026-12-23
            ## Priorities
            - [ ]
            - [ ] Ship **clean** `preview` with [docs](https://example.com)
            > Calm writing
            """
        )

        let preview = QuickOpenSearchService.previewSnippet(for: note, query: "")
        #expect(!preview.contains("##"))
        #expect(!preview.contains("- [ ]"))
        #expect(!preview.contains("[ ]"))
        #expect(!preview.contains("**"))
        #expect(!preview.contains("`"))
        #expect(!preview.contains("https://example.com"))
        #expect(preview.contains("Daily Note 2026-12-23"))
        #expect(preview.contains("Ship clean preview with docs"))
    }

    @Test func rendererTracksInlineCodeHashtagsAndNestedListIndentLevels() {
        let source = """
        - Parent item with `code` #design
          - Nested child item
            - [ ] Deep task
        """
        let rendered = MarkdownRenderer.shared.renderDocument(source, isDarkMode: true)
        #expect(rendered.attributedString.string == source)
        #expect(rendered.inlineCodeRanges.count == 1)
        #expect(rendered.hashtagRanges.count == 1)
        #expect(rendered.listItems.count == 3)
        #expect(rendered.listItems.map(\.indentLevel) == [0, 1, 2])
        #expect(rendered.listItems.last?.isTask == true)
    }

    @MainActor
    @Test func inlineCodeAndHashtagCapsulesPreserveVisibleSpacingOnBothSides() throws {
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 640, height: 600))
        view.textContainerInset = NSSize(width: 24, height: 24)
        view.textContainer?.lineFragmentPadding = 0

        let source = """
        #welcome #guide
        Add tags inline like #design or #design, done.
        Press `Tab` / `Shift-Tab` to indent and `inline code`, okay.
        使用`git`命令处理。
        Every note is a plain `.md` file
        """
        view.string = source
        let nsSource = source as NSString
        let activeLine = nsSource.lineRange(for: nsSource.range(of: "`.md`"))
        view.applyLiveMarkdownStyling(activeLineRange: activeLine)

        let manager = try #require(view.layoutManager)
        let container = try #require(view.textContainer)
        manager.ensureLayout(for: container)

        func glyphBoundingRect(for substring: String, in lineSubstring: String? = nil) throws -> NSRect {
            let searchRange = lineSubstring.map { nsSource.range(of: $0) } ?? NSRange(location: 0, length: nsSource.length)
            let range = nsSource.range(of: substring, options: [], range: searchRange)
            #expect(range.location != NSNotFound)
            let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var rect = manager.boundingRect(forGlyphRange: glyphs, in: container)
            rect.origin.x += view.textContainerOrigin.x
            rect.origin.y += view.textContainerOrigin.y
            return rect
        }

        // 1. Consecutive hashtags `#welcome #guide` stay clearly separated
        let welcomeCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "#welcome")).first)
        let guideCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "#guide")).first)
        #expect(guideCapsule.minX - welcomeCapsule.maxX >= 3.5)

        // 2. `#design` surrounded by spaces has visible breathing room on both sides
        let designLine = "Add tags inline like #design or #design, done."
        let designLineRange = nsSource.range(of: designLine)
        let likeRect = try glyphBoundingRect(for: "like", in: designLine)
        let firstDesignRange = nsSource.range(of: "#design", options: [], range: designLineRange)
        let firstDesignCapsule = try #require(view.capsuleRects(for: firstDesignRange).first)
        let orRect = try glyphBoundingRect(for: "or", in: designLine)
        #expect(firstDesignCapsule.minX - likeRect.maxX >= 3.0)
        #expect(orRect.minX - firstDesignCapsule.maxX >= 3.0)

        // 3. `#design,` followed directly by a comma stays separated without stretching the pill width
        let secondDesignSearch = NSRange(
            location: NSMaxRange(firstDesignRange),
            length: NSMaxRange(designLineRange) - NSMaxRange(firstDesignRange)
        )
        let secondDesignRange = nsSource.range(of: "#design", options: [], range: secondDesignSearch)
        let secondDesignCapsule = try #require(view.capsuleRects(for: secondDesignRange).first)
        let commaRect = try glyphBoundingRect(for: ",", in: designLine)
        #expect(commaRect.minX - secondDesignCapsule.maxX >= 2.0)
        #expect(abs(secondDesignCapsule.width - firstDesignCapsule.width) < 1.0)

        // 4. Folded inline code pills stay separated from words, slash separators, and trailing commas
        let codeLine = "Press `Tab` / `Shift-Tab` to indent and `inline code`, okay."
        let tabCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "Tab", options: [], range: nsSource.range(of: codeLine))).first)
        let slashRect = try glyphBoundingRect(for: "/", in: codeLine)
        let shiftTabCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "Shift-Tab", options: [], range: nsSource.range(of: codeLine))).first)
        #expect(slashRect.minX - tabCapsule.maxX >= 3.0)
        #expect(shiftTabCapsule.minX - slashRect.maxX >= 3.0)

        let inlineCodeCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "inline code")).first)
        let codeCommaRect = try glyphBoundingRect(for: ",", in: codeLine)
        #expect(codeCommaRect.minX - inlineCodeCapsule.maxX >= 2.0)

        // 5. Inline code directly adjacent to CJK text without spaces stays separated on both sides
        let cjkLine = "使用`git`命令处理。"
        let beforeCJKRect = try glyphBoundingRect(for: "用", in: cjkLine)
        let gitCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "git")).first)
        let afterCJKRect = try glyphBoundingRect(for: "命", in: cjkLine)
        #expect(gitCapsule.minX - beforeCJKRect.maxX >= 3.0)
        #expect(afterCJKRect.minX - gitCapsule.maxX >= 3.0)

        // 6. Active inline code line keeps backticks inside the capsule and separates from surrounding words
        let activeLineText = "Every note is a plain `.md` file"
        let plainRect = try glyphBoundingRect(for: "plain", in: activeLineText)
        let mdActiveCapsule = try #require(view.capsuleRects(for: nsSource.range(of: "`.md`")).first)
        let fileRect = try glyphBoundingRect(for: "file", in: activeLineText)
        #expect(mdActiveCapsule.minX - plainRect.maxX >= 3.0)
        #expect(fileRect.minX - mdActiveCapsule.maxX >= 3.0)

        // 7. Underlying Markdown text stays untouched
        #expect(view.string == source)
    }

    @Test func localizationSupportsEnglishDefaultAndSimplifiedChinese() {
        #expect(L10n.text("Notes", zh: "笔记", language: .english) == "Notes")
        #expect(L10n.text("Notes", zh: "笔记", language: .simplifiedChinese) == "笔记")
        #expect(L10n.charStats(charCount: 1, language: .english) == "Saved · 1 char")
        #expect(L10n.charStats(charCount: 42, language: .english) == "Saved · 42 chars")
        #expect(L10n.charStats(charCount: 42, language: .simplifiedChinese) == "已保存 · 42 字")

        let edition = ChangelogEdition(
            id: "2026-12-23-test",
            date: "2026-12-23",
            title: "Test",
            changes: [ChangelogChange(kind: "新增", text: "Item")]
        )
        #expect(edition.dateLabel(isLatest: true, language: .english) == "Latest · 2026.12.23")
        #expect(edition.dateLabel(isLatest: true, language: .simplifiedChinese) == "本次更新 · 2026.12.23")
    }

    @MainActor
    @Test func frontMatterAndInlineTagsPersistAndManageCleanly() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("open-sidenotes-tags-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let storage = FileStorageService(volatileStorageDirectory: dir)
        let store = NoteStore(fileStorage: storage, enableFileWatching: false, autoLoad: false)
        await store.loadNotes()

        let created = await store.addNote(
            title: "Tagged Note",
            content: "Body with #inline",
            tags: ["design", "#Design", "daily"]
        )
        #expect(created.tags == ["#design", "#daily"])
        #expect(created.combinedTags == ["#design", "#daily", "#inline"])

        await store.addTag("project", to: created.id)
        await store.removeTag("daily", from: created.id)

        let reloaded = try await FileStorageService(volatileStorageDirectory: dir).loadAllNotes()
        let saved = try #require(reloaded.first(where: { $0.id == created.id }))
        #expect(saved.tags == ["#design", "#project"])
        #expect(saved.combinedTags == ["#design", "#project", "#inline"])
    }

    @Test func slashCommandsAreCuratedAndSupportBilingualSearch() {
        let triggers = Set(SlashCommand.allCommands.map(\.trigger))
        #expect(triggers.contains("divider"))
        #expect(triggers.contains("code"))
        #expect(triggers.contains("table"))
        #expect(triggers.contains("daily"))
        #expect(!triggers.contains("bold"))
        #expect(!triggers.contains("italic"))
        #expect(!triggers.contains("link"))
        #expect(!triggers.contains("today"))
        #expect(!triggers.contains("issue"))

        let zhMatches = SlashCommand.filter(by: "/分割线")
        #expect(zhMatches.first?.trigger == "divider")
    }
}

struct UpdateAndURLActionTests {
    @Test func semverComparisonHandlesPrefixesAndPrereleases() {
        #expect(GitHubUpdateService.compareVersions("v0.13.0", "0.12.1") == .orderedDescending)
        #expect(GitHubUpdateService.compareVersions("0.13.0", "0.13.0-beta.1") == .orderedDescending)
        #expect(GitHubUpdateService.compareVersions("0.13.0-beta.2", "0.13.0-beta.1") == .orderedDescending)
        #expect(GitHubUpdateService.compareVersions("0.12.1", "v0.12.1") == .orderedSame)
    }

    @Test func preferredAssetSelectsMatchingArchitectureOrFallback() {
        let assets = [
            GitHubRelease.Asset(name: "open-sidenotes-x86_64.dmg", browserDownloadUrl: "https://example.com/intel.dmg", size: 100),
            GitHubRelease.Asset(name: "open-sidenotes-arm64.dmg", browserDownloadUrl: "https://example.com/arm.dmg", size: 100)
        ]

        #expect(GitHubUpdateService.preferredAsset(from: assets, isArm64: true)?.name == "open-sidenotes-arm64.dmg")
        #expect(GitHubUpdateService.preferredAsset(from: assets, isArm64: false)?.name == "open-sidenotes-x86_64.dmg")

        let universalOnly = [
            GitHubRelease.Asset(name: "open-sidenotes-universal.dmg", browserDownloadUrl: "https://example.com/u.dmg", size: 100)
        ]
        #expect(GitHubUpdateService.preferredAsset(from: universalOnly, isArm64: true)?.name == "open-sidenotes-universal.dmg")
    }

    @Test func urlSchemeParserRoutesAllSupportedActions() throws {
        #expect(AppURLAction.parse(try #require(URL(string: "opensidenotes://open"))) == .open)
        #expect(
            AppURLAction.parse(try #require(URL(string: "opensidenotes://new?title=Ideas&content=Hello%20World")))
            == .newNote(title: "Ideas", content: "Hello World")
        )
        #expect(
            AppURLAction.parse(try #require(URL(string: "opensidenotes://daily?append=Ship%20v1")))
            == .daily(append: "Ship v1")
        )

        let id = UUID()
        #expect(
            AppURLAction.parse(try #require(URL(string: "opensidenotes://note?id=\(id.uuidString)")))
            == .openNoteByID(id)
        )
        #expect(
            AppURLAction.parse(try #require(URL(string: "opensidenotes://note?title=Roadmap")))
            == .openNoteByTitle("Roadmap")
        )
        #expect(AppURLAction.parse(try #require(URL(string: "https://example.com"))) == nil)
    }
}
