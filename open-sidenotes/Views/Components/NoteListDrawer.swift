import AppKit
import SwiftUI

enum NotesSidebarMode {
    case split
    case drawer
}

struct NotesSidebarView: View {
    @ObservedObject var noteStore: NoteStore
    @ObservedObject private var settings = ShortcutSettings.shared
    @Binding var selectedNote: Note?
    @Binding var selectedTag: String?
    var mode: NotesSidebarMode = .drawer
    var onCreateNote: () -> Void = {}
    var onClose: () -> Void

    @State private var hoveredNoteId: UUID?
    @State private var searchText: String = ""
    @State private var filteredNotes: [Note] = []
    @State private var selectedIndex: Int = 0
    @State private var keyMonitor: Any?
    @State private var searchGeneration: Int = 0
    @State private var pendingSearchWorkItem: DispatchWorkItem?
    @State private var dismissedSuggestionsText: String?
    @State private var searchBarFrame: CGRect = .zero
    @State private var isHashHintHovered: Bool = false
    @State private var lastSyncedSelectedTag: String?
    @StateObject private var tagSuggestionController = TagSuggestionController()
    @FocusState private var isSearchFocused: Bool
    @Namespace private var selectionNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage {
        settings.appLanguage
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var activeHashToken: QuickOpenSearchService.ActiveHashToken? {
        QuickOpenSearchService.activeHashToken(in: searchText)
    }

    private var filteredTagSuggestions: [TagSummary] {
        guard let token = activeHashToken else { return [] }
        return TagSummary.filter(noteStore.tagSummaries, query: token.query)
    }

    private var isTagSuggestionsPresented: Bool {
        isSearchFocused
            && !noteStore.tagSummaries.isEmpty
            && activeHashToken != nil
            && dismissedSuggestionsText != searchText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            sidebarHeader

            searchBar

            GeometryReader { bodyGeometry in
                ZStack(alignment: .topLeading) {
                    sidebarBody

                    if isTagSuggestionsPresented {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                dismissTagSuggestions()
                            }

                        TagSuggestionsPopover(
                            controller: tagSuggestionController,
                            tags: filteredTagSuggestions,
                            query: activeHashToken?.query ?? "",
                            maxListHeight: min(256, max(96, bodyGeometry.size.height - 44)),
                            searchBarFrame: searchBarFrame,
                            language: lang,
                            onSelectTag: { tag in
                                commitTagSuggestion(tag)
                            },
                            onDismiss: {
                                dismissTagSuggestions()
                            }
                        )
                        .padding(.horizontal, 10)
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                        .zIndex(2)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background(
            VibrantSurface(
                material: .sidebar,
                blendingMode: .behindWindow,
                tint: AppTheme.sidebarBackground,
                tintOpacity: 0.94
            )
        )
        .tint(AppTheme.accent)
        .onAppear {
            if let initialTag = selectedTag {
                lastSyncedSelectedTag = initialTag
                searchText = "\(initialTag) "
            }
            runSearchImmediately()
            if mode == .drawer {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    isSearchFocused = true
                }
                attachKeyMonitor()
            }
            syncSelectionToCurrentNote()
        }
        .onDisappear {
            pendingSearchWorkItem?.cancel()
            pendingSearchWorkItem = nil
            dismissedSuggestionsText = nil
            tagSuggestionController.detachMonitors()
            WorkspaceOverlayCoordinator.shared.setActive(.tagPicker, active: false)
            detachKeyMonitor()
        }
        .onChange(of: searchText) { _, newValue in
            if dismissedSuggestionsText != nil && dismissedSuggestionsText != newValue {
                dismissedSuggestionsText = nil
            }
            if let synced = lastSyncedSelectedTag,
               newValue.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(synced) != .orderedSame {
                lastSyncedSelectedTag = nil
                selectedTag = nil
            }
            selectedIndex = 0
            scheduleSearch()
        }
        .onChange(of: selectedTag) { _, newTag in
            if let tag = newTag {
                lastSyncedSelectedTag = tag
                dismissedSuggestionsText = nil
                searchText = "\(tag) "
            } else if let previous = lastSyncedSelectedTag {
                lastSyncedSelectedTag = nil
                if searchText.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(previous) == .orderedSame {
                    searchText = ""
                }
            }
            selectedIndex = 0
            runSearchImmediately()
        }
        .onChange(of: noteStore.notes) {
            if let tag = selectedTag,
               !noteStore.tagSummaries.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame }) {
                selectedTag = nil
            }
            runSearchImmediately()
        }
        .onChange(of: selectedNote) {
            syncSelectionToCurrentNote()
        }
        .onChange(of: isTagSuggestionsPresented) { _, isOpen in
            WorkspaceOverlayCoordinator.shared.setActive(.tagPicker, active: isOpen) {
                dismissTagSuggestions()
            }
        }
    }

