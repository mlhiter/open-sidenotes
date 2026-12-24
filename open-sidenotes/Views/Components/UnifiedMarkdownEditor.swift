import AppKit
import SwiftUI

struct EditorReplaceCommand: Equatable {
    enum Mode: Equatable {
        case replaceCurrent(query: String, replacement: String, matchIndex: Int)
        case replaceAll(query: String, replacement: String)
    }

    let id = UUID()
    let mode: Mode
}

@MainActor
final class EditorActionBridge {
    weak var coordinator: UnifiedMarkdownCoordinator?

    func insertSlashCommand(_ command: SlashCommand) {
        coordinator?.handleSlashCommandSelection(command)
    }

    func insertCodeBlock(language: CodeLanguage) {
        coordinator?.handleCodeBlockLanguageSelection(language)
    }

    func dismissSlashMenu() {
        coordinator?.closeSlashMenu(restoreFocus: true)
    }

    func dismissLanguageSelector() {
        coordinator?.handleLanguageSelectorDismissed()
    }

    func performReplace(_ command: EditorReplaceCommand) {
        coordinator?.handleReplaceCommand(command)
    }

    func toggleTaskOnCurrentLine() {
        coordinator?.handleToggleTask()
    }

    func focusBodyAtStart() {
        coordinator?.focusBodyAtStart()
    }
}

struct UnifiedMarkdownEditor: View {
    @Binding var title: String
    @Binding var content: String
    var noteUpdatedAt: Date? = nil
    var frontMatterTags: [String] = []
    var inlineTags: [String] = []
    var isNotePinned: Bool = false
    var language: AppLanguage = .english
    var searchQuery: String = ""
    var currentMatchIndex: Int = 0
    var horizontalInset: CGFloat = 24
    @Binding var isScrolledPastTitle: Bool
    @Binding var replaceCommand: EditorReplaceCommand?
    @Binding var toggleTaskTrigger: Int
    var onAddTag: (String) -> Void = { _ in }
    var onRemoveTag: (String) -> Void = { _ in }
    var onSelectTag: (String) -> Void = { _ in }

    @State private var actionBridge = EditorActionBridge()
    @State private var showSlashMenu = false
    @State private var slashMenuAnchor: CGPoint = CGPoint(x: 32, y: 56)
    @State private var slashMenuQuery = ""
    @State private var slashMenuSelectedIndex = 0
    @State private var showLanguageSelector = false
    @State private var previewImageURL: URL?

    var body: some View {
        ZStack(alignment: .topLeading) {
            UnifiedMarkdownTextViewRepresentable(
                title: $title,
                text: $content,
                noteUpdatedAt: noteUpdatedAt,
                frontMatterTags: frontMatterTags,
                inlineTags: inlineTags,
                isNotePinned: isNotePinned,
                language: language,
                searchQuery: searchQuery,
                currentMatchIndex: currentMatchIndex,
                horizontalInset: horizontalInset,
                isScrolledPastTitle: $isScrolledPastTitle,
                actionBridge: actionBridge,
                showSlashMenu: $showSlashMenu,
                slashMenuAnchor: $slashMenuAnchor,
                slashMenuQuery: $slashMenuQuery,
                slashMenuSelectedIndex: $slashMenuSelectedIndex,
                showLanguageSelector: $showLanguageSelector,
                onOpenImagePreview: { url in
                    withAnimation(AppMotion.popover) {
                        previewImageURL = url
                    }
                },
                onAddTag: onAddTag,
                onRemoveTag: onRemoveTag,
                onSelectTag: onSelectTag
            )
            .dropDestination(for: URL.self) { urls, _ in
                let files = urls.filter(NoteImages.isImageFile)
                guard !files.isEmpty else { return false }
                do {
                    let images = NoteImages(directory: FileStorageService.shared.storageDirectory)
                    let links = try images.importFiles(files)
                    let separator = content.isEmpty || content.hasSuffix("\n") ? "" : "\n"
                    content += separator + links
                    return true
                } catch {
                    NSApp.presentError(error)
                    return false
                }
            }

            if showSlashMenu {
                GeometryReader { geometry in
                    let menuOrigin = popoverOrigin(
                        in: geometry.size,
                        menuWidth: 280,
                        menuHeight: estimatedSlashMenuHeight()
                    )

                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                actionBridge.dismissSlashMenu()
                            }

                        SlashCommandMenu(
                            commands: SlashCommand.filter(by: slashMenuQuery),
                            selectedIndex: slashMenuSelectedIndex,
                            onSelect: { command in
                                actionBridge.insertSlashCommand(command)
                            }
                        )
                        .offset(x: menuOrigin.x, y: menuOrigin.y)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                    }
                }
            }

