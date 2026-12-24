import AppKit
import Foundation
import SwiftUI

struct ContentView: View {
    @StateObject private var noteStore = NoteStore()
    @ObservedObject private var changelogStore = ChangelogStore.shared
    @ObservedObject private var settings = ShortcutSettings.shared

    @State private var selectedNote: Note?
    @State private var editingNoteId: UUID?
    @State private var editingTitle: String = ""
    @State private var editingContent: String = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var showDrawer: Bool = false
    @State private var showSplitSidebar: Bool = true
    @State private var showFindBar: Bool = false
    @State private var isEditorScrolled: Bool = false
    @State private var isLoadingNote: Bool = false
    @State private var hasBootstrapped: Bool = false
    @State private var showQuickOpen: Bool = false
    @State private var selectedTagFilter: String? = nil
    @State private var recentNoteIDs: [UUID] = RecentNotesManager.shared.recentNoteIDs()
    @State private var toastMessage: String?

    private var isEditing: Bool {
        editingNoteId != nil
    }

    private var lang: AppLanguage {
        settings.appLanguage
    }

    var body: some View {
        GeometryReader { geometry in
            let isWideMode = geometry.size.width >= CGFloat(ShortcutSettings.splitViewThreshold)
            let isSidebarVisible = isWideMode ? showSplitSidebar : showDrawer

            ZStack(alignment: .leading) {
                AppTheme.canvasBackground.ignoresSafeArea()

                HStack(spacing: 0) {
                    if isWideMode && showSplitSidebar {
                        NotesSidebarView(
                            noteStore: noteStore,
                            selectedNote: $selectedNote,
                            selectedTag: $selectedTagFilter,
                            mode: .split,
                            onCreateNote: { createNewNote() },
                            onClose: {
                                withAnimation(AppMotion.panel) {
                                    showSplitSidebar = false
                                }
                            }
                        )
                        .frame(width: 240)
                        .transition(.move(edge: .leading).combined(with: .opacity))

                        Rectangle()
                            .fill(AppTheme.divider)
                            .frame(width: 1)
                            .transition(.opacity)
                    }

                    VStack(spacing: 0) {
                        UnifiedTopBar(
                            isSidebarOpen: isSidebarVisible,
                            selectedNote: selectedNote,
                            editingTitle: editingTitle,
                            isEditing: isEditing,
                            isEditorScrolled: isEditorScrolled || showFindBar,
                            isFindBarOpen: showFindBar,
                            isWindowPinned: settings.isWindowPinned,
                            hasUnreadChangelog: changelogStore.hasUnread,
                            toastMessage: toastMessage,
                            language: lang,
                            onToggleSidebar: {
                                withAnimation(AppMotion.panel) {
                                    if isWideMode {
                                        showSplitSidebar.toggle()
                                    } else {
                                        showDrawer.toggle()
                                    }
                                }
                            },
                            onCreateNote: { createNewNote() },
                            onToggleFind: {
                                withAnimation(AppMotion.panel) {
                                    showFindBar.toggle()
                                }
                            },
                            onOpenQuickOpen: { toggleQuickOpen() },
                            onTogglePinWindow: { settings.isWindowPinned.toggle() },
                            onTogglePinNote: { note in togglePinNote(note) },
                            onCopyMarkdown: { copyCurrentMarkdown() },
                            onCopyNotePath: { note in
                                copyNoteFilePath(note)
                                showToast(L10n.text("Path copied", zh: "路径已复制", language: lang))
                            },
                            onRevealNoteInFinder: { note in revealNoteInFinder(note) },
                            onOpenDailyNote: {
                                Task { await openOrCreateTodayNote() }
                            },
                            onOpenMarkdownGuide: {
                                Task { await openOrCreateMarkdownGuide() }
                            },
                            onOpenChangelog: { openChangelog() },
                            onOpenSettings: { openSettings() }
                        )

                        NoteEditorView(
                            noteStore: noteStore,
                            selectedNote: $selectedNote,
                            isEditing: .constant(isEditing),
                            title: $editingTitle,
                            content: $editingContent,
                            showFindBar: $showFindBar,
                            isScrolledPastTitle: $isEditorScrolled,
                            onOpenQuickOpen: { toggleQuickOpen() },
                            onCreateNote: { createNewNote() },
                            onAddTag: { rawTag in
                                guard let id = editingNoteId else { return }
                                Task {
                                    await noteStore.addTag(rawTag, to: id)
                                    if selectedNote?.id == id {
                                        selectedNote = noteStore.getNote(by: id)
                                    }
                                }
                            },
                            onRemoveTag: { rawTag in
                                guard let id = editingNoteId else { return }
                                Task {
                                    await noteStore.removeTag(rawTag, from: id)
                                    if selectedNote?.id == id {
                                        selectedNote = noteStore.getNote(by: id)
                                    }
                                }
                            },
                            onSelectTag: { tag in
                                selectedTagFilter = (selectedTagFilter?.caseInsensitiveCompare(tag) == .orderedSame) ? nil : tag
                                withAnimation(AppMotion.panel) {
                                    if isWideMode {
                                        showSplitSidebar = true
                                    } else {
                                        showDrawer = true
                                    }
                                }
                            }
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if !isWideMode && showDrawer {
                    ZStack(alignment: .leading) {
                        AppTheme.scrim
                            .ignoresSafeArea()
                            .transition(.opacity)
                            .onTapGesture {
                                withAnimation(AppMotion.panel) {
                                    showDrawer = false
                                }
                            }

                        NotesSidebarView(
                            noteStore: noteStore,
                            selectedNote: $selectedNote,
                            selectedTag: $selectedTagFilter,
                            mode: .drawer,
                            onCreateNote: {
                                withAnimation(AppMotion.panel) {
                                    showDrawer = false
                                }
                                createNewNote()
                            },
                            onClose: {
                                withAnimation(AppMotion.panel) {
                                    showDrawer = false
                                }
                            }
                        )
                        .frame(width: min(290, max(240, geometry.size.width - 48)))
                        .overlay(alignment: .trailing) {
                            Rectangle()
                                .fill(AppTheme.borderSubtle)
                                .frame(width: 1)
                        }
                        .compositingGroup()
                        .shadow(color: Color.black.opacity(0.20), radius: 22, x: 6, y: 0)
                        .transition(.move(edge: .leading))
                    }
                    .zIndex(3)
                }

                if showQuickOpen {
                    QuickOpenOverlay(
                        indexedNotes: noteStore.searchIndex,
                        recentNoteIDs: recentNoteIDs,
                        onSelect: { note in
                            openNoteFromQuickOpen(note)
                        },
                        onCreateNote: { title in
                            createNoteFromQuickOpen(title: title)
                        },
                        onOpenDailyNote: {
                            withAnimation(AppMotion.popover) {
                                showQuickOpen = false
                            }
                            Task { await openOrCreateTodayNote() }
                        },
                        onDismiss: {
                            withAnimation(AppMotion.popover) {
                                showQuickOpen = false
                            }
                        }
                    )
                    .transition(.opacity)
                    .zIndex(6)
                }
            }
            .overlay {
                let dockedShape = UnevenRoundedRectangle(
                    topLeadingRadius: settings.dockSide == .right ? 14 : 0,
                    bottomLeadingRadius: settings.dockSide == .right ? 14 : 0,
                    bottomTrailingRadius: settings.dockSide == .left ? 14 : 0,
                    topTrailingRadius: settings.dockSide == .left ? 14 : 0,
                    style: .continuous
                )
                ZStack {
                    dockedShape
                        .stroke(AppTheme.borderStrong, lineWidth: 1)
                    dockedShape
                        .inset(by: 1)
                        .stroke(AppTheme.rimHighlight, lineWidth: 1)
                }
                .allowsHitTesting(false)
            }
            .onChange(of: isWideMode) { _, wide in
                if wide && showDrawer {
                    showDrawer = false
                    showSplitSidebar = true
                }
            }
        }
        .tint(AppTheme.accent)
        .onAppear {
            refreshRecentNotes()
        }
        .onChange(of: selectedNote) { _, newNote in
            handleNoteSelection(newNote)
        }
        .onChange(of: noteStore.notes) {
            refreshRecentNotes()
        }
        .onChange(of: noteStore.externalSyncGeneration) {
            reconcileActiveNoteAfterExternalSync()
        }
        .onChange(of: editingTitle) {
            if !isLoadingNote {
                scheduleAutoSave()
            }
        }
        .onChange(of: editingContent) {
            if !isLoadingNote {
                scheduleAutoSave()
            }
        }
        .onChange(of: showDrawer) { _, open in
            WorkspaceOverlayCoordinator.shared.setActive(.drawer, active: open) {
                withAnimation(AppMotion.panel) {
                    showDrawer = false
                }
            }
        }
        .onChange(of: showQuickOpen) { _, open in
            WorkspaceOverlayCoordinator.shared.setActive(.quickOpen, active: open) {
                withAnimation(AppMotion.popover) {
                    showQuickOpen = false
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .flushActiveNoteDraft)) { _ in
            flushPendingSaveNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: .storageDirectoryChanged)) { _ in
            Task {
                await reloadForStorageDirectoryChange()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openNoteByURLAction)) { _ in
            if hasBootstrapped {
                Task {
                    await processPendingURLAction()
                }
            }
        }
        .task {
            await bootstrapNotes()
        }
        .background(workspaceShortcuts)
        .alert(
            L10n.text("Storage Error", zh: "存储错误", language: lang),
            isPresented: Binding(
                get: { noteStore.errorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        noteStore.clearErrorMessage()
                    }
                }
            )
        ) {
            Button(L10n.text("OK", zh: "确定", language: lang), role: .cancel) {
                noteStore.clearErrorMessage()
            }
        } message: {
            Text(noteStore.errorMessage ?? "")
        }
    }

    private func openSettings() {
        NotificationCenter.default.post(name: .openSettingsWindow, object: nil)
    }

    private func openChangelog() {
        NotificationCenter.default.post(name: .openChangelogWindow, object: nil)
    }

    private func showToast(_ message: String) {
        withAnimation(AppMotion.standard) {
            toastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(AppMotion.standard) {
                if toastMessage == message {
                    toastMessage = nil
                }
            }
        }
    }

    private func copyCurrentMarkdown() {
        let trimmedTitle = editingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let markdown = trimmedTitle.isEmpty ? editingContent : "# \(trimmedTitle)\n\n\(editingContent)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        showToast(L10n.text("Markdown copied", zh: "Markdown 已复制", language: lang))
    }

    private func bootstrapNotes() async {
        while noteStore.isLoading {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }

        if !OnboardingManager.hasCreatedWelcomeNote() && noteStore.notes.isEmpty {
            let welcomeNote = await noteStore.addNote(
                title: Constants.defaultWelcomeTitle,
                content: Constants.defaultWelcomeContent,
                isPinned: true,
                tags: Constants.defaultWelcomeTags
            )
            OnboardingManager.markWelcomeNoteCreated()
            selectedNote = welcomeNote
        } else if let lastNoteID = LastOpenedNoteManager.shared.getLastOpenedNoteID(),
                  let note = noteStore.getNote(by: lastNoteID) {
            selectedNote = note
        } else {
            selectedNote = noteStore.notes.first
        }

        hasBootstrapped = true
        await processPendingURLAction()
    }

    private func reloadForStorageDirectoryChange() async {
        flushPendingSaveNow()
        editingNoteId = nil
        selectedNote = nil

        await noteStore.loadNotes()
        refreshRecentNotes()

        if let lastNoteID = LastOpenedNoteManager.shared.getLastOpenedNoteID(),
           let note = noteStore.getNote(by: lastNoteID) {
            selectedNote = note
        } else {
            selectedNote = noteStore.notes.first
        }
    }

    private func reconcileActiveNoteAfterExternalSync() {
        guard let activeId = editingNoteId else {
            if selectedNote == nil {
                selectedNote = noteStore.notes.first
            }
            return
        }

        guard let latestFromDisk = noteStore.getNote(by: activeId) else {
            saveTask?.cancel()
            editingNoteId = nil
            selectedNote = noteStore.notes.first
            return
        }

        let hasUnsavedLocalEdit = (saveTask != nil)
        if !hasUnsavedLocalEdit {
            if latestFromDisk.title != editingTitle || latestFromDisk.content != editingContent {
                isLoadingNote = true
                editingTitle = latestFromDisk.title
                editingContent = latestFromDisk.content
                selectedNote = latestFromDisk
                DispatchQueue.main.async {
                    isLoadingNote = false
                }
            } else if selectedNote != latestFromDisk {
                selectedNote = latestFromDisk
            }
        }
    }

    private func processPendingURLAction() async {
        guard let action = AppURLActionRouter.shared.consumePendingAction() else { return }

        switch action {
        case .open:
            break

        case let .newNote(title, content):
            flushPendingSaveNow()
            let newNote = await noteStore.addNote(
                title: title ?? "Untitled",
                content: content ?? ""
            )
            openNoteFromQuickOpen(newNote)

        case let .daily(appendText):
            await openOrCreateTodayNote(appending: appendText)

        case let .openNoteByID(id):
            if let note = noteStore.getNote(by: id) {
                openNoteFromQuickOpen(note)
            }

        case let .openNoteByTitle(title):
            if let existing = findNote(byTitle: title) {
                openNoteFromQuickOpen(existing)
            } else {
                flushPendingSaveNow()
                let created = await noteStore.addNote(title: title, content: "")
                openNoteFromQuickOpen(created)
            }
        }
    }

    private func handleNoteSelection(_ newNote: Note?) {
        if newNote?.id == editingNoteId {
            return
        }

        flushPendingSaveNow()
        isEditorScrolled = false

        if let note = newNote {
            startEditing(note)
        } else {
            stopEditing()
        }
    }

    private func startEditing(_ note: Note) {
        isLoadingNote = true
        editingNoteId = note.id
        editingTitle = note.title
        editingContent = note.content
        LastOpenedNoteManager.shared.saveLastOpenedNote(note.id)
        RecentNotesManager.shared.record(noteID: note.id)
        refreshRecentNotes()

        DispatchQueue.main.async {
            isLoadingNote = false
        }
    }

    private func stopEditing() {
        editingNoteId = nil
        editingTitle = ""
        editingContent = ""
    }

    private func flushPendingSaveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard let noteId = editingNoteId else { return }
        noteStore.updateNoteImmediately(noteID: noteId, title: editingTitle, content: editingContent)
    }

    private func scheduleAutoSave() {
        guard let noteId = editingNoteId else { return }
        if let note = noteStore.getNote(by: noteId),
           !hasMeaningfulDraftChange(note: note, title: editingTitle, content: editingContent) {
            return
        }

        saveTask?.cancel()

        let titleToSave = editingTitle
        let contentToSave = editingContent

        saveTask = Task {
            try? await Task.sleep(nanoseconds: 900_000_000)

            guard !Task.isCancelled else { return }

            if let note = noteStore.getNote(by: noteId),
               hasMeaningfulDraftChange(note: note, title: titleToSave, content: contentToSave) {
                await noteStore.updateNote(note, title: titleToSave, content: contentToSave)
                if selectedNote?.id == noteId, let refreshed = noteStore.getNote(by: noteId) {
                    selectedNote = refreshed
                }
            }
            saveTask = nil
        }
    }

    private func createNewNote(title: String = "Untitled") {
        flushPendingSaveNow()

        isLoadingNote = true
        selectedNote = nil

        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = normalized.isEmpty ? "Untitled" : normalized

        Task {
            let newNote = await noteStore.addNote(
                title: finalTitle,
                content: ""
            )
            selectedNote = newNote
        }
    }

    private func createNoteFromQuickOpen(title: String) {
        withAnimation(AppMotion.popover) {
            showQuickOpen = false
            showDrawer = false
        }
        createNewNote(title: title)
    }

    private func togglePinNote(_ note: Note) {
        flushPendingSaveNow()
        Task {
            await noteStore.togglePin(for: note.id)
            if selectedNote?.id == note.id {
                selectedNote = noteStore.getNote(by: note.id)
            }
        }
    }

    private func revealNoteInFinder(_ note: Note) {
        flushPendingSaveNow()
        if let url = noteStore.fileURL(for: note.id) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    private func copyNoteFilePath(_ note: Note) {
        flushPendingSaveNow()
        if let url = noteStore.fileURL(for: note.id) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.path, forType: .string)
        }
    }