    private var sidebarHeader: some View {
        HStack(spacing: 7) {
            Image("SidebarLogo")
                .resizable()
                .interpolation(.high)
                .frame(width: 18, height: 18)
                .shadow(color: Color.black.opacity(0.14), radius: 1.5, x: 0, y: 0.75)

            Text(L10n.text("Notes", zh: "笔记", language: lang))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppTheme.textPrimary)

            Text("\(noteStore.notes.count)")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundColor(AppTheme.textMuted)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(AppMotion.quick, value: noteStore.notes.count)

            Spacer(minLength: 4)

            SidebarHeaderButton(
                icon: "plus",
                tooltip: L10n.text("New Note (⌘N)", zh: "新建笔记 (⌘N)", language: lang),
                action: onCreateNote
            )

            if mode == .drawer {
                SidebarHeaderButton(
                    icon: "xmark",
                    tooltip: L10n.text("Close (Esc)", zh: "关闭 (Esc)", language: lang),
                    action: onClose
                )
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(height: 44)
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: activeHashToken != nil ? "number" : "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor((isSearchFocused || activeHashToken != nil) ? AppTheme.accent : AppTheme.textMuted)

            TextField(
                L10n.text("Search notes or #tags", zh: "搜索笔记或 #标签", language: lang),
                text: $searchText
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .regular))
            .foregroundColor(AppTheme.textPrimary)
            .focused($isSearchFocused)
            .onSubmit {
                guard !isTagSuggestionsPresented else { return }
                openSelectedNote()
            }

            if !searchText.isEmpty {
                Button {
                    withAnimation(AppMotion.quick) {
                        searchText = ""
                        selectedTag = nil
                        lastSyncedSelectedTag = nil
                        dismissedSuggestionsText = nil
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AppTheme.textMuted)
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            } else if !noteStore.tagSummaries.isEmpty {
                Button {
                    dismissedSuggestionsText = nil
                    searchText = "#"
                    isSearchFocused = true
                    DispatchQueue.main.async {
                        isSearchFocused = true
                    }
                } label: {
                    Text("#")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(isHashHintHovered ? AppTheme.accent : AppTheme.textMuted)
                        .frame(width: 20, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(isHashHintHovered ? AppTheme.accentSoft : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(AppMotion.quick) {
                        isHashHintHovered = hovering
                    }
                }
                .help(L10n.text("Search by #tag", zh: "输入 # 按标签搜索", language: lang))
                .transition(.opacity)
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 7)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSearchFocused ? AppTheme.surfaceInputFocused : AppTheme.surfaceInput)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSearchFocused ? AppTheme.accentBorder : Color.clear, lineWidth: 1)
                )
        )
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        searchBarFrame = proxy.frame(in: .global)
                    }
                    .onChange(of: proxy.frame(in: .global)) { _, frame in
                        searchBarFrame = frame
                    }
            }
        )
        .animation(AppMotion.quick, value: isSearchFocused)
        .animation(AppMotion.quick, value: searchText.isEmpty)
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }

    private func commitTagSuggestion(_ tag: String) {
        let updated = QuickOpenSearchService.replacingActiveHashToken(in: searchText, with: tag)
        dismissedSuggestionsText = nil
        if reduceMotion || AppMotion.prefersReducedMotion {
            searchText = updated
        } else {
            withAnimation(AppMotion.quick) {
                searchText = updated
            }
        }
        isSearchFocused = true
    }

    private func dismissTagSuggestions() {
        guard isTagSuggestionsPresented else { return }
        if reduceMotion || AppMotion.prefersReducedMotion {
            dismissedSuggestionsText = searchText
        } else {
            withAnimation(AppMotion.quick) {
                dismissedSuggestionsText = searchText
            }
        }
    }

    private var sidebarBody: some View {
        Group {
            if noteStore.isLoading {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView()
                        .scaleEffect(0.8)
                    Text(L10n.text("Loading notes...", zh: "正在加载笔记...", language: lang))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(AppTheme.textMuted)
                    Spacer()
                }
            } else if noteStore.notes.isEmpty {
                emptyState(
                    icon: "note.text",
                    title: L10n.text("No notes yet", zh: "还没有笔记", language: lang),
                    subtitle: L10n.text("Press ⌘N to create your first note", zh: "按 ⌘N 创建第一篇笔记", language: lang)
                )
            } else if filteredNotes.isEmpty {
                let activeTags = QuickOpenSearchService.hashTagTokens(from: searchText)
                emptyState(
                    icon: "magnifyingglass",
                    title: L10n.text("No matching notes", zh: "没有找到匹配笔记", language: lang),
                    subtitle: activeTags.count == 1 && QuickOpenSearchService.textQueryWithoutTags(from: searchText).isEmpty
                        ? L10n.text("No notes tagged \(activeTags[0])", zh: "没有包含 \(activeTags[0]) 的笔记", language: lang)
                        : L10n.text("Try another keyword or #tag", zh: "换个关键词或 #标签试试", language: lang)
                )
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        if isSearching {
                            ForEach(Array(filteredNotes.enumerated()), id: \.element.id) { index, note in
                                noteRowView(note: note, index: index)
                            }
                        } else {
                            ForEach(groupedSections) { section in
                                Text(section.title)
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(lang == .english ? 0.7 : 0.2)
                                    .foregroundColor(AppTheme.textMuted)
                                    .padding(.horizontal, 12)
                                    .padding(.top, section.id == groupedSections.first?.id ? 4 : 14)
                                    .padding(.bottom, 4)

                                ForEach(section.items, id: \.note.id) { item in
                                    noteRowView(note: item.note, index: item.flatIndex)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
                    .padding(.bottom, 16)
                    .animation(reduceMotion ? nil : AppMotion.standard, value: selectedNote?.id)
                    .animation(reduceMotion ? nil : AppMotion.standard, value: filteredNotes.map(\.id))
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func noteRowView(note: Note, index: Int) -> some View {
        SidebarNoteRow(
            note: note,
            isSelected: selectedNote?.id == note.id,
            isFocused: mode == .drawer && index == selectedIndex,
            isHovered: hoveredNoteId == note.id,
            searchQuery: searchText,
            language: lang,
            selectionNamespace: selectionNamespace
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedNote = note
            if mode == .drawer {
                onClose()
            }
        }
        .onHover { hovering in
            withAnimation(AppMotion.quick) {
                hoveredNoteId = hovering ? note.id : nil
            }
            if hovering {
                selectedIndex = index
            }
        }
        .contextMenu {
            Button {
                Task {
                    await noteStore.togglePin(for: note.id)
                    if selectedNote?.id == note.id {
                        selectedNote = noteStore.getNote(by: note.id)
                    }
                }
            } label: {
                Label(
                    note.isPinned
                        ? L10n.text("Unpin", zh: "取消置顶", language: lang)
                        : L10n.text("Pin to Top", zh: "置顶笔记", language: lang),
                    systemImage: note.isPinned ? "pin.slash" : "pin"
                )
            }

            if let url = noteStore.fileURL(for: note.id) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Label(L10n.text("Reveal in Finder", zh: "在访达中显示", language: lang), systemImage: "folder")
                }

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.path, forType: .string)
                } label: {
                    Label(L10n.text("Copy File Path", zh: "复制文件路径", language: lang), systemImage: "link")
                }
            }

            Divider()

            Button(role: .destructive) {
                Task {
                    let deletingSelected = selectedNote?.id == note.id
                    await noteStore.deleteNote(note)
                    if deletingSelected {
                        selectedNote = noteStore.notes.first
                    }
                }
            } label: {
                Label(L10n.text("Move to Trash", zh: "移到废纸篓", language: lang), systemImage: "trash")
            }
        }
    }

    private struct NoteSection: Identifiable {
        struct Item {
            let note: Note
            let flatIndex: Int
        }

        let id: String
        let title: String
        let items: [Item]
    }

    private var groupedSections: [NoteSection] {
        let calendar = Calendar.current
        let now = Date()
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now

        var pinned: [NoteSection.Item] = []
        var today: [NoteSection.Item] = []
        var thisWeek: [NoteSection.Item] = []
        var earlier: [NoteSection.Item] = []

        for (index, note) in filteredNotes.enumerated() {
            let item = NoteSection.Item(note: note, flatIndex: index)
            if note.isPinned {
                pinned.append(item)
            } else if calendar.isDateInToday(note.updatedAt) {
                today.append(item)
            } else if note.updatedAt >= weekAgo {
                thisWeek.append(item)
            } else {
                earlier.append(item)
            }
        }

        var result: [NoteSection] = []
        if !pinned.isEmpty {
            result.append(NoteSection(id: "pinned", title: L10n.text("PINNED", zh: "置顶", language: lang), items: pinned))
        }
        if !today.isEmpty {
            result.append(NoteSection(id: "today", title: L10n.text("TODAY", zh: "今天", language: lang), items: today))
        }
        if !thisWeek.isEmpty {
            result.append(NoteSection(id: "week", title: L10n.text("THIS WEEK", zh: "本周", language: lang), items: thisWeek))
        }
        if !earlier.isEmpty {
            result.append(NoteSection(id: "earlier", title: L10n.text("EARLIER", zh: "更早", language: lang), items: earlier))
        }
        return result
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 24, weight: .light))
                .foregroundColor(AppTheme.textPlaceholder)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(AppTheme.textSecondary)
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundColor(AppTheme.textMuted)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
    }

    private func runSearchImmediately() {
        pendingSearchWorkItem?.cancel()
        searchGeneration += 1
        let ranked = QuickOpenSearchService.sidebarNotes(
            from: noteStore.searchIndex,
            query: searchText,
            tagFilter: nil
        )
        applySearchResults(ranked)
    }

    private func scheduleSearch() {
        pendingSearchWorkItem?.cancel()

        searchGeneration += 1
        let generation = searchGeneration
        let querySnapshot = searchText
        let indexedSnapshot = noteStore.searchIndex

        let workItem = DispatchWorkItem {
            let ranked = QuickOpenSearchService.sidebarNotes(
                from: indexedSnapshot,
                query: querySnapshot,
                tagFilter: nil
            )

            DispatchQueue.main.async {
                guard generation == searchGeneration else { return }
                applySearchResults(ranked)
            }
        }

        pendingSearchWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.06, execute: workItem)
    }

    private func applySearchResults(_ ranked: [Note]) {
        filteredNotes = ranked

        let hasQuery = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !hasQuery,
           let currentSelected = selectedNote,
           let currentIndex = ranked.firstIndex(where: { $0.id == currentSelected.id }) {
            selectedIndex = currentIndex
            return
        }

        if selectedIndex >= ranked.count {
            selectedIndex = max(0, ranked.count - 1)
        }
    }

    private func openSelectedNote() {
        guard !filteredNotes.isEmpty else { return }
        let safeIndex = min(max(0, selectedIndex), filteredNotes.count - 1)
        selectedNote = filteredNotes[safeIndex]
        if mode == .drawer {
            onClose()
        }
    }

    private func moveSelection(by offset: Int) {
        guard !filteredNotes.isEmpty else { return }
        selectedIndex = min(max(0, selectedIndex + offset), filteredNotes.count - 1)
    }

    private func syncSelectionToCurrentNote() {
        guard let selectedNote,
              let index = filteredNotes.firstIndex(where: { $0.id == selectedNote.id }) else {
            return
        }
        selectedIndex = index
    }

    private func attachKeyMonitor() {
        detachKeyMonitor()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if isTagSuggestionsPresented {
                return event
            }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if !modifiers.isEmpty {
                return event
            }

            switch event.keyCode {
            case 125:
                moveSelection(by: 1)
                return nil
            case 126:
                moveSelection(by: -1)
                return nil
            case 36, 76:
                openSelectedNote()
                return nil
            default:
                return event
            }
        }
    }

    private func detachKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