            if showLanguageSelector {
                GeometryReader { geometry in
                    let menuOrigin = popoverOrigin(
                        in: geometry.size,
                        menuWidth: 292,
                        menuHeight: 210
                    )

                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(AppMotion.popover) {
                                    showLanguageSelector = false
                                }
                                actionBridge.dismissLanguageSelector()
                            }

                        LanguageSelector(
                            onSelect: { language in
                                withAnimation(AppMotion.popover) {
                                    showLanguageSelector = false
                                }
                                actionBridge.insertCodeBlock(language: language)
                            },
                            onDismiss: {
                                withAnimation(AppMotion.popover) {
                                    showLanguageSelector = false
                                }
                                actionBridge.dismissLanguageSelector()
                            }
                        )
                        .offset(x: menuOrigin.x, y: menuOrigin.y)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                    }
                }
            }

            if let imageURL = previewImageURL {
                ImageLightboxOverlay(
                    imageURL: imageURL,
                    language: language,
                    onClose: {
                        withAnimation(AppMotion.popover) {
                            previewImageURL = nil
                        }
                    }
                )
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .animation(AppMotion.popover, value: showSlashMenu)
        .animation(AppMotion.popover, value: showLanguageSelector)
        .onChange(of: replaceCommand) { _, command in
            guard let command else { return }
            actionBridge.performReplace(command)
            replaceCommand = nil
        }
        .onChange(of: toggleTaskTrigger) { _, _ in
            actionBridge.toggleTaskOnCurrentLine()
        }
        .onChange(of: showSlashMenu) { _, active in
            WorkspaceOverlayCoordinator.shared.setActive(.slashMenu, active: active) {
                actionBridge.dismissSlashMenu()
            }
        }
        .onChange(of: showLanguageSelector) { _, active in
            WorkspaceOverlayCoordinator.shared.setActive(.languageSelector, active: active) {
                withAnimation(AppMotion.popover) {
                    showLanguageSelector = false
                }
                actionBridge.dismissLanguageSelector()
            }
        }
        .onChange(of: previewImageURL) { _, url in
            WorkspaceOverlayCoordinator.shared.setActive(.imagePreview, active: url != nil) {
                withAnimation(AppMotion.popover) {
                    previewImageURL = nil
                }
            }
        }
        .onDisappear {
            WorkspaceOverlayCoordinator.shared.setActive(.slashMenu, active: false)
            WorkspaceOverlayCoordinator.shared.setActive(.languageSelector, active: false)
            WorkspaceOverlayCoordinator.shared.setActive(.imagePreview, active: false)
        }
    }

    private func popoverOrigin(in containerSize: CGSize, menuWidth: CGFloat, menuHeight: CGFloat) -> CGPoint {
        let margin: CGFloat = 10
        let rawX = slashMenuAnchor.x
        let rawY = slashMenuAnchor.y

        let maxX = max(margin, containerSize.width - menuWidth - margin)
        let clampedX = min(max(margin, rawX), maxX)

        let clampedY: CGFloat
        if rawY + menuHeight + margin > containerSize.height {
            let flippedY = rawY - menuHeight - 28
            clampedY = max(margin, min(flippedY, max(margin, containerSize.height - menuHeight - margin)))
        } else {
            clampedY = max(margin, rawY)
        }

        return CGPoint(x: clampedX, y: clampedY)
    }

    private func estimatedSlashMenuHeight() -> CGFloat {
        let rowHeight: CGFloat = 46
        let maxHeight: CGFloat = 292
        let rowCount = max(1, SlashCommand.filter(by: slashMenuQuery).count)
        return min(maxHeight, CGFloat(rowCount) * rowHeight + 12)
    }
}

