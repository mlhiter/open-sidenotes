import Foundation

/// Pure-logic Markdown editing helpers so list continuation, indentation,
/// todo toggling, smart link pasting, and find/replace are deterministic and testable.
enum MarkdownEditingActions {
    struct TextEdit: Equatable {
        let replacementRange: NSRange
        let replacementText: String
        let newSelection: NSRange
    }

    // MARK: - Fenced Code Block Context

    enum FencedCodeContext: Equatable {
        case outside
        case openingFence(fenceChar: Character, fenceLength: Int, indent: String, hasClosingFenceBelow: Bool)
        case insideBody
        case closingFence
    }

    static func isInsideFencedCodeBlock(in text: String, at utf16Location: Int) -> Bool {
        if case .insideBody = fencedCodeBlockContext(in: text, at: utf16Location) {
            return true
        }
        return false
    }

    static func fencedCodeBlockContext(in text: String, at utf16Location: Int) -> FencedCodeContext {
        let nsText = text as NSString
        let totalLength = nsText.length
        let clampedLoc = min(max(0, utf16Location), totalLength)

        var lines: [(range: NSRange, content: String)] = []
        var cursor = 0
        while cursor < totalLength {
            let lineRange = nsText.lineRange(for: NSRange(location: cursor, length: 0))
            let content = nsText.substring(with: lineRange).trimmingCharacters(in: .newlines)
            lines.append((lineRange, content))
            let next = NSMaxRange(lineRange)
            if next <= cursor { break }
            cursor = next
        }

        // Handle trailing empty line after a final '\n'
        if totalLength > 0 && nsText.character(at: totalLength - 1) == 0x0A {
            lines.append((NSRange(location: totalLength, length: 0), ""))
        } else if lines.isEmpty {
            lines.append((NSRange(location: 0, length: 0), ""))
        }

        var openFenceChar: Character?
        var openFenceLen: Int = 0
        var targetLineIndex: Int = lines.count - 1

        for (idx, line) in lines.enumerated() {
            let lineStart = line.range.location
            let lineEnd = NSMaxRange(line.range)
            if clampedLoc >= lineStart && (clampedLoc < lineEnd || (idx == lines.count - 1 && clampedLoc <= lineEnd)) {
                targetLineIndex = idx
                break
            }
        }

        for idx in 0...targetLineIndex {
            let content = lines[idx].content
            if let fenceChar = openFenceChar {
                if isClosingFenceLine(content, matching: fenceChar, minLength: openFenceLen) {
                    if idx == targetLineIndex {
                        return .closingFence
                    }
                    openFenceChar = nil
                    openFenceLen = 0
                } else if idx == targetLineIndex {
                    return .insideBody
                }
            } else if let opening = parseOpeningFenceLine(content) {
                if idx == targetLineIndex {
                    var hasClosing = false
                    if idx + 1 < lines.count {
                        for futureIdx in (idx + 1)..<lines.count {
                            if isClosingFenceLine(lines[futureIdx].content, matching: opening.char, minLength: opening.length) {
                                hasClosing = true
                                break
                            }
                        }
                    }
                    return .openingFence(
                        fenceChar: opening.char,
                        fenceLength: opening.length,
                        indent: opening.indent,
                        hasClosingFenceBelow: hasClosing
                    )
                }
                openFenceChar = opening.char
                openFenceLen = opening.length
            }
        }

        return .outside
    }

    private static func parseOpeningFenceLine(_ line: String) -> (char: Character, length: Int, indent: String)? {
        var indentCount = 0
        var idx = line.startIndex
        while idx < line.endIndex && line[idx] == " " && indentCount < 4 {
            indentCount += 1
            idx = line.index(after: idx)
        }
        guard indentCount <= 3, idx < line.endIndex else { return nil }
        let fenceChar = line[idx]
        guard fenceChar == "`" || fenceChar == "~" else { return nil }

        var count = 0
        while idx < line.endIndex && line[idx] == fenceChar {
            count += 1
            idx = line.index(after: idx)
        }
        guard count >= 3 else { return nil }

        // Backtick info strings cannot contain backticks per CommonMark.
        let rest = line[idx...]
        if fenceChar == "`" && rest.contains("`") {
            return nil
        }

        return (fenceChar, count, String(repeating: " ", count: indentCount))
    }

