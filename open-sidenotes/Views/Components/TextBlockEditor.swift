import SwiftUI
import AppKit

class SelfSizingTextView: NSView {
    let scrollView: NSScrollView
    let textView: NSTextView

    override init(frame frameRect: NSRect) {
        scrollView = NoteTextView.scrollableTextView()
        textView = scrollView.documentView as! NSTextView
        super.init(frame: frameRect)

        addSubview(scrollView)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        guard let textContainer = textView.textContainer,
              let layoutManager = textView.layoutManager else {
            return NSSize(width: NSView.noIntrinsicMetric, height: 40)
        }

        layoutManager.ensureLayout(for: textContainer)
        let usedRect = layoutManager.usedRect(for: textContainer)
        let inset = textView.textContainerInset
        let contentHeight = usedRect.height + inset.height * 2
        let height = max(ceil(contentHeight), 40)

        return NSSize(width: NSView.noIntrinsicMetric, height: height)
    }
}

struct TextBlockEditor: NSViewRepresentable {
    @Binding var text: String
    let onTextChange: (String) -> Void
    let onDeletePreviousBlock: (() -> Bool)?
    @Binding var showSlashMenu: Bool
    @Binding var slashMenuPosition: CGPoint
    @Binding var slashMenuQuery: String
    @Binding var slashMenuSelectedIndex: Int
    @Binding var selectedSlashCommand: SlashCommand?
    @Binding var selectedLanguage: CodeLanguage?
    @Binding var showLanguageSelector: Bool

    func makeNSView(context: Context) -> SelfSizingTextView {
        let containerView = SelfSizingTextView(frame: .zero)
        let textView = containerView.textView

        textView.isRichText = true
        textView.isEditable = true
        textView.registerForDraggedTypes(textView.registeredDraggedTypes + [.fileURL, .png, .tiff])
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.backgroundColor = .clear
        textView.font = .systemFont(ofSize: 15, weight: .regular)
        textView.textColor = NSColor(red: 0.17, green: 0.17, blue: 0.17, alpha: 1.0)
        textView.textContainerInset = NSSize(width: 0, height: 0)
        textView.delegate = context.coordinator

        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]

