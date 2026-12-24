import SwiftUI

struct ChangelogView: View {
    @ObservedObject var store: ChangelogStore
    @ObservedObject private var settings = ShortcutSettings.shared
    let currentVersion: String

    @MainActor
    init(
        store: ChangelogStore? = nil,
        currentVersion: String? = nil
    ) {
        self.store = store ?? .shared
        self.currentVersion = currentVersion ?? GitHubUpdateService.shared.currentVersion
    }

    private var lang: AppLanguage {
        settings.appLanguage
    }

    var body: some View {
        VStack(spacing: 0) {
            headerSection

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            if store.editions.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(store.editions.enumerated()), id: \.element.id) { index, edition in
                            ChangelogEditionRow(
                                edition: edition,
                                isLatest: index == 0,
                                language: lang
                            )

                            if index < store.editions.count - 1 {
                                Rectangle()
                                    .fill(AppTheme.divider)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
                }
            }
        }
        .background(AppTheme.canvasBackground)
        .tint(AppTheme.accent)
        .frame(minWidth: 460, minHeight: 460)
        .onAppear {
            store.markLatestAsSeen()
        }
    }

    private var headerSection: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("Changelog", zh: "更新日志", language: lang))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AppTheme.textPrimary)

                Text(L10n.text("Open Sidenotes Release History", zh: "Open Sidenotes 迭代记录", language: lang))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(AppTheme.textMuted)
            }

            Spacer(minLength: 8)

            Text("v\(currentVersion)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(AppTheme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(AppTheme.accentSoft)
                )
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 16)
        .background(AppTheme.sidebarBackground)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(AppTheme.textPlaceholder)
            Text(L10n.text("No changelog entries yet", zh: "暂无更新日志", language: lang))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(AppTheme.textMuted)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ChangelogEditionRow: View {
    let edition: ChangelogEdition
    let isLatest: Bool
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if isLatest {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 6, height: 6)
                }

                Text(edition.dateLabel(isLatest: isLatest, language: language))
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(isLatest ? AppTheme.accent : AppTheme.textMuted)

                if isLatest {
                    Text(L10n.text("NEW", zh: "最新", language: language))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(AppTheme.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(AppTheme.accentSoft)
                        )
                }
            }

            Text(edition.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(AppTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(edition.changes) { change in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        ChangelogKindBadge(kind: change.kind, language: language)

                        Text(change.text)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundColor(AppTheme.textSecondary)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding(.vertical, 18)
    }
}

private struct ChangelogKindBadge: View {
    let kind: String
    let language: AppLanguage

    private var displayKind: String {
        guard language == .english else { return kind }
        switch kind {
        case "新增": return "New"
        case "修复": return "Fix"
        case "优化": return "Improved"
        default: return kind
        }
    }

    var body: some View {
        Text(displayKind)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(foregroundColor)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(backgroundColor)
            )
            .fixedSize()
    }

    private var foregroundColor: Color {
        switch kind {
        case "新增":
            return AppTheme.accent
        case "修复":
            return AppTheme.danger
        default:
            return AppTheme.textSecondary
        }
    }

    private var backgroundColor: Color {
        switch kind {
        case "新增":
            return AppTheme.accentSoft
        case "修复":
            return AppTheme.dangerSoft
        default:
            return AppTheme.surfaceMuted
        }
    }
}