    private func toggleQuickOpen() {
        withAnimation(AppMotion.popover) {
            showQuickOpen.toggle()
        }

        if showQuickOpen {
            withAnimation(AppMotion.panel) {
                showDrawer = false
            }
        }
    }

    private func openNoteFromQuickOpen(_ note: Note) {
        withAnimation(AppMotion.popover) {
            showQuickOpen = false
            showDrawer = false
        }
        selectedNote = note
    }

    private func openOrCreateMarkdownGuide() async {
        flushPendingSaveNow()
        if let existing = findNote(byTitle: Constants.defaultWelcomeTitle) {
            openNoteFromQuickOpen(existing)
            return
        }
        let guideNote = await noteStore.addNote(
            title: Constants.defaultWelcomeTitle,
            content: Constants.defaultWelcomeContent,
            isPinned: false,
            tags: Constants.defaultWelcomeTags
        )
        openNoteFromQuickOpen(guideNote)
    }

    private func openOrCreateTodayNote(appending text: String? = nil) async {
        let now = Date()
        let title = todayNoteTitle(from: now)
        let appendSnippet = text?.trimmingCharacters(in: .whitespacesAndNewlines)

        flushPendingSaveNow()

        if let existing = findNote(byTitle: title) {
            if let snippet = appendSnippet, !snippet.isEmpty {
                let separator = existing.content.isEmpty || existing.content.hasSuffix("\n") ? "\n" : "\n\n"
                let updatedContent = existing.content + separator + snippet
                await noteStore.updateNote(existing, title: existing.title, content: updatedContent)
                if let refreshed = noteStore.getNote(by: existing.id) {
                    if editingNoteId == refreshed.id {
                        isLoadingNote = true
                        editingTitle = refreshed.title
                        editingContent = refreshed.content
                        selectedNote = refreshed
                        DispatchQueue.main.async { isLoadingNote = false }
                    } else {
                        openNoteFromQuickOpen(refreshed)
                    }
                    return
                }
            }
            openNoteFromQuickOpen(existing)
            return
        }

        var initialContent = todayNoteTemplate(from: now)
        if let snippet = appendSnippet, !snippet.isEmpty {
            initialContent += "\n\n\(snippet)"
        }

        let note = await noteStore.addNote(
            title: title,
            content: initialContent
        )
        openNoteFromQuickOpen(note)
    }