        if let textContainer = textView.textContainer {
            textContainer.lineFragmentPadding = 0
            textContainer.widthTracksTextView = true
            textContainer.heightTracksTextView = false
            textContainer.containerSize = NSSize(width: containerView.scrollView.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        }

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 6
        textView.defaultParagraphStyle = paragraphStyle
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: 15, weight: .regular),
            .foregroundColor: NSColor(red: 0.17, green: 0.17, blue: 0.17, alpha: 1.0),
            .paragraphStyle: paragraphStyle
        ]

        containerView.scrollView.borderType = .noBorder
        containerView.scrollView.hasVerticalScroller = false
        containerView.scrollView.hasHorizontalScroller = false
        containerView.scrollView.backgroundColor = .clear
        containerView.scrollView.drawsBackground = false

        context.coordinator.containerView = containerView
        context.coordinator.renderMarkdown(in: textView, text: text)

        return containerView
    }

    func updateNSView(_ containerView: SelfSizingTextView, context: Context) {
        let textView = containerView.textView

        context.coordinator.parent = self
        (textView as? NoteTextView)?.imageStore = NoteImages(directory: FileStorageService.shared.storageDirectory)

        if textView.delegate == nil {
            textView.delegate = context.coordinator
        }

        if textView.string != text && !context.coordinator.isUpdating {
            context.coordinator.renderMarkdown(in: textView, text: text)
        }

        if let command = selectedSlashCommand {
            context.coordinator.insertSlashCommand(in: textView, command: command)
            DispatchQueue.main.async {
                self.selectedSlashCommand = nil
            }
        }

        if let language = selectedLanguage, context.coordinator.lastSelectedLanguage != language {
            context.coordinator.lastSelectedLanguage = language
            context.coordinator.insertCodeBlock(in: textView, language: language)
            DispatchQueue.main.async {
                self.selectedLanguage = nil
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TextBlockEditor
        var isUpdating = false
        var slashCommandRange: NSRange?
        var lastSelectedLanguage: CodeLanguage?
        weak var containerView: SelfSizingTextView?

        init(_ parent: TextBlockEditor) {
            self.parent = parent
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.deleteBackward(_:)) {
                let cursorPosition = textView.selectedRange().location
                if cursorPosition == 0 && textView.string.isEmpty {
                    if let callback = parent.onDeletePreviousBlock, callback() {
                        return true
                    }
                }
            }

            if parent.showSlashMenu {
                switch commandSelector {
                case #selector(NSResponder.moveDown(_:)):
                    let filteredCommands = SlashCommand.filter(by: parent.slashMenuQuery)
                    if !filteredCommands.isEmpty {
                        parent.slashMenuSelectedIndex = (parent.slashMenuSelectedIndex + 1) % filteredCommands.count
                    }
                    return true
                case #selector(NSResponder.moveUp(_:)):
                    let filteredCommands = SlashCommand.filter(by: parent.slashMenuQuery)
                    if !filteredCommands.isEmpty {
                        parent.slashMenuSelectedIndex = (parent.slashMenuSelectedIndex - 1 + filteredCommands.count) % filteredCommands.count
                    }
                    return true
                case #selector(NSResponder.insertNewline(_:)):
                    let filteredCommands = SlashCommand.filter(by: parent.slashMenuQuery)
                    if parent.slashMenuSelectedIndex < filteredCommands.count {
                        insertSlashCommand(in: textView, command: filteredCommands[parent.slashMenuSelectedIndex])
                    }
                    return true
                case #selector(NSResponder.cancelOperation(_:)):
                    closeSlashMenu()
                    return true
                default:
                    break
                }
            }
            return false
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }

            (textView as? NoteTextView)?.refreshPreviews()
            let plainText = textView.string
            let cursorPosition = textView.selectedRange().location

            isUpdating = true
            parent.onTextChange(plainText)
            isUpdating = false

            checkSlashCommand(in: textView, at: cursorPosition)

            containerView?.invalidateIntrinsicContentSize()
        }

        func renderMarkdown(in textView: NSTextView, text: String) {
            let attributedString = MarkdownRenderer.shared.render(text)
            textView.textStorage?.setAttributedString(attributedString)
            (textView as? NoteTextView)?.refreshPreviews()

            containerView?.invalidateIntrinsicContentSize()
        }

        func checkSlashCommand(in textView: NSTextView, at position: Int) {
            let text = textView.string as NSString
            let lineRange = text.lineRange(for: NSRange(location: position, length: 0))
            let lineText = text.substring(with: lineRange).trimmingCharacters(in: .newlines)

            let slashPattern = "^\\s*/[a-z0-9]*$"
            if let regex = try? NSRegularExpression(pattern: slashPattern, options: []),
               regex.firstMatch(in: lineText, range: NSRange(location: 0, length: lineText.count)) != nil {

                if let slashRange = lineText.range(of: "/") {
                    let slashIndex = lineText.distance(from: lineText.startIndex, to: slashRange.lowerBound)
                    let absoluteSlashPos = lineRange.location + slashIndex
                    slashCommandRange = NSRange(location: absoluteSlashPos, length: position - absoluteSlashPos)

                    let query = String(lineText[slashRange.lowerBound...].prefix(position - absoluteSlashPos))
                    parent.slashMenuQuery = query

                    let filteredCommands = SlashCommand.filter(by: query)
                    if filteredCommands.isEmpty {
                        closeSlashMenu()
                        return
                    }
                    parent.slashMenuSelectedIndex = min(parent.slashMenuSelectedIndex, max(0, filteredCommands.count - 1))

                    if let layoutManager = textView.layoutManager,
                       let textContainer = textView.textContainer {
                        let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: position, length: 0), actualCharacterRange: nil)
                        let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)

                        if let window = textView.window {
                            // Anchor slash menu to the caret line's top edge.
                            let textViewPoint = CGPoint(x: rect.minX, y: rect.minY)
                            let windowPoint = textView.convert(textViewPoint, to: nil)
                            let screenPoint = window.convertPoint(toScreen: windowPoint)
                            parent.slashMenuPosition = screenPoint
                        }
                    }

                    parent.showSlashMenu = true
                } else {
                    closeSlashMenu()
                }
            } else {
                closeSlashMenu()
            }
        }

        func insertSlashCommand(in textView: NSTextView, command: SlashCommand) {
            guard let range = slashCommandRange else {
                return
            }

            if command.needsLanguageSelector {
                parent.showSlashMenu = false
                parent.slashMenuQuery = ""
                parent.slashMenuSelectedIndex = 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    self.parent.showLanguageSelector = true
                }
                return
            }

            let resolved = resolveTemplateAndCursorOffset(for: command)
            let template = resolved.template
            let cursorOffset = resolved.cursorOffset

            if textView.shouldChangeText(in: range, replacementString: template) {
                textView.textStorage?.replaceCharacters(in: range, with: template)
                textView.didChangeText()

                let newPosition = range.location + cursorOffset
                textView.setSelectedRange(NSRange(location: newPosition, length: 0))
            }

            closeSlashMenu()
        }

        func insertCodeBlock(in textView: NSTextView, language: CodeLanguage) {
            guard let range = slashCommandRange else {
                return
            }

            let languageId = language.highlightIdentifier
            let template = languageId.isEmpty ? "```\n\n```" : "```\(languageId)\n\n```"

            if textView.shouldChangeText(in: range, replacementString: template) {
                textView.textStorage?.replaceCharacters(in: range, with: template)
                textView.didChangeText()
            }

            slashCommandRange = nil
        }

        private func resolveTemplateAndCursorOffset(for command: SlashCommand) -> (template: String, cursorOffset: Int) {
            var template = command.resolvedTemplate()

            if let cursorMarkerRange = template.range(of: SlashCommand.cursorMarker) {
                let offset = template.distance(from: template.startIndex, to: cursorMarkerRange.lowerBound)
                template.removeSubrange(cursorMarkerRange)
                return (template, offset)
            }

            if let textRange = template.range(of: "text") {
                let offset = template.distance(from: template.startIndex, to: textRange.lowerBound)
                return (template, offset)
            }

            if let urlRange = template.range(of: "url") {
                let offset = template.distance(from: template.startIndex, to: urlRange.lowerBound)
                return (template, offset)
            }

            return (template, template.count)
        }

        func closeSlashMenu() {
            parent.showSlashMenu = false
            parent.slashMenuQuery = ""
            parent.slashMenuSelectedIndex = 0
            slashCommandRange = nil
        }
    }
}