fileprivate struct DocumentHeaderView: View {
    @Binding var title: String
    let updatedAt: Date?
    let frontMatterTags: [String]
    let inlineTags: [String]
    let isPinned: Bool
    let language: AppLanguage
    let onSubmitTitle: () -> Void
    let onAddTag: (String) -> Void
    let onRemoveTag: (String) -> Void
    let onSelectTag: (String) -> Void

    @State private var isAddingTag = false
    @State private var tagDraft = ""
    @State private var hoveredTag: String?
    @FocusState private var isTagInputFocused: Bool

    private var allTags: [String] {
        Note.normalizeTags(frontMatterTags + inlineTags)
    }

    private func isFrontMatterTag(_ tag: String) -> Bool {
        frontMatterTags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(
                L10n.text("Untitled", zh: "无标题", language: language),
                text: $title
            )
            .font(.system(size: 26, weight: .bold))
            .tracking(-0.45)
            .foregroundColor(AppTheme.textPrimary)
            .textFieldStyle(.plain)
            .onSubmit(onSubmitTitle)

            HStack(spacing: 7) {
                if let updatedAt {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(AppTheme.accent)
                            .frame(width: 5, height: 5)
                        Text(L10n.editedAgo(from: updatedAt, language: language))
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(AppTheme.textMuted)
                    }
                }

                if isPinned {
                    Text("·")
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.textPlaceholder)
                    HStack(spacing: 3) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(L10n.text("Pinned", zh: "已置顶", language: language))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(AppTheme.accent)
                }

                Text("·")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textPlaceholder)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(allTags, id: \.self) { tag in
                            let removable = isFrontMatterTag(tag)
                            let hovered = hoveredTag == tag
                            HStack(spacing: 3) {
                                Button {
                                    onSelectTag(tag)
                                } label: {
                                    Text(tag)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(AppTheme.accent)
                                }
                                .buttonStyle(.plain)

                                if removable && hovered {
                                    Button {
                                        onRemoveTag(tag)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundColor(AppTheme.accent.opacity(0.75))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(AppTheme.accentSoft)
                            )
                            .onHover { isHovering in
                                withAnimation(AppMotion.quick) {
                                    hoveredTag = isHovering ? tag : (hoveredTag == tag ? nil : hoveredTag)
                                }
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        }

                        if isAddingTag {
                            HStack(spacing: 2) {
                                Text("#")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(AppTheme.accent)
                                TextField(
                                    L10n.text("tag", zh: "标签名", language: language),
                                    text: $tagDraft
                                )
                                .textFieldStyle(.plain)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(AppTheme.textPrimary)
                                .frame(width: 68)
                                .focused($isTagInputFocused)
                                .onSubmit {
                                    commitTagDraft()
                                }
                                .onExitCommand {
                                    cancelTagDraft()
                                }
                            }
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(AppTheme.surfaceInputFocused)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5)
                                            .stroke(AppTheme.accentBorder, lineWidth: 1)
                                    )
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .leading)))
                        } else {
                            Button {
                                withAnimation(AppMotion.quick) {
                                    isAddingTag = true
                                }
                                tagDraft = ""
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                                    isTagInputFocused = true
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text(L10n.text("Tag", zh: "标签", language: language))
                                        .font(.system(size: 10.5, weight: .medium))
                                }
                                .foregroundColor(AppTheme.textMuted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(AppTheme.surfaceInput)
                                )
                            }
                            .buttonStyle(.plain)
                            .help(L10n.text("Add tag to note", zh: "为笔记添加标签", language: language))
                            .transition(.opacity)
                        }
                    }
                    .animation(AppMotion.standard, value: allTags)
                    .animation(AppMotion.quick, value: isAddingTag)
                }
                .scrollIndicators(.never)
                .frame(height: 22)

                Spacer(minLength: 0)
            }
            .animation(AppMotion.standard, value: isPinned)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 6)
        .tint(AppTheme.accent)
        .onChange(of: isTagInputFocused) { _, focused in
            if !focused && isAddingTag {
                commitTagDraft()
            }
        }
    }

    private func commitTagDraft() {
        let trimmed = tagDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            onAddTag(trimmed)
        }
        tagDraft = ""
        withAnimation(AppMotion.quick) {
            isAddingTag = false
        }
    }

    private func cancelTagDraft() {
        tagDraft = ""
        withAnimation(AppMotion.quick) {
            isAddingTag = false
        }
    }
}

