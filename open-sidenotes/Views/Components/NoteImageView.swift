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

    var onOpenImagePreview: ((URL) -> Void)?
    var onAppearanceStyleRefreshNeeded: (() -> Void)?

    /// Optional embedded header view (document title + metadata) that scrolls 1:1 with the text.
    weak var documentHeaderView: NSView?
    var documentHeaderTopPadding: CGFloat = 14

    private(set) var renderedCodeBlocks: [CodeBlockMetadata] = []
    private(set) var renderedTables: [TableMetadata] = []
    private(set) var renderedTaskItems: [TaskItemMetadata] = []
    private(set) var renderedListItems: [ListItemMetadata] = []
    private var renderedQuoteRanges: [NSRange] = []
    private var renderedRuleRanges: [NSRange] = []
    private var renderedInlineCodeRanges: [NSRange] = []
    private var renderedHashtagRanges: [NSRange] = []
    private var lastRenderedActiveLineRange: NSRange?

    private var links: [(name: String, end: Int)] = []
    private var previews: [String: NSImage] = [:]
    private var pending: Set<String> = []

    private(set) var codeCopyHitTargets: [(rect: NSRect, block: CodeBlockMetadata)] = []
    private var taskCheckboxHitTargets: [(rect: NSRect, task: TaskItemMetadata)] = []
    private var imageHitTargets: [(rect: NSRect, name: String)] = []
    private var copiedBlockRange: NSRange?
    private var copyFeedbackWorkItem: DispatchWorkItem?

    private var lastSearchQuery: String = ""
    private var lastSearchMatchIndex: Int = 0
    private var isApplyingLiveStyles = false

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureCapabilities()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureCapabilities()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureCapabilities()
    }

    private func configureCapabilities() {
        insertionPointColor = AppTheme.editorCaret
        if #available(macOS 15.0, *) {
            writingToolsBehavior = .complete
        }
    }

    var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    override func layout() {
        super.layout()
        layoutDocumentHeaderIfNeeded()
    }

    func layoutDocumentHeaderIfNeeded() {
        guard let header = documentHeaderView else { return }
        let horizontalInset = textContainerInset.width
        let availableWidth = max(120, bounds.width - horizontalInset * 2)
        let fittingHeight = max(56, ceil(header.fittingSize.height))
        let targetFrame = NSRect(
            x: horizontalInset,
            y: documentHeaderTopPadding,
            width: availableWidth,
            height: fittingHeight
        )
        if abs(header.frame.origin.x - targetFrame.origin.x) > 0.5 ||
            abs(header.frame.origin.y - targetFrame.origin.y) > 0.5 ||
            abs(header.frame.width - targetFrame.width) > 0.5 ||
            abs(header.frame.height - targetFrame.height) > 0.5 {
            header.frame = targetFrame
        }
        let desiredVerticalInset = max(84, documentHeaderTopPadding + fittingHeight + 16)
        if abs(textContainerInset.height - desiredVerticalInset) > 0.5 {
            textContainerInset = NSSize(width: horizontalInset, height: desiredVerticalInset)
            needsDisplay = true
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        insertionPointColor = AppTheme.editorCaret
        applyLiveMarkdownStyling(activeLineRange: currentActiveLineRange())
        if !lastSearchQuery.isEmpty {
            applySearchHighlight(query: lastSearchQuery, currentMatchIndex: lastSearchMatchIndex, scrollToCurrent: false)
        }
        onAppearanceStyleRefreshNeeded?()
        needsDisplay = true
    }

    func currentActiveLineRange() -> NSRange? {
        let nsText = string as NSString
        let length = nsText.length
        guard length > 0 else { return nil }
        let loc = min(max(0, selectedRange().location), length)
        return nsText.lineRange(for: NSRange(location: loc, length: 0))
    }

    /// Re-applies AST Markdown styling in-place without mutating text storage characters
    /// or disturbing IME marked text, selection, scroll position, or the undo stack.
    func applyLiveMarkdownStyling(activeLineRange: NSRange? = nil) {
        guard !isApplyingLiveStyles, !hasMarkedText(), let storage = textStorage else { return }

        let currentText = string
        let rendered = MarkdownRenderer.shared.renderDocument(
            currentText,
            activeLineRange: activeLineRange,
            isDarkMode: isDarkAppearance
        )

        lastRenderedActiveLineRange = activeLineRange
        renderedCodeBlocks = rendered.codeBlocks
        renderedTables = rendered.tables
        renderedTaskItems = rendered.taskItems
        renderedListItems = rendered.listItems
        renderedQuoteRanges = rendered.quoteRanges
        renderedRuleRanges = rendered.horizontalRuleRanges
        renderedInlineCodeRanges = rendered.inlineCodeRanges
        renderedHashtagRanges = rendered.hashtagRanges

        guard rendered.attributedString.length == storage.length else {
            needsDisplay = true
            return
        }

        isApplyingLiveStyles = true
        storage.beginEditing()
        let fullRange = NSRange(location: 0, length: storage.length)
        rendered.attributedString.enumerateAttributes(in: fullRange, options: []) { attrs, subRange, _ in
            storage.setAttributes(attrs, range: subRange)
        }
        storage.endEditing()
        isApplyingLiveStyles = false

        updateTypingAttributesForCurrentSelection()
        if !lastSearchQuery.isEmpty {
            applySearchHighlight(query: lastSearchQuery, currentMatchIndex: lastSearchMatchIndex, scrollToCurrent: false)
        }
        needsDisplay = true
    }

    func updateTypingAttributesForCurrentSelection() {
        let cursorLocation = selectedRange().location

        if renderedCodeBlocks.contains(where: {
            cursorLocation >= $0.codeRange.location && cursorLocation <= NSMaxRange($0.codeRange)
        }) || MarkdownEditingActions.isInsideFencedCodeBlock(in: string, at: cursorLocation) {
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = 4.5
            paragraphStyle.firstLineHeadIndent = 13
            paragraphStyle.headIndent = 13
            paragraphStyle.tailIndent = -13
            typingAttributes = [
                .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
                .foregroundColor: AppTheme.editorText,
                .paragraphStyle: paragraphStyle
            ]
            return
        }

        if let table = renderedTables.first(where: {
            cursorLocation >= $0.fullRange.location && cursorLocation <= NSMaxRange($0.fullRange)
        }) {
            let isHeaderRow = table.rows.first.map {
                cursorLocation >= $0.lineRange.location && cursorLocation <= NSMaxRange($0.lineRange)
            } ?? false
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = 5
            paragraphStyle.firstLineHeadIndent = 10
            paragraphStyle.headIndent = 10
            paragraphStyle.tailIndent = -10
            typingAttributes = [
                .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: isHeaderRow ? .semibold : .regular),
                .foregroundColor: AppTheme.editorText,
                .paragraphStyle: paragraphStyle
            ]
            return
        }

        if MarkdownEditingActions.isInsideTable(in: string, at: cursorLocation) {
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = 5
            paragraphStyle.firstLineHeadIndent = 10
            paragraphStyle.headIndent = 10
            paragraphStyle.tailIndent = -10
            typingAttributes = [
                .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
                .foregroundColor: AppTheme.editorText,
                .paragraphStyle: paragraphStyle
            ]
            return
        }

        resetDefaultTypingAttributes()
    }

    func resetDefaultTypingAttributes() {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = MarkdownRenderer.baseLineSpacing
        typingAttributes = [
            .font: NSFont.systemFont(ofSize: MarkdownRenderer.baseFontSize, weight: .regular),
            .foregroundColor: AppTheme.editorText,
            .paragraphStyle: paragraphStyle
        ]
    }

    // MARK: - Search Highlight (Temporary Attributes)

    func applySearchHighlight(query: String, currentMatchIndex: Int, scrollToCurrent: Bool = true) {
        lastSearchQuery = query
        lastSearchMatchIndex = currentMatchIndex

        guard let layoutManager, let storage = textStorage else { return }
        let fullRange = NSRange(location: 0, length: storage.length)
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)

        guard !query.isEmpty, storage.length > 0 else { return }

        let matches = MarkdownEditingActions.findMatches(of: query, in: string)
        guard !matches.isEmpty else { return }

        let clampedIndex = min(max(0, currentMatchIndex), matches.count - 1)
        for (index, range) in matches.enumerated() {
            let color = (index == clampedIndex) ? AppTheme.editorSearchCurrentMatch : AppTheme.editorSearchMatch
            layoutManager.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
        }

        if scrollToCurrent {
            scrollRangeToVisible(matches[clampedIndex])
        }
    }

    // MARK: - Undo-safe Programmatic Edit Helper

    @discardableResult
    func applyUndoableEdit(_ edit: MarkdownEditingActions.TextEdit) -> Bool {
        guard isEditable else { return false }
        let length = (string as NSString).length
        guard edit.replacementRange.location != NSNotFound,
              NSMaxRange(edit.replacementRange) <= length else {
            return false
        }

        guard shouldChangeText(in: edit.replacementRange, replacementString: edit.replacementText) else {
            return false
        }

        textStorage?.replaceCharacters(in: edit.replacementRange, with: edit.replacementText)

        let updatedLength = (string as NSString).length
        let safeLoc = min(max(0, edit.newSelection.location), updatedLength)
        let safeLen = min(max(0, edit.newSelection.length), updatedLength - safeLoc)
        setSelectedRange(NSRange(location: safeLoc, length: safeLen))

        didChangeText()
        return true
    }

    // MARK: - Code Block Copy

    func copyCodeBlock(_ block: CodeBlockMetadata) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(block.code, forType: .string)

        copyFeedbackWorkItem?.cancel()
        copiedBlockRange = block.fullRange
        needsDisplay = true

        let workItem = DispatchWorkItem { [weak self] in
            self?.copiedBlockRange = nil
            self?.needsDisplay = true
        }
        copyFeedbackWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    // MARK: - Image Previews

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
        layoutManager?.invalidateLayout(
            forCharacterRange: NSRange(location: 0, length: string.utf16.count),
            actualCharacterRange: nil
        )
        enclosingScrollView?.superview?.invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    private func size(of image: NSImage, width: CGFloat) -> NSSize {
        let usableWidth = max(1, width - 4)
        let scale = min(1, usableWidth / max(1, image.size.width), 360 / max(1, image.size.height))
        return NSSize(width: floor(image.size.width * scale), height: ceil(image.size.height * scale))
    }

    // Reserve space on the visual line containing the closing parenthesis, even for wrapped links.
    func layoutManager(
        _ manager: NSLayoutManager,
        shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer,
        forGlyphRange glyphs: NSRange
    ) -> Bool {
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

    // MARK: - Custom Drawing (Code Blocks, Tables, Quotes, Capsules, Guides, Checkboxes & Bullets)

    struct CodeBlockVisualGeometry: Equatable {
        let cardRect: NSRect
        let headerRect: NSRect?
    }

    func codeBlockVisualGeometry(for block: CodeBlockMetadata) -> CodeBlockVisualGeometry? {
        guard let manager = layoutManager, let container = textContainer else { return nil }
        let textLength = textStorage?.length ?? 0
        guard textLength > 0, block.fullRange.location < textLength else { return nil }

        let clamped = NSIntersectionRange(block.fullRange, NSRange(location: 0, length: textLength))
        guard clamped.length > 0 else { return nil }
        let glyphRange = manager.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }
        var cardRect = manager.boundingRect(forGlyphRange: glyphRange, in: container)

        if block.closingFenceRange == nil, NSMaxRange(clamped) == textLength {
            let extraRect = manager.extraLineFragmentRect
            if extraRect.height > 0 {
                cardRect = cardRect.union(extraRect)
            }
        }

        cardRect.origin.x = textContainerOrigin.x
        cardRect.origin.y += textContainerOrigin.y - 3
        cardRect.size.width = container.size.width
        cardRect.size.height += 6

        var headerRect: NSRect?
        if block.openingFenceRange.location < textLength {
            let firstGlyph = manager.glyphIndexForCharacter(at: block.openingFenceRange.location)
            if firstGlyph < manager.numberOfGlyphs {
                let openLineRect = manager.lineFragmentRect(forGlyphAt: firstGlyph, effectiveRange: nil)
                let headerBottom = textContainerOrigin.y + openLineRect.maxY - 1
                let headerHeight = min(max(24, headerBottom - cardRect.minY), cardRect.height)
                headerRect = NSRect(
                    x: cardRect.minX,
                    y: cardRect.minY,
                    width: cardRect.width,
                    height: headerHeight
                )
            }
        }

        return CodeBlockVisualGeometry(cardRect: cardRect, headerRect: headerRect)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)

        guard let manager = layoutManager, let container = textContainer else { return }
        let textLength = textStorage?.length ?? 0
        guard textLength > 0 else { return }

        // 1. Code block rounded cards + integrated top header bar
        for block in renderedCodeBlocks {
            guard let geometry = codeBlockVisualGeometry(for: block) else { continue }
            let bounding = geometry.cardRect
            guard rect.intersects(bounding) else { continue }

            let cardPath = NSBezierPath(roundedRect: bounding, xRadius: 10, yRadius: 10)
            AppTheme.editorCodeBlockBackground.setFill()
            cardPath.fill()

            // Integrated top header strip spanning the opening fence line
            if let headerRect = geometry.headerRect {
                NSGraphicsContext.saveGraphicsState()
                cardPath.addClip()
                AppTheme.editorCodeBlockHeaderBackground.setFill()
                headerRect.fill()

                let dividerRect = NSRect(x: bounding.minX, y: floor(headerRect.maxY), width: bounding.width, height: 1)
                AppTheme.editorCodeBlockBorder.setFill()
                dividerRect.fill()
                NSGraphicsContext.restoreGraphicsState()
            }

            AppTheme.editorCodeBlockBorder.setStroke()
            cardPath.lineWidth = 1
            cardPath.stroke()
        }

        // 2. Markdown table cards, header tint, zebra rows, and row dividers
        for table in renderedTables {
            guard table.fullRange.location < textLength else { continue }
            let clamped = NSIntersectionRange(table.fullRange, NSRange(location: 0, length: textLength))
            guard clamped.length > 0 else { continue }
            let glyphRange = manager.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            var cardRect = manager.boundingRect(forGlyphRange: glyphRange, in: container)
            cardRect.origin.x = textContainerOrigin.x
            cardRect.origin.y += textContainerOrigin.y - 3
            cardRect.size.width = container.size.width
            cardRect.size.height += 6

            guard rect.intersects(cardRect) else { continue }

            let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 9, yRadius: 9)
            AppTheme.editorTableBackground.setFill()
            cardPath.fill()

            NSGraphicsContext.saveGraphicsState()
            cardPath.addClip()

            var bodyRowOrdinal = 0
            for (rowIdx, row) in table.rows.enumerated() {
                guard row.lineRange.location < textLength else { continue }
                let rowClamped = NSIntersectionRange(row.lineRange, NSRange(location: 0, length: textLength))
                guard rowClamped.length > 0 else { continue }
                let rowGlyphs = manager.glyphRange(forCharacterRange: rowClamped, actualCharacterRange: nil)
                guard rowGlyphs.length > 0 else { continue }
                var rowRect = manager.boundingRect(forGlyphRange: rowGlyphs, in: container)
                rowRect.origin.x = cardRect.minX
                rowRect.origin.y += textContainerOrigin.y
                rowRect.size.width = cardRect.width

                if row.isHeader {
                    let headerRect = NSRect(
                        x: cardRect.minX,
                        y: cardRect.minY,
                        width: cardRect.width,
                        height: max(0, rowRect.maxY - cardRect.minY)
                    )
                    AppTheme.editorTableHeaderBackground.setFill()
                    headerRect.fill()
                } else if row.isDelimiter {
                    let sepRect = NSRect(
                        x: cardRect.minX,
                        y: floor(rowRect.maxY),
                        width: cardRect.width,
                        height: 1
                    )
                    AppTheme.editorTableBorder.setFill()
                    sepRect.fill()
                } else {
                    if bodyRowOrdinal % 2 == 1 {
                        AppTheme.editorTableAlternateRowBackground.setFill()
                        rowRect.fill()
                    }
                    if rowIdx < table.rows.count - 1 {
                        let dividerRect = NSRect(
                            x: cardRect.minX,
                            y: floor(rowRect.maxY),
                            width: cardRect.width,
                            height: 0.5
                        )
                        AppTheme.editorTableBorder.setFill()
                        dividerRect.fill()
                    }
                    bodyRowOrdinal += 1
                }
            }

            NSGraphicsContext.restoreGraphicsState()

            AppTheme.editorTableBorder.setStroke()
            cardPath.lineWidth = 1
            cardPath.stroke()
        }

        // 3. Blockquotes: soft tinted card + refined vertical accent bar
        for quoteRange in renderedQuoteRanges {
            guard quoteRange.location < textLength else { continue }
            let clamped = NSIntersectionRange(quoteRange, NSRange(location: 0, length: textLength))
            guard clamped.length > 0 else { continue }
            let glyphRange = manager.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            let bounding = manager.boundingRect(forGlyphRange: glyphRange, in: container)

            let cardRect = NSRect(
                x: textContainerOrigin.x,
                y: textContainerOrigin.y + bounding.minY - 3,
                width: container.size.width,
                height: bounding.height + 4
            )
            if rect.intersects(cardRect) {
                let bgPath = NSBezierPath(roundedRect: cardRect, xRadius: 7, yRadius: 7)
                AppTheme.editorQuoteBackground.setFill()
                bgPath.fill()

                let barRect = NSRect(
                    x: cardRect.minX + 1,
                    y: cardRect.minY + 3,
                    width: 2.5,
                    height: max(12, cardRect.height - 6)
                )
                let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.25, yRadius: 1.25)
                AppTheme.editorQuoteBar.setFill()
                barPath.fill()
            }
        }

        // 4. Inline code rounded pill capsules
        drawRoundedCapsules(
            for: renderedInlineCodeRanges,
            in: rect,
            fill: AppTheme.editorInlineCodeBackground,
            stroke: AppTheme.editorInlineCodeBorder,
            cornerRadius: 4.5
        )

        // 5. Hashtag pill capsules
        drawRoundedCapsules(
            for: renderedHashtagRanges,
            in: rect,
            fill: AppTheme.editorTagBackground,
            stroke: nil,
            cornerRadius: 4.5
        )

        // 6. Logseq-style vertical indent guide lines for nested list items
        for item in renderedListItems where item.indentLevel >= 1 {
            guard item.lineRange.location < textLength else { continue }
            let clamped = NSIntersectionRange(item.lineRange, NSRange(location: 0, length: textLength))
            guard clamped.length > 0 else { continue }
            let glyphRange = manager.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            let bounding = manager.boundingRect(forGlyphRange: glyphRange, in: container)
            let lineTop = textContainerOrigin.y + bounding.minY
            let lineHeight = bounding.height

            for level in 0..<item.indentLevel {
                let guideX = textContainerOrigin.x + CGFloat(level) * MarkdownRenderer.listIndentStep + 5.5
                let guideRect = NSRect(x: guideX, y: lineTop, width: 1.25, height: lineHeight)
                if rect.intersects(guideRect) {
                    AppTheme.editorIndentGuide.setFill()
                    guideRect.fill()
                }
            }
        }

        // 7. Horizontal rules
        for ruleRange in renderedRuleRanges {
            guard ruleRange.location < textLength else { continue }
            let clamped = NSIntersectionRange(ruleRange, NSRange(location: 0, length: textLength))
            guard clamped.length > 0 else { continue }
            let glyphRange = manager.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            let bounding = manager.boundingRect(forGlyphRange: glyphRange, in: container)
            let lineRect = NSRect(
                x: textContainerOrigin.x,
                y: textContainerOrigin.y + bounding.midY,
                width: container.size.width,
                height: 1
            )
            if rect.intersects(lineRect) {
                AppTheme.editorHorizontalRule.setFill()
                lineRect.fill()
            }
        }
    }

    func capsuleRects(
        for range: NSRange,
        horizontalPadding: CGFloat = MarkdownRenderer.capsuleHorizontalPadding,
        verticalPadding: CGFloat = MarkdownRenderer.capsuleVerticalPadding
    ) -> [NSRect] {
        guard let manager = layoutManager,
              let container = textContainer,
              let storage = textStorage else {
            return []
        }
        let textLength = storage.length
        guard textLength > 0, range.location < textLength else { return [] }
        let clamped = NSIntersectionRange(range, NSRange(location: 0, length: textLength))
        guard clamped.length > 0 else { return [] }
        let glyphRange = manager.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return [] }

        let lastCharIndex = NSMaxRange(clamped) - 1
        let trailingKern: CGFloat = (lastCharIndex >= 0 && lastCharIndex < textLength)
            ? ((storage.attribute(.kern, at: lastCharIndex, effectiveRange: nil) as? NSNumber)
                .map { max(0, CGFloat($0.doubleValue)) } ?? 0)
            : 0

        var enclosingRects: [NSRect] = []
        manager.enumerateEnclosingRects(
            forGlyphRange: glyphRange,
            withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
            in: container
        ) { enclosingRect, _ in
            enclosingRects.append(enclosingRect)
        }

        return enclosingRects.enumerated().map { index, enclosingRect in
            let isLastFragment = (index == enclosingRects.count - 1)
            let rawWidth = isLastFragment
                ? max(4, enclosingRect.width - trailingKern)
                : enclosingRect.width
            return NSRect(
                x: textContainerOrigin.x + enclosingRect.minX - horizontalPadding,
                y: textContainerOrigin.y + enclosingRect.minY + 1 - verticalPadding,
                width: rawWidth + horizontalPadding * 2,
                height: max(14, enclosingRect.height - MarkdownRenderer.baseLineSpacing + 2 + verticalPadding * 2)
            )
        }
    }

    private func drawRoundedCapsules(
        for ranges: [NSRange],
        in dirtyRect: NSRect,
        fill: NSColor,
        stroke: NSColor?,
        cornerRadius: CGFloat,
        horizontalPadding: CGFloat = MarkdownRenderer.capsuleHorizontalPadding,
        verticalPadding: CGFloat = MarkdownRenderer.capsuleVerticalPadding
    ) {
        for range in ranges {
            for adjusted in capsuleRects(
                for: range,
                horizontalPadding: horizontalPadding,
                verticalPadding: verticalPadding
            ) {
                guard dirtyRect.intersects(adjusted) else { continue }
                let path = NSBezierPath(roundedRect: adjusted, xRadius: cornerRadius, yRadius: cornerRadius)
                fill.setFill()
                path.fill()
                if let stroke {
                    stroke.setStroke()
                    path.lineWidth = 0.75
                    path.stroke()
                }
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let manager = layoutManager, let container = textContainer else { return }
        let length = textStorage?.length ?? 0
        let lang = ShortcutSettings.shared.appLanguage

        // 1. Code block header bar language label + Copy button
        codeCopyHitTargets.removeAll(keepingCapacity: true)
        for block in renderedCodeBlocks {
            guard let geometry = codeBlockVisualGeometry(for: block),
                  let headerRect = geometry.headerRect else { continue }
            let isOpeningLineActive = lastRenderedActiveLineRange.map {
                NSIntersectionRange($0, block.openingFenceRange).length > 0
            } ?? false

            let headerMidY = headerRect.midY

            // Left lowercase language label (hidden while editing the opening fence directly)
            if !isOpeningLineActive {
                let langLabel = (block.language.isEmpty ? "code" : block.language.lowercased()) as NSString
                let langAttrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                    .foregroundColor: AppTheme.editorCodeBlockHeaderText
                ]
                let langSize = langLabel.size(withAttributes: langAttrs)
                let langPoint = NSPoint(
                    x: headerRect.minX + 12,
                    y: headerMidY - langSize.height / 2
                )
                let langRect = NSRect(origin: langPoint, size: langSize)
                if dirtyRect.intersects(langRect) {
                    langLabel.draw(at: langPoint, withAttributes: langAttrs)
                }
            }

            // Right clean Copy / Copied button
            let isCopied = copiedBlockRange == block.fullRange
            let copyLabel = (isCopied
                ? L10n.text("Copied", zh: "已复制", language: lang)
                : L10n.text("Copy", zh: "复制", language: lang)) as NSString
            let copyAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
                .foregroundColor: isCopied ? AppTheme.editorTaskCheckbox : AppTheme.editorCodeBlockHeaderText
            ]
            let copyTextSize = copyLabel.size(withAttributes: copyAttrs)
            let copyWidth = copyTextSize.width + 14
            let copyHeight = min(20, headerRect.height)
            let copyRect = NSRect(
                x: headerRect.maxX - copyWidth - 8,
                y: headerMidY - copyHeight / 2,
                width: copyWidth,
                height: copyHeight
            )
            codeCopyHitTargets.append((copyRect, block))

            if dirtyRect.intersects(copyRect) {
                if isCopied {
                    let pillPath = NSBezierPath(roundedRect: copyRect, xRadius: 5, yRadius: 5)
                    AppTheme.editorTagBackground.setFill()
                    pillPath.fill()
                }
                copyLabel.draw(
                    at: NSPoint(x: copyRect.midX - copyTextSize.width / 2, y: copyRect.midY - copyTextSize.height / 2),
                    withAttributes: copyAttrs
                )
            }
        }

        // 2. Vector rounded task checkboxes
        taskCheckboxHitTargets.removeAll(keepingCapacity: true)
        for task in renderedTaskItems {
            guard NSMaxRange(task.checkboxRange) <= length else { continue }
            let glyphRange = manager.glyphRange(forCharacterRange: task.checkboxRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            let firstGlyph = manager.glyphIndexForCharacter(at: task.checkboxRange.location)
            let lineRect = firstGlyph < manager.numberOfGlyphs
                ? manager.lineFragmentUsedRect(forGlyphAt: firstGlyph, effectiveRange: nil)
                : manager.boundingRect(forGlyphRange: glyphRange, in: container)

            let boxSize: CGFloat = 14
            let indentLevel = renderedListItems.first(where: { $0.lineRange == task.lineRange })?.indentLevel ?? 0
            let alignedX = textContainerOrigin.x + CGFloat(indentLevel) * MarkdownRenderer.listIndentStep
            let boxOrigin = NSPoint(
                x: alignedX,
                y: textContainerOrigin.y + lineRect.minY + (lineRect.height - MarkdownRenderer.baseLineSpacing + 1 - boxSize) / 2 + 1
            )
            let boxRect = NSRect(origin: boxOrigin, size: NSSize(width: boxSize, height: boxSize))
            taskCheckboxHitTargets.append((boxRect, task))

            guard dirtyRect.intersects(boxRect.insetBy(dx: -2, dy: -2)) else { continue }

            let boxPath = NSBezierPath(roundedRect: boxRect, xRadius: 4, yRadius: 4)
            if task.isChecked {
                AppTheme.editorTaskCheckbox.setFill()
                boxPath.fill()

                let check = NSBezierPath()
                check.move(to: NSPoint(x: boxRect.minX + 3.4, y: boxRect.midY + 0.3))
                check.line(to: NSPoint(x: boxRect.minX + 6.1, y: boxRect.maxY - 3.6))
                check.line(to: NSPoint(x: boxRect.maxX - 3.2, y: boxRect.minY + 3.9))
                check.lineWidth = 1.75
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                AppTheme.editorTaskCheckmark.setStroke()
                check.stroke()
            } else {
                AppTheme.editorTaskCheckboxBorder.setStroke()
                boxPath.lineWidth = 1.4
                boxPath.stroke()
            }
        }

        // 3. Logseq-style crisp bullet dots for unordered non-task list items
        for item in renderedListItems where !item.isOrdered && !item.isTask {
            guard NSMaxRange(item.markerRange) <= length else { continue }
            let glyphRange = manager.glyphRange(forCharacterRange: item.markerRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            let firstGlyph = manager.glyphIndexForCharacter(at: item.markerRange.location)
            let lineRect = firstGlyph < manager.numberOfGlyphs
                ? manager.lineFragmentUsedRect(forGlyphAt: firstGlyph, effectiveRange: nil)
                : manager.boundingRect(forGlyphRange: glyphRange, in: container)

            let dotSize: CGFloat = 5
            let alignedX = textContainerOrigin.x + CGFloat(item.indentLevel) * MarkdownRenderer.listIndentStep + 4.5
            let dotRect = NSRect(
                x: alignedX,
                y: textContainerOrigin.y + lineRect.minY + (lineRect.height - MarkdownRenderer.baseLineSpacing + 1 - dotSize) / 2 + 1,
                width: dotSize,
                height: dotSize
            )
            if dirtyRect.intersects(dotRect.insetBy(dx: -1, dy: -1)) {
                let dotPath = NSBezierPath(ovalIn: dotRect)
                AppTheme.editorBulletDot.setFill()
                dotPath.fill()
            }
        }

        // 4. Inline image thumbnails
        imageHitTargets.removeAll(keepingCapacity: true)
        guard !previews.isEmpty else { return }
        var offsets: [Int: CGFloat] = [:]
        for link in links.reversed() where link.end < length {
            guard let image = previews[link.name] else { continue }
            let glyph = manager.glyphIndexForCharacter(at: link.end)
            guard glyph < manager.numberOfGlyphs else { continue }
            var range = NSRange()
            let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &range)
            let dimensions = size(of: image, width: container.size.width)
            let offset = offsets[range.location, default: 0]
            let origin = NSPoint(
                x: textContainerOrigin.x,
                y: textContainerOrigin.y + line.maxY - offset - dimensions.height - 6
            )
            let frame = NSRect(origin: origin, size: dimensions)
            imageHitTargets.append((frame, link.name))

            if dirtyRect.intersects(frame) {
                NSGraphicsContext.saveGraphicsState()
                let clipPath = NSBezierPath(roundedRect: frame, xRadius: 8, yRadius: 8)
                clipPath.addClip()
                image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                NSGraphicsContext.restoreGraphicsState()

                let borderPath = NSBezierPath(roundedRect: frame, xRadius: 8, yRadius: 8)
                AppTheme.editorCodeBlockBorder.setStroke()
                borderPath.lineWidth = 0.75
                borderPath.stroke()
            }
            offsets[range.location] = offset + dimensions.height + 12
        }
    }

    // MARK: - Mouse & Context Menu Interactions

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let overInteractive = codeCopyHitTargets.contains(where: { $0.rect.insetBy(dx: -4, dy: -4).contains(point) })
            || taskCheckboxHitTargets.contains(where: { $0.rect.insetBy(dx: -5, dy: -4).contains(point) })
            || imageHitTargets.contains(where: { $0.rect.contains(point) })

        if overInteractive {
            NSCursor.pointingHand.set()
            return
        }
        super.mouseMoved(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        // 1. Copy button on a fenced code block
        if let target = codeCopyHitTargets.first(where: { $0.rect.insetBy(dx: -4, dy: -4).contains(point) }) {
            copyCodeBlock(target.block)
            return
        }

        // 2. Click on an inline image preview -> open full preview
        if let imageTarget = imageHitTargets.first(where: { $0.rect.contains(point) }),
           let url = imageStore.fileURL(for: imageTarget.name) {
            onOpenImagePreview?(url)
            return
        }

        // 3. Click on a vector GFM task checkbox -> toggle state
        if event.clickCount == 1, isEditable {
            if let hit = taskCheckboxHitTargets.first(where: { $0.rect.insetBy(dx: -5, dy: -4).contains(point) }) {
                let replacement = hit.task.isChecked ? " " : "x"
                let edit = MarkdownEditingActions.TextEdit(
                    replacementRange: hit.task.stateCharacterRange,
                    replacementText: replacement,
                    newSelection: NSRange(location: NSMaxRange(hit.task.checkboxRange), length: 0)
                )
                applyUndoableEdit(edit)
                return
            }
        }

        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        let point = convert(event.locationInWindow, from: nil)
        let lang = ShortcutSettings.shared.appLanguage

        if let imageTarget = imageHitTargets.first(where: { $0.rect.contains(point) }),
           let url = imageStore.fileURL(for: imageTarget.name) {
            let previewItem = NSMenuItem(
                title: L10n.text("Preview Image", zh: "预览图片", language: lang),
                action: #selector(contextPreviewImage(_:)),
                keyEquivalent: ""
            )
            previewItem.target = self
            previewItem.representedObject = url

            let revealItem = NSMenuItem(
                title: L10n.text("Reveal Image in Finder", zh: "在访达中显示图片", language: lang),
                action: #selector(contextRevealImage(_:)),
                keyEquivalent: ""
            )
            revealItem.target = self
            revealItem.representedObject = url

            menu.insertItem(previewItem, at: 0)
            menu.insertItem(revealItem, at: 1)
            menu.insertItem(.separator(), at: 2)
            return menu
        }

        let charIndex = characterIndexForInsertion(at: point)
        if let block = renderedCodeBlocks.first(where: {
            charIndex >= $0.fullRange.location && charIndex <= NSMaxRange($0.fullRange)
        }) {
            let copyItem = NSMenuItem(
                title: L10n.text("Copy Code", zh: "复制代码", language: lang),
                action: #selector(contextCopyCode(_:)),
                keyEquivalent: ""
            )
            copyItem.target = self
            copyItem.representedObject = block.code
            menu.insertItem(copyItem, at: 0)
            menu.insertItem(.separator(), at: 1)
        } else if renderedTables.contains(where: {
            charIndex >= $0.fullRange.location && charIndex <= NSMaxRange($0.fullRange)
        }) || MarkdownEditingActions.isInsideTable(in: string, at: charIndex) {
            let anchor = NSNumber(value: charIndex)

            let formatItem = NSMenuItem(
                title: L10n.text("Format Table", zh: "格式化表格", language: lang),
                action: #selector(contextFormatTable(_:)),
                keyEquivalent: ""
            )
            formatItem.target = self
            formatItem.representedObject = anchor

            let addRowItem = NSMenuItem(
                title: L10n.text("Insert Row Below", zh: "在下方插入行", language: lang),
                action: #selector(contextInsertTableRow(_:)),
                keyEquivalent: ""
            )
            addRowItem.target = self
            addRowItem.representedObject = anchor

            let addColItem = NSMenuItem(
                title: L10n.text("Insert Column Right", zh: "在右侧插入列", language: lang),
                action: #selector(contextInsertTableColumn(_:)),
                keyEquivalent: ""
            )
            addColItem.target = self
            addColItem.representedObject = anchor

            menu.insertItem(formatItem, at: 0)
            menu.insertItem(addRowItem, at: 1)
            menu.insertItem(addColItem, at: 2)
            menu.insertItem(.separator(), at: 3)
        }

        return menu
    }

    @objc private func contextCopyCode(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    @objc private func contextFormatTable(_ sender: NSMenuItem) {
        let loc = (sender.representedObject as? NSNumber)?.intValue ?? selectedRange().location
        if let edit = MarkdownEditingActions.formatTableEdit(in: string, selection: NSRange(location: loc, length: 0)) {
            applyUndoableEdit(edit)
        }
    }

    @objc private func contextInsertTableRow(_ sender: NSMenuItem) {
        let loc = (sender.representedObject as? NSNumber)?.intValue ?? selectedRange().location
        if let edit = MarkdownEditingActions.insertTableRowEdit(in: string, selection: NSRange(location: loc, length: 0)) {
            applyUndoableEdit(edit)
        }
    }

    @objc private func contextInsertTableColumn(_ sender: NSMenuItem) {
        let loc = (sender.representedObject as? NSNumber)?.intValue ?? selectedRange().location
        if let edit = MarkdownEditingActions.insertTableColumnEdit(in: string, selection: NSRange(location: loc, length: 0)) {
            applyUndoableEdit(edit)
        }
    }

    @objc private func contextPreviewImage(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        onOpenImagePreview?(url)
    }

    @objc private func contextRevealImage(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Paste & Drag-Drop Images / Smart URL Links

    override func paste(_ sender: Any?) {
        guard isEditable else { return super.paste(sender) }

        if acceptsImages(.general) {
            do {
                if let markdown = try imageStore.importImages(from: .general) {
                    insertText(markdown, replacementRange: selectedRange())
                    return
                }
            } catch {
                presentError(error)
                return
            }
        }

        if selectedRange().length > 0,
           !MarkdownEditingActions.isInsideFencedCodeBlock(in: string, at: selectedRange().location),
           let pastedString = NSPasteboard.general.string(forType: .string),
           let linkEdit = MarkdownEditingActions.smartLinkPasteEdit(
               in: string,
               selection: selectedRange(),
               pastedString: pastedString
           ) {
            if applyUndoableEdit(linkEdit) {
                return
            }
        }

        super.paste(sender)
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
