import Foundation

enum QuickOpenSearchService {
    struct IndexedNote {
        let note: Note
        let title: String
        let content: String
        let tags: [String]
        let lowercaseTags: Set<String>
    }

    struct ActiveHashToken: Equatable {
        let range: Range<String.Index>
        let query: String
    }

    private static let maxQueryTokens = 6

    /// Detects an active `#tag` token at the end of a search string (when not followed by whitespace).
    /// Examples: `"#"` -> `""`, `"#de"` -> `"de"`, `"notes #wo"` -> `"wo"`, `"#work "` -> `nil`.
    static func activeHashToken(in text: String) -> ActiveHashToken? {
        guard !text.isEmpty, let lastChar = text.last, !lastChar.isWhitespace else {
            return nil
        }

        let tokenStart: String.Index
        if let lastSpace = text.lastIndex(where: \.isWhitespace) {
            tokenStart = text.index(after: lastSpace)
        } else {
            tokenStart = text.startIndex
        }

        guard tokenStart < text.endIndex, text[tokenStart] == "#" else {
            return nil
        }

        let afterHash = text.index(after: tokenStart)
        let query = String(text[afterHash...])
        if query.hasPrefix("#") {
            return nil
        }

        return ActiveHashToken(range: tokenStart..<text.endIndex, query: query)
    }

    /// Replaces the trailing active `#...` token with the chosen canonical `#tag ` (with trailing space).
    static func replacingActiveHashToken(in text: String, with tag: String) -> String {
        guard let token = activeHashToken(in: text) else {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "\(tag) " : "\(trimmed) \(tag) "
        }
        var updated = text
        updated.replaceSubrange(token.range, with: "\(tag) ")
        return updated
    }

    /// Extracts non-tag text keywords from a search query so title/preview highlighting focuses on prose keywords.
    static func textQueryWithoutTags(from query: String) -> String {
        query
            .split(whereSeparator: \.isWhitespace)
            .filter { !$0.hasPrefix("#") }
            .map(String.init)
            .joined(separator: " ")
    }

    /// Extracts lowercased `#tag` filter tokens (excluding bare `#`) from a search query.
    static func hashTagTokens(from query: String) -> [String] {
        query
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .prefix(maxQueryTokens)
            .compactMap { token -> String? in
                guard token.hasPrefix("#") else { return nil }
                let bare = token.dropFirst()
                return bare.isEmpty ? nil : "#\(bare)"
            }
    }

    static func buildIndex(from notes: [Note]) -> [IndexedNote] {
        notes.map { note in
            let normalizedContent = note.content
                .replacingOccurrences(of: "\n", with: " ")
                .lowercased()
            let tags = note.combinedTags

            return IndexedNote(
                note: note,
                title: note.title.lowercased(),
                content: normalizedContent,
                tags: tags,
                lowercaseTags: Set(tags.map { $0.lowercased() })
            )
        }
    }

    static func sidebarNotes(
        from notes: [Note],
        query: String,
        tagFilter: String? = nil
    ) -> [Note] {
        sidebarNotes(
            from: buildIndex(from: notes),
            query: query,
            tagFilter: tagFilter
        )
    }

    static func sidebarNotes(
        from indexedNotes: [IndexedNote],
        query: String,
        tagFilter: String? = nil
    ) -> [Note] {
        rankedNotes(
            from: indexedNotes,
            query: query,
            recentNoteIDs: [],
            tagFilter: tagFilter,
            limit: max(24, indexedNotes.count)
        )
    }

    static func rankedNotes(
        from notes: [Note],
        query: String,
        recentNoteIDs: [UUID],
        tagFilter: String? = nil,
        limit: Int = 24
    ) -> [Note] {
        rankedNotes(
            from: buildIndex(from: notes),
            query: query,
            recentNoteIDs: recentNoteIDs,
            tagFilter: tagFilter,
            limit: limit
        )
    }