    private static func isClosingFenceLine(_ line: String, matching fenceChar: Character, minLength: Int) -> Bool {
        var indentCount = 0
        var idx = line.startIndex
        while idx < line.endIndex && line[idx] == " " && indentCount < 4 {
            indentCount += 1
            idx = line.index(after: idx)
        }
        guard indentCount <= 3, idx < line.endIndex, line[idx] == fenceChar else { return false }

        var count = 0
        while idx < line.endIndex && line[idx] == fenceChar {
            count += 1
            idx = line.index(after: idx)
        }
        guard count >= minLength else { return false }

        let trailing = line[idx...].trimmingCharacters(in: .whitespaces)
        return trailing.isEmpty
    }

    // MARK: - Smart Enter (Code Block / Table / List / Task / Quote Continuation)

    static func smartNewlineEdit(in text: String, selection: NSRange) -> TextEdit? {
        guard selection.length == 0 else { return nil }
        let nsText = text as NSString
        guard selection.location <= nsText.length else { return nil }

        let lineRange = nsText.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineContent = nsText.substring(with: lineRange)
        let lineWithoutNewline = lineContent.trimmingCharacters(in: CharacterSet.newlines)
        let lineContentLength = (lineWithoutNewline as NSString).length
        let cursorOffsetInLine = selection.location - lineRange.location

        // 0. Fenced code block handling: auto-close unclosed opening fence & auto-indent body lines.
        switch fencedCodeBlockContext(in: text, at: selection.location) {
        case let .openingFence(fenceChar, fenceLength, indent, hasClosingFenceBelow):
            if cursorOffsetInLine == lineContentLength && !hasClosingFenceBelow {
                let closingFence = String(repeating: fenceChar, count: fenceLength)
                let insertion = "\n\(indent)\n\(indent)\(closingFence)"
                let cursorOffset = ("\n\(indent)" as NSString).length
                return TextEdit(
                    replacementRange: selection,
                    replacementText: insertion,
                    newSelection: NSRange(location: selection.location + cursorOffset, length: 0)
                )
            }
            return nil

        case .insideBody:
            let prefixBeforeCursor = (lineWithoutNewline as NSString).substring(
                with: NSRange(location: 0, length: min(cursorOffsetInLine, lineContentLength))
            )
            var indent = ""
            for ch in prefixBeforeCursor {
                if ch == " " || ch == "\t" {
                    indent.append(ch)
                } else {
                    break
                }
            }
            guard !indent.isEmpty else { return nil }
            let insertion = "\n\(indent)"
            return TextEdit(
                replacementRange: selection,
                replacementText: insertion,
                newSelection: NSRange(location: selection.location + (insertion as NSString).length, length: 0)
            )

        case .closingFence:
            return nil

        case .outside:
            break
        }

        // 0.5. Markdown Table: Return adds a new row (or exits table if current last body row is empty).
        if let tableEdit = tableNewlineEdit(in: text, selection: selection) {
            return tableEdit
        }

        // Only trigger list/quote continuation when cursor is at the end of the line (ignoring trailing newline).
        guard cursorOffsetInLine == lineContentLength else { return nil }

        // 1. Task list item: `  - [ ] text` or `- [x] text`
        if let match = taskLineRegex?.firstMatch(
            in: lineWithoutNewline,
            range: NSRange(location: 0, length: lineContentLength)
        ) {
            let indent = (lineWithoutNewline as NSString).substring(with: match.range(at: 1))
            let marker = (lineWithoutNewline as NSString).substring(with: match.range(at: 2))
            let body = (lineWithoutNewline as NSString).substring(with: match.range(at: 4))

            if body.trimmingCharacters(in: .whitespaces).isEmpty {
                // Empty task item -> clear prefix and exit list.
                let clearRange = NSRange(location: lineRange.location, length: lineContentLength)
                return TextEdit(
                    replacementRange: clearRange,
                    replacementText: "",
                    newSelection: NSRange(location: lineRange.location, length: 0)
                )
            }

            let continuation = "\n\(indent)\(marker) [ ] "
            return TextEdit(
                replacementRange: selection,
                replacementText: continuation,
                newSelection: NSRange(location: selection.location + (continuation as NSString).length, length: 0)
            )
        }

        // 2. Unordered bullet list: `  - text`, `* text`, `+ text`
        if let match = bulletLineRegex?.firstMatch(
            in: lineWithoutNewline,
            range: NSRange(location: 0, length: lineContentLength)
        ) {
            let indent = (lineWithoutNewline as NSString).substring(with: match.range(at: 1))
            let marker = (lineWithoutNewline as NSString).substring(with: match.range(at: 2))
            let body = (lineWithoutNewline as NSString).substring(with: match.range(at: 3))

            if body.trimmingCharacters(in: .whitespaces).isEmpty {
                let clearRange = NSRange(location: lineRange.location, length: lineContentLength)
                return TextEdit(
                    replacementRange: clearRange,
                    replacementText: "",
                    newSelection: NSRange(location: lineRange.location, length: 0)
                )
            }

            let continuation = "\n\(indent)\(marker) "
            return TextEdit(
                replacementRange: selection,
                replacementText: continuation,
                newSelection: NSRange(location: selection.location + (continuation as NSString).length, length: 0)
            )
        }

        // 3. Ordered list: `  1. text`
        if let match = orderedLineRegex?.firstMatch(
            in: lineWithoutNewline,
            range: NSRange(location: 0, length: lineContentLength)
        ) {
            let indent = (lineWithoutNewline as NSString).substring(with: match.range(at: 1))
            let numberStr = (lineWithoutNewline as NSString).substring(with: match.range(at: 2))
            let body = (lineWithoutNewline as NSString).substring(with: match.range(at: 3))

            if body.trimmingCharacters(in: .whitespaces).isEmpty {
                let clearRange = NSRange(location: lineRange.location, length: lineContentLength)
                return TextEdit(
                    replacementRange: clearRange,
                    replacementText: "",
                    newSelection: NSRange(location: lineRange.location, length: 0)
                )
            }

            let nextNumber = (Int(numberStr) ?? 1) + 1
            let continuation = "\n\(indent)\(nextNumber). "
            return TextEdit(
                replacementRange: selection,
                replacementText: continuation,
                newSelection: NSRange(location: selection.location + (continuation as NSString).length, length: 0)
            )
        }

        // 4. Blockquote: `> text`
        if let match = quoteLineRegex?.firstMatch(
            in: lineWithoutNewline,
            range: NSRange(location: 0, length: lineContentLength)
        ) {
            let prefix = (lineWithoutNewline as NSString).substring(with: match.range(at: 1))
            let body = (lineWithoutNewline as NSString).substring(with: match.range(at: 2))

            if body.trimmingCharacters(in: .whitespaces).isEmpty {
                let clearRange = NSRange(location: lineRange.location, length: lineContentLength)
                return TextEdit(
                    replacementRange: clearRange,
                    replacementText: "",
                    newSelection: NSRange(location: lineRange.location, length: 0)
                )
            }

            let continuation = "\n\(prefix) "
            return TextEdit(
                replacementRange: selection,
                replacementText: continuation,
                newSelection: NSRange(location: selection.location + (continuation as NSString).length, length: 0)
            )
        }

        return nil
    }