private struct SidebarHeaderButton: View {
    let icon: String
    let tooltip: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isHovered ? AppTheme.textPrimary : AppTheme.textMuted)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(isHovered ? AppTheme.surfaceHover : Color.clear)
                )
        }
        .buttonStyle(TactileIconButtonStyle())
        .animation(AppMotion.quick, value: isHovered)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

private struct TactileIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(AppMotion.quick, value: configuration.isPressed)
    }
}

private struct SidebarNoteRow: View {
    let note: Note
    let isSelected: Bool
    let isFocused: Bool
    let isHovered: Bool
    let searchQuery: String
    let language: AppLanguage
    let selectionNamespace: Namespace.ID

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                if isSelected {
                    Capsule()
                        .fill(AppTheme.accent)
                        .matchedGeometryEffect(id: "sidebarActiveBar", in: selectionNamespace)
                }
            }
            .frame(width: 2.5, height: 24)
            .padding(.leading, 3.5)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if note.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(AppTheme.accent)
                    }

                    Text(highlightedTitle)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(L10n.relativeShortTime(from: note.updatedAt, language: language))
                        .font(.system(size: 10, weight: .regular))
                        .monospacedDigit()
                        .foregroundColor(AppTheme.textMuted)
                }

                Text(highlightedPreview)
                    .font(.system(size: 11, weight: .regular))
                    .lineLimit(1)

                if !note.combinedTags.isEmpty {
                    let activeHashNeedles = QuickOpenSearchService.hashTagTokens(from: searchQuery)
                        .map { String($0.dropFirst()) }
                    HStack(spacing: 4) {
                        ForEach(note.combinedTags.prefix(3), id: \.self) { tag in
                            let lowerTag = tag.lowercased()
                            let isTagMatched = activeHashNeedles.contains { needle in
                                lowerTag == "#\(needle)" || lowerTag.hasPrefix("#\(needle)") || lowerTag.dropFirst().contains(needle)
                            }
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(isTagMatched ? AppTheme.accent : AppTheme.tagDotColor(for: tag))
                                    .frame(width: 4.5, height: 4.5)
                                Text(tag)
                                    .font(.system(size: 9.5, weight: isTagMatched ? .semibold : .medium))
                                    .foregroundColor(isTagMatched ? AppTheme.accentStrong : AppTheme.textMuted)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.top, 1)
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, 10)
            .padding(.vertical, 8.5)
        }
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(rowBackground)
        )
        .animation(AppMotion.standard, value: isSelected)
        .animation(AppMotion.quick, value: isHovered)
        .animation(AppMotion.quick, value: isFocused)
    }

    private var rowBackground: Color {
        if isSelected {
            return AppTheme.surfaceSelected
        }
        if isHovered || isFocused {
            return AppTheme.surfaceHover
        }
        return Color.clear
    }

    private var noteTitle: String {
        let normalized = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? L10n.text("Untitled", zh: "无标题", language: language) : normalized
    }

    private var emptyPlaceholder: String {
        L10n.text("Empty note", zh: "空白笔记", language: language)
    }

    private var textSearchQuery: String {
        QuickOpenSearchService.textQueryWithoutTags(from: searchQuery)
    }

    private var notePreview: String {
        QuickOpenSearchService.previewSnippet(
            for: note,
            query: textSearchQuery,
            maxLength: 100,
            emptyPlaceholder: emptyPlaceholder
        )
    }

    private var highlightedTitle: AttributedString {
        highlight(text: noteTitle, query: textSearchQuery, baseColor: AppTheme.textPrimary)
    }

    private var highlightedPreview: AttributedString {
        highlight(
            text: notePreview,
            query: textSearchQuery,
            baseColor: notePreview == emptyPlaceholder ? AppTheme.textPlaceholder : AppTheme.textMuted
        )
    }

    private func highlight(text: String, query: String, baseColor: Color) -> AttributedString {
        var attributed = AttributedString(text)
        attributed.foregroundColor = baseColor

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return attributed }

        let lowerText = text.lowercased()
        let lowerQuery = trimmed.lowercased()
        var searchStart = lowerText.startIndex

        while let range = lowerText.range(of: lowerQuery, range: searchStart..<lowerText.endIndex) {
            if let lower = AttributedString.Index(range.lowerBound, within: attributed),
               let upper = AttributedString.Index(range.upperBound, within: attributed) {
                attributed[lower..<upper].foregroundColor = AppTheme.accentStrong
                attributed[lower..<upper].backgroundColor = AppTheme.accentHighlight
            }
            searchStart = range.upperBound
        }

        return attributed
    }
}

