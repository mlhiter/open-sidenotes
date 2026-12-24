import Testing
import SwiftUI
import AppKit
@testable import open_sidenotes

struct open_sidenotesTests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
    }

}

@MainActor
struct CodeBlockCopyTests {

    @Test func noteTextViewCopiesCodeBlockToClipboard() throws {
        let source = """
        Intro text

        ```swift
        let x = 42
        ```
        """
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 300))
        view.string = source
        view.applyLiveMarkdownStyling()

        let block = try #require(view.renderedCodeBlocks.first)
        #expect(block.language == "swift")
        #expect(block.code == "let x = 42")

        NSPasteboard.general.clearContents()
        view.copyCodeBlock(block)

        let clipboardContent = NSPasteboard.general.string(forType: .string)
        #expect(clipboardContent == "let x = 42")
    }

    @Test func codeBlockHeaderCopyButtonStaysVerticallyCenteredInsideHeaderStrip() throws {
        let cases: [(name: String, source: String)] = [
            (
                "after paragraph with paragraphSpacingBefore",
                """
                Intro text

                ```swift
                let x = 42
                ```
                """
            ),
            (
                "at start of document",
                """
                ```swift
                let x = 42
                ```
                """
            ),
            (
                "single-line unclosed fence",
                """
                Intro text

                ```swift
                """
            )
        ]

        for testCase in cases {
            let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 360, height: 300))
            view.textContainerInset = NSSize(width: 24, height: 84)
            view.string = testCase.source
            view.applyLiveMarkdownStyling()
            if let container = view.textContainer {
                view.layoutManager?.ensureLayout(for: container)
            }

            let block = try #require(view.renderedCodeBlocks.first, "Missing code block for \(testCase.name)")
            let geometry = try #require(view.codeBlockVisualGeometry(for: block), "Missing geometry for \(testCase.name)")
            let headerRect = try #require(geometry.headerRect, "Missing headerRect for \(testCase.name)")

            #expect(abs(headerRect.minY - geometry.cardRect.minY) < 0.01)
            #expect(headerRect.height <= geometry.cardRect.height + 0.01)

            // Draw into an offscreen bitmap context so draw(_:) populates codeCopyHitTargets.
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)

            let copyTarget = try #require(view.codeCopyHitTargets.first, "Missing copy target for \(testCase.name)")
            #expect(abs(copyTarget.rect.midY - headerRect.midY) < 0.01)
            #expect(copyTarget.rect.minY >= headerRect.minY - 0.01)
            #expect(copyTarget.rect.maxY <= headerRect.maxY + 0.01)
        }
    }
}

struct QuickOpenSearchServiceTests {
    @Test func searchMatchesBodyContent() throws {
        let notes = [
            Note(title: "Untitled", content: "alpha beta keyword here"),
            Note(title: "Other", content: "nothing")
        ]

        let result = QuickOpenSearchService.rankedNotes(
            from: notes,
            query: "keyword",
            recentNoteIDs: []
        )

        #expect(result.first?.title == "Untitled")
    }

    @Test func searchPrefersRecentWhenScoresAreSimilar() throws {
        let noteA = Note(id: UUID(), title: "Meeting Plan", content: "same body")
        let noteB = Note(id: UUID(), title: "Meeting Plan", content: "same body")

        let result = QuickOpenSearchService.rankedNotes(
            from: [noteA, noteB],
            query: "meeting",
            recentNoteIDs: [noteB.id, noteA.id]
        )

        #expect(result.first?.id == noteB.id)
    }

    @Test func emptyQueryStillPrefersRecentNotes() throws {
        let older = Note(
            id: UUID(),
            title: "Older",
            content: "same",
            createdAt: Date(timeIntervalSince1970: 10),
            updatedAt: Date(timeIntervalSince1970: 10)
        )
        let newer = Note(
            id: UUID(),
            title: "Newer",
            content: "same",
            createdAt: Date(timeIntervalSince1970: 20),
            updatedAt: Date(timeIntervalSince1970: 20)
        )

        let result = QuickOpenSearchService.rankedNotes(
            from: [older, newer],
            query: "",
            recentNoteIDs: [older.id]
        )

        #expect(result.first?.id == older.id)
    }

