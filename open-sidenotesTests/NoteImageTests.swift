import AppKit
import Testing
@testable import open_sidenotes

@MainActor
struct NoteImageTests {
    private func withDirectory(_ test: (NoteImages) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try test(NoteImages(directory: directory))
    }

    private func bitmap() throws -> NSBitmapImageRep {
        try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1600, pixelsHigh: 800,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    }

    @Test func pasteReplacesSelectionWithEditableMarkdown() throws {
        try withDirectory { images in
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 300),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            let scrollView = NoteTextView.scrollableTextView()
            window.contentView = scrollView
            let view = scrollView.documentView as! NoteTextView
            view.allowsUndo = true
            window.makeFirstResponder(view)
            view.imageStore = images
            view.string = "📷 replace"
            board.setString("normal text", forType: .string)
            let range = (view.string as NSString).range(of: "replace")
            #expect(!view.insertImages(from: board, at: range))
            board.clearContents()
            let tiff = try #require(try bitmap().tiffRepresentation)
            board.setData(tiff, forType: .tiff)
            #expect(view.insertImages(from: board, at: range))
            #expect(view.string.hasPrefix("📷 ![Image](assets/"))
            let name = try #require(NoteImages.references(in: view.string).first)
            #expect(name.hasSuffix(".png"))
            let preview = try #require(images.thumbnail(for: name))
            #expect(preview.width == 1200)
            #expect(preview.height == 600)
            let undo = try #require(view.undoManager)
            undo.undo()
            #expect(view.string == "📷 replace")
            undo.redo()
            #expect(NoteImages.references(in: view.string) == [name])
            withExtendedLifetime(window) {}
        }
    }

    @Test func droppedFilesSurviveRemovalOfOriginal() throws {
        try withDirectory { images in
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            let png = try #require(try bitmap().representation(using: .png, properties: [:]))
            let files = ["a.png", "图 片.png"].map { images.directory.appendingPathComponent($0) }
            for file in files { try png.write(to: file) }
            board.writeObjects(files as [NSURL])
            let markdown = try #require(try images.importImages(from: board))
            for file in files { try FileManager.default.removeItem(at: file) }
            let names = NoteImages.references(in: markdown)
            #expect(Set(names).count == 2)
            for name in names {
                #expect(images.thumbnail(for: name) != nil)
            }
        }
    }

    @Test func imageAfterCodeAndEmojiSurvivesReopening() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileStorageService(volatileStorageDirectory: directory)
        let images = NoteImages(directory: directory)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let png = try #require(try bitmap().representation(using: .png, properties: [:]))
        board.setData(png, forType: .png)
        let link = try #require(try images.importImages(from: board))
        let content = "📷\n```swift\nlet x = 1\n```\n" + link
        try store.saveNoteImmediately(Note(title: "Photo", content: content))
        let notes = try await FileStorageService(volatileStorageDirectory: directory).loadAllNotes()
        let note = try #require(notes.first)
        let rendered = MarkdownRenderer.shared.renderDocument(note.content)
        #expect(rendered.attributedString.string == note.content)
        #expect(rendered.codeBlocks.count == 1)
        let name = try #require(NoteImages.references(in: note.content).first)
        #expect(images.thumbnail(for: name) != nil)
    }

    @Test func wrappedImageLinkReservesSpaceBeforeFollowingText() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let images = NoteImages(directory: directory)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let png = try #require(try bitmap().representation(using: .png, properties: [:]))
        board.setData(png, forType: .png)
        let link = try #require(try images.importImages(from: board))
        let source = "📷 [Example](https://example.com)\n" + link + "\nNext paragraph"
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 240, height: 600))
        view.imageStore = images
        view.textStorage?.setAttributedString(MarkdownRenderer.shared.render(source))
        #expect(view.string == source)
        let label = (source as NSString).range(of: "Example")
        #expect(view.textStorage?.attribute(.link, at: label.location, effectiveRange: nil) != nil)
        view.refreshPreviews()

        let manager = try #require(view.layoutManager)
        let container = try #require(view.textContainer)
        let end = try #require(NoteImages.matches(in: source).first?.end)
        let glyph = manager.glyphIndexForCharacter(at: end)
        for _ in 0..<100 {
            manager.ensureLayout(for: container)
            if manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).height > 100 { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let next = manager.glyphIndexForCharacter(at: end + 2)
        #expect(line.height > 100)
        #expect(manager.lineFragmentRect(forGlyphAt: next, effectiveRange: nil).minY >= line.maxY)

        view.string = "Text only"
        view.refreshPreviews()
        manager.ensureLayout(for: container)
        #expect(manager.usedRect(for: container).height < 100)
    }

    @Test func ignoresExternalAndEscapedReferences() {
        let text = #"![a](https://example.org/a.png) ![](assets/../b.png) \![](assets/c.png) `![example](assets/test.png)` ![图](assets/d.png)"#
        #expect(NoteImages.references(in: text) == ["d.png"])
    }

    @Test func rejectsInvalidImagesAndSymlinks() throws {
        try withDirectory { images in
            let file = images.directory.appendingPathComponent("test.png")
            try Data("invalid".utf8).write(to: file)
            let png = try #require(try bitmap().representation(using: .png, properties: [:]))
            let valid = images.directory.appendingPathComponent("valid.png")
            try png.write(to: valid)
            #expect(throws: CocoaError.self) { try images.importFiles([valid, file]) }
            let entries = try FileManager.default.contentsOfDirectory(atPath: images.directory.appendingPathComponent("assets").path)
            #expect(entries.isEmpty)
            try FileManager.default.removeItem(at: images.directory.appendingPathComponent("assets"))
            try png.write(to: file)
            let assets = images.directory.appendingPathComponent("assets")
            try FileManager.default.createSymbolicLink(at: assets, withDestinationURL: images.directory)
            #expect(throws: CocoaError.self) { try images.importFiles([file]) }
            #expect(images.thumbnail(for: "test.png") == nil)
        }
    }

    @Test func ignoresIconDataWhenNonImageFileURLIsOnPasteboard() throws {
        try withDirectory { images in
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            let doc = images.directory.appendingPathComponent("notes.txt")
            try Data("hello".utf8).write(to: doc)
            let tiff = try #require(try bitmap().tiffRepresentation)

            let item = NSPasteboardItem()
            item.setString(doc.absoluteString, forType: .fileURL)
            item.setString("notes.txt", forType: .string)
            item.setData(tiff, forType: .tiff)
            board.writeObjects([item])

            #expect(NoteImages.fileURLs(on: board).count == 1)
            #expect(board.availableType(from: [.tiff]) == .tiff)
            #expect(!NoteImages.hasImportableImages(on: board))
            #expect(try images.importImages(from: board) == nil)
            #expect(!FileManager.default.fileExists(atPath: images.directory.appendingPathComponent("assets").path))
        }
    }
}
