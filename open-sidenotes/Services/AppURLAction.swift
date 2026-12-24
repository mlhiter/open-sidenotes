import Foundation

enum AppURLAction: Equatable {
    case open
    case newNote(title: String?, content: String?)
    case daily(append: String?)
    case openNoteByID(UUID)
    case openNoteByTitle(String)

    static let scheme = "opensidenotes"

    static func parse(_ url: URL) -> AppURLAction? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }

        let host = (components.host ?? "").lowercased()
        let pathPart = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let action = host.isEmpty ? pathPart : host

        let queryItems = components.queryItems ?? []
        func value(_ name: String) -> String? {
            queryItems.first(where: { $0.name.lowercased() == name })?.value
        }

        switch action {
        case "", "open":
            return .open

        case "new":
            let title = value("title")?.trimmingCharacters(in: .whitespacesAndNewlines)
            let content = value("content") ?? value("text")
            return .newNote(
                title: (title?.isEmpty == false) ? title : nil,
                content: content
            )

        case "daily", "today":
            let append = value("append") ?? value("text")
            return .daily(append: (append?.isEmpty == false) ? append : nil)

        case "note":
            if let idStr = value("id"), let uuid = UUID(uuidString: idStr) {
                return .openNoteByID(uuid)
            }
            if let title = value("title")?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                return .openNoteByTitle(title)
            }
            return .open

        default:
            return nil
        }
    }
}

@MainActor
final class AppURLActionRouter: ObservableObject {
    static let shared = AppURLActionRouter()

    @Published var pendingAction: AppURLAction?

    private init() {}

    func dispatch(_ action: AppURLAction) {
        pendingAction = action
        NotificationCenter.default.post(name: .openNoteByURLAction, object: nil)
    }

    func consumePendingAction() -> AppURLAction? {
        defer { pendingAction = nil }
        return pendingAction
    }
}
