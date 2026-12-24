import Foundation

struct ChangelogChange: Codable, Equatable, Hashable, Identifiable {
    let kind: String
    let text: String

    var id: String {
        "\(kind):\(text)"
    }
}

struct ChangelogEdition: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let date: String
    let title: String
    let changes: [ChangelogChange]

    var formattedDate: String {
        date.replacingOccurrences(of: "-", with: ".")
    }

    func dateLabel(isLatest: Bool) -> String {
        isLatest ? "本次更新 · \(formattedDate)" : formattedDate
    }

    func dateLabel(isLatest: Bool, language: AppLanguage) -> String {
        guard isLatest else { return formattedDate }
        switch language {
        case .english:
            return "Latest · \(formattedDate)"
        case .simplifiedChinese:
            return "本次更新 · \(formattedDate)"
        }
    }
}

enum ChangelogValidationError: Error, LocalizedError, Equatable {
    case emptyCatalog
    case invalidDate(String)
    case idDatePrefixMismatch(id: String, date: String)
    case duplicateID(String)
    case outOfOrderDate(previous: String, current: String)
    case emptyTitle(id: String)
    case emptyChanges(id: String)
    case emptyChangeField(id: String)
    case duplicateChangeText(String)
    case missingHistoricalEdition(date: String)
    case modifiedHistoricalID(date: String, expected: String, actual: String)
    case modifiedHistoricalContent(date: String)
    case staleReadMarker(date: String, id: String)

    var errorDescription: String? {
        switch self {
        case .emptyCatalog:
            return "更新日志不能为空"
        case .invalidDate(let date):
            return "日期格式无效：\(date)"
        case .idDatePrefixMismatch(let id, let date):
            return "id 日期前缀必须与期次一致：\(id) vs \(date)"
        case .duplicateID(let id):
            return "期次 id 不得重复：\(id)"
        case .outOfOrderDate(let previous, let current):
            return "日期必须严格倒序且每天一期：\(previous) 不大于 \(current)"
        case .emptyTitle(let id):
            return "期次标题不能为空：\(id)"
        case .emptyChanges(let id):
            return "期次变更列表不能为空：\(id)"
        case .emptyChangeField(let id):
            return "期次变更类型与内容不能为空：\(id)"
        case .duplicateChangeText(let text):
            return "不得把历史内容复制到新一期：\(text)"
        case .missingHistoricalEdition(let date):
            return "历史期 \(date) 不得删除或改日期"
        case .modifiedHistoricalID(let date, let expected, let actual):
            return "历史期 \(date) 的 id 应保留：期望 \(expected)，实际 \(actual)"
        case .modifiedHistoricalContent(let date):
            return "历史期 \(date) 的内容应保留"
        case .staleReadMarker(let date, let id):
            return "当期 \(date) 内容变化必须更新已读标识 id（当前仍为 \(id)）"
        }
    }
}

enum ChangelogCatalog {
    static let resourceName = "changelog"
    static let resourceExtension = "json"

    private final class BundleToken {}

    static func load(from bundle: Bundle? = nil) -> [ChangelogEdition] {
        let candidateBundles = [bundle, Bundle(for: BundleToken.self), Bundle.main].compactMap { $0 }
        for candidate in candidateBundles {
            if let url = candidate.url(forResource: resourceName, withExtension: resourceExtension),
               let data = try? Data(contentsOf: url),
               let editions = try? decode(from: data) {
                return editions
            }
        }
        return []
    }

    static func decode(from data: Data) throws -> [ChangelogEdition] {
        try JSONDecoder().decode([ChangelogEdition].self, from: data)
    }

    static func validate(
        editions: [ChangelogEdition],
        baseline: [ChangelogEdition] = []
    ) throws {
        guard !editions.isEmpty else {
            throw ChangelogValidationError.emptyCatalog
        }

        var seenIDs = Set<String>()
        var seenTexts = Set<String>()

        for (index, edition) in editions.enumerated() {
            guard isValidISODate(edition.date) else {
                throw ChangelogValidationError.invalidDate(edition.date)
            }
            guard edition.id.hasPrefix(edition.date) else {
                throw ChangelogValidationError.idDatePrefixMismatch(id: edition.id, date: edition.date)
            }
            guard seenIDs.insert(edition.id).inserted else {
                throw ChangelogValidationError.duplicateID(edition.id)
            }
            if index > 0 {
                let previousDate = editions[index - 1].date
                guard previousDate > edition.date else {
                    throw ChangelogValidationError.outOfOrderDate(previous: previousDate, current: edition.date)
                }
            }
            guard !edition.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ChangelogValidationError.emptyTitle(id: edition.id)
            }
            guard !edition.changes.isEmpty else {
                throw ChangelogValidationError.emptyChanges(id: edition.id)
            }
            for change in edition.changes {
                guard !change.kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !change.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ChangelogValidationError.emptyChangeField(id: edition.id)
                }
                guard seenTexts.insert(change.text).inserted else {
                    throw ChangelogValidationError.duplicateChangeText(change.text)
                }
            }
        }

        let latestDate = editions[0].date
        for old in baseline {
            guard let current = editions.first(where: { $0.date == old.date }) else {
                throw ChangelogValidationError.missingHistoricalEdition(date: old.date)
            }
            let sameContent = current.title == old.title && current.changes == old.changes
            if old.date < latestDate {
                guard current.id == old.id else {
                    throw ChangelogValidationError.modifiedHistoricalID(
                        date: old.date,
                        expected: old.id,
                        actual: current.id
                    )
                }
                guard sameContent else {
                    throw ChangelogValidationError.modifiedHistoricalContent(date: old.date)
                }
            } else if !sameContent {
                guard current.id != old.id else {
                    throw ChangelogValidationError.staleReadMarker(date: old.date, id: old.id)
                }
            }
        }
    }

    private static func isValidISODate(_ value: String) -> Bool {
        let pattern = #"^\d{4}-\d{2}-\d{2}$"#
        guard value.range(of: pattern, options: .regularExpression) != nil else {
            return false
        }
        guard let parsed = isoDateFormatter.date(from: value) else {
            return false
        }
        return isoDateFormatter.string(from: parsed) == value
    }

    private static let isoDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