    // MARK: - Code Block Indentation (Tab / Shift-Tab)

    static func codeBlockIndentEdit(in text: String, selection: NSRange, outdent: Bool) -> TextEdit? {
        let nsText = text as NSString
        guard selection.location <= nsText.length,
              isInsideFencedCodeBlock(in: text, at: selection.location) else {
            return nil
        }

        if !outdent && selection.length == 0 {
            return TextEdit(
                replacementRange: selection,
                replacementText: "  ",
                newSelection: NSRange(location: selection.location + 2, length: 0)
            )
        }

        let affectedRange = nsText.lineRange(for: selection)
        let snippet = nsText.substring(with: affectedRange)
        let hadTrailingNewline = snippet.hasSuffix("\n")
        let rawLines = (hadTrailingNewline ? String(snippet.dropLast()) : snippet).components(separatedBy: "\n")

        var transformedLines: [String] = []
        var firstLineDelta = 0
        var totalDelta = 0

        for (idx, line) in rawLines.enumerated() {
            if outdent {
                if line.hasPrefix("  ") {
                    transformedLines.append(String(line.dropFirst(2)))
                    if idx == 0 { firstLineDelta = -2 }
                    totalDelta -= 2
                } else if line.hasPrefix(" ") || line.hasPrefix("\t") {
                    transformedLines.append(String(line.dropFirst(1)))
                    if idx == 0 { firstLineDelta = -1 }
                    totalDelta -= 1
                } else {
                    transformedLines.append(line)
                }
            } else {
                transformedLines.append("  " + line)
                if idx == 0 { firstLineDelta = 2 }
                totalDelta += 2
            }
        }

        guard totalDelta != 0 else { return nil }

        var replacement = transformedLines.joined(separator: "\n")
        if hadTrailingNewline {
            replacement.append("\n")
        }

        let newLoc = max(affectedRange.location, selection.location + firstLineDelta)
        let newLen = selection.length == 0 ? 0 : max(0, selection.length + totalDelta - firstLineDelta)
        return TextEdit(
            replacementRange: affectedRange,
            replacementText: replacement,
            newSelection: NSRange(location: newLoc, length: newLen)
        )
    }

