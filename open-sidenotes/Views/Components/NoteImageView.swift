import AppKit

// Use the normal text insertion path so undo, selection and autosave see only Markdown.
final class NoteTextView: NSTextView, NSLayoutManagerDelegate {
    var imageStore = NoteImages(directory: FileStorageService.shared.storageDirectory) {
        didSet {
            if oldValue.directory != imageStore.directory {
                previews.removeAll()
                refreshPreviews()
            }
        }
    }

    private var links: [(name: String, end: Int)] = []
    private var previews: [String: NSImage] = [:]
    private var pending: Set<String> = []

    func refreshPreviews() {
        guard !links.isEmpty || string.contains("![") else { return }
        layoutManager?.delegate = self
        links = NoteImages.matches(in: string)
        let names = Set(links.map(\.name))
        previews = previews.filter { names.contains($0.key) }
        for name in names where previews[name] == nil && pending.insert(name).inserted {
            let store = imageStore
            Task { [weak self] in
                let result = await Task.detached(priority: .userInitiated) {
                    store.thumbnail(for: name)
                }.value
                guard let self else { return }
                self.pending.remove(name)
                guard self.imageStore.directory == store.directory else {
                    self.refreshPreviews()
                    return
                }
                guard let result, self.links.contains(where: { $0.name == name }) else { return }
                self.previews[name] = NSImage(cgImage: result, size: .zero)
                self.invalidatePreviews()
            }
        }
        invalidatePreviews()
    }

    private func invalidatePreviews() {
        layoutManager?.invalidateLayout(forCharacterRange: NSRange(location: 0, length: string.utf16.count),
                                        actualCharacterRange: nil)
        enclosingScrollView?.superview?.invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    private func size(of image: NSImage, width: CGFloat) -> NSSize {
        let scale = min(1, max(1, width) / image.size.width, 360 / image.size.height)
        return NSSize(width: floor(image.size.width * scale), height: ceil(image.size.height * scale))
    }

    // Reserve space on the visual line containing the closing parenthesis, even for wrapped links.
    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
                       lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>,
                       baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer,
                       forGlyphRange glyphs: NSRange) -> Bool {
        guard !previews.isEmpty else { return false }
        let range = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var height: CGFloat = 0
        for link in links where NSLocationInRange(link.end, range) {
            if let image = previews[link.name] {
                height += size(of: image, width: container.size.width).height + 12
            }
        }
        guard height > 0 else { return false }
        rect.pointee.size.height += height
        used.pointee.size.height += height
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let manager = layoutManager, let container = textContainer, !previews.isEmpty else { return }
        var offsets: [Int: CGFloat] = [:]
        let length = textStorage?.length ?? 0
        for link in links.reversed() where link.end < length {
            guard let image = previews[link.name] else { continue }
            let glyph = manager.glyphIndexForCharacter(at: link.end)
            guard glyph < manager.numberOfGlyphs else { continue }
            var range = NSRange()
            let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &range)
            let dimensions = size(of: image, width: container.size.width)
            let offset = offsets[range.location, default: 0]
            let origin = NSPoint(x: textContainerOrigin.x,
                                 y: textContainerOrigin.y + line.maxY - offset - dimensions.height - 6)
            let frame = NSRect(origin: origin, size: dimensions)
            if dirtyRect.intersects(frame) {
                image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            offsets[range.location] = offset + dimensions.height + 12
        }
    }

    override func paste(_ sender: Any?) {
        guard isEditable, acceptsImages(.general) else { return super.paste(sender) }
        do {
            guard let markdown = try imageStore.importImages(from: .general) else {
                return super.paste(sender)
            }
            insertText(markdown, replacementRange: selectedRange())
        } catch {
            presentError(error)
        }
    }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(paste(_:)), isEditable, acceptsImages(.general) { return true }
        return super.validateMenuItem(item)
    }

    private func acceptsImages(_ board: NSPasteboard) -> Bool {
        NoteImages.hasImportableImages(on: board)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if isEditable, acceptsImages(sender.draggingPasteboard) { return .copy }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if isEditable, acceptsImages(sender.draggingPasteboard) { return .copy }
        return super.draggingUpdated(sender)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if isEditable, acceptsImages(sender.draggingPasteboard) { return true }
        return super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard isEditable, acceptsImages(sender.draggingPasteboard) else { return super.performDragOperation(sender) }
        let point = convert(sender.draggingLocation, from: nil)
        let range = NSRange(location: characterIndexForInsertion(at: point), length: 0)
        window?.makeFirstResponder(self)
        return insertImages(from: sender.draggingPasteboard, at: range)
    }

    func insertImages(from board: NSPasteboard, at range: NSRange) -> Bool {
        guard isEditable else { return false }
        do {
            guard let markdown = try imageStore.importImages(from: board) else { return false }
            insertText(markdown, replacementRange: range)
        } catch {
            presentError(error)
            return false
        }
        return true
    }
}
