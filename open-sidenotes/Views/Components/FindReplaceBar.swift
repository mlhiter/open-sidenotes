import SwiftUI

struct FindReplaceBar: View {
    @Binding var searchText: String
    @Binding var replaceText: String
    @Binding var showReplace: Bool
    var matchCount: Int
    var currentMatch: Int
    var onNext: () -> Void
    var onPrevious: () -> Void
    var onReplace: () -> Void
    var onReplaceAll: () -> Void
    var onClose: () -> Void

    @ObservedObject private var settings = ShortcutSettings.shared
    @FocusState private var isSearchFocused: Bool

    private var lang: AppLanguage {
        settings.appLanguage
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(isSearchFocused ? AppTheme.accent : AppTheme.textMuted)

                    TextField(L10n.text("Find", zh: "查找", language: lang), text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.textPrimary)
                        .focused($isSearchFocused)
                        .onSubmit { onNext() }

                    if !searchText.isEmpty {
                        Text("\(currentMatch)/\(matchCount)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(AppTheme.textMuted)
                    }
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(isSearchFocused ? AppTheme.surfaceInputFocused : AppTheme.surfaceInput)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(isSearchFocused ? AppTheme.accentBorder : AppTheme.borderSubtle, lineWidth: 1)
                        )
                )
                .animation(AppMotion.quick, value: isSearchFocused)

                Button(action: onPrevious) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(FindBarButton())
                .disabled(matchCount == 0)

                Button(action: onNext) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(FindBarButton())
                .disabled(matchCount == 0)

                Button(action: {
                    withAnimation(AppMotion.standard) {
                        showReplace.toggle()
                    }
                }) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(FindBarButton(isActive: showReplace))
                .help(L10n.text("Toggle Replace", zh: "展开或收起替换", language: lang))

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(FindBarButton())
                .help(L10n.text("Close (Esc)", zh: "关闭 (Esc)", language: lang))
            }

            if showReplace {
                HStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.swap")
                            .font(.system(size: 11.5))
                            .foregroundColor(AppTheme.textMuted)

                        TextField(L10n.text("Replace", zh: "替换为", language: lang), text: $replaceText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundColor(AppTheme.textPrimary)
                            .onSubmit { onReplace() }
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(AppTheme.surfaceInput)
                            .overlay(
                                RoundedRectangle(cornerRadius: 7)
                                    .stroke(AppTheme.borderSubtle, lineWidth: 1)
                            )
                    )

                    Button(action: onReplace) {
                        Text(L10n.text("Replace", zh: "替换", language: lang))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(FindBarTextButton())
                    .disabled(matchCount == 0)

                    Button(action: onReplaceAll) {
                        Text(L10n.text("All", zh: "全部", language: lang))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(FindBarTextButton())
                    .disabled(matchCount == 0)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .clipped()
        .background(
            VibrantSurface(
                material: .popover,
                blendingMode: .withinWindow,
                tint: AppTheme.surfaceElevated,
                tintOpacity: 0.90
            )
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)
        }
        .tint(AppTheme.accent)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isSearchFocused = true
            }
        }
    }
}

struct FindBarButton: ButtonStyle {
    var isActive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(isActive ? AppTheme.accent : AppTheme.textSecondary)
            .frame(width: 26, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(configuration.isPressed ? AppTheme.surfaceHover : (isActive ? AppTheme.accentSoft : Color.clear))
            )
            .scaleEffect(configuration.isPressed ? 0.93 : 1.0)
            .animation(AppMotion.quick, value: configuration.isPressed)
            .animation(AppMotion.quick, value: isActive)
    }
}

private struct FindBarTextButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(AppTheme.textPrimary)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(configuration.isPressed ? AppTheme.surfaceHover : AppTheme.surfaceInput)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(AppTheme.borderSubtle, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(AppMotion.quick, value: configuration.isPressed)
    }
}
