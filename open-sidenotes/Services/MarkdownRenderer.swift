import AppKit
import Highlighter
import Markdown

struct CodeBlockMetadata: Equatable {
    let fullRange: NSRange
    let openingFenceRange: NSRange
    let codeRange: NSRange
    let closingFenceRange: NSRange?
    let language: String
    let code: String
}

struct TaskItemMetadata: Equatable {
    let lineRange: NSRange
    let checkboxRange: NSRange
    let stateCharacterRange: NSRange
    let isChecked: Bool
}

struct ListItemMetadata: Equatable {
    let lineRange: NSRange
    let markerRange: NSRange
    let indentLevel: Int
    let isOrdered: Bool
    let isTask: Bool
}

struct TableRowMetadata: Equatable {
    let lineRange: NSRange
    let isHeader: Bool
    let isDelimiter: Bool
    let pipeRanges: [NSRange]
}

struct TableMetadata: Equatable {
    let fullRange: NSRange
    let rows: [TableRowMetadata]
    let columnCount: Int
}

struct RenderedMarkdown {
    let attributedString: NSAttributedString
    let codeBlocks: [CodeBlockMetadata]
    let tables: [TableMetadata]
    let taskItems: [TaskItemMetadata]
    let listItems: [ListItemMetadata]
    let quoteRanges: [NSRange]
    let horizontalRuleRanges: [NSRange]
    let inlineCodeRanges: [NSRange]
    let hashtagRanges: [NSRange]
}

/// Maps 1-based `(line, UTF-8 byte column)` locations produced by `swift-markdown`
/// to exact UTF-16 `NSRange`s in `NSString` / `NSTextStorage`.
struct MarkdownSourceMapper {
    private let source: String
    private let nsLength: Int
    private let lineStarts: [String.Index]
    private let lineEnds: [String.Index]

    init(source: String) {
        self.source = source
        self.nsLength = (source as NSString).length

        var starts: [String.Index] = []
        var ends: [String.Index] = []

        var index = source.startIndex
        if source.isEmpty {
            starts.append(source.startIndex)
            ends.append(source.startIndex)
        } else {
            while true {
                starts.append(index)
                var cursor = index
                while cursor < source.endIndex && source[cursor] != "\n" {
                    cursor = source.index(after: cursor)
                }
                ends.append(cursor)
                if cursor < source.endIndex {
                    index = source.index(after: cursor)
                    if index == source.endIndex {
                        starts.append(index)
                        ends.append(index)
                        break
                    }
                } else {
                    break
                }
            }
        }

        self.lineStarts = starts
        self.lineEnds = ends
    }

    func nsRange(for sourceRange: SourceRange?) -> NSRange? {
        guard let sourceRange else { return nil }
        guard let start = stringIndex(for: sourceRange.lowerBound),
              let end = stringIndex(for: sourceRange.upperBound),
              start <= end else {
            return nil
        }
        let range = NSRange(start..<end, in: source)
        guard range.location != NSNotFound,
              range.location >= 0,
              NSMaxRange(range) <= nsLength else {
            return nil
        }
        return range
    }

    private func stringIndex(for location: SourceLocation) -> String.Index? {
        let lineIdx = location.line - 1
        guard lineIdx >= 0, lineIdx < lineStarts.count else { return nil }

        let lineStart = lineStarts[lineIdx]
        let lineEnd = lineEnds[lineIdx]
        let byteOffset = max(0, location.column - 1)

        if let utf8Index = source.utf8.index(lineStart, offsetBy: byteOffset, limitedBy: lineEnd) {
            return utf8Index.samePosition(in: source) ?? lineEnd
        }
        return lineEnd
    }
}

final class MarkdownRenderer {
    static let shared = MarkdownRenderer()

    private let lightHighlighter: Highlighter?
    private let darkHighlighter: Highlighter?
    private let highlightCacheLock = NSLock()
    private var highlightCache: [HighlightCacheKey: [(NSRange, NSColor)]] = [:]
    private let maxHighlightCacheEntries = 200

    private struct HighlightCacheKey: Hashable {
        let language: String
        let code: String
        let isDark: Bool
    }

    static let baseFontSize: CGFloat = 14.5
    static let baseLineSpacing: CGFloat = 7.0
    static let listIndentStep: CGFloat = 18.0
    static let capsuleHorizontalPadding: CGFloat = 4.5
    static let capsuleVerticalPadding: CGFloat = 0.5

    // Outer kerning deltas reserve real horizontal breathing room around rounded capsules
    // so tags and inline code never collide with surrounding words, punctuation, or adjacent pills.
    private static let capsuleOuterGapSpace: CGFloat = 5.0
    private static let capsuleOuterGapFoldedSpace: CGFloat = 4.5
    private static let capsuleOuterGapPunctuation: CGFloat = 7.0
    private static let capsuleOuterGapFoldedPunctuation: CGFloat = 6.5
    private static let capsuleOuterGapAdjacent: CGFloat = 8.5
    private static let capsuleOuterGapFoldedAdjacent: CGFloat = 8.0

    private let baseFont = NSFont.systemFont(ofSize: MarkdownRenderer.baseFontSize, weight: .regular)
    private let inlineCodeFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    private let codeBlockFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    private let hiddenMarkFont = NSFont.systemFont(ofSize: 1.0, weight: .regular)

    init() {
        let light = Highlighter()
        light?.ignoreIllegals = true
        light?.setTheme("xcode")
        light?.theme.setCodeFont(NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular))
        self.lightHighlighter = light

