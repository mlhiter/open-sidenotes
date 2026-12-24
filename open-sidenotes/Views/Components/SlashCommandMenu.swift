import SwiftUI

struct SlashCommandMenu: View {
    let commands: [SlashCommand]
    let selectedIndex: Int
    let onSelect: (SlashCommand) -> Void

    private let rowHeight: CGFloat = 46
    private let maxMenuHeight: CGFloat = 292

    var body: some View {
        let contentHeight = CGFloat(commands.count) * rowHeight + 12
        let menuHeight = min(maxMenuHeight, max(rowHeight + 12, contentHeight))

        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(commands.enumerated()), id: \.element.id) { index, command in
                        Button(action: {
                            onSelect(command)
                        }) {
                            SlashCommandRow(
                                command: command,
                                isSelected: index == selectedIndex
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(command.id)
                    }
                }
                .padding(6)
            }
            .scrollIndicators(.never)
            .frame(height: menuHeight)
            .onAppear {
                scrollToSelectedCommand(with: proxy)
            }
            .onChange(of: selectedIndex) {
                scrollToSelectedCommand(with: proxy)
            }
            .onChange(of: commands) {
                scrollToSelectedCommand(with: proxy)
            }
        }
        .frame(width: 280)
        .background(
            VibrantSurface(
                material: .popover,
                blendingMode: .withinWindow,
                tint: AppTheme.surfaceElevated,
                tintOpacity: 0.93
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(AppTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 22, x: 0, y: 8)
    }

    private func scrollToSelectedCommand(with proxy: ScrollViewProxy) {
        guard commands.indices.contains(selectedIndex) else { return }
        let selectedID = commands[selectedIndex].id
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.12)) {
                proxy.scrollTo(selectedID, anchor: .center)
            }
        }
    }
}

struct SlashCommandRow: View {
    let command: SlashCommand
    let isSelected: Bool
    @ObservedObject private var settings = ShortcutSettings.shared

    var body: some View {
        let lang = settings.appLanguage
        HStack(spacing: 10) {
            Image(systemName: command.icon)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textMuted)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isSelected ? AppTheme.accentSoft : AppTheme.surfaceInput)
                )

            VStack(alignment: .leading, spacing: 1.5) {
                Text(command.localizedTitle(for: lang))
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(AppTheme.textPrimary)

                Text(command.localizedDescription(for: lang))
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(AppTheme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text("/\(command.trigger)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(AppTheme.textMuted)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4.5)
                        .fill(AppTheme.surfaceInput)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5)
                                .stroke(AppTheme.borderSubtle, lineWidth: 1)
                        )
                )
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? AppTheme.surfaceSelected : Color.clear)
        )
        .animation(AppMotion.quick, value: isSelected)
    }
}
