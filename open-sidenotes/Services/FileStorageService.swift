import Foundation

class FileStorageService {
    static let shared = FileStorageService()

    private let fileManager = FileManager.default
    private let storageDirectoryKey = "customStorageDirectory"
    private let lock = NSLock()
    private let iso8601Formatter = ISO8601DateFormatter()
    private let shouldPersistStorageDirectory: Bool
    private var storageDirectoryURL: URL

    private var noteFileIndex: [UUID: URL] = [:]
    private var fileOwnerIndex: [URL: UUID] = [:]
    private var indexHydrated = false
    private var indexedStoragePath: String?
    private var lastInternalWriteDate: Date = .distantPast

    var storageDirectory: URL {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storageDirectoryURL
        }
        set {
            let normalizedDirectory = newValue.standardizedFileURL
            lock.lock()
            defer { lock.unlock() }
            storageDirectoryURL = normalizedDirectory
            resetIndexIfNeededLocked(for: normalizedDirectory.path)
            try? createStorageDirectoryIfNeeded(at: normalizedDirectory)

            if shouldPersistStorageDirectory {
                UserDefaults.standard.set(normalizedDirectory.path, forKey: storageDirectoryKey)
            }
        }
    }

    var isWithinInternalWriteGraceWindow: Bool {
        lock.lock()
        defer { lock.unlock() }
        return Date().timeIntervalSince(lastInternalWriteDate) < 0.45
    }

    private init(
        shouldPersistStorageDirectory: Bool = true,
        initialDirectory: URL? = nil
    ) {
        self.shouldPersistStorageDirectory = shouldPersistStorageDirectory

        if let initialDirectory {
            storageDirectoryURL = initialDirectory.standardizedFileURL
        } else if let customPath = UserDefaults.standard.string(forKey: storageDirectoryKey) {
            storageDirectoryURL = URL(fileURLWithPath: customPath).standardizedFileURL
        } else {
            storageDirectoryURL = Constants.defaultNotesDirectory().standardizedFileURL
        }

        lock.lock()
        defer { lock.unlock() }
        try? createStorageDirectoryIfNeeded(at: storageDirectoryURL)
        indexedStoragePath = storageDirectoryURL.path
    }

    convenience init(volatileStorageDirectory directory: URL) {
        self.init(
            shouldPersistStorageDirectory: false,
            initialDirectory: directory
        )
    }

    func loadAllNotes() async throws -> [Note] {
        try withStorageLock {
            resetIndexIfNeededLocked()
            try createStorageDirectoryIfNeededLocked()

            let fileURLs = try markdownFileURLsLocked()

            noteFileIndex.removeAll()
            fileOwnerIndex.removeAll()

            var notes: [Note] = []
            notes.reserveCapacity(fileURLs.count)

            for fileURL in fileURLs {
                let note = try loadNoteSync(from: fileURL)
                notes.append(note)
                setIndexLocked(noteID: note.id, fileURL: fileURL)
            }

            indexHydrated = true

            return Self.sortNotes(notes)
        }
    }

    func fileURL(for noteID: UUID) -> URL? {
        withStorageLock {
            resetIndexIfNeededLocked()
            if let indexed = noteFileIndex[noteID], fileManager.fileExists(atPath: indexed.path) {
                return indexed
            }
            return try? findFileByIDLocked(noteID)
        }
    }

    func saveNote(_ note: Note) async throws {
        try withStorageLock {
            try saveNoteLocked(note)
        }
    }

    func saveNoteImmediately(_ note: Note) throws {
        try withStorageLock {
            try saveNoteLocked(note)
        }
    }

    func deleteNote(_ note: Note) async throws {
        try withStorageLock {
            resetIndexIfNeededLocked()
            try createStorageDirectoryIfNeededLocked()
            try hydrateIndexIfNeededLocked()

            let existingURL: URL?
            if let indexedURL = noteFileIndex[note.id] {
                existingURL = indexedURL
            } else {
                existingURL = try findFileByIDLocked(note.id)
            }

            if let existingURL {
                lastInternalWriteDate = Date()
                // Prefer moving to macOS Trash so accidental deletes are recoverable.
                // Fall back to direct removal in environments/volumes without Trash (e.g., temporary test dirs).
                if shouldPersistStorageDirectory {
                    do {
                        try fileManager.trashItem(at: existingURL, resultingItemURL: nil)
                    } catch {
                        try fileManager.removeItem(at: existingURL)
                    }
                } else {
                    try fileManager.removeItem(at: existingURL)
                }
                noteFileIndex.removeValue(forKey: note.id)
                fileOwnerIndex.removeValue(forKey: existingURL)
            }
        }
    }

    static func sortNotes(_ notes: [Note]) -> [Note] {
        notes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.createdAt > rhs.createdAt
        }
    }

    private func preferredBaseFileURL(for note: Note) -> URL {
        let safeName = sanitizeFileName(note.title)
        let baseName = safeName.isEmpty ? "Untitled" : safeName
        return storageDirectoryURL.standardizedFileURL.appendingPathComponent("\(baseName).md")
    }

    private func sanitizeFileName(_ name: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let sanitized = name.components(separatedBy: illegal).joined()
        return sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func destinationFileURLLocked(for note: Note) throws -> URL {
        let baseURL = preferredBaseFileURL(for: note).standardizedFileURL

        if canUseFileURLLocked(baseURL, noteID: note.id) {
            return baseURL
        }

        let baseName = baseURL.deletingPathExtension().lastPathComponent
        var counter = 1

        while true {
            let candidateURL = storageDirectoryURL
                .standardizedFileURL
                .appendingPathComponent("\(baseName) \(counter).md")
            if canUseFileURLLocked(candidateURL, noteID: note.id) {
                return candidateURL.standardizedFileURL
            }
            counter += 1
        }
    }

    private func saveNoteLocked(_ note: Note) throws {
        resetIndexIfNeededLocked()
        try createStorageDirectoryIfNeededLocked()
        try hydrateIndexIfNeededLocked()

        let previousURL: URL?
        if let indexedURL = noteFileIndex[note.id] {
            previousURL = indexedURL
        } else {
            previousURL = try findFileByIDLocked(note.id)
        }

        if let previousURL,
           fileManager.fileExists(atPath: previousURL.path),
           let existingNote = try? loadNoteSync(from: previousURL),
           !hasMeaningfulPersistenceChange(existing: existingNote, incoming: note) {
            setIndexLocked(noteID: note.id, fileURL: previousURL)
            return
        }

        let fileURL = try destinationFileURLLocked(for: note)
        let content = formatNoteContent(note)
        lastInternalWriteDate = Date()
        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        if let previousURL, previousURL != fileURL, fileManager.fileExists(atPath: previousURL.path) {
            do {
                try fileManager.removeItem(at: previousURL)
            } catch CocoaError.fileNoSuchFile {
                // Ignore: old file already gone.
            }
            fileOwnerIndex.removeValue(forKey: previousURL)
        }

        setIndexLocked(noteID: note.id, fileURL: fileURL)
    }

    private func hasMeaningfulPersistenceChange(existing: Note, incoming: Note) -> Bool {
        let existingTitle = normalizeTitleForPersistence(existing.title)
        let incomingTitle = normalizeTitleForPersistence(incoming.title)
        let existingContent = normalizeContentForPersistence(existing.content)
        let incomingContent = normalizeContentForPersistence(incoming.content)

        return existingTitle != incomingTitle
            || existingContent != incomingContent
            || existing.isPinned != incoming.isPinned
            || existing.tags != incoming.tags
    }

    private func normalizeTitleForPersistence(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func normalizeContentForPersistence(_ content: String) -> String {
        content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func canUseFileURLLocked(_ fileURL: URL, noteID: UUID) -> Bool {
        let normalizedURL = fileURL.standardizedFileURL

        if !fileManager.fileExists(atPath: normalizedURL.path) {
            return true
        }

        if let ownerID = ownerIDLocked(for: normalizedURL), ownerID == noteID {
            return true
        }

        return false
    }

    private func ownerIDLocked(for fileURL: URL) -> UUID? {
        let normalizedURL = fileURL.standardizedFileURL

        if let owner = fileOwnerIndex[normalizedURL] {
            return owner
        }

        guard fileManager.fileExists(atPath: normalizedURL.path) else {
            return nil
        }

        guard let note = try? loadNoteSync(from: normalizedURL) else {
            return nil
        }

        setIndexLocked(noteID: note.id, fileURL: normalizedURL)
        return note.id
    }

    private func findFileByIDLocked(_ id: UUID) throws -> URL? {
        if let indexedURL = noteFileIndex[id] {
            return indexedURL
        }

        let files = try markdownFileURLsLocked()
        for file in files {
            if let note = try? loadNoteSync(from: file), note.id == id {
                setIndexLocked(noteID: id, fileURL: file)
                return file
            }
        }

        return nil
    }

    private func hydrateIndexIfNeededLocked() throws {
        guard !indexHydrated else {
            return
        }

        let fileURLs = try markdownFileURLsLocked()
        for fileURL in fileURLs {
            if fileOwnerIndex[fileURL] != nil {
                continue
            }
            if let note = try? loadNoteSync(from: fileURL) {
                setIndexLocked(noteID: note.id, fileURL: fileURL)
            }
        }

        indexHydrated = true
    }

    private func markdownFileURLsLocked() throws -> [URL] {
        try fileManager.contentsOfDirectory(
            at: storageDirectoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "md" }
        .map { $0.standardizedFileURL }
    }

    private func setIndexLocked(noteID: UUID, fileURL: URL) {
        let normalizedURL = fileURL.standardizedFileURL

        if let oldURL = noteFileIndex[noteID], oldURL != normalizedURL {
            fileOwnerIndex.removeValue(forKey: oldURL)
        }

        noteFileIndex[noteID] = normalizedURL
        fileOwnerIndex[normalizedURL] = noteID
    }

    private func resetIndexIfNeededLocked(for path: String? = nil) {
        let currentPath = path ?? storageDirectoryURL.path

        if indexedStoragePath != currentPath {
            noteFileIndex.removeAll()
            fileOwnerIndex.removeAll()
            indexHydrated = false
            indexedStoragePath = currentPath
        }
    }

    private func loadNoteSync(from fileURL: URL) throws -> Note {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        return parseNoteContent(content, fileURL: fileURL)
    }

    private func formatNoteContent(_ note: Note) -> String {
        let encodedTitle = encodeFrontMatterString(note.title)
        var lines = [
            "---",
            "title: \(encodedTitle)",
            "id: \(note.id.uuidString)",
            "createdAt: \(iso8601Formatter.string(from: note.createdAt))",
            "updatedAt: \(iso8601Formatter.string(from: note.updatedAt))"
        ]
        if note.isPinned {
            lines.append("pinned: true")
        }
        if !note.tags.isEmpty {
            let bareTags = note.tags.map { tag -> String in
                let stripped = tag.hasPrefix("#") ? String(tag.dropFirst()) : tag
                return encodeFrontMatterString(stripped)
            }
            lines.append("tags: [\(bareTags.joined(separator: ", "))]")
        }
        lines.append("---")
        lines.append("")
        lines.append(note.content)
        return lines.joined(separator: "\n")
    }

    private func parseNoteContent(_ content: String, fileURL: URL) -> Note {
        let resourceValues = try? fileURL.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        let fallbackCreatedAt = resourceValues?.creationDate ?? Date()
        let fallbackUpdatedAt = resourceValues?.contentModificationDate ?? fallbackCreatedAt
        let fallbackFilenameTitle = fileURL.deletingPathExtension().lastPathComponent

        guard let split = splitFrontMatter(from: content) else {
            let inferredID = UUID(uuidString: fallbackFilenameTitle) ?? stableUUID(for: fileURL)
            let inferredTitle = UUID(uuidString: fallbackFilenameTitle) == nil && !fallbackFilenameTitle.isEmpty
                ? fallbackFilenameTitle
                : "Untitled"
            return Note(
                id: inferredID,
                title: inferredTitle,
                content: content,
                createdAt: fallbackCreatedAt,
                updatedAt: fallbackUpdatedAt,
                isPinned: false
            )
        }

        let frontMatter = split.frontMatter
        let markdownContent = split.content

        var title = fallbackFilenameTitle.isEmpty ? "Untitled" : fallbackFilenameTitle
        var id = stableUUID(for: fileURL)
        var createdAt = fallbackCreatedAt
        var updatedAt = fallbackUpdatedAt
        var isPinned = false
        var tags: [String] = []
        var readingMultilineTags = false

        let lines = frontMatter.components(separatedBy: .newlines)
        for line in lines {
            if readingMultilineTags {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("- ") {
                    let rawItem = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    let decoded = decodeFrontMatterString(rawItem)
                    if !decoded.isEmpty {
                        tags.append(decoded)
                    }
                    continue
                } else {
                    readingMultilineTags = false
                }
            }

            guard let (key, rawValue) = parseFrontMatterLine(line) else { continue }
            let value = decodeFrontMatterString(rawValue)

            switch key {
            case "title":
                title = value
            case "id":
                id = UUID(uuidString: value) ?? id
            case "createdAt":
                createdAt = iso8601Formatter.date(from: value) ?? createdAt
            case "updatedAt":
                updatedAt = iso8601Formatter.date(from: value) ?? updatedAt
            case "pinned":
                isPinned = value.lowercased() == "true"
            case "tags":
                let parsedInline = parseFrontMatterTags(rawValue)
                if !parsedInline.isEmpty {
                    tags.append(contentsOf: parsedInline)
                } else if rawValue.trimmingCharacters(in: .whitespaces).isEmpty {
                    readingMultilineTags = true
                }
            default:
                break
            }
        }

        return Note(
            id: id,
            title: title,
            content: markdownContent,
            createdAt: createdAt,
            updatedAt: updatedAt,
            isPinned: isPinned,
            tags: tags
        )
    }

    /// Generates a deterministic UUID for externally created Markdown files without front matter
    /// so repeated reloads preserve note identity instead of generating random UUIDs every reload.
    private func stableUUID(for fileURL: URL) -> UUID {
        let name = fileURL.standardizedFileURL.lastPathComponent
        var bytes = [UInt8](repeating: 0, count: 16)
        var hash1: UInt64 = 14695981039346656037
        var hash2: UInt64 = 1099511628211
        for byte in name.utf8 {
            hash1 ^= UInt64(byte)
            hash1 = hash1 &* 1099511628211
            hash2 = (hash2 &* 31) &+ UInt64(byte)
        }
        withUnsafeBytes(of: hash1.bigEndian) { ptr in
            for i in 0..<8 { bytes[i] = ptr[i] }
        }
        withUnsafeBytes(of: hash2.bigEndian) { ptr in
            for i in 0..<8 { bytes[8 + i] = ptr[i] }
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private func splitFrontMatter(from rawContent: String) -> (frontMatter: String, content: String)? {
        let normalized = rawContent.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        guard lines.first == "---" else {
            return nil
        }

        guard let closingIndex = lines.dropFirst().firstIndex(of: "---") else {
            return nil
        }

        let frontMatterLines = Array(lines[1..<closingIndex])
        let contentStart = lines.index(after: closingIndex)
        var contentLines = contentStart < lines.count ? Array(lines[contentStart...]) : []

        // Drop the separator blank line written between front matter and body.
        if contentLines.first == "" {
            contentLines.removeFirst()
        }

        return (
            frontMatterLines.joined(separator: "\n"),
            contentLines.joined(separator: "\n")
        )
    }

    private func parseFrontMatterLine(_ line: String) -> (String, String)? {
        guard let colonIndex = line.firstIndex(of: ":") else {
            return nil
        }

        let key = line[..<colonIndex].trimmingCharacters(in: .whitespaces)
        let valueStart = line.index(after: colonIndex)
        let value = line[valueStart...].trimmingCharacters(in: .whitespaces)

        guard !key.isEmpty else {
            return nil
        }

        return (key, value)
    }

    private func encodeFrontMatterString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }

    private func decodeFrontMatterString(_ rawValue: String) -> String {
        guard let data = rawValue.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(String.self, from: data) else {
            return rawValue
        }
        return decoded
    }

    private func parseFrontMatterTags(_ rawValue: String) -> [String] {
        var trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            trimmed = String(trimmed.dropFirst().dropLast())
        }
        return trimmed
            .split(separator: ",")
            .map { decodeFrontMatterString(String($0).trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.isEmpty }
    }

    private func createStorageDirectoryIfNeededLocked() throws {
        try createStorageDirectoryIfNeeded(at: storageDirectoryURL)
    }

    private func createStorageDirectoryIfNeeded(at directory: URL) throws {
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: nil
            )
        }
    }

    private func withStorageLock<T>(_ operation: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }
}