        let dark = Highlighter()
        dark?.ignoreIllegals = true
        dark?.setTheme("atom-one-dark")
        dark?.theme.setCodeFont(NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular))
        self.darkHighlighter = dark
    }

    static func normalizedHighlightLanguage(_ language: String) -> String {
        let trimmed = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch trimmed {
        case "", "plain", "plaintext", "text", "txt":
            return ""
        case "js", "jsx":
            return "javascript"
        case "ts", "tsx":
            return "typescript"
        case "py":
            return "python"
        case "sh", "zsh", "shell":
            return "bash"
        case "yml":
            return "yaml"
        case "md":
            return "markdown"
        case "c++", "cc", "cxx":
            return "cpp"
        case "c#", "cs":
            return "csharp"
        case "rb":
            return "ruby"
        case "rs":
            return "rust"
        case "kt":
            return "kotlin"
        case "objc", "obj-c":
            return "objectivec"
        case "html", "htm":
            return "xml"
        default:
            return trimmed
        }
    }

    func render(_ markdown: String) -> NSAttributedString {
        renderDocument(markdown).attributedString
    }

    func renderDocument(
        _ markdown: String,
        activeLineRange: NSRange? = nil,
        isDarkMode: Bool = false
    ) -> RenderedMarkdown {
        guard !markdown.isEmpty else {
            return RenderedMarkdown(
                attributedString: NSAttributedString(string: ""),
                codeBlocks: [],
                tables: [],
                taskItems: [],
                listItems: [],
                quoteRanges: [],
                horizontalRuleRanges: [],
                inlineCodeRanges: [],
                hashtagRanges: []
            )
        }

        let baseParagraph = NSMutableParagraphStyle()
        baseParagraph.lineSpacing = Self.baseLineSpacing

        let attributed = NSMutableAttributedString(
            string: markdown,
            attributes: [
                .font: baseFont,
                .foregroundColor: AppTheme.editorText,
                .paragraphStyle: baseParagraph
            ]
        )

        let document = Document(parsing: markdown, options: [.parseBlockDirectives, .parseSymbolLinks])
        let mapper = MarkdownSourceMapper(source: markdown)

        var walker = MarkdownStyleWalker(
            source: markdown,
            attributed: attributed,
            mapper: mapper,
            activeLineRange: activeLineRange,
            isDarkMode: isDarkMode,
            renderer: self
        )
        walker.visit(document)

        let hashtagRanges = applyHashtagStyling(to: attributed, excluding: walker.protectedCodeRanges)

        return RenderedMarkdown(
            attributedString: attributed,
            codeBlocks: walker.codeBlocks,
            tables: walker.tables,
            taskItems: walker.taskItems,
            listItems: walker.listItems,
            quoteRanges: walker.quoteRanges,
            horizontalRuleRanges: walker.horizontalRuleRanges,
            inlineCodeRanges: walker.inlineCodeRanges,
            hashtagRanges: hashtagRanges
        )
    }

    /// Extracts `#tags` from Markdown while skipping fenced code blocks, inline code, links, and headings.
    static func extractTags(from markdown: String) -> [String] {
        guard markdown.contains("#") else { return [] }
        let document = Document(parsing: markdown)
        let mapper = MarkdownSourceMapper(source: markdown)
        var collector = TagCollector(source: markdown, mapper: mapper)
        collector.visit(document)
        return collector.orderedTags
    }

    fileprivate func syntaxHighlightColors(
        code: String,
        language: String,
        isDarkMode: Bool
    ) -> [(NSRange, NSColor)] {
        let normalizedLang = Self.normalizedHighlightLanguage(language)
        guard !normalizedLang.isEmpty, !code.isEmpty else { return [] }

        let key = HighlightCacheKey(language: normalizedLang, code: code, isDark: isDarkMode)
        highlightCacheLock.lock()
        if let cached = highlightCache[key] {
            highlightCacheLock.unlock()
            return cached
        }
        highlightCacheLock.unlock()

        let engine = isDarkMode ? darkHighlighter : lightHighlighter
        guard let highlighted = engine?.highlight(code, as: normalizedLang),
              highlighted.length == (code as NSString).length else {
            return []
        }

        var runs: [(NSRange, NSColor)] = []
        highlighted.enumerateAttribute(
            .foregroundColor,
            in: NSRange(location: 0, length: highlighted.length),
            options: []
        ) { value, range, _ in
            if let color = value as? NSColor {
                runs.append((range, color))
            }
        }

        highlightCacheLock.lock()
        if highlightCache.count >= maxHighlightCacheEntries {
            highlightCache.removeAll(keepingCapacity: true)
        }
        highlightCache[key] = runs
        highlightCacheLock.unlock()

        return runs
    }

    private func applyHashtagStyling(to attributed: NSMutableAttributedString, excluding protectedRanges: [NSRange]) -> [NSRange] {
        let nsString = attributed.string as NSString
        guard nsString.length > 1 else { return [] }

        guard let regex = Self.hashtagRegex else { return [] }
        let matches = regex.matches(in: attributed.string, range: NSRange(location: 0, length: nsString.length))
        var tagRanges: [NSRange] = []

        for match in matches {
            let tagRange = match.range(at: 1)
            guard tagRange.location != NSNotFound,
                  !protectedRanges.contains(where: { NSIntersectionRange($0, tagRange).length > 0 }) else {
                continue
            }
            tagRanges.append(tagRange)
            attributed.addAttributes([
                .foregroundColor: AppTheme.editorTagText,
                .font: NSFont.systemFont(ofSize: 13, weight: .medium)
            ], range: tagRange)
            applyCapsuleOuterSpacing(
                to: attributed,
                capsuleRange: tagRange,
                outerRange: tagRange,
                usesFoldedDelimiters: false
            )
        }
        return tagRanges
    }

    fileprivate func applyCapsuleOuterSpacing(
        to attributed: NSMutableAttributedString,
        capsuleRange: NSRange,
        outerRange: NSRange,
        usesFoldedDelimiters: Bool
    ) {
        let nsString = attributed.string as NSString
        let totalLength = nsString.length
        guard capsuleRange.length > 0,
              outerRange.length > 0,
              outerRange.location >= 0,
              NSMaxRange(outerRange) <= totalLength,
              capsuleRange.location >= outerRange.location,
              NSMaxRange(capsuleRange) <= NSMaxRange(outerRange) else {
            return
        }

        let outerStart = outerRange.location
        let outerEnd = NSMaxRange(outerRange)

        if usesFoldedDelimiters {
            let openKernTarget = capsuleRange.location - 1
            let closeKernTarget = outerEnd - 1

            if openKernTarget >= outerStart && openKernTarget < totalLength {
                if outerStart == 0 || Self.isLineBreak(nsString.character(at: outerStart - 1)) {
                    Self.addKern(Self.capsuleHorizontalPadding, at: openKernTarget, in: attributed)
                } else {
                    let prev = nsString.character(at: outerStart - 1)
                    if Self.isHorizontalWhitespace(prev) {
                        Self.addKern(Self.capsuleOuterGapFoldedSpace, at: openKernTarget, in: attributed)
                    } else if Self.isOpeningOrSeparatorPunctuation(prev) {
                        Self.addKern(Self.capsuleOuterGapFoldedPunctuation, at: openKernTarget, in: attributed)
                    } else {
                        Self.addKern(Self.capsuleOuterGapFoldedAdjacent, at: openKernTarget, in: attributed)
                    }
                }
            }

            if closeKernTarget >= NSMaxRange(capsuleRange) && closeKernTarget < totalLength,
               outerEnd < totalLength,
               !Self.isLineBreak(nsString.character(at: outerEnd)) {
                let next = nsString.character(at: outerEnd)
                if Self.isHorizontalWhitespace(next) {
                    Self.addKern(Self.capsuleOuterGapFoldedSpace, at: closeKernTarget, in: attributed)
                } else if Self.isClosingOrSeparatorPunctuation(next) {
                    Self.addKern(Self.capsuleOuterGapFoldedPunctuation, at: closeKernTarget, in: attributed)
                } else {
                    Self.addKern(Self.capsuleOuterGapFoldedAdjacent, at: closeKernTarget, in: attributed)
                }
            }
        } else {
            if outerStart > 0 && !Self.isLineBreak(nsString.character(at: outerStart - 1)) {
                let prev = nsString.character(at: outerStart - 1)
                if Self.isHorizontalWhitespace(prev) {
                    Self.addKern(Self.capsuleOuterGapSpace, at: outerStart - 1, in: attributed)
                } else if Self.isOpeningOrSeparatorPunctuation(prev) {
                    Self.addKern(Self.capsuleOuterGapPunctuation, at: outerStart - 1, in: attributed)
                } else {
                    Self.addKern(Self.capsuleOuterGapAdjacent, at: outerStart - 1, in: attributed)
                }
            }

            if outerEnd < totalLength && !Self.isLineBreak(nsString.character(at: outerEnd)) {
                let next = nsString.character(at: outerEnd)
                if Self.isHorizontalWhitespace(next) {
                    Self.addKern(Self.capsuleOuterGapSpace, at: outerEnd, in: attributed)
                } else {
                    let trailingTarget = NSMaxRange(capsuleRange) - 1
                    if Self.isClosingOrSeparatorPunctuation(next) {
                        Self.addKern(Self.capsuleOuterGapPunctuation, at: trailingTarget, in: attributed)
                    } else {
                        Self.addKern(Self.capsuleOuterGapAdjacent, at: trailingTarget, in: attributed)
                    }
                }
            }
        }
    }

    private static func addKern(_ delta: CGFloat, at utf16Index: Int, in attributed: NSMutableAttributedString) {
        let nsString = attributed.string as NSString
        guard utf16Index >= 0, utf16Index < nsString.length else { return }
        let charRange = nsString.rangeOfComposedCharacterSequence(at: utf16Index)
        let existing = (attributed.attribute(.kern, at: charRange.location, effectiveRange: nil) as? NSNumber)
            .map { CGFloat($0.doubleValue) } ?? 0
        attributed.addAttribute(.kern, value: existing + delta, range: charRange)
    }

    private static func isLineBreak(_ unit: unichar) -> Bool {
        unit == 0x0A || unit == 0x0D
    }

    private static func isHorizontalWhitespace(_ unit: unichar) -> Bool {
        unit == 0x20 || unit == 0x09
    }

    private static func isOpeningOrSeparatorPunctuation(_ unit: unichar) -> Bool {
        switch unit {
        case 0x28, 0x5B, 0x7B, 0x2F, 0x22, 0x27, // ( [ { / " '
             0x201C, 0x2018,                      // “ ‘
             0xFF08, 0x3010, 0x300C, 0x300E,      // （ 【 「 『
             0x300A, 0x3008, 0x3001:              // 《 〈 、
            return true
        default:
            return false
        }
    }

    private static func isClosingOrSeparatorPunctuation(_ unit: unichar) -> Bool {
        switch unit {
        case 0x2C, 0x2E, 0x3B, 0x3A, 0x21, 0x3F, // , . ; : ! ?
             0x29, 0x5D, 0x7D, 0x2F, 0x22, 0x27, // ) ] } / " '
             0x201D, 0x2019,                      // ” ’
             0xFF0C, 0x3002, 0xFF1B, 0xFF1A,      // ， 。 ； ：
             0xFF01, 0xFF1F, 0xFF09, 0x3011,      // ！ ？ ） 】
             0x300D, 0x300F, 0x300B, 0x3009, 0x3001: // 」 』 》 〉 、
            return true
        default:
            return false
        }
    }

    fileprivate static let hashtagRegex = try? NSRegularExpression(
        pattern: #"(?:^|[\s(])(#[A-Za-z0-9_\-\u4E00-\u9FFF]+)(?=$|[\s.,;:!?)])"#,
        options: [.anchorsMatchLines]
    )

    fileprivate func isRangeActive(_ range: NSRange, activeLineRange: NSRange?) -> Bool {
        guard let activeLineRange else { return false }
        return NSIntersectionRange(range, activeLineRange).length > 0
    }

    fileprivate func markColor(for range: NSRange, activeLineRange: NSRange?) -> NSColor {
        if isRangeActive(range, activeLineRange: activeLineRange) {
            return AppTheme.editorSyntaxMark
        }
        return AppTheme.editorSyntaxMarkDimmed
    }

    fileprivate func applySyntaxDelimiterStyle(
        to attributed: NSMutableAttributedString,
        delimiterRange: NSRange,
        lineRange: NSRange,
        activeLineRange: NSRange?,
        activeFont: NSFont
    ) {
        if isRangeActive(lineRange, activeLineRange: activeLineRange) {
            attributed.addAttributes([
                .font: activeFont,
                .foregroundColor: AppTheme.editorSyntaxMark
            ], range: delimiterRange)
        } else {
            attributed.addAttributes([
                .font: hiddenMarkFont,
                .foregroundColor: NSColor.clear,
                .strikethroughStyle: 0
            ], range: delimiterRange)
        }
    }

    fileprivate func fontWithTrait(_ trait: NSFontDescriptor.SymbolicTraits, on existing: NSFont?) -> NSFont {
        let base = existing ?? baseFont
        var traits = base.fontDescriptor.symbolicTraits
        traits.insert(trait)
        let descriptor = base.fontDescriptor.withSymbolicTraits(traits)
        return NSFont(descriptor: descriptor, size: base.pointSize) ?? base
    }
}