    static func rankedNotes(
        from indexedNotes: [IndexedNote],
        query: String,
        recentNoteIDs: [UUID],
        tagFilter: String? = nil,
        limit: Int = 24
    ) -> [Note] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedTagFilter = tagFilter?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let rawTokens = trimmedQuery
            .split(whereSeparator: \.isWhitespace)
            .prefix(maxQueryTokens)
            .map(String.init)

        var hashNeedles: [String] = []
        var textTokens: [String] = []
        var hasBareHash = false

        for token in rawTokens where !token.isEmpty {
            if token.hasPrefix("#") {
                let needle = String(token.dropFirst())
                if needle.isEmpty {
                    hasBareHash = true
                } else {
                    hashNeedles.append(needle)
                }
            } else {
                textTokens.append(token)
            }
        }

        let textPhrase = textTokens.joined(separator: " ")
        let recentRank = Dictionary(uniqueKeysWithValues: recentNoteIDs.enumerated().map { ($1, $0) })

        let scored = indexedNotes.compactMap { indexedNote -> (note: Note, score: Int, recentOrder: Int)? in
            if let tag = normalizedTagFilter, !tag.isEmpty {
                guard indexedNote.lowercaseTags.contains(tag) else { return nil }
            }

            let recentOrder = recentRank[indexedNote.note.id] ?? Int.max
            let recentBonus = recentOrder == Int.max ? 0 : max(0, 80 - recentOrder * 3)
            let pinBonus = indexedNote.note.isPinned ? 25 : 0

            guard !trimmedQuery.isEmpty else {
                return (indexedNote.note, recentBonus + pinBonus, recentOrder)
            }

            let title = indexedNote.title
            let content = indexedNote.content
            let baseline = recentBonus + pinBonus
            var score = baseline

            if !hashNeedles.isEmpty {
                for needle in hashNeedles {
                    let exact = "#\(needle)"
                    var bestTagScore = 0
                    for tag in indexedNote.lowercaseTags {
                        if tag == exact {
                            bestTagScore = max(bestTagScore, 140)
                        } else if tag.hasPrefix(exact) {
                            bestTagScore = max(bestTagScore, 95)
                        } else if tag.dropFirst().contains(needle) {
                            bestTagScore = max(bestTagScore, 60)
                        }
                    }
                    guard bestTagScore > 0 else { return nil }
                    score += bestTagScore
                }
            } else if hasBareHash && textTokens.isEmpty {
                guard !indexedNote.lowercaseTags.isEmpty else { return nil }
                score += 40
            }

            if !textTokens.isEmpty {
                var textScore = 0
                if title.contains(textPhrase) {
                    textScore += 140
                }
                if content.contains(textPhrase) {
                    textScore += 70
                }
                if indexedNote.lowercaseTags.contains("#\(textPhrase)") {
                    textScore += 110
                }

                for token in textTokens {
                    if title.contains(token) {
                        textScore += 35
                    } else if isSubsequence(token, in: title) {
                        textScore += 18
                    }

                    if indexedNote.lowercaseTags.contains(token) || indexedNote.lowercaseTags.contains("#\(token)") {
                        textScore += 45
                    }

                    if content.contains(token) {
                        textScore += 16
                    }
                }

                guard textScore > 0 else { return nil }
                score += textScore
            }

            if score <= baseline {
                return nil
            }

            return (indexedNote.note, score, recentOrder)
        }