private struct ImageLightboxOverlay: View {
    let imageURL: URL
    let language: AppLanguage
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCardVisible = false

    var body: some View {
        ZStack {
            AppTheme.scrim
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }

            VStack(spacing: 10) {
                HStack {
                    Text(imageURL.lastPathComponent)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(AppTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([imageURL])
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 6).fill(AppTheme.surfaceInput))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.text("Reveal in Finder", zh: "在访达中显示", language: language))

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 6).fill(AppTheme.surfaceInput))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.text("Close (Esc)", zh: "关闭 (Esc)", language: language))
                }

                if let image = NSImage(contentsOf: imageURL) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 520, maxHeight: 460)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Text(L10n.text("Unable to load image", zh: "无法加载图片", language: language))
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.textMuted)
                        .padding(24)
                }
            }
            .padding(14)
            .background(
                VibrantSurface(
                    material: .popover,
                    blendingMode: .withinWindow,
                    tint: AppTheme.surfaceElevated,
                    tintOpacity: 0.94
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(AppTheme.borderStrong, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.24), radius: 24, x: 0, y: 10)
            .padding(18)
            .scaleEffect((isCardVisible || reduceMotion) ? 1.0 : 0.95)
            .opacity(isCardVisible ? 1 : 0)
            .onAppear {
                if reduceMotion {
                    isCardVisible = true
                } else {
                    withAnimation(AppMotion.popover) {
                        isCardVisible = true
                    }
                }
            }
        }
    }
}

private struct UnifiedMarkdownTextViewRepresentable: NSViewRepresentable {
    @Binding var title: String
    @Binding var text: String
    let noteUpdatedAt: Date?
    let frontMatterTags: [String]
    let inlineTags: [String]
    let isNotePinned: Bool
    let language: AppLanguage
    let searchQuery: String
    let currentMatchIndex: Int
    let horizontalInset: CGFloat
    @Binding var isScrolledPastTitle: Bool
    let actionBridge: EditorActionBridge

    @Binding var showSlashMenu: Bool
    @Binding var slashMenuAnchor: CGPoint
    @Binding var slashMenuQuery: String
    @Binding var slashMenuSelectedIndex: Int
    @Binding var showLanguageSelector: Bool
    let onOpenImagePreview: (URL) -> Void
    let onAddTag: (String) -> Void
    let onRemoveTag: (String) -> Void
    let onSelectTag: (String) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NoteTextView.scrollableTextView()
        let textView = scrollView.documentView as! NoteTextView