    // MARK: - Markdown Table Editing (Align / Tab Navigation / Row & Column Operations)

    private enum TableColumnAlignment {
        case none
        case left
        case center
        case right

        func delimiterString(width: Int) -> String {
            let w = max(3, width)
            switch self {
            case .none:
                return String(repeating: "-", count: w)
            case .left:
                return ":" + String(repeating: "-", count: max(2, w - 1))
            case .right:
                return String(repeating: "-", count: max(2, w - 1)) + ":"
            case .center:
                return ":" + String(repeating: "-", count: max(1, w - 2)) + ":"
            }
        }
    }

    private struct ParsedTableBlock {
        let range: NSRange
        let hadTrailingNewline: Bool
        let lineRanges: [NSRange]
        var rows: [[String]]          // Row 0 = header, Row 1 = delimiter (placeholder), Row 2+ = body
        var alignments: [TableColumnAlignment]
        let cursorRow: Int
        let cursorCol: Int
    }

    static func isInsideTable(in text: String, at utf16Location: Int) -> Bool {
        locateTableBlock(in: text, at: utf16Location) != nil
    }

    static func tableTabEdit(in text: String, selection: NSRange, backward: Bool) -> TextEdit? {
        guard var block = locateTableBlock(in: text, at: selection.location) else { return nil }
        let colCount = max(1, block.alignments.count)

        var targetRow = block.cursorRow
        var targetCol = block.cursorCol

        if backward {
            if block.cursorRow == 1 {
                targetRow = 0
                targetCol = colCount - 1
            } else if block.cursorCol > 0 {
                targetRow = block.cursorRow
                targetCol = block.cursorCol - 1
            } else if block.cursorRow == 2 {
                targetRow = 0
                targetCol = colCount - 1
            } else if block.cursorRow > 2 {
                targetRow = block.cursorRow - 1
                targetCol = colCount - 1
            } else {
                targetRow = 0
                targetCol = 0
            }
        } else {
            if block.cursorRow == 1 {
                if block.rows.count <= 2 {
                    block.rows.append(Array(repeating: "", count: colCount))
                }
                targetRow = 2
                targetCol = 0
            } else if block.cursorCol + 1 < colCount {
                targetRow = block.cursorRow
                targetCol = block.cursorCol + 1
            } else if block.cursorRow == 0 {
                if block.rows.count <= 2 {
                    block.rows.append(Array(repeating: "", count: colCount))
                }
                targetRow = 2
                targetCol = 0
            } else if block.cursorRow + 1 < block.rows.count {
                targetRow = block.cursorRow + 1
                targetCol = 0
            } else {
                block.rows.append(Array(repeating: "", count: colCount))
                targetRow = block.rows.count - 1
                targetCol = 0
            }
        }

        return buildFormattedTableEdit(
            from: block,
            focusRow: targetRow,
            focusCol: targetCol,
            selectCellContent: true
        )
    }

    static func formatTableEdit(in text: String, selection: NSRange) -> TextEdit? {
        guard let block = locateTableBlock(in: text, at: selection.location) else { return nil }
        let focusRow = block.cursorRow == 1 ? 0 : block.cursorRow
        return buildFormattedTableEdit(
            from: block,
            focusRow: focusRow,
            focusCol: block.cursorCol,
            selectCellContent: false
        )
    }

    static func insertTableRowEdit(in text: String, selection: NSRange) -> TextEdit? {
        guard var block = locateTableBlock(in: text, at: selection.location) else { return nil }
        let colCount = max(1, block.alignments.count)
        let insertIndex = block.cursorRow < 2 ? 2 : (block.cursorRow + 1)
        block.rows.insert(Array(repeating: "", count: colCount), at: min(insertIndex, block.rows.count))

        return buildFormattedTableEdit(
            from: block,
            focusRow: insertIndex,
            focusCol: 0,
            selectCellContent: false
        )
    }

