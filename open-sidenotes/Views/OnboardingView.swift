import SwiftUI

struct OnboardingView: View {
    @ObservedObject private var settings = ShortcutSettings.shared
    @State private var cursorX: CGFloat = 300
    @State private var panelOffset: CGFloat = 148
    let onClose: () -> Void

    private var lang: AppLanguage {
        settings.appLanguage
    }

    var body: some View {
        ZStack {
            AppTheme.canvasBackground.ignoresSafeArea()

            VStack(spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 68, height: 68)
                    .padding(.top, 38)

                VStack(spacing: 6) {
                    Text(L10n.text("Welcome to Open Sidenotes", zh: "欢迎使用 Open Sidenotes", language: lang))
                        .font(.system(size: 23, weight: .bold))
                        .tracking(-0.3)
                        .foregroundColor(AppTheme.textPrimary)

                    Text(L10n.text(
                        "Slide to the edge of any screen or press ⌘⌃Space\nto summon your calm Markdown scratchpad",
                        zh: "鼠标贴近任意屏幕边缘，或按下 ⌘⌃Space\n随时呼出你的极简 Markdown 侧边笔记",
                        language: lang
                    ))
                    .font(.system(size: 13.5))
                    .foregroundColor(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 13)
                        .fill(AppTheme.surfaceSecondary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 13)
                                .stroke(AppTheme.borderSubtle, lineWidth: 1)
                        )
                        .frame(width: 472, height: 214)

                    ZStack(alignment: .trailing) {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(AppTheme.surfacePrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(AppTheme.borderStrong, lineWidth: 1)
                            )
                            .frame(width: 148, height: 194)
                            .overlay(
                                VStack(alignment: .leading, spacing: 9) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(AppTheme.accent)
                                        .frame(width: 68, height: 8)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(AppTheme.textPlaceholder.opacity(0.45))
                                        .frame(width: 112, height: 6)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(AppTheme.textPlaceholder.opacity(0.32))
                                        .frame(width: 92, height: 6)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(AppTheme.accentSoft)
                                        .frame(width: 104, height: 24)
                                    Spacer()
                                }
                                .padding(14)
                            )
                            .shadow(color: Color.black.opacity(0.14), radius: 12, x: -4, y: 0)
                            .offset(x: panelOffset)
                    }
                    .frame(width: 452, height: 194, alignment: .trailing)
                    .clipped()

                    Image(systemName: "cursorarrow.rays")
                        .font(.system(size: 24))
                        .foregroundColor(AppTheme.textPrimary)
                        .position(x: cursorX, y: 102)
                }
                .padding(.vertical, 6)

                Text(L10n.text(
                    "Drag the inner edge to resize (≥ 680 px enters Split View) · Pin with ⌘⇧P",
                    zh: "拖动内侧边缘可无级调宽（≥ 680 px 进入双栏视图）· ⌘⇧P 固定面板",
                    language: lang
                ))
                .font(.system(size: 11.5))
                .foregroundColor(AppTheme.textMuted)

                Button(action: onClose) {
                    Text(L10n.text("Get Started", zh: "开始使用", language: lang))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(AppTheme.accentForeground)
                        .frame(width: 144)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 9)
                                .fill(AppTheme.accent)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .padding(.bottom, 38)
            }
        }
        .frame(width: 600, height: 550)
        .tint(AppTheme.accent)
        .onAppear {
            startAnimation()
        }
    }

    private func startAnimation() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.easeInOut(duration: 1.9)) {
                cursorX = 492
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
                withAnimation(.easeOut(duration: 0.28)) {
                    panelOffset = 0
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation(.easeIn(duration: 0.28)) {
                        panelOffset = 148
                    }

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            cursorX = 300
                        }

                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            startAnimation()
                        }
                    }
                }
            }
        }
    }
}