    @Test func sidebarNotesStayInChronologicalAndPinnedOrder() throws {
        let pinnedOlder = Note(
            id: UUID(),
            title: "Pinned Older",
            content: "body #work",
            createdAt: Date(timeIntervalSince1970: 10),
            updatedAt: Date(timeIntervalSince1970: 10),
            isPinned: true
        )
        let regularOlder = Note(
            id: UUID(),
            title: "Earlier Note",
            content: "body #work",
            createdAt: Date(timeIntervalSince1970: 20),
            updatedAt: Date(timeIntervalSince1970: 20)
        )
        let regularNewer = Note(
            id: UUID(),
            title: "Newer Note",
            content: "body #work",
            createdAt: Date(timeIntervalSince1970: 40),
            updatedAt: Date(timeIntervalSince1970: 40)
        )
        let regularMiddle = Note(
            id: UUID(),
            title: "Middle Note",
            content: "body",
            createdAt: Date(timeIntervalSince1970: 30),
            updatedAt: Date(timeIntervalSince1970: 30)
        )

        let all = QuickOpenSearchService.sidebarNotes(
            from: [regularOlder, regularMiddle, pinnedOlder, regularNewer],
            query: ""
        )
        #expect(all.map(\.id) == [pinnedOlder.id, regularNewer.id, regularMiddle.id, regularOlder.id])

        let tagged = QuickOpenSearchService.sidebarNotes(
            from: [regularOlder, regularMiddle, pinnedOlder, regularNewer],
            query: "",
            tagFilter: "#work"
        )
        #expect(tagged.map(\.id) == [pinnedOlder.id, regularNewer.id, regularOlder.id])
    }

    @Test func sidebarNotesDoesNotTruncateAtQuickOpenDefaultLimit() throws {
        let notes = (0..<30).map { index in
            Note(
                title: "Note \(index)",
                content: "body",
                createdAt: Date(timeIntervalSince1970: TimeInterval(index)),
                updatedAt: Date(timeIntervalSince1970: TimeInterval(index))
            )
        }

        let result = QuickOpenSearchService.sidebarNotes(from: notes, query: "")
        #expect(result.count == 30)
        #expect(result.first?.title == "Note 29")
        #expect(result.last?.title == "Note 0")
    }
}

struct SlashCommandTests {
    @Test func dateCommandResolvesCurrentDate() throws {
        let formatter = ISO8601DateFormatter()
        let fixedDate = formatter.date(from: "2026-02-12T12:00:00Z")!
        let dateCommand = SlashCommand.allCommands.first { $0.trigger == "date" }!

        let output = dateCommand.resolvedTemplate(referenceDate: fixedDate)
        #expect(output == "2026-02-12")
    }

    @Test func dailyTemplateResolvesDatePlaceholder() throws {
        let formatter = ISO8601DateFormatter()
        let fixedDate = formatter.date(from: "2026-02-12T12:00:00Z")!
        let dailyCommand = SlashCommand.allCommands.first { $0.trigger == "daily" }!

        let output = dailyCommand.resolvedTemplate(referenceDate: fixedDate)
        #expect(output.contains("Date: 2026-02-12"))
        #expect(output.contains(SlashCommand.cursorMarker))
    }
}

actor StorageTestLock {
    static let shared = StorageTestLock()

    func run<T>(_ operation: () async throws -> T) async throws -> T {
        try await operation()
    }
}

struct FileStorageServiceTests {
    @Test func roundTripsTitleContainingColon() async throws {
        try await StorageTestLock.shared.run {
            try await withIsolatedStorage { service, _ in
                let note = Note(
                    title: "计划: 第一周",
                    content: "first line\nsecond line"
                )

                try await service.saveNote(note)
                let loaded = try await service.loadAllNotes()
                let reloaded = try #require(loaded.first(where: { $0.id == note.id }))

                #expect(reloaded.title == note.title)
                #expect(reloaded.content == note.content)
            }
        }
    }

