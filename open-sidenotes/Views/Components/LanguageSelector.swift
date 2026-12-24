import AppKit
import SwiftUI

struct LanguageSelector: View {
    let onSelect: (CodeLanguage) -> Void
    var onDismiss: () -> Void = {}
    @State private var selectedIndex: Int = 0
    @State private var eventMonitor: Any?
    @State private var isReady: Bool = false

    private let languages: [CodeLanguage] = [
        .swift, .python,
        .javascript, .typescript,
        .json, .bash,
        .sql, .html,
        .css, .plain
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 5),
        GridItem(.flexible(), spacing: 5)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(languages.enumerated()), id: \.element) { index, language in
                    LanguageOptionRow(
                        language: language,
                        isSelected: index == selectedIndex,
                        onHoverChanged: { hovering in
                            if hovering {
                                selectedIndex = index
                            }
                        },
                        onTap: {
                            onSelect(language)
                        }
                    )
                }
            }
            .padding(7)
        }
        .frame(width: 292)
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
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.isReady = true
                self.eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    self.handleKeyEvent(event)
                }
            }
        }
        .onDisappear {
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
                eventMonitor = nil
            }
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        guard isReady else {
            return event
        }

        switch event.keyCode {
        case 123: // Left
            selectedIndex = max(0, selectedIndex - 1)
            return nil
        case 124: // Right
            selectedIndex = min(languages.count - 1, selectedIndex + 1)
            return nil
        case 125: // Down
            selectedIndex = min(languages.count - 1, selectedIndex + 2)
            return nil
        case 126: // Up
            selectedIndex = max(0, selectedIndex - 2)
            return nil
        case 36, 76: // Return / Enter
            onSelect(languages[selectedIndex])
            return nil
        case 53: // Escape
            onDismiss()
            return nil
        default:
            return event
        }
    }
}

struct LanguageOptionRow: View {
    let language: CodeLanguage
    let isSelected: Bool
    var onHoverChanged: (Bool) -> Void = { _ in }
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Image(systemName: language.icon)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textMuted)
                    .frame(width: 16, height: 16)

                Text(language.displayName)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(AppTheme.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .frame(height: 32)
            .padding(.horizontal, 9)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isSelected ? AppTheme.surfaceSelected : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(isSelected ? AppTheme.accentBorder : Color.clear, lineWidth: 1)
            )
            .animation(AppMotion.quick, value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover(perform: onHoverChanged)
    }
}