        textView.isRichText = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.registerForDraggedTypes(textView.registeredDraggedTypes + [.fileURL, .png, .tiff])
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: horizontalInset, height: 92)
        textView.delegate = context.coordinator
        textView.onOpenImagePreview = onOpenImagePreview
        textView.imageStore = NoteImages(directory: FileStorageService.shared.storageDirectory)
        textView.resetDefaultTypingAttributes()

        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]

        if let textContainer = textView.textContainer {
            textContainer.lineFragmentPadding = 0
            textContainer.widthTracksTextView = true
            textContainer.heightTracksTextView = false
        }

        // Embed the document title & metadata header directly inside NoteTextView so it scrolls 1:1 with the body.
        let headerView = makeHeaderView()
        let headerHost = NSHostingView(rootView: headerView)
        headerHost.translatesAutoresizingMaskIntoConstraints = true
        textView.addSubview(headerHost)
        textView.documentHeaderView = headerHost
        textView.layoutDocumentHeaderIfNeeded()
        context.coordinator.headerHost = headerHost

        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScroller = CustomScroller()
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.contentView.postsBoundsChangedNotifications = true

        context.coordinator.textView = textView
        context.coordinator.observeScroll(of: scrollView.contentView)
        actionBridge.coordinator = context.coordinator
        context.coordinator.loadInitialText(text, into: textView)

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NoteTextView else { return }

        context.coordinator.parent = self
        actionBridge.coordinator = context.coordinator
        textView.onOpenImagePreview = onOpenImagePreview

        context.coordinator.headerHost?.rootView = makeHeaderView()

        if abs(textView.textContainerInset.width - horizontalInset) > 0.5 {
            textView.textContainerInset = NSSize(width: horizontalInset, height: textView.textContainerInset.height)
        }
        textView.layoutDocumentHeaderIfNeeded()

        if context.coordinator.lastLanguage != language {
            context.coordinator.lastLanguage = language
            textView.needsDisplay = true
        }

        let currentDirectory = FileStorageService.shared.storageDirectory
        if textView.imageStore.directory != currentDirectory {
            textView.imageStore = NoteImages(directory: currentDirectory)
        }

        if text != context.coordinator.lastObservedBindingText {
            context.coordinator.lastObservedBindingText = text
            if textView.string != text && !context.coordinator.isUpdatingFromTextView && !textView.hasMarkedText() {
                context.coordinator.loadInitialText(text, into: textView)
            }
        }

        if context.coordinator.lastSearchQuery != searchQuery || context.coordinator.lastSearchMatchIndex != currentMatchIndex {
            context.coordinator.lastSearchQuery = searchQuery
            context.coordinator.lastSearchMatchIndex = currentMatchIndex
            textView.applySearchHighlight(query: searchQuery, currentMatchIndex: currentMatchIndex, scrollToCurrent: true)
        }
    }

    func makeCoordinator() -> UnifiedMarkdownCoordinator {
        UnifiedMarkdownCoordinator(self)
    }

    private func makeHeaderView() -> DocumentHeaderView {
        DocumentHeaderView(
            title: $title,
            updatedAt: noteUpdatedAt,
            frontMatterTags: frontMatterTags,
            inlineTags: inlineTags,
            isPinned: isNotePinned,
            language: language,
            onSubmitTitle: {
                actionBridge.focusBodyAtStart()
            },
            onAddTag: onAddTag,
            onRemoveTag: onRemoveTag,
            onSelectTag: onSelectTag
        )
    }
}

@MainActor
final class UnifiedMarkdownCoordinator: NSObject, NSTextViewDelegate {
    fileprivate var parent: UnifiedMarkdownTextViewRepresentable
    weak var textView: NoteTextView?
    fileprivate weak var headerHost: NSHostingView<DocumentHeaderView>?
    var isUpdatingFromTextView = false
    var lastObservedBindingText: String = ""
    var slashCommandRange: NSRange?
    var lastSearchQuery: String = ""
    var lastSearchMatchIndex: Int = 0
    var lastLanguage: AppLanguage = .english

    private var lastActiveLineRange: NSRange?
    private var pendingStyleWorkItem: DispatchWorkItem?
    private var scrollObserver: NSObjectProtocol?

    fileprivate init(_ parent: UnifiedMarkdownTextViewRepresentable) {
        self.parent = parent
        self.lastObservedBindingText = parent.text
        self.lastLanguage = parent.language
    }

    deinit {
        if let scrollObserver {
            NotificationCenter.default.removeObserver(scrollObserver)
        }
    }

