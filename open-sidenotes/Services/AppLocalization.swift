import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    var id: String { rawValue }

    var nativeName: String {
        switch self {
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    var localeIdentifier: String {
        rawValue
    }
}

enum L10n {
    static func text(_ en: String, zh: String, language: AppLanguage = ShortcutSettings.shared.appLanguage) -> String {
        switch language {
        case .english: return en
        case .simplifiedChinese: return zh
        }
    }

    static func relativeShortTime(from date: Date, now: Date = Date(), language: AppLanguage = ShortcutSettings.shared.appLanguage) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch language {
        case .english:
            if seconds < 60 { return "now" }
            if seconds < 3600 { return "\(seconds / 60)m" }
            if seconds < 86400 { return "\(seconds / 3600)h" }
            if seconds < 604800 { return "\(seconds / 86400)d" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMM d"
            return formatter.string(from: date)

        case .simplifiedChinese:
            if seconds < 60 { return "刚刚" }
            if seconds < 3600 { return "\(seconds / 60)分钟前" }
            if seconds < 86400 { return "\(seconds / 3600)小时前" }
            if seconds < 604800 { return "\(seconds / 86400)天前" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "M月d日"
            return formatter.string(from: date)
        }
    }

    static func editedAgo(from date: Date, now: Date = Date(), language: AppLanguage = ShortcutSettings.shared.appLanguage) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch language {
        case .english:
            if seconds < 60 { return "Edited just now" }
            if seconds < 3600 { return "Edited \(seconds / 60)m ago" }
            if seconds < 86400 { return "Edited \(seconds / 3600)h ago" }
            if seconds < 604800 { return "Edited \(seconds / 86400)d ago" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMM d"
            return "Edited \(formatter.string(from: date))"

        case .simplifiedChinese:
            if seconds < 60 { return "刚刚编辑" }
            if seconds < 3600 { return "\(seconds / 60) 分钟前编辑" }
            if seconds < 86400 { return "\(seconds / 3600) 小时前编辑" }
            if seconds < 604800 { return "\(seconds / 86400) 天前编辑" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "M月d日"
            return "\(formatter.string(from: date)) 编辑"
        }
    }

    static func charStats(charCount: Int, language: AppLanguage = ShortcutSettings.shared.appLanguage) -> String {
        switch language {
        case .english:
            let unit = charCount == 1 ? "char" : "chars"
            return "Saved · \(charCount) \(unit)"
        case .simplifiedChinese:
            return "已保存 · \(charCount) 字"
        }
    }

    static func noteCountLabel(_ count: Int, language: AppLanguage = ShortcutSettings.shared.appLanguage) -> String {
        switch language {
        case .english:
            return "\(count) \(count == 1 ? "note" : "notes")"
        case .simplifiedChinese:
            return "\(count) 篇笔记"
        }
    }
}