@MainActor
private final class TagSuggestionController: ObservableObject {
    @Published var highlightedIndex: Int = 0

    var tags: [TagSummary] = []
    var popoverFrame: CGRect = .zero
    var searchBarFrame: CGRect = .zero
    var onSelect: ((String) -> Void)?
    var onDismiss: (() -> Void)?

    private var keyMonitor: Any?
    private var clickMonitor: Any?

    deinit {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
        }
    }

    func sync(
        tags: [TagSummary],
        searchBarFrame: CGRect,
        onSelect: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.tags = tags
        self.searchBarFrame = searchBarFrame
        self.onSelect = onSelect
        self.onDismiss = onDismiss
        if highlightedIndex >= tags.count {
            highlightedIndex = max(0, tags.count - 1)
        }
    }

    func attachMonitors() {
        detachMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers.contains(.command) || modifiers.contains(.control) || modifiers.contains(.option) {
                return event
            }
            if let textView = NSApp.keyWindow?.firstResponder as? NSTextView, textView.hasMarkedText() {
                return event
            }

            let count = self.tags.count
            switch event.keyCode {
            case 125: // Down
                guard count > 0 else { return event }
                self.highlightedIndex = min(self.highlightedIndex + 1, count - 1)
                return nil
            case 126: // Up
                guard count > 0 else { return event }
                self.highlightedIndex = max(self.highlightedIndex - 1, 0)
                return nil
            case 36, 76, 48: // Return, Enter, Tab
                guard self.tags.indices.contains(self.highlightedIndex) else { return event }
                let chosen = self.tags[self.highlightedIndex].name
                self.onSelect?(chosen)
                return nil
            default:
                return event
            }
        }

        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, !self.popoverFrame.isEmpty else { return event }
            guard event.window is KeyableWindow,
                  let contentHeight = event.window?.contentView?.bounds.height else {
                DispatchQueue.main.async {
                    self.onDismiss?()
                }
                return event
            }
            let clickPoint = CGPoint(
                x: event.locationInWindow.x,
                y: contentHeight - event.locationInWindow.y
            )
            if !self.popoverFrame.contains(clickPoint) && !self.searchBarFrame.contains(clickPoint) {
                DispatchQueue.main.async {
                    self.onDismiss?()
                }
            }
            return event
        }
    }

    func detachMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
    }
}