    static func insertTableColumnEdit(in text: String, selection: NSRange) -> TextEdit? {
        guard var block = locateTableBlock(in: text, at: selection.location) else { return nil }
        let insertCol = min(block.cursorCol + 1, block.alignments.count)
        let newColNumber = block.alignments.count + 1
        block.alignments.insert(.none, at: insertCol)

        for rowIdx in block.rows.indices {
            if rowIdx == 0 {
                block.rows[rowIdx].insert("Column \(newColNumber)", at: min(insertCol, block.rows[rowIdx].count))
            } else if rowIdx == 1 {
                block.rows[rowIdx].insert("---", at: min(insertCol, block.rows[rowIdx].count))
            } else {
                block.rows[rowIdx].insert("", at: min(insertCol, block.rows[rowIdx].count))
            }
        }

        let focusRow = block.cursorRow == 1 ? 0 : block.cursorRow
        return buildFormattedTableEdit(
            from: block,
            focusRow: focusRow,
            focusCol: insertCol,
            selectCellContent: focusRow == 0
        )
    }

    private static func tableNewlineEdit(in text: String, selection: NSRange) -> TextEdit? {
        guard var block = locateTableBlock(in: text, at: selection.location) else { return nil }
        let colCount = max(1, block.alignments.count)

        // If on an empty last body row, exit the table cleanly.
        if block.cursorRow >= 2 && block.cursorRow == block.rows.count - 1 {
            let isRowEmpty = block.rows[block.cursorRow].allSatisfy {
                $0.trimmingCharacters(in: .whitespaces).isEmpty
            }
            if isRowEmpty {
                let currentLineRange = block.lineRanges[block.cursorRow]
                let replacement = "\n"
                let cursorPos = block.hadTrailingNewline
                    ? currentLineRange.location
                    : currentLineRange.location + 1
                return TextEdit(
                    replacementRange: currentLineRange,
                    replacementText: replacement,
                    newSelection: NSRange(location: cursorPos, length: 0)
                )
            }
        }

        let insertIndex = block.cursorRow < 2 ? 2 : (block.cursorRow + 1)
        block.rows.insert(Array(repeating: "", count: colCount), at: min(insertIndex, block.rows.count))

        return buildFormattedTableEdit(
            from: block,
            focusRow: insertIndex,
            focusCol: 0,
            selectCellContent: false
        )
    }

    private static func locateTableBlock(in text: String, at utf16Location: Int) -> ParsedTableBlock? {
        let nsText = text as NSString
        let totalLength = nsText.length
        guard totalLength > 0, utf16Location <= totalLength else { return nil }
        guard !isInsideFencedCodeBlock(in: text, at: utf16Location) else { return nil }

        let currentLineRange = nsText.lineRange(for: NSRange(location: utf16Location, length: 0))
        let currentLineText = nsText.substring(with: currentLineRange).trimmingCharacters(in: .newlines)
        guard containsUnescapedPipe(currentLineText) else { return nil }

        // Gather contiguous table lines above and below.
        var lineRanges: [NSRange] = [currentLineRange]

        var upPos = currentLineRange.location
        while upPos > 0 {
            let prevRange = nsText.lineRange(for: NSRange(location: upPos - 1, length: 0))
            let prevText = nsText.substring(with: prevRange).trimmingCharacters(in: .newlines)
            if prevText.trimmingCharacters(in: .whitespaces).isEmpty ||
                !containsUnescapedPipe(prevText) ||
                isInsideFencedCodeBlock(in: text, at: prevRange.location) {
                break
            }
            lineRanges.insert(prevRange, at: 0)
            upPos = prevRange.location
        }

        var downPos = NSMaxRange(currentLineRange)
        while downPos < totalLength {
            let nextRange = nsText.lineRange(for: NSRange(location: downPos, length: 0))
            let nextText = nsText.substring(with: nextRange).trimmingCharacters(in: .newlines)
            if nextText.trimmingCharacters(in: .whitespaces).isEmpty ||
                !containsUnescapedPipe(nextText) ||
                isInsideFencedCodeBlock(in: text, at: nextRange.location) {
                break
            }
            lineRanges.append(nextRange)
            let nextEnd = NSMaxRange(nextRange)
            if nextEnd <= downPos { break }
            downPos = nextEnd
        }

        guard lineRanges.count >= 2 else { return nil }

        let delimiterLineText = nsText.substring(with: lineRanges[1]).trimmingCharacters(in: .newlines)
        guard let parsedAlignments = parseDelimiterAlignments(delimiterLineText), !parsedAlignments.isEmpty else {
            return nil
        }

        var rows: [[String]] = lineRanges.map { range in
            let lineText = nsText.substring(with: range).trimmingCharacters(in: .newlines)
            return splitTableCells(lineText)
        }

        let colCount = max(parsedAlignments.count, rows.map(\.count).max() ?? 1)
        var alignments = parsedAlignments
        while alignments.count < colCount {
            alignments.append(.none)
        }
        for idx in rows.indices {
            while rows[idx].count < colCount {
                rows[idx].append("")
            }
        }

        guard let cursorRow = lineRanges.firstIndex(where: { $0.location == currentLineRange.location }) else {
            return nil
        }

        let offsetInCurrentLine = max(0, utf16Location - currentLineRange.location)
        let cursorCol = columnIndex(in: currentLineText, atUTF16Offset: offsetInCurrentLine, columnCount: colCount)

        let blockStart = lineRanges.first!.location
        let blockEnd = NSMaxRange(lineRanges.last!)
        let blockRange = NSRange(location: blockStart, length: blockEnd - blockStart)
        let hadTrailingNewline = nsText.substring(with: lineRanges.last!).hasSuffix("\n")

        return ParsedTableBlock(
            range: blockRange,
            hadTrailingNewline: hadTrailingNewline,
            lineRanges: lineRanges,
            rows: rows,
            alignments: alignments,
            cursorRow: cursorRow,
            cursorCol: cursorCol
        )
    }

