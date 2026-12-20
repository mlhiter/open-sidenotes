import SwiftUI
import AppKit

struct BlockEditor: View {
    @Binding var content: String
    @State private var blocks: [any ContentBlock] = []
    @State private var showSlashMenu = false
    @State private var slashMenuPosition: CGPoint = .zero
    @State private var slashMenuQuery = ""
    @State private var slashMenuSelectedIndex = 0
    @State private var selectedSlashCommand: SlashCommand?
    @State private var showLanguageSelector = false
    @State private var selectedLanguage: CodeLanguage?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                        blockView(for: block, at: index)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 24)
            }
            .dropDestination(for: URL.self) { urls, _ in
                // Drops in the blank area below the editor append to the note.
                let files = urls.filter(NoteImages.isImageFile)
                guard !files.isEmpty, let last = blocks.last as? TextBlock else { return false }
                do {
                    let images = NoteImages(directory: FileStorageService.shared.storageDirectory)
                    let links = try images.importFiles(files)
                    let separator = last.content.isEmpty || last.content.hasSuffix("\n") ? "" : "\n"
                    updateTextBlock(at: blocks.count - 1, with: last.content + separator + links)
                    return true
                } catch {
                    NSApp.presentError(error)
                    return false
                }
            }

            if showSlashMenu {
                GeometryReader { geometry in
                    let menuOrigin = slashMenuOrigin(in: geometry.size)

                    SlashCommandMenu(
                        commands: SlashCommand.filter(by: slashMenuQuery),
                        selectedIndex: slashMenuSelectedIndex,
                        onSelect: { command in
                            insertCommand(command)
                        }
                    )
                    .offset(x: menuOrigin.x, y: menuOrigin.y)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }
            }

            if showLanguageSelector {
                LanguageSelector(onSelect: { language in
                    insertCodeBlock(language: language)
                })
                .padding(.leading, 48)
                .padding(.top, 72)
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .onAppear {
            parseContent()
        }
        .onChange(of: content) { newValue in
            let shouldUpdate = shouldReparse(newValue)
            if shouldUpdate {
                parseContent()
            }
        }
    }

    @ViewBuilder
    private func blockView(for block: any ContentBlock, at index: Int) -> some View {
        if let textBlock = block as? TextBlock {
            TextBlockEditor(
                text: Binding(
                    get: { textBlock.content },
                    set: { newValue in
                        updateTextBlock(at: index, with: newValue)
                    }
                ),
                onTextChange: { newValue in
                    updateTextBlock(at: index, with: newValue)
                },
                onDeletePreviousBlock: index > 0 ? {
                    deletePreviousBlock(at: index)
                } : nil,
                showSlashMenu: $showSlashMenu,
                slashMenuPosition: $slashMenuPosition,
                slashMenuQuery: $slashMenuQuery,
                slashMenuSelectedIndex: $slashMenuSelectedIndex,
                selectedSlashCommand: $selectedSlashCommand,
                selectedLanguage: $selectedLanguage,
                showLanguageSelector: $showLanguageSelector
            )
        } else if let codeBlock = block as? CodeBlock {
            CodeBlockEditor(
                code: Binding(
                    get: { codeBlock.code },
                    set: { newValue in
                        updateCodeBlock(at: index, with: newValue)
                    }
                ),
                language: codeBlock.language,
                onCodeChange: { newValue in
                    updateCodeBlock(at: index, with: newValue)
                }
            )
        }
    }

    private func parseContent() {
        blocks = BlockParser.parse(content)
    }

    private func shouldReparse(_ newContent: String) -> Bool {
        let hasCodeBlockMarker = newContent.contains("```")
        let currentHasCodeBlock = blocks.contains(where: { $0 is CodeBlock })

        if hasCodeBlockMarker && !currentHasCodeBlock {
            return true
        }

        return false
    }

    private func updateTextBlock(at index: Int, with newValue: String) {
        guard index < blocks.count, blocks[index] is TextBlock else {
            return
        }

        let oldBlockId = blocks[index].id
        let hasCodeBlock = newValue.contains("```")

        blocks[index] = TextBlock(id: oldBlockId, content: newValue)

        if hasCodeBlock {
            saveContent()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                parseContent()
            }
        } else {
            saveContent()
        }
    }

    private func updateCodeBlock(at index: Int, with newValue: String) {
        guard index < blocks.count, let codeBlock = blocks[index] as? CodeBlock else { return }

        let blockId = codeBlock.id
        let language = codeBlock.language

        blocks[index] = CodeBlock(id: blockId, language: language, code: newValue)
        saveContent()
    }

    private func saveContent() {
        content = BlockParser.serialize(blocks)
    }

    private func deletePreviousBlock(at index: Int) -> Bool {
        guard index > 0 && index <= blocks.count else {
            return false
        }

        let previousIndex = index - 1

        blocks.remove(at: previousIndex)
        saveContent()

        return true
    }

    private func insertCommand(_ command: SlashCommand) {
        if command.needsLanguageSelector {
            selectedSlashCommand = nil
            showSlashMenu = false
            withAnimation(.easeInOut(duration: 0.15)) {
                showLanguageSelector = true
            }
        } else {
            showSlashMenu = false
            selectedSlashCommand = command
        }
    }

    private func insertCodeBlock(language: CodeLanguage) {
        withAnimation(.easeInOut(duration: 0.15)) {
            showLanguageSelector = false
        }
        selectedLanguage = language
    }

    private func slashMenuOrigin(in containerSize: CGSize) -> CGPoint {
        let fallback = CGPoint(x: 48, y: 72)
        guard let window = NSApp.keyWindow else { return fallback }

        let menuWidth: CGFloat = 280
        let menuHeight = estimatedSlashMenuHeight()
        let margin: CGFloat = 10

        let screenPoint = NSPoint(x: slashMenuPosition.x, y: slashMenuPosition.y)
        let windowPoint = window.convertPoint(fromScreen: screenPoint)

        // windowPoint is bottom-left based; SwiftUI offset is top-left based.
        let rawX = windowPoint.x
        let rawY = containerSize.height - windowPoint.y

        let maxX = max(margin, containerSize.width - menuWidth - margin)
        let maxY = max(margin, containerSize.height - menuHeight - margin)

        let clampedX = min(max(margin, rawX), maxX)
        let clampedY = min(max(margin, rawY), maxY)

        return CGPoint(x: clampedX, y: clampedY)
    }

    private func estimatedSlashMenuHeight() -> CGFloat {
        let rowHeight: CGFloat = 56
        let maxHeight: CGFloat = 300
        let rowCount = max(1, SlashCommand.filter(by: slashMenuQuery).count)
        return min(maxHeight, CGFloat(rowCount) * rowHeight)
    }
}