        return scored
            .sorted { lhs, rhs in
                if trimmedQuery.isEmpty && lhs.note.isPinned != rhs.note.isPinned && lhs.recentOrder == Int.max && rhs.recentOrder == Int.max {
                    return lhs.note.isPinned && !rhs.note.isPinned
                }
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                if lhs.recentOrder != rhs.recentOrder { return lhs.recentOrder < rhs.recentOrder }
                if lhs.note.updatedAt != rhs.note.updatedAt { return lhs.note.updatedAt > rhs.note.updatedAt }
                return lhs.note.createdAt > rhs.note.createdAt
            }
            .prefix(limit)
            .map(\.note)
    }

    /// Strips common Markdown syntax so list and quick-open previews read like clean prose.
    static func cleanMarkdownPreview(from content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        var cleanedParts: [String] = []
        var insideCodeFence = false

        for rawLine in lines {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                insideCodeFence.toggle()
                continue
            }
            if insideCodeFence || line.isEmpty || line == "---" || line == "***" || line == "___" {
                continue
            }

            // Strip ATX heading markers (`#`, `##`, ...)
            while line.hasPrefix("#") {
                line.removeFirst()
            }
            line = line.trimmingCharacters(in: .whitespaces)

            // Strip quote / task / bullet prefixes (including empty trailing markers like `- [ ]` or `-`)
            if line == "-" || line == "*" || line == "+" || line == ">"
                || line == "- [ ]" || line == "- [x]" || line == "- [X]"
                || line == "* [ ]" || line == "* [x]" || line == "* [X]"
                || line == "[ ]" || line == "[x]" || line == "[X]" {
                continue
            }

            var strippedPrefix = true
            while strippedPrefix {
                strippedPrefix = false
                for prefix in ["> ", "- [ ] ", "- [x] ", "- [X] ", "* [ ] ", "* [x] ", "* [X] ", "- ", "* ", "+ "] {
                    if line.hasPrefix(prefix) {
                        line = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                        strippedPrefix = true
                        break
                    }
                }
            }
            if line == "[ ]" || line == "[x]" || line == "[X]" || line.isEmpty {
                continue
            }

            // Strip ordered list markers (`1. `, `2. `)
            if let range = line.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
                line.removeSubrange(range)
            }

            // Remove inline image links `![alt](url)` and unwrap standard links `[label](url)` -> `label`
            line = line.replacingOccurrences(of: #"!\[([^\]]*)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
            line = line.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)

            // Strip inline formatting markers
            line = line
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "~~", with: "")
                .replacingOccurrences(of: "`", with: "")
                .replacingOccurrences(of: #"^\|+|\|+$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "|", with: " ")
                .trimmingCharacters(in: .whitespaces)

            // Skip table delimiter rows like `--- :---:`
            if !line.isEmpty && line.range(of: #"^[:\-\s]+$"#, options: .regularExpression) != nil {
                continue
            }

            // Collapse multiple internal spaces
            line = line.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)

            if !line.isEmpty {
                cleanedParts.append(line)
            }
        }

        return cleanedParts.joined(separator: " · ")
    }

    /// Produces a compact preview snippet centered around the first matching search query if present.
    static func previewSnippet(
        for note: Note,
        query: String,
        maxLength: Int = 120,
        emptyPlaceholder: String = "No content"
    ) -> String {
        let collapsed = cleanMarkdownPreview(from: note.content)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !collapsed.isEmpty else { return emptyPlaceholder }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return String(collapsed.prefix(maxLength))
        }

        let lowerCollapsed = collapsed.lowercased()
        let lowerQuery = trimmedQuery.lowercased()
        let matchRange = lowerCollapsed.range(of: lowerQuery) ?? trimmedQuery
            .split(whereSeparator: \.isWhitespace)
            .compactMap { lowerCollapsed.range(of: $0.lowercased()) }
            .first

        guard let range = matchRange else {
            return String(collapsed.prefix(maxLength))
        }

        let matchStartOffset = lowerCollapsed.distance(from: lowerCollapsed.startIndex, to: range.lowerBound)
        if matchStartOffset < maxLength / 2 {
            return String(collapsed.prefix(maxLength))
        }

        let contextStartOffset = max(0, matchStartOffset - 28)
        let startIndex = collapsed.index(collapsed.startIndex, offsetBy: min(contextStartOffset, collapsed.count))
        let remaining = String(collapsed[startIndex...].prefix(maxLength))
        return "…" + remaining
    }

    private static func isSubsequence(_ needle: String, in haystack: String) -> Bool {
        if needle.isEmpty { return true }
        var needleIndex = needle.startIndex

        for char in haystack {
            if char == needle[needleIndex] {
                needle.formIndex(after: &needleIndex)
                if needleIndex == needle.endIndex {
                    return true
                }
            }
        }

        return false
    }
}