    @Test func keepsUniqueFilesForSameTitleAndRapidRename() async throws {
        try await StorageTestLock.shared.run {
            try await withIsolatedStorage { service, directory in
                var first = Note(title: "Same Title", content: "alpha")
                let second = Note(title: "Same Title", content: "beta")

                try await service.saveNote(first)
                try await service.saveNote(second)

                first.title = "Renamed Once"
                first.content = "alpha 1"
                first.updatedAt = Date()
                try await service.saveNote(first)

                first.title = "Same Title"
                first.content = "alpha 2"
                first.updatedAt = Date()
                try await service.saveNote(first)

                first.title = "Final Title"
                first.content = "alpha 3"
                first.updatedAt = Date()
                try await service.saveNote(first)

                let files = try markdownFiles(in: directory)
                #expect(files.count == 2)

                let loaded = try await service.loadAllNotes()
                #expect(loaded.contains(where: { $0.id == first.id && $0.title == "Final Title" }))
                #expect(loaded.contains(where: { $0.id == second.id && $0.title == "Same Title" }))
            }
        }
    }

    @Test func deleteAfterRenameRemovesCurrentFile() async throws {
        try await StorageTestLock.shared.run {
            try await withIsolatedStorage { service, directory in
                var note = Note(title: "Draft", content: "keep")
                try await service.saveNote(note)

                note.title = "Draft Updated"
                note.updatedAt = Date()
                try await service.saveNote(note)

                try await service.deleteNote(note)

                let files = try markdownFiles(in: directory)
                #expect(files.isEmpty)
            }
        }
    }

    @Test func loadsLegacyUnquotedTitleWithColon() async throws {
        try await StorageTestLock.shared.run {
            try await withIsolatedStorage { service, directory in
                let id = UUID()
                let createdAt = ISO8601DateFormatter().string(from: Date())
                let legacy = """
                ---
                title: Legacy: Note Title
                id: \(id.uuidString)
                createdAt: \(createdAt)
                updatedAt: \(createdAt)
                ---

                legacy body
                """

                let fileURL = directory.appendingPathComponent("legacy.md")
                try legacy.write(to: fileURL, atomically: true, encoding: .utf8)

                let loaded = try await service.loadAllNotes()
                let note = try #require(loaded.first(where: { $0.id == id }))
                #expect(note.title == "Legacy: Note Title")
                #expect(note.content == "legacy body")
            }
        }
    }

    @Test func skipsWriteWhenOnlyNormalizedTitleOrLineEndingsDiffer() async throws {
        try await StorageTestLock.shared.run {
            try await withIsolatedStorage { service, directory in
                let baseline = Note(
                    id: UUID(),
                    title: "Plan",
                    content: "line1\nline2",
                    createdAt: Date(timeIntervalSince1970: 100),
                    updatedAt: Date(timeIntervalSince1970: 200)
                )
                try await service.saveNote(baseline)

                let normalizedEquivalent = Note(
                    id: baseline.id,
                    title: "  Plan  ",
                    content: "line1\r\nline2",
                    createdAt: baseline.createdAt,
                    updatedAt: Date(timeIntervalSince1970: 999)
                )
                try await service.saveNote(normalizedEquivalent)

                let files = try markdownFiles(in: directory)
                #expect(files.count == 1)

                let loaded = try await service.loadAllNotes()
                let saved = try #require(loaded.first(where: { $0.id == baseline.id }))
                #expect(saved.title == baseline.title)
                #expect(saved.content == baseline.content)
                #expect(saved.updatedAt == baseline.updatedAt)
            }
        }
    }

    private func withIsolatedStorage(
        _ operation: (FileStorageService, URL) async throws -> Void
    ) async throws {
        let fileManager = FileManager.default
        let temporaryDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("open-sidenotes-tests-\(UUID().uuidString)", isDirectory: true)

        try fileManager.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        let service = FileStorageService(volatileStorageDirectory: temporaryDirectory)

        defer {
            try? fileManager.removeItem(at: temporaryDirectory)
        }

        _ = try await service.loadAllNotes()
        try await operation(service, temporaryDirectory)
    }

    private func markdownFiles(in directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension == "md" }
    }
}
