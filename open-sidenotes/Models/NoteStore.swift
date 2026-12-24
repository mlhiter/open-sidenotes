import Foundation

struct TagSummary: Identifiable, Equatable, Hashable {
    let name: String
    let noteCount: Int

    var id: String { name.lowercased() }

    static func build(from indexedNotes: [QuickOpenSearchService.IndexedNote]) -> [TagSummary] {
        var counts: [String: Int] = [:]
        var canonicalNames: [String: String] = [:]

        for entry in indexedNotes {
            var seenInNote: Set<String> = []
            for tag in entry.tags {
                let key = tag.lowercased()
                guard seenInNote.insert(key).inserted else { continue }
                if canonicalNames[key] == nil {
                    canonicalNames[key] = tag
                }
                counts[key, default: 0] += 1
            }
        }

        return counts.compactMap { key, count -> TagSummary? in
            guard let name = canonicalNames[key] else { return nil }
            return TagSummary(name: name, noteCount: count)
        }
        .sorted { lhs, rhs in
            if lhs.noteCount != rhs.noteCount {
                return lhs.noteCount > rhs.noteCount
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    static func filter(_ summaries: [TagSummary], query: String) -> [TagSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return summaries }

        var needle = trimmed.lowercased()
        while needle.hasPrefix("#") {
            needle.removeFirst()
        }
        guard !needle.isEmpty else { return summaries }

        return summaries
            .compactMap { summary -> (summary: TagSummary, rank: Int)? in
                let lowered = summary.name.lowercased()
                let bare = lowered.hasPrefix("#") ? String(lowered.dropFirst()) : lowered
                if bare == needle {
                    return (summary, 0)
                }
                if bare.hasPrefix(needle) {
                    return (summary, 1)
                }
                if bare.contains(needle) {
                    return (summary, 2)
                }
                if isSubsequence(needle, in: bare) {
                    return (summary, 3)
                }
                return nil
            }
            .sorted { lhs, rhs in
                if lhs.rank != rhs.rank {
                    return lhs.rank < rhs.rank
                }
                if lhs.summary.noteCount != rhs.summary.noteCount {
                    return lhs.summary.noteCount > rhs.summary.noteCount
                }
                return lhs.summary.name.localizedCaseInsensitiveCompare(rhs.summary.name) == .orderedAscending
            }
            .map(\.summary)
    }

    private static func isSubsequence(_ needle: String, in haystack: String) -> Bool {
        var needleIndex = needle.startIndex
        for char in haystack {
            if char == needle[needleIndex] {
                needleIndex = needle.index(after: needleIndex)
                if needleIndex == needle.endIndex {
                    return true
                }
            }
        }
        return false
    }
}

@MainActor
class NoteStore: ObservableObject {
    @Published private(set) var notes: [Note] = []
    @Published private(set) var searchIndex: [QuickOpenSearchService.IndexedNote] = []
    @Published private(set) var allTags: [String] = []
    @Published private(set) var tagSummaries: [TagSummary] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published private(set) var externalSyncGeneration: Int = 0

    private let fileStorage: FileStorageService
    private let directoryWatcher = DirectoryWatcher()
    private let enableFileWatching: Bool
    private var stateGeneration: Int = 0
    private var activeLoadTask: Task<Void, Never>?

    init(
        fileStorage: FileStorageService = .shared,
        enableFileWatching: Bool = true,
        autoLoad: Bool = true
    ) {
        self.fileStorage = fileStorage
        self.enableFileWatching = enableFileWatching
        if autoLoad {
            activeLoadTask = Task { [weak self] in
                await self?.loadNotes()
            }
        }
    }

    deinit {
        activeLoadTask?.cancel()
        directoryWatcher.stop()
    }

    func loadNotes() async {
        activeLoadTask?.cancel()
        activeLoadTask = nil
        stateGeneration += 1
        let generation = stateGeneration
        isLoading = true
        errorMessage = nil

        do {
            let loaded = try await fileStorage.loadAllNotes()
            guard generation == stateGeneration else {
                isLoading = false
                return
            }
            notes = FileStorageService.sortNotes(loaded)
            rebuildDerivedIndexes()
            restartDirectoryWatcherIfNeeded()
        } catch {
            if generation == stateGeneration {
                errorMessage = "Failed to load notes: \(error.localizedDescription)"
            }
        }

        if generation == stateGeneration {
            isLoading = false
        }
    }

    func reloadFromExternalChanges() async {
        guard !isLoading else { return }
        let generation = stateGeneration
        do {
            let loaded = try await fileStorage.loadAllNotes()
            guard generation == stateGeneration else { return }
            let sorted = FileStorageService.sortNotes(loaded)
            if sorted != notes {
                notes = sorted
                rebuildDerivedIndexes()
                externalSyncGeneration += 1
            }
        } catch {
            // Avoid interrupting editing with transient filesystem watch errors.
        }
    }

    func addNote(title: String, content: String, isPinned: Bool = false, tags: [String] = []) async -> Note {
        stateGeneration += 1
        let note = Note(title: title, content: content, isPinned: isPinned, tags: tags)
        notes.insert(note, at: 0)
        notes = FileStorageService.sortNotes(notes)
        rebuildDerivedIndexes()
        await saveNote(note)
        return note
    }

    func updateNote(_ note: Note, title: String, content: String) async {
        if let updatedNote = applyNoteChanges(noteID: note.id, title: title, content: content) {
            await saveNote(updatedNote)
        }
    }

    func updateNoteImmediately(noteID: UUID, title: String, content: String) {
        if let updatedNote = applyNoteChanges(noteID: noteID, title: title, content: content) {
            saveNoteImmediately(updatedNote)
        }
    }

    func togglePin(for noteID: UUID) async {
        guard let index = notes.firstIndex(where: { $0.id == noteID }) else { return }
        stateGeneration += 1
        notes[index].isPinned.toggle()
        let updated = notes[index]
        notes = FileStorageService.sortNotes(notes)
        rebuildDerivedIndexes()
        await saveNote(updated)
    }

    func addTag(_ rawTag: String, to noteID: UUID) async {
        guard let normalized = Note.normalizeTag(rawTag),
              let index = notes.firstIndex(where: { $0.id == noteID }) else {
            return
        }
        let existing = notes[index].tags
        guard !existing.contains(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) else {
            return
        }
        stateGeneration += 1
        notes[index].tags = Note.normalizeTags(existing + [normalized])
        let updated = notes[index]
        rebuildDerivedIndexes()
        await saveNote(updated)
    }

    func removeTag(_ rawTag: String, from noteID: UUID) async {
        guard let normalized = Note.normalizeTag(rawTag),
              let index = notes.firstIndex(where: { $0.id == noteID }) else {
            return
        }
        let filtered = notes[index].tags.filter { $0.caseInsensitiveCompare(normalized) != .orderedSame }
        guard filtered.count != notes[index].tags.count else { return }
        stateGeneration += 1
        notes[index].tags = filtered
        let updated = notes[index]
        rebuildDerivedIndexes()
        await saveNote(updated)
    }

    func deleteNote(_ note: Note) async {
        stateGeneration += 1
        notes.removeAll { $0.id == note.id }
        rebuildDerivedIndexes()

        do {
            try await fileStorage.deleteNote(note)
        } catch {
            errorMessage = "Failed to delete note: \(error.localizedDescription)"
        }
    }

    func getNote(by id: UUID) -> Note? {
        notes.first { $0.id == id }
    }

    func fileURL(for noteID: UUID) -> URL? {
        fileStorage.fileURL(for: noteID)
    }

    func clearErrorMessage() {
        errorMessage = nil
    }

    private func restartDirectoryWatcherIfNeeded() {
        guard enableFileWatching else { return }
        let directory = fileStorage.storageDirectory
        if directoryWatcher.watchedURL == directory.standardizedFileURL {
            return
        }
        directoryWatcher.watch(directory: directory) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.fileStorage.isWithinInternalWriteGraceWindow {
                    return
                }
                await self.reloadFromExternalChanges()
            }
        }
    }