private struct TagSuggestionsPopover: View {
    @ObservedObject var controller: TagSuggestionController
    let tags: [TagSummary]
    let query: String
    let maxListHeight: CGFloat
    let searchBarFrame: CGRect
    let language: AppLanguage
    let onSelectTag: (String) -> Void
    let onDismiss: () -> Void

    private var listHeight: CGFloat {
        let estimated = CGFloat(tags.count) * 30 + 10
        return min(maxListHeight, max(40, estimated))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(L10n.text("TAGS", zh: "标签", language: language))
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(language == .english ? 0.65 : 0.2)
                    .foregroundColor(AppTheme.textMuted)

                Spacer(minLength: 4)

                Text("\(tags.count)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(AppTheme.textMuted)
            }
            .padding(.horizontal, 10)
            .frame(height: 24)

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            if tags.isEmpty {
                VStack(spacing: 4) {
                    Text(L10n.text("No matching tags", zh: "没有匹配的标签", language: language))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(AppTheme.textMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(tags.enumerated()), id: \.element.id) { index, summary in
                                tagRow(summary: summary, index: index)
                                    .id(summary.id)
                            }
                        }
                        .padding(5)
                        .animation(AppMotion.quick, value: controller.highlightedIndex)
                    }
                    .scrollIndicators(.never)
                    .frame(height: listHeight)
                    .onAppear {
                        scrollToHighlighted(with: proxy, animated: false)
                    }
                    .onChange(of: controller.highlightedIndex) {
                        scrollToHighlighted(with: proxy, animated: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(
            VibrantSurface(
                material: .popover,
                blendingMode: .withinWindow,
                tint: AppTheme.surfaceElevated,
                tintOpacity: 0.94
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(AppTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 20, x: 0, y: 8)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        controller.popoverFrame = proxy.frame(in: .global)
                    }
                    .onChange(of: proxy.frame(in: .global)) { _, frame in
                        controller.popoverFrame = frame
                    }
            }
        )
        .onAppear {
            controller.highlightedIndex = 0
            controller.sync(
                tags: tags,
                searchBarFrame: searchBarFrame,
                onSelect: onSelectTag,
                onDismiss: onDismiss
            )
            controller.attachMonitors()
        }
        .onDisappear {
            controller.detachMonitors()
        }
        .onChange(of: query) {
            controller.highlightedIndex = 0
            controller.sync(
                tags: tags,
                searchBarFrame: searchBarFrame,
                onSelect: onSelectTag,
                onDismiss: onDismiss
            )
        }
        .onChange(of: tags) { _, newTags in
            controller.sync(
                tags: newTags,
                searchBarFrame: searchBarFrame,
                onSelect: onSelectTag,
                onDismiss: onDismiss
            )
        }
        .onChange(of: searchBarFrame) { _, newFrame in
            controller.searchBarFrame = newFrame
        }
    }

    private func tagRow(summary: TagSummary, index: Int) -> some View {
        let isHighlighted = index == controller.highlightedIndex
        return Button {
            onSelectTag(summary.name)
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(AppTheme.tagDotColor(for: summary.name))
                    .frame(width: 5.5, height: 5.5)

                Text(highlightedTagLabel(for: summary.name, isHighlighted: isHighlighted))
                    .font(.system(size: 12, weight: isHighlighted ? .medium : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                Text("\(summary.noteCount)")
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(AppTheme.textMuted)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6.5)
                    .fill(isHighlighted ? AppTheme.surfaceSelected : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                controller.highlightedIndex = index
            }
        }
    }

    private func highlightedTagLabel(for tagName: String, isHighlighted: Bool) -> AttributedString {
        var attributed = AttributedString(tagName)
        attributed.foregroundColor = isHighlighted ? AppTheme.textPrimary : AppTheme.textSecondary

        var needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while needle.hasPrefix("#") {
            needle.removeFirst()
        }
        guard !needle.isEmpty else { return attributed }

        let lowerText = tagName.lowercased()
        if let range = lowerText.range(of: needle),
           let lower = AttributedString.Index(range.lowerBound, within: attributed),
           let upper = AttributedString.Index(range.upperBound, within: attributed) {
            attributed[lower..<upper].foregroundColor = AppTheme.accentStrong
            attributed[lower..<upper].backgroundColor = AppTheme.accentHighlight
        }
        return attributed
    }

    private func scrollToHighlighted(with proxy: ScrollViewProxy, animated: Bool) {
        guard tags.indices.contains(controller.highlightedIndex) else { return }
        let targetID = tags[controller.highlightedIndex].id
        DispatchQueue.main.async {
            if animated && !AppMotion.prefersReducedMotion {
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
            } else {
                proxy.scrollTo(targetID, anchor: .center)
            }
        }
    }
}
