import Foundation

struct Note: Identifiable, Equatable, Hashable {
    let id: UUID
    var title: String
    var content: String
    var createdAt: Date
    var updatedAt: Date
    var isPinned: Bool
    var tags: [String]

    init(
        id: UUID = UUID(),
        title: String,
        content: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false,
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
        self.tags = Self.normalizeTags(tags)
    }

    /// Normalizes raw tag input (e.g. `"design"`, `"#Design"`, `"  #work  "`) into clean `#tag` tokens.
    static func normalizeTag(_ raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        cleaned = cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        guard !cleaned.isEmpty else { return nil }
        return "#\(cleaned)"
    }

    static func normalizeTags(_ rawTags: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for raw in rawTags {
            guard let normalized = normalizeTag(raw) else { continue }
            let key = normalized.lowercased()
            if seen.insert(key).inserted {
                result.append(normalized)
            }
        }
        return result
    }

    /// Combines explicit front-matter tags and inline `#tags` extracted from Markdown body.
    var combinedTags: [String] {
        Self.normalizeTags(tags + MarkdownRenderer.extractTags(from: content))
    }
}
