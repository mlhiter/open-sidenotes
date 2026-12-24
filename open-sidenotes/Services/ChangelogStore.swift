import Foundation

@MainActor
final class ChangelogStore: ObservableObject {
    static let shared = ChangelogStore()
    static let seenEditionKey = "open-sidenotes:changelog:seen"

    @Published private(set) var editions: [ChangelogEdition]
    @Published private(set) var lastSeenEditionID: String?

    private let userDefaults: UserDefaults

    init(
        editions: [ChangelogEdition]? = nil,
        userDefaults: UserDefaults = .standard
    ) {
        self.editions = editions ?? ChangelogCatalog.load()
        self.userDefaults = userDefaults
        self.lastSeenEditionID = userDefaults.string(forKey: Self.seenEditionKey)
    }

    var latestEditionID: String? {
        editions.first?.id
    }

    var hasUnread: Bool {
        guard let latestEditionID else { return false }
        return lastSeenEditionID != latestEditionID
    }

    func markLatestAsSeen() {
        guard let latestEditionID else { return }
        lastSeenEditionID = latestEditionID
        userDefaults.set(latestEditionID, forKey: Self.seenEditionKey)
    }
}
