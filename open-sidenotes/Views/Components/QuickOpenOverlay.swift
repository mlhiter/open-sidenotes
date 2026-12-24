import AppKit
import SwiftUI

struct QuickOpenOverlay: View {
    let indexedNotes: [QuickOpenSearchService.IndexedNote]
    let recentNoteIDs: [UUID]
    let onSelect: (Note) -> Void
    var onCreateNote: ((String) -> Void)? = nil
    var onOpenDailyNote: (() -> Void)? = nil
    let onDismiss: () -> Void

    @ObservedObject private var settings = ShortcutSettings.shared
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var keyMonitor: Any?
    @State private var searchResults: [Note] = []
    @State private var searchGeneration: Int = 0
    @State private var pendingSearchWorkItem: DispatchWorkItem?
    @State private var isCardVisible: Bool = false
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage {
        settings.appLanguage
    }

    private enum PaletteItem: Identifiable {
        case note(Note)
        case createNote(String)
        case dailyNote

        var id: String {
            switch self {
            case let .note(note): return "note-\(note.id.uuidString)"
            case let .createNote(title): return "create-\(title)"
            case .dailyNote: return "action-daily"
            }
        }
    }

    private var paletteItems: [PaletteItem] {
        var items: [PaletteItem] = searchResults.map { .note($0) }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if onOpenDailyNote != nil {
                items.append(.dailyNote)
            }
            if onCreateNote != nil {
                items.append(.createNote(""))
            }
        } else if onCreateNote != nil {
            let exactMatch = searchResults.contains {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmed) == .orderedSame
            }
            if !exactMatch {
                items.append(.createNote(trimmed))
            }
        }
        return items
    }

    var body: some View {
        GeometryReader { geometry in
            let availableWidth = max(240, geometry.size.width - 32)
            let panelWidth = min(500, availableWidth)
            let listHeight = min(340, max(120, geometry.size.height - 190))

            ZStack {
                AppTheme.scrim
                    .ignoresSafeArea()
                    .onTapGesture {
                        onDismiss()
                    }

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 9) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(AppTheme.accent)

                        TextField(
                            L10n.text("Jump to note or create...", zh: "快速跳转或新建笔记...", language: lang),
                            text: $query
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(AppTheme.textPrimary)
                        .focused($isSearchFocused)

                        if !query.isEmpty {
                            Button {
                                withAnimation(AppMotion.quick) {
                                    query = ""
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(AppTheme.textMuted)
                            }
                            .buttonStyle(.plain)
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        }

                        Text("⌘J")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(AppTheme.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(AppTheme.surfaceInput)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5)
                                            .stroke(AppTheme.borderSubtle, lineWidth: 1)
                                    )
                            )
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    Rectangle()
                        .fill(AppTheme.divider)
                        .frame(height: 1)

                    if paletteItems.isEmpty {
                        VStack(spacing: 8) {
                            Spacer(minLength: 28)
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(size: 22, weight: .light))
                                .foregroundColor(AppTheme.textPlaceholder)
                            Text(L10n.text("No matching notes", zh: "没有找到匹配的笔记", language: lang))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(AppTheme.textMuted)
                            Spacer(minLength: 28)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        ScrollViewReader { proxy in
                            ScrollView(showsIndicators: false) {
                                LazyVStack(spacing: 2) {
                                    ForEach(Array(paletteItems.enumerated()), id: \.element.id) { index, item in
                                        paletteRow(for: item, isSelected: index == selectedIndex)
                                            .id(item.id)
                                            .onHover { hovering in
                                                if hovering {
                                                    selectedIndex = index
                                                }
                                            }
                                    }
                                }
                                .padding(6)
                                .animation(reduceMotion ? nil : AppMotion.quick, value: selectedIndex)
                            }
                            .scrollIndicators(.never)
                            .frame(maxHeight: listHeight)
                            .onChange(of: selectedIndex) {
                                scrollToSelectedItem(with: proxy)
                            }
                        }
                    }

                    Rectangle()
                        .fill(AppTheme.divider)
                        .frame(height: 1)

                    HStack(spacing: 14) {
                        Text(L10n.text("↩ Open", zh: "↩ 打开", language: lang))
                        Text(L10n.text("↑↓ Navigate", zh: "↑↓ 选择", language: lang))
                        Text(L10n.text("Esc Close", zh: "Esc 关闭", language: lang))
                        Spacer()
                        Text(L10n.noteCountLabel(searchResults.count, language: lang))
                            .monospacedDigit()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(AppTheme.textMuted)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .frame(width: panelWidth)
                .background(
                    VibrantSurface(
                        material: .popover,
                        blendingMode: .withinWindow,
                        tint: AppTheme.surfaceElevated,
                        tintOpacity: 0.92
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .overlay(
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(AppTheme.borderStrong, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.28), radius: 32, x: 0, y: 12)
                .padding(.horizontal, 16)
                .scaleEffect((isCardVisible || reduceMotion) ? 1.0 : 0.96)
                .offset(y: (isCardVisible || reduceMotion) ? 0 : -6)
                .opacity(isCardVisible ? 1 : 0)
            }
        }
        .tint(AppTheme.accent)
        .animation(AppMotion.quick, value: query.isEmpty)
        .onAppear {
            query = ""
            selectedIndex = 0
            runSearchImmediately()
            if reduceMotion {
                isCardVisible = true
            } else {
                withAnimation(AppMotion.popover) {
                    isCardVisible = true
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isSearchFocused = true
            }
            attachKeyMonitor()
        }
        .onDisappear {
            pendingSearchWorkItem?.cancel()
            pendingSearchWorkItem = nil
            detachKeyMonitor()
        }
        .onChange(of: query) {
            selectedIndex = 0
            scheduleSearch()
        }
        .onChange(of: indexedNotes.count) {
            runSearchImmediately()
        }
        .onChange(of: recentNoteIDs) {
            scheduleSearch()
        }
    }

    @ViewBuilder
    private func paletteRow(for item: PaletteItem, isSelected: Bool) -> some View {
        switch item {
        case let .note(note):
            QuickOpenRow(
                note: note,
                query: query,
                isSelected: isSelected,
                language: lang,
                onTap: { onSelect(note) }
            )
        case let .createNote(title):
            QuickActionRow(
                icon: "plus.square",
                title: title.isEmpty
                    ? L10n.text("Create New Note", zh: "新建笔记", language: lang)
                    : L10n.text("Create \"\(title)\"", zh: "新建「\(title)」", language: lang),
                shortcut: "⌘N",
                isSelected: isSelected,
                onTap: { onCreateNote?(title) }
            )
        case .dailyNote:
            QuickActionRow(
                icon: "calendar",
                title: L10n.text("Open Today's Daily Note", zh: "打开今日笔记", language: lang),
                shortcut: "⌘D",
                isSelected: isSelected,
                onTap: { onOpenDailyNote?() }
            )
        }
    }

    private func activateSelectedItem() {
        let items = paletteItems
        guard items.indices.contains(selectedIndex) else { return }
        switch items[selectedIndex] {
        case let .note(note):
            onSelect(note)
        case let .createNote(title):
            onCreateNote?(title)
        case .dailyNote:
            onOpenDailyNote?()
        }
    }

    private func runSearchImmediately() {
        pendingSearchWorkItem?.cancel()
        searchGeneration += 1
        let ranked = QuickOpenSearchService.rankedNotes(
            from: indexedNotes,
            query: query,
            recentNoteIDs: recentNoteIDs
        )
        applySearchResults(ranked)
    }

    private func scheduleSearch() {
        pendingSearchWorkItem?.cancel()

        searchGeneration += 1
        let generation = searchGeneration
        let querySnapshot = query
        let recentSnapshot = recentNoteIDs
        let indexedSnapshot = indexedNotes

        let workItem = DispatchWorkItem {
            let ranked = QuickOpenSearchService.rankedNotes(
                from: indexedSnapshot,
                query: querySnapshot,
                recentNoteIDs: recentSnapshot
            )

            DispatchQueue.main.async {
                guard generation == searchGeneration else { return }
                applySearchResults(ranked)
            }
        }

        pendingSearchWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.05, execute: workItem)
    }

    private func applySearchResults(_ ranked: [Note]) {
        searchResults = ranked
        let totalCount = paletteItems.count
        if selectedIndex >= totalCount {
            selectedIndex = max(0, totalCount - 1)
        }
    }

    private func scrollToSelectedItem(with proxy: ScrollViewProxy) {
        let items = paletteItems
        guard items.indices.contains(selectedIndex) else { return }
        let targetID = items[selectedIndex].id
        DispatchQueue.main.async {
            if reduceMotion {
                proxy.scrollTo(targetID, anchor: .center)
            } else {
                withAnimation(AppMotion.quick) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
            }
        }
    }

    private func attachKeyMonitor() {
        detachKeyMonitor()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let count = paletteItems.count
            switch event.keyCode {
            case 125:
                if count > 0 {
                    selectedIndex = min(selectedIndex + 1, count - 1)
                    return nil
                }
            case 126:
                if count > 0 {
                    selectedIndex = max(selectedIndex - 1, 0)
                    return nil
                }
            case 36, 76:
                if count > 0 {
                    activateSelectedItem()
                    return nil
                }
            default:
                break
            }

            return event
        }
    }

    private func detachKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

private struct QuickActionRow: View {
    let icon: String
    let title: String
    let shortcut: String
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(AppTheme.accent)
                    .frame(width: 18)

                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(AppTheme.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(shortcut)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(AppTheme.textMuted)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5)
                            .fill(AppTheme.surfaceInput)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4.5)
                                    .stroke(AppTheme.borderSubtle, lineWidth: 1)
                            )
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? AppTheme.surfaceSelected : Color.clear)
            )
            .animation(AppMotion.quick, value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct QuickOpenRow: View {
    let note: Note
    let query: String
    let isSelected: Bool
    let language: AppLanguage
    let onTap: () -> Void

    private var titleText: String {
        let trimmed = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L10n.text("Untitled", zh: "无标题", language: language) : trimmed
    }

    private var previewText: String {
        QuickOpenSearchService.previewSnippet(
            for: note,
            query: query,
            maxLength: 120,
            emptyPlaceholder: L10n.text("Empty note", zh: "空白笔记", language: language)
        )
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(isSelected ? AppTheme.accent : Color.clear)
                    .frame(width: 2.5)
                    .padding(.vertical, 5)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(alignment: .center, spacing: 6) {
                        if note.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundColor(AppTheme.accent)
                        }

                        Text(titleText)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundColor(AppTheme.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 6)

                        Text(L10n.relativeShortTime(from: note.updatedAt, language: language))
                            .font(.system(size: 10, weight: .regular))
                            .monospacedDigit()
                            .foregroundColor(AppTheme.textMuted)
                    }

                    Text(previewText)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(AppTheme.textMuted)
                        .lineLimit(1)
                }
                .padding(.leading, 8)
                .padding(.trailing, 8)
                .padding(.vertical, 7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? AppTheme.surfaceSelected : Color.clear)
            )
            .animation(AppMotion.quick, value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