    private static func buildFormattedTableEdit(
        from block: ParsedTableBlock,
        focusRow: Int,
        focusCol: Int,
        selectCellContent: Bool
    ) -> TextEdit {
        let colCount = max(1, block.alignments.count)

        var colWidths = Array(repeating: 3, count: colCount)
        for col in 0..<colCount {
            switch block.alignments[col] {
            case .none: colWidths[col] = 3
            case .left, .right: colWidths[col] = 4
            case .center: colWidths[col] = 5
            }
        }

        for (rowIdx, row) in block.rows.enumerated() where rowIdx != 1 {
            for col in 0..<colCount {
                let cell = col < row.count ? row[col].trimmingCharacters(in: .whitespaces) : ""
                colWidths[col] = max(colWidths[col], displayWidth(of: cell))
            }
        }

        var outputLines: [String] = []
        var cellFocusRanges: [[NSRange]] = []
        var runningOffset = 0

        for (rowIdx, row) in block.rows.enumerated() {
            var line = "|"
            var rowCellRanges: [NSRange] = []

            for col in 0..<colCount {
                let width = colWidths[col]
                if rowIdx == 1 {
                    let delim = block.alignments[col].delimiterString(width: width)
                    let cellStart = runningOffset + (line as NSString).length + 1
                    line += " \(delim) |"
                    rowCellRanges.append(NSRange(location: cellStart, length: 0))
                } else {
                    let trimmed = (col < row.count ? row[col] : "").trimmingCharacters(in: .whitespaces)
                    let padCount = max(0, width - displayWidth(of: trimmed))
                    let padding = String(repeating: " ", count: padCount)

                    let cellContentStart = runningOffset + (line as NSString).length + 1
                    let trimmedLen = (trimmed as NSString).length
                    line += " \(trimmed)\(padding) |"

                    if selectCellContent && trimmedLen > 0 {
                        rowCellRanges.append(NSRange(location: cellContentStart, length: trimmedLen))
                    } else {
                        rowCellRanges.append(NSRange(location: cellContentStart + trimmedLen, length: 0))
                    }
                }
            }

            outputLines.append(line)
            cellFocusRanges.append(rowCellRanges)
            runningOffset += (line as NSString).length + 1 // +1 for '\n'
        }

        var formatted = outputLines.joined(separator: "\n")
        if block.hadTrailingNewline {
            formatted.append("\n")
        }

        let clampedRow = min(max(0, focusRow), max(0, cellFocusRanges.count - 1))
        let clampedCol = min(max(0, focusCol), max(0, colCount - 1))
        let relativeSelection = cellFocusRanges[clampedRow][clampedCol]
        let absoluteSelection = NSRange(
            location: block.range.location + relativeSelection.location,
            length: relativeSelection.length
        )

        return TextEdit(
            replacementRange: block.range,
            replacementText: formatted,
            newSelection: absoluteSelection
        )
    }

    private static func containsUnescapedPipe(_ line: String) -> Bool {
        var escaped = false
        for ch in line {
            if escaped {
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                return true
            }
        }
        return false
    }

