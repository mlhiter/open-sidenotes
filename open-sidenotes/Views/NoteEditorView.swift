import AppKit
import SwiftUI

struct NoteEditorView: View {
    @ObservedObject var noteStore: NoteStore
    @ObservedObject private var settings = ShortcutSettings.shared
    @Binding var selectedNote: Note?
    @Binding var isEditing: Bool
    @Binding var title: String
    @Binding var content: String
    @Binding var showFindBar: Bool
    @Binding var isScrolledPastTitle: Bool
    var onOpenQuickOpen: () -> Void = {}
    var onCreateNote: () -> Void = {}
    var onAddTag: (String) -> Void = { _ in }
    var onRemoveTag: (String) -> Void = { _ in }
    var onSelectTag: (String) -> Void = { _ in }

    @State private var findText = ""
    @State private var replaceText = ""
    @State private var showReplace = false
    @State private var matchRanges: [NSRange] = []
    @State private var currentMatchIndex = 0
    @State private var replaceCommand: EditorReplaceCommand?
    @State private var toggleTaskTrigger = 0
    @State private var isStatPillHovered = false

    private var lang: AppLanguage {
        settings.appLanguage
    }

    private var inlineNoteTags: [String] {
        MarkdownRenderer.extractTags(from: content)
    }

    private var frontMatterNoteTags: [String] {
        selectedNote?.tags ?? []
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                if showFindBar {
                    FindReplaceBar(
                        searchText: $findText,
                        replaceText: $replaceText,
                        showReplace: $showReplace,
                        matchCount: matchRanges.count,
                        currentMatch: matchRanges.isEmpty ? 0 : currentMatchIndex + 1,
                        onNext: { navigateMatch(forward: true) },
                        onPrevious: { navigateMatch(forward: false) },
                        onReplace: { replaceCurrent() },
                        onReplaceAll: { replaceAll() },
                        onClose: { closeFindBar() }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if isEditing || selectedNote == nil {
                    GeometryReader { geometry in
                        let maxReadableWidth: CGFloat = 600
                        let minInset: CGFloat = geometry.size.width >= 480 ? 36 : 26
                        let horizontalInset = max(minInset, floor((geometry.size.width - maxReadableWidth) / 2))

                        NoteSwitchRevealView {
                            UnifiedMarkdownEditor(
                                title: $title,
                                content: $content,
                                noteUpdatedAt: selectedNote?.updatedAt,
                                frontMatterTags: frontMatterNoteTags,
                                inlineTags: inlineNoteTags,
                                isNotePinned: selectedNote?.isPinned ?? false,
                                language: lang,
                                searchQuery: showFindBar ? findText : "",
                                currentMatchIndex: currentMatchIndex,
                                horizontalInset: horizontalInset,
                                isScrolledPastTitle: $isScrolledPastTitle,
                                replaceCommand: $replaceCommand,
                                toggleTaskTrigger: $toggleTaskTrigger,
                                onAddTag: onAddTag,
                                onRemoveTag: onRemoveTag,
                                onSelectTag: onSelectTag
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .id(selectedNote?.id)
                    }
                } else {
                    emptyStateView
                        .transition(.opacity)
                }
            }
            .clipped()
            .animation(AppMotion.contentSwitch, value: isEditing || selectedNote == nil)

            if isEditing && selectedNote != nil {
                floatingStatPill
                    .padding(.trailing, 14)
                    .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.surfacePrimary)
        .onChange(of: findText) {
            updateMatches()
        }
        .onChange(of: content) {
            if showFindBar {
                updateMatches()
            }
        }
        .onChange(of: showFindBar) { _, isOpen in
            WorkspaceOverlayCoordinator.shared.setActive(.findBar, active: isOpen) {
                closeFindBar()
            }
            if isOpen {
                updateMatches()
            }
        }
        .onDisappear {
            WorkspaceOverlayCoordinator.shared.setActive(.findBar, active: false)
        }
        .background(editorShortcuts)
    }

    private var floatingStatPill: some View {
        Button(action: onOpenQuickOpen) {
            HStack(spacing: 6) {
                Circle()
                    .fill(AppTheme.accent)
                    .frame(width: 5, height: 5)
                    .opacity(0.85)

                Text(L10n.charStats(charCount: trimmedCharCount, language: lang))
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(AppTheme.textMuted)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(AppMotion.quick, value: trimmedCharCount)
            }
            .padding(.horizontal, 9.5)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(AppTheme.sidebarBackground.opacity(0.92))
                    .overlay(
                        Capsule()
                            .stroke(AppTheme.borderSubtle, lineWidth: 1)
                    )
            )
            .scaleEffect(isStatPillHovered ? 1.02 : 1.0)
            .opacity(isStatPillHovered ? 1.0 : 0.78)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(AppMotion.quick) {
                isStatPillHovered = hovering
            }
        }
        .help(L10n.text("Quick Open (⌘J)", zh: "快速跳转 (⌘J)", language: lang))
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: "square.and.pencil")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(AppTheme.textPlaceholder)

            Text(L10n.text("No note selected", zh: "未选择笔记", language: lang))
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(AppTheme.textSecondary)

            Button(action: onCreateNote) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                    Text(L10n.text("New Note", zh: "新建笔记", language: lang))
                        .font(.system(size: 12, weight: .medium))
                    Text("⌘N")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(AppTheme.textMuted)
                }
                .foregroundColor(AppTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(AppTheme.surfaceInput)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(AppTheme.borderSubtle, lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var trimmedCharCount: Int {
        content.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    private var editorShortcuts: some View {
        Group {
            Button("") {
                withAnimation(AppMotion.panel) {
                    showFindBar.toggle()
                }
            }
            .keyboardShortcut("f", modifiers: .command)
            .hidden()

            Button("") {
                toggleTaskTrigger &+= 1
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .hidden()
        }
    }

    private func closeFindBar() {
        withAnimation(AppMotion.panel) {
            showFindBar = false
        }
    }

    private func updateMatches() {
        matchRanges = MarkdownEditingActions.findMatches(of: findText, in: content)
        if matchRanges.isEmpty {
            currentMatchIndex = 0
        } else if currentMatchIndex >= matchRanges.count {
            currentMatchIndex = max(0, matchRanges.count - 1)
        }
    }

    private func navigateMatch(forward: Bool) {
        guard !matchRanges.isEmpty else { return }
        if forward {
            currentMatchIndex = (currentMatchIndex + 1) % matchRanges.count
        } else {
            currentMatchIndex = (currentMatchIndex - 1 + matchRanges.count) % matchRanges.count
        }
    }

    private func replaceCurrent() {
        guard !findText.isEmpty, !matchRanges.isEmpty else { return }
        replaceCommand = EditorReplaceCommand(
            mode: .replaceCurrent(query: findText, replacement: replaceText, matchIndex: currentMatchIndex)
        )
    }

    private func replaceAll() {
        guard !findText.isEmpty, !matchRanges.isEmpty else { return }
        replaceCommand = EditorReplaceCommand(
            mode: .replaceAll(query: findText, replacement: replaceText)
        )
    }
}

private struct NoteSwitchRevealView<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed = false
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .opacity(isRevealed ? 1 : 0)
            .offset(y: (isRevealed || reduceMotion) ? 0 : 6)
            .onAppear {
                if reduceMotion {
                    isRevealed = true
                } else {
                    withAnimation(AppMotion.contentSwitch) {
                        isRevealed = true
                    }
                }
            }
    }
}