private struct MarkdownStyleWalker: MarkupWalker {
    let source: String
    let nsSource: NSString
    let attributed: NSMutableAttributedString
    let mapper: MarkdownSourceMapper
    let activeLineRange: NSRange?
    let isDarkMode: Bool
    let renderer: MarkdownRenderer

    var codeBlocks: [CodeBlockMetadata] = []
    var tables: [TableMetadata] = []
    var taskItems: [TaskItemMetadata] = []
    var listItems: [ListItemMetadata] = []
    var quoteRanges: [NSRange] = []
    var horizontalRuleRanges: [NSRange] = []
    var inlineCodeRanges: [NSRange] = []
    var protectedCodeRanges: [NSRange] = []

    private var quoteDepth: Int = 0

    init(
        source: String,
        attributed: NSMutableAttributedString,
        mapper: MarkdownSourceMapper,
        activeLineRange: NSRange?,
        isDarkMode: Bool,
        renderer: MarkdownRenderer
    ) {
        self.source = source
        self.nsSource = source as NSString
        self.attributed = attributed
        self.mapper = mapper
        self.activeLineRange = activeLineRange
        self.isDarkMode = isDarkMode
        self.renderer = renderer
    }

    mutating func visitHeading(_ heading: Heading) {
        guard let range = mapper.nsRange(for: heading.range) else {
            descendInto(heading)
            return
        }

        let fontSize: CGFloat
        let fontWeight: NSFont.Weight
        let kern: CGFloat
        let lineSpacing: CGFloat
        let paragraphSpacingBefore: CGFloat
        let paragraphSpacingAfter: CGFloat

        switch heading.level {
        case 1:
            fontSize = 21; fontWeight = .bold; kern = -0.35
            lineSpacing = 5.5; paragraphSpacingBefore = 14; paragraphSpacingAfter = 5
        case 2:
            fontSize = 17.5; fontWeight = .semibold; kern = -0.25
            lineSpacing = 5; paragraphSpacingBefore = 13; paragraphSpacingAfter = 4
        case 3:
            fontSize = 15.5; fontWeight = .semibold; kern = -0.15
            lineSpacing = 4.5; paragraphSpacingBefore = 10; paragraphSpacingAfter = 3
        case 4:
            fontSize = 14.5; fontWeight = .semibold; kern = 0
            lineSpacing = 4.5; paragraphSpacingBefore = 7; paragraphSpacingAfter = 2
        case 5:
            fontSize = 14; fontWeight = .semibold; kern = 0
            lineSpacing = 4.5; paragraphSpacingBefore = 5; paragraphSpacingAfter = 2
        default:
            fontSize = 13.5; fontWeight = .medium; kern = 0
            lineSpacing = 4.5; paragraphSpacingBefore = 4; paragraphSpacingAfter = 2
        }

        let headingFont = NSFont.systemFont(ofSize: fontSize, weight: fontWeight)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.paragraphSpacingBefore = paragraphSpacingBefore
        paragraph.paragraphSpacing = paragraphSpacingAfter

        attributed.addAttributes([
            .font: headingFont,
            .foregroundColor: AppTheme.editorText,
            .paragraphStyle: paragraph,
            .kern: kern
        ], range: range)

        // Fold ATX leading `# ` on inactive lines so headings align cleanly with body text.
        let text = nsSource.substring(with: range)
        var prefixLength = 0
        for unit in text.utf16 {
            if unit == 0x23 { // '#'
                prefixLength += 1
            } else {
                break
            }
        }
        if prefixLength > 0 {
            let markerLen = min(range.length, prefixLength + (text.utf16.count > prefixLength && Array(text.utf16)[prefixLength] == 0x20 ? 1 : 0))
            let markerRange = NSRange(location: range.location, length: markerLen)
            renderer.applySyntaxDelimiterStyle(
                to: attributed,
                delimiterRange: markerRange,
                lineRange: range,
                activeLineRange: activeLineRange,
                activeFont: NSFont.monospacedSystemFont(ofSize: max(11, fontSize * 0.56), weight: .medium)
            )
            protectedCodeRanges.append(markerRange)
        }

        descendInto(heading)
    }