    func observeScroll(of clipView: NSClipView) {
        if let scrollObserver {
            NotificationCenter.default.removeObserver(scrollObserver)
        }
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: clipView,
            queue: .main
        ) { [weak self, weak clipView] _ in
            guard let self, let clipView else { return }
            let scrolled = clipView.bounds.origin.y > 44
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.parent.isScrolledPastTitle != scrolled {
                    self.parent.isScrolledPastTitle = scrolled
                }
            }
        }
    }

    func focusBodyAtStart() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: 0, length: 0))
    }

    func loadInitialText(_ newText: String, into textView: NoteTextView) {
        pendingStyleWorkItem?.cancel()
        isUpdatingFromTextView = true
        lastObservedBindingText = newText
        textView.string = newText
        textView.applyLiveMarkdownStyling(activeLineRange: textView.currentActiveLineRange())
        textView.refreshPreviews()
        textView.undoManager?.removeAllActions()
        isUpdatingFromTextView = false
        lastActiveLineRange = textView.currentActiveLineRange()
        if !lastSearchQuery.isEmpty {
            textView.applySearchHighlight(query: lastSearchQuery, currentMatchIndex: lastSearchMatchIndex, scrollToCurrent: false)
        }
    }

    func textDidChange(_ notification: Notification) {
        guard let textView = notification.object as? NoteTextView else { return }

        if textView.hasMarkedText() {
            return
        }

        let plainText = textView.string
        let cursorPosition = textView.selectedRange().location

        isUpdatingFromTextView = true
        parent.text = plainText
        isUpdatingFromTextView = false

        textView.refreshPreviews()
        if !parent.showLanguageSelector {
            checkSlashCommand(in: textView, at: cursorPosition)
        }
        scheduleLiveStyling(for: textView)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard let textView = notification.object as? NoteTextView,
              !isUpdatingFromTextView,
              !textView.hasMarkedText() else {
            return
        }

        textView.updateTypingAttributesForCurrentSelection()

        let activeLine = textView.currentActiveLineRange()
        if activeLine != lastActiveLineRange {
            lastActiveLineRange = activeLine
            scheduleLiveStyling(for: textView, immediate: true)
        }
    }

    func textDidEndEditing(_ notification: Notification) {
        guard let textView = notification.object as? NoteTextView else { return }
        pendingStyleWorkItem?.cancel()
        lastActiveLineRange = nil
        textView.applyLiveMarkdownStyling(activeLineRange: nil)
    }

    private func scheduleLiveStyling(for textView: NoteTextView, immediate: Bool = false) {
        pendingStyleWorkItem?.cancel()

        let isLargeDocument = (textView.string as NSString).length > 12_000
        let delay: TimeInterval = immediate ? 0 : (isLargeDocument ? 0.12 : 0.025)

        let workItem = DispatchWorkItem { [weak self, weak textView] in
            guard let self, let textView, !textView.hasMarkedText() else { return }
            let activeLine = textView.currentActiveLineRange()
            self.lastActiveLineRange = activeLine
            textView.applyLiveMarkdownStyling(activeLineRange: activeLine)
        }
        pendingStyleWorkItem = workItem
        if delay == 0 {
            workItem.perform()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard let noteTextView = textView as? NoteTextView else { return false }

        if parent.showSlashMenu {
            switch commandSelector {
            case #selector(NSResponder.moveDown(_:)):
                let filtered = SlashCommand.filter(by: parent.slashMenuQuery)
                if !filtered.isEmpty {
                    parent.slashMenuSelectedIndex = (parent.slashMenuSelectedIndex + 1) % filtered.count
                }
                return true
            case #selector(NSResponder.moveUp(_:)):
                let filtered = SlashCommand.filter(by: parent.slashMenuQuery)
                if !filtered.isEmpty {
                    parent.slashMenuSelectedIndex = (parent.slashMenuSelectedIndex - 1 + filtered.count) % filtered.count
                }
                return true
            case #selector(NSResponder.insertNewline(_:)):
                let filtered = SlashCommand.filter(by: parent.slashMenuQuery)
                if parent.slashMenuSelectedIndex < filtered.count {
                    handleSlashCommandSelection(filtered[parent.slashMenuSelectedIndex])
                }
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                closeSlashMenu(restoreFocus: true)
                return true
            default:
                break
            }
        }

        if commandSelector == #selector(NSResponder.insertNewline(_:)), !noteTextView.hasMarkedText() {
            if let edit = MarkdownEditingActions.smartNewlineEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange()
            ) {
                let applied = noteTextView.applyUndoableEdit(edit)
                if applied {
                    scheduleLiveStyling(for: noteTextView, immediate: true)
                }
                return applied
            }
        }

        if commandSelector == #selector(NSResponder.insertTab(_:)), !noteTextView.hasMarkedText() {
            if let edit = MarkdownEditingActions.tableTabEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange(),
                backward: false
            ) ?? MarkdownEditingActions.codeBlockIndentEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange(),
                outdent: false
            ) ?? MarkdownEditingActions.listIndentEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange(),
                outdent: false
            ) {
                let applied = noteTextView.applyUndoableEdit(edit)
                if applied {
                    scheduleLiveStyling(for: noteTextView, immediate: true)
                }
                return applied
            }
        }

        if commandSelector == #selector(NSResponder.insertBacktab(_:)), !noteTextView.hasMarkedText() {
            if let edit = MarkdownEditingActions.tableTabEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange(),
                backward: true
            ) ?? MarkdownEditingActions.codeBlockIndentEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange(),
                outdent: true
            ) ?? MarkdownEditingActions.listIndentEdit(
                in: noteTextView.string,
                selection: noteTextView.selectedRange(),
                outdent: true
            ) {
                let applied = noteTextView.applyUndoableEdit(edit)
                if applied {
                    scheduleLiveStyling(for: noteTextView, immediate: true)
                }
                return applied
            }
        }

        return false
    }

    // MARK: - Direct Action Handlers

    func handleReplaceCommand(_ command: EditorReplaceCommand) {
        guard let textView else { return }
        switch command.mode {
        case let .replaceCurrent(query, replacement, matchIndex):
            let matches = MarkdownEditingActions.findMatches(of: query, in: textView.string)
            guard !matches.isEmpty else { return }
            let safeIndex = min(max(0, matchIndex), matches.count - 1)
            let range = matches[safeIndex]
            let edit = MarkdownEditingActions.TextEdit(
                replacementRange: range,
                replacementText: replacement,
                newSelection: NSRange(location: range.location + (replacement as NSString).length, length: 0)
            )
            textView.applyUndoableEdit(edit)

        case let .replaceAll(query, replacement):
            guard !query.isEmpty else { return }
            let updated = textView.string.replacingOccurrences(of: query, with: replacement, options: .caseInsensitive)
            guard updated != textView.string else { return }
            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            let edit = MarkdownEditingActions.TextEdit(
                replacementRange: fullRange,
                replacementText: updated,
                newSelection: NSRange(location: min(textView.selectedRange().location, (updated as NSString).length), length: 0)
            )
            textView.applyUndoableEdit(edit)
        }
    }

    func handleToggleTask() {
        guard let textView else { return }
        if let edit = MarkdownEditingActions.toggleTaskOnCurrentLine(in: textView.string, selection: textView.selectedRange()) {
            textView.applyUndoableEdit(edit)
            scheduleLiveStyling(for: textView, immediate: true)
        }
    }

    func handleSlashCommandSelection(_ command: SlashCommand) {
        guard let textView else { return }

        if command.needsLanguageSelector {
            parent.showSlashMenu = false
            parent.slashMenuQuery = ""
            parent.slashMenuSelectedIndex = 0
            parent.showLanguageSelector = true
            return
        }

        let range = validSlashReplacementRange(in: textView)
        let resolved = Self.resolveTemplateAndCursorOffset(for: command)
        let edit = MarkdownEditingActions.TextEdit(
            replacementRange: range,
            replacementText: resolved.template,
            newSelection: NSRange(location: range.location + resolved.cursorOffsetUTF16, length: 0)
        )

        closeSlashMenu(restoreFocus: true)
        textView.applyUndoableEdit(edit)
        scheduleLiveStyling(for: textView, immediate: true)
    }

    func handleCodeBlockLanguageSelection(_ language: CodeLanguage) {
        guard let textView else { return }

        let range = validSlashReplacementRange(in: textView)
        let edit = Self.codeBlockEdit(replacing: range, language: language)

        slashCommandRange = nil
        parent.showSlashMenu = false
        parent.showLanguageSelector = false
        textView.window?.makeFirstResponder(textView)
        textView.applyUndoableEdit(edit)
        scheduleLiveStyling(for: textView, immediate: true)
    }

    func handleLanguageSelectorDismissed() {
        slashCommandRange = nil
        if let textView {
            textView.window?.makeFirstResponder(textView)
        }
    }

    static func codeBlockEdit(replacing range: NSRange, language: CodeLanguage) -> MarkdownEditingActions.TextEdit {
        let languageId = language.highlightIdentifier
        let opening = languageId.isEmpty ? "```\n" : "```\(languageId)\n"
        let template = "\(opening)\n```"
        let cursorOffset = (opening as NSString).length

        return MarkdownEditingActions.TextEdit(
            replacementRange: range,
            replacementText: template,
            newSelection: NSRange(location: range.location + cursorOffset, length: 0)
        )
    }

    static func resolveTemplateAndCursorOffset(for command: SlashCommand) -> (template: String, cursorOffsetUTF16: Int) {
        var template = command.resolvedTemplate()

        if let markerRange = template.range(of: SlashCommand.cursorMarker) {
            let offset = template.utf16.distance(from: template.startIndex, to: markerRange.lowerBound)
            template.removeSubrange(markerRange)
            return (template, offset)
        }

        if let textRange = template.range(of: "text") {
            let offset = template.utf16.distance(from: template.startIndex, to: textRange.lowerBound)
            return (template, offset)
        }

        if let urlRange = template.range(of: "url") {
            let offset = template.utf16.distance(from: template.startIndex, to: urlRange.lowerBound)
            return (template, offset)
        }

        return (template, (template as NSString).length)
    }

    // MARK: - Slash Command Detection

    func checkSlashCommand(in textView: NoteTextView, at position: Int) {
        let nsText = textView.string as NSString
        guard position <= nsText.length else {
            closeSlashMenu()
            return
        }

        if MarkdownEditingActions.isInsideFencedCodeBlock(in: textView.string, at: position) {
            closeSlashMenu()
            return
        }

        let lineRange = nsText.lineRange(for: NSRange(location: position, length: 0))
        let lineText = nsText.substring(with: lineRange).trimmingCharacters(in: .newlines)
        let lineUTF16Len = (lineText as NSString).length

        let slashPattern = "^\\s*/[a-z0-9]*$"
        guard let regex = try? NSRegularExpression(pattern: slashPattern, options: []),
              regex.firstMatch(in: lineText, range: NSRange(location: 0, length: lineUTF16Len)) != nil,
              let slashRange = lineText.range(of: "/") else {
            closeSlashMenu()
            return
        }

        let slashUTF16Offset = lineText.utf16.distance(from: lineText.startIndex, to: slashRange.lowerBound)
        let absoluteSlashPos = lineRange.location + slashUTF16Offset
        let queryLen = max(0, position - absoluteSlashPos)
        guard absoluteSlashPos + queryLen <= nsText.length else {
            closeSlashMenu()
            return
        }

        slashCommandRange = NSRange(location: absoluteSlashPos, length: queryLen)
        let query = nsText.substring(with: NSRange(location: absoluteSlashPos, length: queryLen))
        parent.slashMenuQuery = query

        let filtered = SlashCommand.filter(by: query)
        if filtered.isEmpty {
            closeSlashMenu()
            return
        }
        parent.slashMenuSelectedIndex = min(parent.slashMenuSelectedIndex, max(0, filtered.count - 1))

        updatePopoverAnchor(in: textView, at: position)
        parent.showSlashMenu = true
    }

    private func updatePopoverAnchor(in textView: NoteTextView, at position: Int) {
        guard let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let scrollView = textView.enclosingScrollView else {
            return
        }

        let totalLen = (textView.string as NSString).length
        let glyphRect: NSRect
        if totalLen > 0 {
            let anchorCharIndex = min(max(0, position - 1), totalLen - 1)
            let glyphRange = layoutManager.glyphRange(
                forCharacterRange: NSRange(location: anchorCharIndex, length: 1),
                actualCharacterRange: nil
            )
            let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            glyphRect = rect.isEmpty ? layoutManager.extraLineFragmentRect : rect
        } else {
            glyphRect = layoutManager.extraLineFragmentRect
        }

        let pointInTextView = NSPoint(
            x: glyphRect.minX + textView.textContainerOrigin.x,
            y: glyphRect.maxY + textView.textContainerOrigin.y + 4
        )
        let pointInScrollView = scrollView.convert(pointInTextView, from: textView)
        let yFromTop = scrollView.isFlipped ? pointInScrollView.y : (scrollView.bounds.height - pointInScrollView.y)
        parent.slashMenuAnchor = CGPoint(x: pointInScrollView.x, y: yFromTop)
    }

    private func validSlashReplacementRange(in textView: NoteTextView) -> NSRange {
        let totalLength = (textView.string as NSString).length
        if let range = slashCommandRange,
           range.location != NSNotFound,
           range.location >= 0,
           NSMaxRange(range) <= totalLength {
            return range
        }
        return textView.selectedRange()
    }

    func closeSlashMenu(restoreFocus: Bool = false) {
        parent.showSlashMenu = false
        parent.slashMenuQuery = ""
        parent.slashMenuSelectedIndex = 0
        slashCommandRange = nil
        if restoreFocus, let textView {
            textView.window?.makeFirstResponder(textView)
        }
    }
}