    private func refreshRecentNotes() {
        let existingIDs = Set(noteStore.notes.map(\.id))
        recentNoteIDs = RecentNotesManager.shared.recentNoteIDs().filter { existingIDs.contains($0) }
    }

    private func findNote(byTitle title: String) -> Note? {
        let normalizedTarget = normalizeTitle(title)
        return noteStore.notes.first { normalizeTitle($0.title) == normalizedTarget }
    }

    private func normalizeTitle(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func hasMeaningfulDraftChange(note: Note, title: String, content: String) -> Bool {
        let existingTitle = normalizeTitleForPersistence(note.title)
        let incomingTitle = normalizeTitleForPersistence(title)
        let existingContent = normalizeContentForPersistence(note.content)
        let incomingContent = normalizeContentForPersistence(content)
        return existingTitle != incomingTitle || existingContent != incomingContent
    }

    private func normalizeTitleForPersistence(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func normalizeContentForPersistence(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func todayNoteTitle(from date: Date) -> String {
        "Daily \(Self.dailyNoteDateFormatter.string(from: date))"
    }

    private func todayNoteTemplate(from date: Date) -> String {
        """
        ## Priorities
        - [ ] 

        ## Notes
        - 

        ## Follow-ups
        - [ ] 
        """
    }

    private static let dailyNoteDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private var workspaceShortcuts: some View {
        Group {
            Button("") {
                createNewNote()
            }
            .keyboardShortcut("n", modifiers: .command)
            .hidden()

            Button("") {
                openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)
            .hidden()

            Button("") {
                toggleQuickOpen()
            }
            .keyboardShortcut("j", modifiers: .command)
            .hidden()

            Button("") {
                Task {
                    await openOrCreateTodayNote()
                }
            }
            .keyboardShortcut("d", modifiers: .command)
            .hidden()

            Button("") {
                settings.isWindowPinned.toggle()
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .hidden()

            Button("") {
                withAnimation(AppMotion.panel) {
                    if settings.panelWidth >= ShortcutSettings.splitViewThreshold {
                        showSplitSidebar.toggle()
                    } else {
                        showDrawer.toggle()
                    }
                }
            }
            .keyboardShortcut("\\", modifiers: .command)
            .hidden()
        }
    }
}

private struct UnifiedTopBar: View {
    let isSidebarOpen: Bool
    let selectedNote: Note?
    let editingTitle: String
    let isEditing: Bool
    let isEditorScrolled: Bool
    let isFindBarOpen: Bool
    let isWindowPinned: Bool
    let hasUnreadChangelog: Bool
    let toastMessage: String?
    let language: AppLanguage

    let onToggleSidebar: () -> Void
    let onCreateNote: () -> Void
    let onToggleFind: () -> Void
    let onOpenQuickOpen: () -> Void
    let onTogglePinWindow: () -> Void
    let onTogglePinNote: (Note) -> Void
    let onCopyMarkdown: () -> Void
    let onCopyNotePath: (Note) -> Void
    let onRevealNoteInFinder: (Note) -> Void
    let onOpenDailyNote: () -> Void
    let onOpenMarkdownGuide: () -> Void
    let onOpenChangelog: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 3) {
            GhostIconButton(
                icon: "sidebar.left",
                tooltip: L10n.text("Toggle Sidebar (⌘\\)", zh: "切换侧边栏 (⌘\\)", language: language),
                isActive: false,
                action: onToggleSidebar
            )

            if let toastMessage {
                HStack(spacing: 5) {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 5.5, height: 5.5)
                    Text(toastMessage)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(AppTheme.accent)
                        .lineLimit(1)
                }
                .padding(.leading, 6)
                .transition(.opacity.combined(with: .offset(y: -4)).combined(with: .scale(scale: 0.96, anchor: .leading)))
            } else {
                Button(action: onOpenQuickOpen) {
                    HStack(spacing: 5) {
                        if let note = selectedNote, note.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(AppTheme.accent)
                        }

                        Text(noteBreadcrumb)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AppTheme.textMuted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(isEditorScrolled ? 1 : 0)
                .offset(y: isEditorScrolled ? 0 : 3)
                .animation(AppMotion.quick, value: isEditorScrolled)
                .animation(AppMotion.contentSwitch, value: selectedNote?.id)
                .allowsHitTesting(isEditorScrolled)
                .help(L10n.text("Quick Open (⌘J)", zh: "快速跳转 (⌘J)", language: language))
            }

            Spacer(minLength: 4)

            GhostIconButton(
                icon: "magnifyingglass",
                tooltip: L10n.text("Quick Open (⌘J)", zh: "快速跳转 (⌘J)", language: language),
                action: onOpenQuickOpen
            )

            GhostIconButton(
                icon: "calendar",
                tooltip: L10n.text("Today's Daily Note (⌘D)", zh: "今日笔记 (⌘D)", language: language),
                action: onOpenDailyNote
            )

            GhostIconButton(
                icon: isWindowPinned ? "pin.fill" : "pin",
                tooltip: isWindowPinned
                    ? L10n.text("Unpin Panel (⌘⇧P)", zh: "取消固定面板 (⌘⇧P)", language: language)
                    : L10n.text("Pin Panel Open (⌘⇧P)", zh: "固定面板防隐藏 (⌘⇧P)", language: language),
                isActive: isWindowPinned,
                action: onTogglePinWindow
            )

            Menu {
                Button {
                    onCreateNote()
                } label: {
                    Label(
                        L10n.text("New Note (⌘N)", zh: "新建笔记 (⌘N)", language: language),
                        systemImage: "square.and.pencil"
                    )
                }

                Button {
                    onToggleFind()
                } label: {
                    Label(
                        L10n.text("Find & Replace (⌘F)", zh: "查找与替换 (⌘F)", language: language),
                        systemImage: "text.magnifyingglass"
                    )
                }

                Button {
                    onOpenMarkdownGuide()
                } label: {
                    Label(
                        L10n.text("Markdown Syntax Guide", zh: "Markdown 语法指南", language: language),
                        systemImage: "book.pages"
                    )
                }

                if let note = selectedNote, isEditing {
                    Divider()

                    Button {
                        onTogglePinNote(note)
                    } label: {
                        Label(
                            note.isPinned
                                ? L10n.text("Unpin Note", zh: "取消置顶笔记", language: language)
                                : L10n.text("Pin Note to Top", zh: "置顶笔记", language: language),
                            systemImage: note.isPinned ? "pin.slash" : "pin"
                        )
                    }

                    Button {
                        onCopyMarkdown()
                    } label: {
                        Label(
                            L10n.text("Copy Markdown", zh: "复制 Markdown", language: language),
                            systemImage: "doc.on.doc"
                        )
                    }

                    Button {
                        onCopyNotePath(note)
                    } label: {
                        Label(
                            L10n.text("Copy File Path", zh: "复制文件路径", language: language),
                            systemImage: "link"
                        )
                    }

                    Button {
                        onRevealNoteInFinder(note)
                    } label: {
                        Label(
                            L10n.text("Reveal in Finder", zh: "在访达中显示", language: language),
                            systemImage: "folder"
                        )
                    }
                }

                Divider()

                Button {
                    onOpenChangelog()
                } label: {
                    Label(
                        hasUnreadChangelog
                            ? L10n.text("Changelog (New)", zh: "更新日志（有新内容）", language: language)
                            : L10n.text("Changelog", zh: "更新日志", language: language),
                        systemImage: "clock.arrow.circlepath"
                    )
                }

                Button {
                    onOpenSettings()
                } label: {
                    Label(
                        L10n.text("Settings... (⌘,)", zh: "设置... (⌘,)", language: language),
                        systemImage: "gearshape"
                    )
                }
            } label: {
                GhostIconLabel(
                    icon: "ellipsis",
                    isActive: isFindBarOpen,
                    showUnreadDot: hasUnreadChangelog
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(L10n.text("More & Settings", zh: "更多与设置", language: language))
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(AppTheme.canvasBackground)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)
                .opacity(isEditorScrolled ? 1 : 0)
                .animation(.easeOut(duration: 0.16), value: isEditorScrolled)
        }
    }

    private var noteBreadcrumb: String {
        let candidate = editingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !candidate.isEmpty {
            return candidate
        }
        if let note = selectedNote {
            let trimmed = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return L10n.text("Untitled", zh: "无标题", language: language)
    }
}

private struct GhostIconLabel: View {
    let icon: String
    var isActive: Bool = false
    var isHovered: Bool = false
    var showUnreadDot: Bool = false

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 13.5, weight: .regular))
            .contentTransition(.symbolEffect(.replace))
            .foregroundColor(iconColor)
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(backgroundColor)
            )
            .overlay(alignment: .topTrailing) {
                if showUnreadDot {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 5.5, height: 5.5)
                        .overlay(
                            Circle()
                                .stroke(AppTheme.canvasBackground, lineWidth: 1.4)
                        )
                        .offset(x: -4, y: 4)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(AppMotion.quick, value: isHovered)
            .animation(AppMotion.standard, value: isActive)
    }

    private var iconColor: Color {
        if isActive { return AppTheme.accent }
        if isHovered { return AppTheme.textPrimary }
        return AppTheme.textMuted
    }

    private var backgroundColor: Color {
        if isActive { return AppTheme.accentSoft }
        if isHovered { return AppTheme.surfaceHover }
        return Color.clear
    }
}

private struct GhostIconButton: View {
    let icon: String
    let tooltip: String
    var isActive: Bool = false
    var showUnreadDot: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            GhostIconLabel(
                icon: icon,
                isActive: isActive,
                isHovered: isHovered,
                showUnreadDot: showUnreadDot
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(GhostPressButtonStyle())
        .onHover { hovering in
            isHovered = hovering
        }
        .help(tooltip)
    }
}

private struct GhostPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(AppMotion.quick, value: configuration.isPressed)
    }
}