    mutating func visitStrong(_ strong: Strong) {
        guard let range = mapper.nsRange(for: strong.range) else {
            descendInto(strong)
            return
        }

        descendInto(strong)

        let text = nsSource.substring(with: range)
        let delimiterLength: Int
        if (text.hasPrefix("**") && text.hasSuffix("**")) || (text.hasPrefix("__") && text.hasSuffix("__")) {
            delimiterLength = 2
        } else {
            delimiterLength = 0
        }

        let contentStart = range.location + delimiterLength
        let contentLength = max(0, range.length - delimiterLength * 2)
        if contentLength > 0 {
            let contentRange = NSRange(location: contentStart, length: contentLength)
            applyTrait(.bold, to: contentRange)
        }

        if delimiterLength > 0 && range.length >= delimiterLength * 2 {
            let openRange = NSRange(location: range.location, length: delimiterLength)
            let closeRange = NSRange(location: NSMaxRange(range) - delimiterLength, length: delimiterLength)
            let activeFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: openRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: closeRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
        }
    }

    mutating func visitEmphasis(_ emphasis: Emphasis) {
        guard let range = mapper.nsRange(for: emphasis.range) else {
            descendInto(emphasis)
            return
        }

        descendInto(emphasis)

        let text = nsSource.substring(with: range)
        let hasDelimiters = (text.hasPrefix("*") && text.hasSuffix("*")) || (text.hasPrefix("_") && text.hasSuffix("_"))
        let delimiterLength = hasDelimiters && range.length >= 2 ? 1 : 0

        let contentStart = range.location + delimiterLength
        let contentLength = max(0, range.length - delimiterLength * 2)
        if contentLength > 0 {
            let contentRange = NSRange(location: contentStart, length: contentLength)
            applyTrait(.italic, to: contentRange)
        }

        if delimiterLength > 0 {
            let openRange = NSRange(location: range.location, length: 1)
            let closeRange = NSRange(location: NSMaxRange(range) - 1, length: 1)
            let activeFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: openRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: closeRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
        }
    }

