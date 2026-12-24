import Foundation

struct SlashCommand: Identifiable, Equatable {
    let id = UUID()
    let trigger: String
    let title: String
    let description: String
    let template: String
    let icon: String
    let needsLanguageSelector: Bool

    static let cursorMarker = "<|cursor|>"

    static let allCommands: [SlashCommand] = [
        SlashCommand(
            trigger: "h1",
            title: "Heading 1",
            description: "Large section heading",
            template: "# ",
            icon: "textformat.size.larger",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "h2",
            title: "Heading 2",
            description: "Medium section heading",
            template: "## ",
            icon: "textformat.size",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "h3",
            title: "Heading 3",
            description: "Small section heading",
            template: "### ",
            icon: "textformat.size.smaller",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "todo",
            title: "Task List",
            description: "Interactive checkbox item",
            template: "- [ ] ",
            icon: "checkmark.square",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "ul",
            title: "Bullet List",
            description: "Unordered list with indent guides",
            template: "- ",
            icon: "list.bullet",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "ol",
            title: "Numbered List",
            description: "Auto-incrementing ordered list",
            template: "1. ",
            icon: "list.number",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "quote",
            title: "Quote",
            description: "Tinted blockquote callout",
            template: "> \(cursorMarker)",
            icon: "text.quote",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "code",
            title: "Code Block",
            description: "Syntax-highlighted code snippet",
            template: "```\n\n```",
            icon: "chevron.left.forwardslash.chevron.right",
            needsLanguageSelector: true
        ),
        SlashCommand(
            trigger: "table",
            title: "Table",
            description: "Auto-aligning Markdown table",
            template: """
            | Column 1 | Column 2 | Column 3 |
            | -------- | -------- | -------- |
            | \(cursorMarker)        |          |          |
            """,
            icon: "tablecells",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "divider",
            title: "Divider",
            description: "Horizontal section rule",
            template: "---\n\(cursorMarker)",
            icon: "minus",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "date",
            title: "Date",
            description: "Insert today's ISO date",
            template: "",
            icon: "calendar",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "daily",
            title: "Daily Note",
            description: "Priorities, notes & follow-ups",
            template: """
            ## Daily Log — Date: {{date}}

            ### Priorities
            - [ ] \(cursorMarker)

            ### Notes
            - 

            ### Follow-ups
            - [ ] 
            """,
            icon: "sunrise",
            needsLanguageSelector: false
        ),
        SlashCommand(
            trigger: "meeting",
            title: "Meeting Notes",
            description: "Agenda, discussion & action items",
            template: """
            ## Meeting Notes
            - Date: {{date}}
            - Attendees: 
            - Agenda: \(cursorMarker)

            ### Notes
            - 

            ### Action Items
            - [ ] 
            """,
            icon: "person.3",
            needsLanguageSelector: false
        )
    ]

    func localizedTitle(for language: AppLanguage) -> String {
        guard language == .simplifiedChinese else { return title }
        switch trigger {
        case "h1": return "一级标题"
        case "h2": return "二级标题"
        case "h3": return "三级标题"
        case "todo": return "待办任务"
        case "ul": return "无序列表"
        case "ol": return "有序列表"
        case "quote": return "引用块"
        case "code": return "代码块"
        case "table": return "表格"
        case "divider": return "分割线"
        case "date": return "当前日期"
        case "daily": return "每日速记模板"
        case "meeting": return "会议纪要模板"
        default: return title
        }
    }

    func localizedDescription(for language: AppLanguage) -> String {
        guard language == .simplifiedChinese else { return description }
        switch trigger {
        case "h1": return "大号章节标题"
        case "h2": return "中号章节标题"
        case "h3": return "小号章节标题"
        case "todo": return "可点击勾选的待办项"
        case "ul": return "支持嵌套引导线的无序列表"
        case "ol": return "回车自动递增的编号列表"
        case "quote": return "带左侧强调竖线的引用段落"
        case "code": return "带语法高亮与一键复制的代码块"
        case "table": return "支持 Tab 切格对齐的表格"
        case "divider": return "插入水平分割线"
        case "date": return "插入今天的 YYYY-MM-DD 日期"
        case "daily": return "优先级、笔记与跟进事项"
        case "meeting": return "议程、记录与行动项"
        default: return description
        }
    }

    static func filter(by query: String) -> [SlashCommand] {
        if query.isEmpty || query == "/" {
            return allCommands
        }

        let searchTerm = (query.hasPrefix("/") ? String(query.dropFirst()) : query).lowercased()
        return allCommands.filter { command in
            command.trigger.lowercased().hasPrefix(searchTerm) ||
            command.title.lowercased().contains(searchTerm) ||
            command.description.lowercased().contains(searchTerm) ||
            command.localizedTitle(for: .simplifiedChinese).lowercased().contains(searchTerm)
        }
    }

    func resolvedTemplate(referenceDate: Date = Date()) -> String {
        switch trigger {
        case "date":
            return Self.dateFormatter.string(from: referenceDate)
        case "daily", "meeting":
            return template.replacingOccurrences(
                of: "{{date}}",
                with: Self.dateFormatter.string(from: referenceDate)
            )
        default:
            return template
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