    private func rebuildDerivedIndexes() {
        searchIndex = QuickOpenSearchService.buildIndex(from: notes)
        let summaries = TagSummary.build(from: searchIndex)
        tagSummaries = summaries
        allTags = summaries
            .map(\.name)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    @discardableResult
    private func applyNoteChanges(noteID: UUID, title: String, content: String) -> Note? {
        guard let index = notes.firstIndex(where: { $0.id == noteID }) else {
            return nil
        }

        let existingNote = notes[index]
        let existingTitle = normalizeTitleForPersistence(existingNote.title)
        let incomingTitle = normalizeTitleForPersistence(title)
        let existingContent = normalizeContentForPersistence(existingNote.content)
        let incomingContent = normalizeContentForPersistence(content)

        guard existingTitle != incomingTitle || existingContent != incomingContent else {
            return nil
        }

        stateGeneration += 1
        notes[index].title = title
        notes[index].content = content
        notes[index].updatedAt = Date()
        let updated = notes[index]
        notes = FileStorageService.sortNotes(notes)
        rebuildDerivedIndexes()
        return updated
    }

    private func normalizeTitleForPersistence(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func normalizeContentForPersistence(_ content: String) -> String {
        content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func saveNote(_ note: Note) async {
        do {
            try await fileStorage.saveNote(note)
        } catch {
            errorMessage = "Failed to save note: \(error.localizedDescription)"
        }
    }

    private func saveNoteImmediately(_ note: Note) {
        do {
            try fileStorage.saveNoteImmediately(note)
        } catch {
            errorMessage = "Failed to save note: \(error.localizedDescription)"
        }
    }
}