    mutating func visitStrikethrough(_ strikethrough: Strikethrough) {
        guard let range = mapper.nsRange(for: strikethrough.range) else {
            descendInto(strikethrough)
            return
        }

        descendInto(strikethrough)

        let text = nsSource.substring(with: range)
        let delimiterLength: Int
        if text.hasPrefix("~~") && text.hasSuffix("~~") && range.length >= 4 {
            delimiterLength = 2
        } else if text.hasPrefix("~") && text.hasSuffix("~") && range.length >= 2 {
            delimiterLength = 1
        } else {
            delimiterLength = 0
        }

        let contentRange = NSRange(
            location: range.location + delimiterLength,
            length: max(0, range.length - delimiterLength * 2)
        )
        if contentRange.length > 0 {
            attributed.addAttributes([
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .foregroundColor: AppTheme.editorCompletedTask
            ], range: contentRange)
        }

        if delimiterLength > 0 {
            let openRange = NSRange(location: range.location, length: delimiterLength)
            let closeRange = NSRange(location: NSMaxRange(range) - delimiterLength, length: delimiterLength)
            let activeFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: openRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: closeRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
        }
    }

    mutating func visitInlineCode(_ inlineCode: InlineCode) {
        guard let range = mapper.nsRange(for: inlineCode.range) else { return }
        protectedCodeRanges.append(range)

        let text = nsSource.substring(with: range)
        var backtickCount = 0
        for unit in text.utf16 {
            if unit == 0x60 { backtickCount += 1 } else { break }
        }

        let delimiterLen = (backtickCount > 0 && range.length >= backtickCount * 2) ? backtickCount : 0
        let contentRange = NSRange(
            location: range.location + delimiterLen,
            length: max(0, range.length - delimiterLen * 2)
        )

        let isActive = renderer.isRangeActive(range, activeLineRange: activeLineRange)
        let capsuleRange = (isActive && delimiterLen > 0) ? range : contentRange

        if contentRange.length > 0 {
            inlineCodeRanges.append(capsuleRange)
            attributed.addAttributes([
                .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
                .foregroundColor: AppTheme.editorInlineCode
            ], range: contentRange)
        }

        if delimiterLen > 0 {
            let openRange = NSRange(location: range.location, length: delimiterLen)
            let closeRange = NSRange(location: NSMaxRange(range) - delimiterLen, length: delimiterLen)
            let activeFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: openRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)
            renderer.applySyntaxDelimiterStyle(to: attributed, delimiterRange: closeRange, lineRange: range, activeLineRange: activeLineRange, activeFont: activeFont)

            if contentRange.length > 0 {
                renderer.applyCapsuleOuterSpacing(
                    to: attributed,
                    capsuleRange: capsuleRange,
                    outerRange: range,
                    usesFoldedDelimiters: !isActive
                )
            }
        } else if contentRange.length > 0 {
            renderer.applyCapsuleOuterSpacing(
                to: attributed,
                capsuleRange: contentRange,
                outerRange: range,
                usesFoldedDelimiters: false
            )
        }
    }

    mutating func visitLink(_ link: Link) {
        guard let range = mapper.nsRange(for: link.range) else {
            descendInto(link)
            return
        }
        protectedCodeRanges.append(range)

        let raw = nsSource.substring(with: range)
        // Skip image links (`![alt](url)`) which are handled by visitImage / NoteTextView.
        if range.location > 0 && nsSource.character(at: range.location - 1) == 0x21 {
            return
        }

        descendInto(link)

        // Inline link syntax: `[label](destination)`
        if raw.hasPrefix("["), let closeBracket = raw.range(of: "]("), raw.hasSuffix(")") {
            let openBracketLen = 1
            let labelEndOffset = raw.utf16.distance(from: raw.startIndex, to: closeBracket.lowerBound)
            let labelRange = NSRange(location: range.location + openBracketLen, length: max(0, labelEndOffset - openBracketLen))
            let tailRange = NSRange(location: range.location + labelEndOffset, length: range.length - labelEndOffset)
            let activeFont = NSFont.systemFont(ofSize: 11.5, weight: .regular)

            renderer.applySyntaxDelimiterStyle(
                to: attributed,
                delimiterRange: NSRange(location: range.location, length: 1),
                lineRange: range,
                activeLineRange: activeLineRange,
                activeFont: activeFont
            )
            renderer.applySyntaxDelimiterStyle(
                to: attributed,
                delimiterRange: tailRange,
                lineRange: range,
                activeLineRange: activeLineRange,
                activeFont: activeFont
            )

            if labelRange.length > 0 {
                var attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: AppTheme.editorLink,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: AppTheme.editorLink.withAlphaComponent(0.38)
                ]
                if let destination = link.destination, !destination.isEmpty {
                    attrs[.link] = destination
                }
                attributed.addAttributes(attrs, range: labelRange)
            }
        } else if let destination = link.destination, !destination.isEmpty {
            attributed.addAttributes([
                .foregroundColor: AppTheme.editorLink,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: AppTheme.editorLink.withAlphaComponent(0.38),
                .link: destination
            ], range: range)
        }
    }

    mutating func visitImage(_ image: Markdown.Image) {
        guard let range = mapper.nsRange(for: image.range) else { return }
        protectedCodeRanges.append(range)

        let markColor = renderer.markColor(for: range, activeLineRange: activeLineRange)
        attributed.addAttributes([
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: markColor
        ], range: range)
    }

    mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
        quoteDepth += 1
        defer { quoteDepth -= 1 }

        guard let range = mapper.nsRange(for: blockQuote.range) else {
            descendInto(blockQuote)
            return
        }

        quoteRanges.append(range)

        let indent = CGFloat(quoteDepth) * 16.0
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = MarkdownRenderer.baseLineSpacing
        paragraph.firstLineHeadIndent = indent
        paragraph.headIndent = indent
        paragraph.tailIndent = -12
        paragraph.paragraphSpacingBefore = 4
        paragraph.paragraphSpacing = 4

        attributed.addAttributes([
            .foregroundColor: AppTheme.editorQuote,
            .paragraphStyle: paragraph
        ], range: range)

        // Hide leading `> ` on inactive lines so the tinted card & left bar stay clean.
        var cursor = range.location
        let rangeEnd = NSMaxRange(range)
        while cursor < rangeEnd {
            let lineRange = nsSource.lineRange(for: NSRange(location: cursor, length: 0))
            let clipped = NSIntersectionRange(lineRange, range)
            let lineStr = nsSource.substring(with: clipped)
            var markerLen = 0
            for unit in lineStr.utf16 {
                if unit == 0x20 || unit == 0x3E { // space or '>'
                    markerLen += 1
                } else {
                    break
                }
            }
            if markerLen > 0 {
                let markerRange = NSRange(location: clipped.location, length: markerLen)
                renderer.applySyntaxDelimiterStyle(
                    to: attributed,
                    delimiterRange: markerRange,
                    lineRange: clipped,
                    activeLineRange: activeLineRange,
                    activeFont: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
                )
            }
            cursor = NSMaxRange(lineRange)
            if lineRange.length == 0 { break }
        }

        descendInto(blockQuote)
    }

    mutating func visitThematicBreak(_ thematicBreak: ThematicBreak) {
        guard let range = mapper.nsRange(for: thematicBreak.range) else { return }
        horizontalRuleRanges.append(range)

        if renderer.isRangeActive(range, activeLineRange: activeLineRange) {
            attributed.addAttributes([
                .foregroundColor: AppTheme.editorSyntaxMark,
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            ], range: range)
        } else {
            attributed.addAttributes([
                .foregroundColor: NSColor.clear,
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            ], range: range)
        }
    }

    mutating func visitListItem(_ listItem: ListItem) {
        guard let range = mapper.nsRange(for: listItem.range) else {
            descendInto(listItem)
            return
        }

        let firstLineRange = nsSource.lineRange(for: NSRange(location: range.location, length: 0))
        let firstLine = nsSource.substring(with: firstLineRange)

        var indentSpaces = 0
        for scalar in firstLine.unicodeScalars {
            if scalar == " " {
                indentSpaces += 1
            } else if scalar == "\t" {
                indentSpaces += 2
            } else {
                break
            }
        }
        let indentLevel = min(6, indentSpaces / 2)

        // Apply clean hanging indentation for nested list items so wrapped lines align nicely.
        let listParagraph = NSMutableParagraphStyle()
        listParagraph.lineSpacing = MarkdownRenderer.baseLineSpacing - 0.5
        let baseIndent = CGFloat(indentLevel) * MarkdownRenderer.listIndentStep
        listParagraph.firstLineHeadIndent = baseIndent
        listParagraph.headIndent = baseIndent + 18
        listParagraph.paragraphSpacing = 3
        attributed.addAttribute(.paragraphStyle, value: listParagraph, range: firstLineRange)

        // Check for GFM Task checkbox (`- [ ] ` / `- [x] `) first
        if let checkbox = listItem.checkbox,
           let taskMatch = Self.taskMarkerRegex?.firstMatch(
                in: firstLine,
                range: NSRange(location: 0, length: (firstLine as NSString).length)
           ) {
            let indentRel = taskMatch.range(at: 1)
            let dashRel = taskMatch.range(at: 2)
            let boxRel = taskMatch.range(at: 3)
            let stateRel = taskMatch.range(at: 4)
            let contentRel = taskMatch.range(at: 5)

            if boxRel.location != NSNotFound && stateRel.location != NSNotFound {
                let boxRange = NSRange(location: firstLineRange.location + boxRel.location, length: boxRel.length)
                let stateRange = NSRange(location: firstLineRange.location + stateRel.location, length: stateRel.length)
                let isChecked = (checkbox == .checked)

                // Hide leading whitespace + `- ` + `[ ]` text visually while preserving exact character layout
                // so the custom-drawn rounded vector checkbox renders cleanly in place.
                if indentRel.location != NSNotFound && indentRel.length > 0 {
                    let indentRange = NSRange(location: firstLineRange.location + indentRel.location, length: indentRel.length)
                    attributed.addAttributes([
                        .font: NSFont.systemFont(ofSize: 1.0),
                        .foregroundColor: NSColor.clear
                    ], range: indentRange)
                }
                if dashRel.location != NSNotFound {
                    let dashAndSpaceLen = max(dashRel.length, boxRel.location - dashRel.location)
                    let dashRange = NSRange(location: firstLineRange.location + dashRel.location, length: dashAndSpaceLen)
                    attributed.addAttributes([
                        .font: NSFont.systemFont(ofSize: 1.0),
                        .foregroundColor: NSColor.clear
                    ], range: dashRange)
                }

                attributed.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                    .foregroundColor: NSColor.clear
                ], range: boxRange)

                taskItems.append(
                    TaskItemMetadata(
                        lineRange: firstLineRange,
                        checkboxRange: boxRange,
                        stateCharacterRange: stateRange,
                        isChecked: isChecked
                    )
                )

                listItems.append(
                    ListItemMetadata(
                        lineRange: firstLineRange,
                        markerRange: boxRange,
                        indentLevel: indentLevel,
                        isOrdered: false,
                        isTask: true
                    )
                )

                if isChecked, contentRel.location != NSNotFound && contentRel.length > 0 {
                    let contentRange = NSRange(location: firstLineRange.location + contentRel.location, length: contentRel.length)
                    attributed.addAttributes([
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .strikethroughColor: AppTheme.editorTaskCheckboxBorder,
                        .foregroundColor: AppTheme.editorCompletedTask
                    ], range: contentRange)
                }
            }
        } else if let bulletMatch = Self.listMarkerRegex?.firstMatch(
            in: firstLine,
            range: NSRange(location: 0, length: (firstLine as NSString).length)
        ) {
            let indentRel = bulletMatch.range(at: 1)
            let markerRel = bulletMatch.range(at: 2)
            if indentRel.location != NSNotFound && indentRel.length > 0 {
                let indentRange = NSRange(location: firstLineRange.location + indentRel.location, length: indentRel.length)
                attributed.addAttributes([
                    .font: NSFont.systemFont(ofSize: 1.0),
                    .foregroundColor: NSColor.clear
                ], range: indentRange)
            }
            if markerRel.location != NSNotFound {
                let markerRange = NSRange(location: firstLineRange.location + markerRel.location, length: markerRel.length)
                let markerText = (firstLine as NSString).substring(with: markerRel)
                let isOrdered = markerText.hasSuffix(".")

                if isOrdered {
                    attributed.addAttributes([
                        .foregroundColor: AppTheme.editorTaskCheckbox,
                        .font: NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .medium)
                    ], range: markerRange)
                } else {
                    // Hide raw `-`/`*`/`+` glyph so NoteTextView draws a crisp circular Logseq bullet dot.
                    attributed.addAttributes([
                        .foregroundColor: NSColor.clear,
                        .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
                    ], range: markerRange)
                }

                listItems.append(
                    ListItemMetadata(
                        lineRange: firstLineRange,
                        markerRange: markerRange,
                        indentLevel: indentLevel,
                        isOrdered: isOrdered,
                        isTask: false
                    )
                )
            }
        }

        descendInto(listItem)
    }

    mutating func visitCodeBlock(_ codeBlock: Markdown.CodeBlock) {
        guard let range = mapper.nsRange(for: codeBlock.range) else { return }
        protectedCodeRanges.append(range)

        let raw = nsSource.substring(with: range)
        let trimmedPrefix = raw.trimmingCharacters(in: .whitespaces)
        let isFenced = trimmedPrefix.hasPrefix("```") || trimmedPrefix.hasPrefix("~~~")

        let codeParagraph = NSMutableParagraphStyle()
        codeParagraph.lineSpacing = 4.5
        codeParagraph.firstLineHeadIndent = 13
        codeParagraph.headIndent = 13
        codeParagraph.tailIndent = -13

        attributed.addAttributes([
            .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
            .foregroundColor: AppTheme.editorText,
            .paragraphStyle: codeParagraph
        ], range: range)

        guard isFenced else { return }

        let openingLineRange = NSIntersectionRange(
            nsSource.lineRange(for: NSRange(location: range.location, length: 0)),
            range
        )
        let openingParagraph = NSMutableParagraphStyle()
        openingParagraph.lineSpacing = 4
        openingParagraph.firstLineHeadIndent = 13
        openingParagraph.headIndent = 13
        openingParagraph.tailIndent = -13
        openingParagraph.paragraphSpacingBefore = 8
        openingParagraph.paragraphSpacing = 5

        let openingActive = renderer.isRangeActive(openingLineRange, activeLineRange: activeLineRange)
        attributed.addAttributes([
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: openingActive ? AppTheme.editorSyntaxMark : NSColor.clear,
            .paragraphStyle: openingParagraph
        ], range: openingLineRange)

        // Identify closing fence line if present.
        var closingFenceRange: NSRange?
        let rangeEnd = NSMaxRange(range)
        if rangeEnd > NSMaxRange(openingLineRange) {
            let lastCharIndex = max(range.location, rangeEnd - 1)
            let lastLineRange = NSIntersectionRange(
                nsSource.lineRange(for: NSRange(location: lastCharIndex, length: 0)),
                range
            )
            let lastLineTrimmed = nsSource.substring(with: lastLineRange).trimmingCharacters(in: .whitespacesAndNewlines)
            if lastLineTrimmed.hasPrefix("```") || lastLineTrimmed.hasPrefix("~~~") {
                closingFenceRange = lastLineRange
                let closingParagraph = NSMutableParagraphStyle()
                closingParagraph.lineSpacing = 4
                closingParagraph.firstLineHeadIndent = 13
                closingParagraph.headIndent = 13
                closingParagraph.tailIndent = -13
                closingParagraph.paragraphSpacing = 8

                let closingActive = renderer.isRangeActive(lastLineRange, activeLineRange: activeLineRange)
                attributed.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: closingActive ? AppTheme.editorSyntaxMark : NSColor.clear,
                    .paragraphStyle: closingParagraph
                ], range: lastLineRange)
            }
        } else {
            openingParagraph.paragraphSpacing = 8
            attributed.addAttribute(.paragraphStyle, value: openingParagraph, range: openingLineRange)
        }

        let codeStart = NSMaxRange(openingLineRange)
        let codeEnd = closingFenceRange?.location ?? rangeEnd
        let codeLength = max(0, codeEnd - codeStart)
        let codeRange = NSRange(location: codeStart, length: codeLength)

        let language = (codeBlock.language ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var codeString = codeLength > 0 ? nsSource.substring(with: codeRange) : ""
        if codeString.hasSuffix("\n") {
            codeString.removeLast()
        }

        if codeLength > 0 && !language.isEmpty {
            let rawCodeSlice = nsSource.substring(with: codeRange)
            let runs = renderer.syntaxHighlightColors(code: rawCodeSlice, language: language, isDarkMode: isDarkMode)
            for (relRange, color) in runs {
                let targetRange = NSRange(location: codeRange.location + relRange.location, length: relRange.length)
                if NSMaxRange(targetRange) <= attributed.length {
                    attributed.addAttribute(.foregroundColor, value: color, range: targetRange)
                }
            }
        }

        codeBlocks.append(
            CodeBlockMetadata(
                fullRange: range,
                openingFenceRange: openingLineRange,
                codeRange: codeRange,
                closingFenceRange: closingFenceRange,
                language: language,
                code: codeString
            )
        )
    }

    mutating func visitTable(_ table: Markdown.Table) {
        guard let range = mapper.nsRange(for: table.range) else {
            descendInto(table)
            return
        }

        var lineRanges: [NSRange] = []
        var cursor = range.location
        let rangeEnd = NSMaxRange(range)
        while cursor < rangeEnd {
            let rawLine = nsSource.lineRange(for: NSRange(location: cursor, length: 0))
            let clipped = NSIntersectionRange(rawLine, range)
            if clipped.length > 0 {
                lineRanges.append(clipped)
            }
            let nextCursor = NSMaxRange(rawLine)
            if nextCursor <= cursor { break }
            cursor = nextCursor
        }

        guard !lineRanges.isEmpty else {
            descendInto(table)
            return
        }

        var rowMetadata: [TableRowMetadata] = []
        for (index, lineRange) in lineRanges.enumerated() {
            let lineText = nsSource.substring(with: lineRange)
            let isHeader = (index == 0)
            let isDelimiter = (index == 1) && Self.isTableDelimiterLine(lineText)
            let pipeRanges = Self.unescapedPipeRanges(in: lineText, baseLocation: lineRange.location)

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 5
            paragraph.firstLineHeadIndent = 10
            paragraph.headIndent = 10
            paragraph.tailIndent = -10
            if index == 0 {
                paragraph.paragraphSpacingBefore = 6
            }
            if index == lineRanges.count - 1 {
                paragraph.paragraphSpacing = 6
            }

            if isDelimiter {
                attributed.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
                    .foregroundColor: renderer.markColor(for: lineRange, activeLineRange: activeLineRange),
                    .paragraphStyle: paragraph
                ], range: lineRange)
            } else if isHeader {
                attributed.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .semibold),
                    .foregroundColor: AppTheme.editorText,
                    .paragraphStyle: paragraph
                ], range: lineRange)
            } else {
                attributed.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
                    .foregroundColor: AppTheme.editorText,
                    .paragraphStyle: paragraph
                ], range: lineRange)
            }

            if !isDelimiter {
                for pipeRange in pipeRanges {
                    attributed.addAttribute(.foregroundColor, value: AppTheme.editorTablePipe, range: pipeRange)
                }
            }

            rowMetadata.append(
                TableRowMetadata(
                    lineRange: lineRange,
                    isHeader: isHeader,
                    isDelimiter: isDelimiter,
                    pipeRanges: pipeRanges
                )
            )
        }

        tables.append(
            TableMetadata(
                fullRange: range,
                rows: rowMetadata,
                columnCount: max(1, table.maxColumnCount)
            )
        )

        descendInto(table)
    }

    private static func isTableDelimiterLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("-") else { return false }
        for scalar in trimmed.unicodeScalars {
            switch scalar {
            case "|", "-", ":", " ", "\t":
                continue
            default:
                return false
            }
        }
        return true
    }

    private static func unescapedPipeRanges(in line: String, baseLocation: Int) -> [NSRange] {
        let nsLine = line as NSString
        var ranges: [NSRange] = []
        var idx = 0
        var escaped = false
        while idx < nsLine.length {
            let ch = nsLine.character(at: idx)
            if escaped {
                escaped = false
            } else if ch == 0x5C { // '\'
                escaped = true
            } else if ch == 0x7C { // '|'
                ranges.append(NSRange(location: baseLocation + idx, length: 1))
            }
            idx += 1
        }
        return ranges
    }

    private func applyTrait(_ trait: NSFontDescriptor.SymbolicTraits, to range: NSRange) {
        attributed.enumerateAttribute(.font, in: range, options: []) { value, subRange, _ in
            let current = value as? NSFont
            let updated = renderer.fontWithTrait(trait, on: current)
            attributed.addAttribute(.font, value: updated, range: subRange)
        }
    }

    private static let listMarkerRegex = try? NSRegularExpression(
        pattern: #"^(\s*)([-*+]|\d+\.)\s+"#,
        options: []
    )

    private static let taskMarkerRegex = try? NSRegularExpression(
        pattern: #"^(\s*)([-*+])\s+(\[([ xX])\])\s*(.*)$"#,
        options: []
    )
}

