import Foundation
import Testing
@testable import open_sidenotes

@MainActor
struct ChangelogTests {
    @Test func bundledChangelogLoadsAndPassesValidation() throws {
        let editions = ChangelogCatalog.load()
        #expect(!editions.isEmpty)
        try ChangelogCatalog.validate(editions: editions)

        let latest = try #require(editions.first)
        #expect(latest.dateLabel(isLatest: true) == "本次更新 · \(latest.formattedDate)")
        #expect(latest.dateLabel(isLatest: false) == latest.formattedDate)

        let earliest = try #require(editions.last)
        #expect(earliest.date == "2025-05-31")
    }

    @Test func storeTracksUnreadStateAndReTriggersOnRevisionBump() throws {
        let suiteName = "open-sidenotes.changelog.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let initialEditions = [
            ChangelogEdition(
                id: "2026-12-21-changelog-module",
                date: "2026-12-21",
                title: "首期",
                changes: [ChangelogChange(kind: "新增", text: "新增更新日志模块")]
            )
        ]

        let firstStore = ChangelogStore(editions: initialEditions, userDefaults: defaults)
        #expect(firstStore.hasUnread)

        firstStore.markLatestAsSeen()
        #expect(!firstStore.hasUnread)

        let reopenedStore = ChangelogStore(editions: initialEditions, userDefaults: defaults)
        #expect(!reopenedStore.hasUnread)

        let bumpedEditions = [
            ChangelogEdition(
                id: "2026-12-21-changelog-module-r2",
                date: "2026-12-21",
                title: "首期",
                changes: [
                    ChangelogChange(kind: "新增", text: "新增更新日志模块"),
                    ChangelogChange(kind: "优化", text: "补充同日修订内容")
                ]
            )
        ]

        let updatedStore = ChangelogStore(editions: bumpedEditions, userDefaults: defaults)
        #expect(updatedStore.hasUnread)
    }

    @Test func validatorRejectsRedatingCopyingRewritingAndStaleReadMarkers() throws {
        let old = ChangelogEdition(
            id: "2026-12-20-r1",
            date: "2026-12-20",
            title: "旧期",
            changes: [ChangelogChange(kind: "新增", text: "旧功能")]
        )
        let next = ChangelogEdition(
            id: "2026-12-21-r1",
            date: "2026-12-21",
            title: "新期",
            changes: [ChangelogChange(kind: "新增", text: "新功能")]
        )

        try ChangelogCatalog.validate(editions: [next, old], baseline: [old])

        let redated = ChangelogEdition(id: next.id, date: next.date, title: old.title, changes: old.changes)
        #expect(throws: ChangelogValidationError.missingHistoricalEdition(date: old.date)) {
            try ChangelogCatalog.validate(editions: [redated], baseline: [old])
        }

        let copied = ChangelogEdition(id: next.id, date: next.date, title: next.title, changes: old.changes)
        #expect(throws: ChangelogValidationError.duplicateChangeText("旧功能")) {
            try ChangelogCatalog.validate(editions: [copied, old], baseline: [old])
        }

        let mutatedOld = ChangelogEdition(
            id: old.id,
            date: old.date,
            title: old.title,
            changes: [ChangelogChange(kind: "新增", text: "改写旧功能")]
        )
        #expect(throws: ChangelogValidationError.modifiedHistoricalContent(date: old.date)) {
            try ChangelogCatalog.validate(editions: [next, mutatedOld], baseline: [old])
        }

        let staleSameDay = ChangelogEdition(
            id: old.id,
            date: old.date,
            title: old.title,
            changes: old.changes + next.changes
        )
        #expect(throws: ChangelogValidationError.staleReadMarker(date: old.date, id: old.id)) {
            try ChangelogCatalog.validate(editions: [staleSameDay], baseline: [old])
        }

        let bumpedSameDay = ChangelogEdition(
            id: "2026-12-20-r2",
            date: old.date,
            title: old.title,
            changes: old.changes + next.changes
        )
        try ChangelogCatalog.validate(editions: [bumpedSameDay], baseline: [old])
    }
}