    private static func splitTableCells(_ line: String) -> [String] {
        var cells: [String] = []
        var current = ""
        var escaped = false

        for ch in line {
            if escaped {
                current.append(ch)
                escaped = false
            } else if ch == "\\" {
                current.append(ch)
                escaped = true
            } else if ch == "|" {
                cells.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        cells.append(current)

        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|"), !cells.isEmpty {
            cells.removeFirst()
        }
        if trimmed.hasSuffix("|") && !trimmed.hasSuffix("\\|"), !cells.isEmpty {
            cells.removeLast()
        }

        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseDelimiterAlignments(_ line: String) -> [TableColumnAlignment]? {
        let cells = splitTableCells(line)
        guard !cells.isEmpty else { return nil }

        var result: [TableColumnAlignment] = []
        for cell in cells {
            let trimmed = cell.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            let startsColon = trimmed.hasPrefix(":")
            let endsColon = trimmed.hasSuffix(":")
            var inner = trimmed
            if startsColon { inner.removeFirst() }
            if endsColon && !inner.isEmpty { inner.removeLast() }
            guard !inner.isEmpty, inner.allSatisfy({ $0 == "-" }) else { return nil }

            switch (startsColon, endsColon) {
            case (true, true): result.append(.center)
            case (true, false): result.append(.left)
            case (false, true): result.append(.right)
            case (false, false): result.append(.none)
            }
        }
        return result
    }

    private static func columnIndex(in line: String, atUTF16Offset offset: Int, columnCount: Int) -> Int {
        let nsLine = line as NSString
        let limit = min(max(0, offset), nsLine.length)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let hasLeadingPipe = trimmed.hasPrefix("|")

        var pipesBeforeCursor = 0
        var escaped = false
        var idx = 0
        while idx < limit {
            let ch = nsLine.character(at: idx)
            if escaped {
                escaped = false
            } else if ch == 0x5C {
                escaped = true
            } else if ch == 0x7C {
                pipesBeforeCursor += 1
            }
            idx += 1
        }

        let rawCol = hasLeadingPipe ? max(0, pipesBeforeCursor - 1) : pipesBeforeCursor
        return min(max(0, rawCol), max(0, columnCount - 1))
    }

    /// Computes monospaced visual column width, treating CJK / fullwidth / emoji characters as width 2.
    static func displayWidth(of string: String) -> Int {
        var width = 0
        for scalar in string.unicodeScalars {
            let v = scalar.value
            let isWide =
                (0x1100...0x115F).contains(v) ||
                (0x2E80...0x303E).contains(v) ||
                (0x3041...0x33FF).contains(v) ||
                (0x3400...0x4DBF).contains(v) ||
                (0x4E00...0x9FFF).contains(v) ||
                (0xA960...0xA97C).contains(v) ||
                (0xAC00...0xD7A3).contains(v) ||
                (0xF900...0xFAFF).contains(v) ||
                (0xFE10...0xFE6F).contains(v) ||
                (0xFF01...0xFF60).contains(v) ||
                (0xFFE0...0xFFE6).contains(v) ||
                (0x1F300...0x1FAFF).contains(v) ||
                (0x20000...0x3FFFD).contains(v)
            width += isWide ? 2 : 1
        }
        return width
    }

    // MARK: - List Indentation (Tab / Shift-Tab)

    static func listIndentEdit(in text: String, selection: NSRange, outdent: Bool) -> TextEdit? {
        let nsText = text as NSString
        guard selection.location <= nsText.length else { return nil }

        let lineRange = nsText.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineContent = nsText.substring(with: lineRange)
        let lineWithoutNewline = lineContent.trimmingCharacters(in: CharacterSet.newlines)
        let lineLen = (lineWithoutNewline as NSString).length

        let isListLine =
            taskLineRegex?.firstMatch(in: lineWithoutNewline, range: NSRange(location: 0, length: lineLen)) != nil ||
            bulletLineRegex?.firstMatch(in: lineWithoutNewline, range: NSRange(location: 0, length: lineLen)) != nil ||
            orderedLineRegex?.firstMatch(in: lineWithoutNewline, range: NSRange(location: 0, length: lineLen)) != nil

        guard isListLine else { return nil }

        if outdent {
            var spacesToRemove = 0
            for unit in lineWithoutNewline.utf16.prefix(2) {
                if unit == 0x20 { // space
                    spacesToRemove += 1
                } else {
                    break
                }
            }
            guard spacesToRemove > 0 else { return nil }

            let removeRange = NSRange(location: lineRange.location, length: spacesToRemove)
            let newLocation = max(lineRange.location, selection.location - spacesToRemove)
            return TextEdit(
                replacementRange: removeRange,
                replacementText: "",
                newSelection: NSRange(location: newLocation, length: selection.length)
            )
        } else {
            let insertRange = NSRange(location: lineRange.location, length: 0)
            return TextEdit(
                replacementRange: insertRange,
                replacementText: "  ",
                newSelection: NSRange(location: selection.location + 2, length: selection.length)
            )
        }
    }

    // MARK: - Toggle Todo on Current Line

    static func toggleTaskOnCurrentLine(in text: String, selection: NSRange) -> TextEdit? {
        let nsText = text as NSString
        guard selection.location <= nsText.length else { return nil }

        let lineRange = nsText.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineContent = nsText.substring(with: lineRange)
        let lineWithoutNewline = lineContent.trimmingCharacters(in: CharacterSet.newlines)
        let lineLen = (lineWithoutNewline as NSString).length

        if let match = taskLineRegex?.firstMatch(
            in: lineWithoutNewline,
            range: NSRange(location: 0, length: lineLen)
        ) {
            let stateRangeRel = match.range(at: 3)
            let stateChar = (lineWithoutNewline as NSString).substring(with: stateRangeRel)
            let replacement = stateChar.lowercased() == "x" ? " " : "x"
            let absoluteRange = NSRange(location: lineRange.location + stateRangeRel.location, length: stateRangeRel.length)
            return TextEdit(
                replacementRange: absoluteRange,
                replacementText: replacement,
                newSelection: selection
            )
        }

        // Convert plain or bullet line to an unchecked task item.
        if let bulletMatch = bulletLineRegex?.firstMatch(
            in: lineWithoutNewline,
            range: NSRange(location: 0, length: lineLen)
        ) {
            let indentRange = bulletMatch.range(at: 1)
            let markerRange = bulletMatch.range(at: 2)
            let insertOffset = lineRange.location + NSMaxRange(markerRange) + 1
            let clamped = min(insertOffset, lineRange.location + lineLen)
            _ = indentRange
            return TextEdit(
                replacementRange: NSRange(location: clamped, length: 0),
                replacementText: "[ ] ",
                newSelection: NSRange(location: selection.location + 4, length: selection.length)
            )
        }

        let insertText = "- [ ] "
        return TextEdit(
            replacementRange: NSRange(location: lineRange.location, length: 0),
            replacementText: insertText,
            newSelection: NSRange(location: selection.location + (insertText as NSString).length, length: selection.length)
        )
    }

    // MARK: - Smart URL Paste

    static func smartLinkPasteEdit(in text: String, selection: NSRange, pastedString: String) -> TextEdit? {
        guard selection.length > 0 else { return nil }
        let trimmedURL = pastedString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isWebURL(trimmedURL) else { return nil }

        let nsText = text as NSString
        guard NSMaxRange(selection) <= nsText.length else { return nil }
        let selectedText = nsText.substring(with: selection)
        guard !selectedText.contains("\n"), !isWebURL(selectedText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }

        let markdownLink = "[\(selectedText)](\(trimmedURL))"
        return TextEdit(
            replacementRange: selection,
            replacementText: markdownLink,
            newSelection: NSRange(location: selection.location + (markdownLink as NSString).length, length: 0)
        )
    }

    private static func isWebURL(_ candidate: String) -> Bool {
        guard !candidate.contains(where: \.isWhitespace),
              let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host,
              !host.isEmpty else {
            return false
        }
        return true
    }

    // MARK: - Case-insensitive UTF-16 Search Matches

    static func findMatches(of query: String, in text: String) -> [NSRange] {
        guard !query.isEmpty, !text.isEmpty else { return [] }
        let nsText = text as NSString
        let totalLength = nsText.length
        var results: [NSRange] = []
        var searchLocation = 0

        while searchLocation < totalLength {
            let searchRange = NSRange(location: searchLocation, length: totalLength - searchLocation)
            let found = nsText.range(of: query, options: [.caseInsensitive], range: searchRange)
            if found.location == NSNotFound || found.length == 0 {
                break
            }
            results.append(found)
            searchLocation = NSMaxRange(found)
        }

        return results
    }

    // MARK: - Regexes

    private static let taskLineRegex = try? NSRegularExpression(
        pattern: #"^(\s*)([-*+])\s+\[([ xX])\](?:\s+(.*)|\s*)$"#,
        options: []
    )
    private static let bulletLineRegex = try? NSRegularExpression(
        pattern: #"^(\s*)([-*+])\s+(.*)$"#,
        options: []
    )
    private static let orderedLineRegex = try? NSRegularExpression(
        pattern: #"^(\s*)(\d+)\.\s+(.*)$"#,
        options: []
    )
    private static let quoteLineRegex = try? NSRegularExpression(
        pattern: #"^(\s*>+)\s+(.*)$"#,
        options: []
    )
}