private struct TagCollector: MarkupWalker {
    let source: String
    let nsSource: NSString
    let mapper: MarkdownSourceMapper
    private var seen: Set<String> = []
    var orderedTags: [String] = []

    init(source: String, mapper: MarkdownSourceMapper) {
        self.source = source
        self.nsSource = source as NSString
        self.mapper = mapper
    }

    mutating func visitCodeBlock(_ codeBlock: Markdown.CodeBlock) {
        // Ignore hashtags inside code blocks.
    }

    mutating func visitInlineCode(_ inlineCode: InlineCode) {
        // Ignore hashtags inside inline code.
    }

    mutating func visitLink(_ link: Link) {
        // Ignore URL fragments like `#section`.
    }

    mutating func visitText(_ text: Markdown.Text) {
        guard let range = mapper.nsRange(for: text.range),
              let regex = MarkdownRenderer.hashtagRegex else {
            return
        }
        let snippet = nsSource.substring(with: range)
        let matches = regex.matches(in: snippet, range: NSRange(location: 0, length: (snippet as NSString).length))
        for match in matches {
            let tagRange = match.range(at: 1)
            guard tagRange.location != NSNotFound else { continue }
            let rawTag = (snippet as NSString).substring(with: tagRange)
            let normalized = rawTag.lowercased()
            if seen.insert(normalized).inserted {
                orderedTags.append(rawTag)
            }
        }
    }
}
