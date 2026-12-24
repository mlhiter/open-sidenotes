import AppKit
import SwiftUI

private enum SettingsTab: String, CaseIterable, Identifiable {
    case appearance
    case workspace
    case storage
    case updates

    var id: String { rawValue }

    func title(for language: AppLanguage) -> String {
        switch self {
        case .appearance: return L10n.text("Appearance", zh: "外观与语言", language: language)
        case .workspace: return L10n.text("Workspace", zh: "工作区", language: language)
        case .storage: return L10n.text("Storage", zh: "本地存储", language: language)
        case .updates: return L10n.text("Updates", zh: "更新与日志", language: language)
        }
    }

    var icon: String {
        switch self {
        case .appearance: return "circle.lefthalf.filled"
        case .workspace: return "sidebar.right"
        case .storage: return "folder"
        case .updates: return "arrow.down.circle"
        }
    }
}

struct CustomToggleStyle: ToggleStyle {
    var tintColor: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.label
            Spacer(minLength: 8)

            RoundedRectangle(cornerRadius: 12)
                .fill(configuration.isOn ? tintColor : AppTheme.surfaceMuted)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(configuration.isOn ? Color.clear : AppTheme.borderSubtle, lineWidth: 1)
                )
                .frame(width: 40, height: 22)
                .overlay(
                    Circle()
                        .fill(Color.white)
                        .shadow(color: Color.black.opacity(0.22), radius: 1.5, x: 0, y: 0.5)
                        .padding(2.5)
                        .offset(x: configuration.isOn ? 9 : -9)
                )
                .onTapGesture {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                        configuration.isOn.toggle()
                    }
                }
        }
    }
}

struct CustomSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var tintColor: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(AppTheme.surfaceMuted)
                    .frame(height: 5)

                RoundedRectangle(cornerRadius: 2.5)
                    .fill(tintColor)
                    .frame(width: progress(in: geometry.size.width), height: 5)

                Circle()
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.24), radius: 2.5, x: 0, y: 1)
                    .frame(width: 14, height: 14)
                    .offset(x: progress(in: geometry.size.width) - 7)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                updateValue(in: geometry.size.width, at: gesture.location.x)
                            }
                    )
            }
            .frame(height: 16)
        }
        .frame(height: 16)
    }

    private func progress(in width: CGFloat) -> CGFloat {
        let normalizedValue = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        return CGFloat(normalizedValue) * width
    }

    private func updateValue(in width: CGFloat, at location: CGFloat) {
        let normalizedValue = max(0, min(1, location / width))
        let raw = range.lowerBound + normalizedValue * (range.upperBound - range.lowerBound)
        let stepped = round(raw / step) * step
        value = max(range.lowerBound, min(range.upperBound, stepped))
    }
}

struct SettingsView: View {
    @State private var selectedTab: SettingsTab = .appearance
    @State private var hoveredTab: SettingsTab?
    @State private var currentPath: String
    @State private var showReloadAlert = false
    @Namespace private var settingsTabNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject private var shortcutSettings = ShortcutSettings.shared
    @ObservedObject private var updateService = GitHubUpdateService.shared
    @ObservedObject private var changelogStore = ChangelogStore.shared

    let onPathChanged: () -> Void

    init(onPathChanged: @escaping () -> Void) {
        self.onPathChanged = onPathChanged
        _currentPath = State(initialValue: FileStorageService.shared.storageDirectory.path)
    }

    private var lang: AppLanguage {
        shortcutSettings.appLanguage
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar

            Rectangle()
                .fill(AppTheme.divider)
                .frame(width: 1)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    tabContent
                }
                .id(selectedTab)
                .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 4)))
                .padding(.horizontal, 26)
                .padding(.top, 30)
                .padding(.bottom, 26)
            }
            .scrollIndicators(.never)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.canvasBackground)
            .animation(reduceMotion ? nil : AppMotion.contentSwitch, value: selectedTab)
        }
        .frame(width: 650, height: 492)
        .background(AppTheme.canvasBackground)
        .tint(AppTheme.accent)
        .alert(
            L10n.text("Reload Required", zh: "需要重新加载", language: lang),
            isPresented: $showReloadAlert
        ) {
            Button(L10n.text("Reload Now", zh: "立即重新加载", language: lang), role: .none) {
                onPathChanged()
            }
            Button(L10n.text("Later", zh: "稍后", language: lang), role: .cancel) { }
        } message: {
            Text(L10n.text(
                "Storage location changed. Reload notes to see files from the new location?",
                zh: "存储路径已更改，是否立即重新加载新目录中的笔记？",
                language: lang
            ))
        }
        .sheet(isPresented: $updateService.showUpdateAlert) {
            UpdateAlertView(updateService: updateService)
        }
        .animation(.easeInOut(duration: 0.18), value: shortcutSettings.autoHideOnMouseExit)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.text("Settings", zh: "设置", language: lang))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AppTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.top, 34)
                .padding(.bottom, 10)

            ForEach(SettingsTab.allCases) { tab in
                let isSelected = selectedTab == tab
                let isHovered = hoveredTab == tab
                Button {
                    withAnimation(reduceMotion ? nil : AppMotion.standard) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(isSelected ? AppTheme.accent : (isHovered ? AppTheme.textPrimary : AppTheme.textMuted))
                            .frame(width: 16)

                        Text(tab.title(for: lang))
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundColor(isSelected ? AppTheme.textPrimary : AppTheme.textSecondary)

                        Spacer()

                        if tab == .updates && changelogStore.hasUnread {
                            Circle()
                                .fill(AppTheme.accent)
                                .frame(width: 6, height: 6)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7.5)
                    .background {
                        ZStack {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(AppTheme.surfaceSelected)
                                    .matchedGeometryEffect(id: "settingsSelectedTab", in: settingsTabNamespace)
                            } else if isHovered {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(AppTheme.surfaceHover)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(AppMotion.quick) {
                        hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
                    }
                }
            }

            Spacer()

            Text("v\(updateService.currentVersion)")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundColor(AppTheme.textMuted)
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
        }
        .padding(.horizontal, 8)
        .frame(width: 176)
        .frame(maxHeight: .infinity)
        .background(
            VibrantSurface(
                material: .sidebar,
                blendingMode: .behindWindow,
                tint: AppTheme.sidebarBackground,
                tintOpacity: 0.84
            )
        )
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .appearance:
            appearanceSection
        case .workspace:
            workspaceSection
        case .storage:
            storageSection
        case .updates:
            updatesSection
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader(
                L10n.text("Appearance & Language", zh: "外观与语言", language: lang),
                subtitle: L10n.text(
                    "Warm Paper & Deep Slate Ink low-glare palette",
                    zh: "暖纸浅色与深石板墨低眩光双色主题",
                    language: lang
                )
            )

            HStack(spacing: 10) {
                ForEach(AppAppearanceMode.allCases) { mode in
                    AppearanceOptionCard(
                        mode: mode,
                        language: lang,
                        isSelected: shortcutSettings.appearanceMode == mode
                    ) {
                        shortcutSettings.appearanceMode = mode
                    }
                }
            }

            SettingsGroup {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("Interface Language", zh: "界面语言", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textPrimary)
                        Text(L10n.text(
                            "Switch immediately across panel, menus & changelog",
                            zh: "默认英文，切换后立即生效于全界面与菜单栏",
                            language: lang
                        ))
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.textMuted)
                    }

                    Spacer()

                    Picker("", selection: $shortcutSettings.appLanguage) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.nativeName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 164)
                }

                rowDivider

                Toggle(isOn: $shortcutSettings.showDockIcon) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("Show Dock Icon", zh: "在程序坞显示图标", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textPrimary)
                        Text(L10n.text(
                            "Keep Open Sidenotes visible in the macOS Dock",
                            zh: "关闭后仅保留顶部菜单栏常驻图标",
                            language: lang
                        ))
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.textMuted)
                    }
                }
                .toggleStyle(CustomToggleStyle(tintColor: AppTheme.accent))
            }
        }
    }

    private var workspaceSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader(
                L10n.text("Workspace & Shortcuts", zh: "工作区与快捷键", language: lang),
                subtitle: L10n.text(
                    "Docking side, responsive split width, auto-hide and hotkey",
                    zh: "停靠边缘、宽窄自适应双栏、自动隐藏与全局热键",
                    language: lang
                )
            )

            SettingsGroup {
                HStack {
                    Text(L10n.text("Dock Side", zh: "停靠边缘", language: lang))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AppTheme.textPrimary)

                    Spacer()

                    Picker("", selection: $shortcutSettings.dockSide) {
                        ForEach(EdgeDockSide.allCases) { side in
                            Text(side.localizedName(for: lang)).tag(side)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }

                rowDivider

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.text("Panel Width", zh: "面板宽度", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textPrimary)

                        Spacer()

                        let modeName = shortcutSettings.panelWidth >= ShortcutSettings.splitViewThreshold
                            ? L10n.text("Split View", zh: "双栏模式", language: lang)
                            : L10n.text("Compact", zh: "窄栏模式", language: lang)
                        Text("\(Int(shortcutSettings.panelWidth)) px · \(modeName)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundColor(AppTheme.accent)
                    }

                    HStack(spacing: 6) {
                        widthPresetButton(L10n.text("Compact", zh: "紧凑", language: lang), width: 440)
                        widthPresetButton(L10n.text("Split", zh: "双栏", language: lang), width: 780)
                        widthPresetButton(L10n.text("Wide", zh: "宽屏", language: lang), width: 920)
                    }

                    Text(L10n.text(
                        "Drag the inner panel edge to resize freely; ≥ \(Int(ShortcutSettings.splitViewThreshold)) px expands to two-column split view.",
                        zh: "拖动面板内侧边缘可自由调整宽度；≥ \(Int(ShortcutSettings.splitViewThreshold)) px 自动展开双栏视图。",
                        language: lang
                    ))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textMuted)
                }

                rowDivider

                Toggle(isOn: $shortcutSettings.edgeActivationEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("Open when mouse hits screen edge", zh: "鼠标贴近屏幕边缘时自动呼出", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textPrimary)
                        Text(L10n.text(
                            "Outer edges only; shared multi-display seams are ignored",
                            zh: "仅响应外侧物理边缘，自动忽略多屏拼接处以防误触",
                            language: lang
                        ))
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.textMuted)
                    }
                }
                .toggleStyle(CustomToggleStyle(tintColor: AppTheme.accent))

                rowDivider

                Toggle(isOn: $shortcutSettings.autoHideOnMouseExit) {
                    Text(L10n.text("Auto-hide when mouse exits", zh: "鼠标移出面板后自动隐藏", language: lang))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AppTheme.textPrimary)
                }
                .toggleStyle(CustomToggleStyle(tintColor: AppTheme.accent))

                if shortcutSettings.autoHideOnMouseExit {
                    VStack(spacing: 6) {
                        HStack {
                            Text(L10n.text("Hide Delay", zh: "隐藏延迟", language: lang))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(AppTheme.textSecondary)

                            Spacer()

                            Text(String(format: "%.1f s", shortcutSettings.hideDelay))
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(AppTheme.accent)
                        }

                        CustomSlider(
                            value: $shortcutSettings.hideDelay,
                            range: 0.0...3.0,
                            step: 0.1,
                            tintColor: AppTheme.accent
                        )
                    }
                    .padding(.top, 4)
                }
            }

            SettingsGroup {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("Toggle Window", zh: "呼出 / 隐藏热键", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textPrimary)
                        Text(L10n.text("Global shortcut to show or hide panel", zh: "在任意应用与桌面空间呼出侧边栏", language: lang))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textMuted)
                    }

                    Spacer()

                    ShortcutRecorderView(shortcut: $shortcutSettings.toggleWindowShortcut)
                        .frame(width: 150)
                }
            }
        }
    }

    private var storageSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader(
                L10n.text("Storage", zh: "本地存储", language: lang),
                subtitle: L10n.text(
                    "Local Markdown files folder with automatic external live-sync",
                    zh: "纯本地 Markdown 文件夹，支持外部编辑器实时双向同步",
                    language: lang
                )
            )

            SettingsGroup {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.text("Notes Folder", zh: "笔记存储目录", language: lang))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(AppTheme.textSecondary)

                    Text(currentPath)
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(3)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(AppTheme.surfaceInput)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(AppTheme.borderSubtle, lineWidth: 1)
                                )
                        )

                    HStack(spacing: 8) {
                        SettingsPrimaryButton(title: L10n.text("Choose Folder", zh: "选择目录", language: lang)) {
                            selectFolder()
                        }

                        SettingsGhostButton(title: L10n.text("Reset Default", zh: "恢复默认", language: lang)) {
                            resetToDefault()
                        }
                    }

                    Text(L10n.text(
                        "Plain .md files with YAML front matter — edits from Logseq, Obsidian, VS Code, or CLI sync live.",
                        zh: "每篇笔记均为带 YAML Front Matter 的普通 .md 文件，兼容 Logseq、Obsidian、VS Code 与 Git。",
                        language: lang
                    ))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textMuted)
                }
            }
        }
    }

    private var updatesSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader(
                L10n.text("Updates & Changelog", zh: "更新与日志", language: lang),
                subtitle: L10n.text("Release checks via GitHub Releases", zh: "通过 GitHub Releases 检查与下载新版本", language: lang)
            )

            SettingsGroup {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Open Sidenotes v\(updateService.currentVersion)")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(AppTheme.textPrimary)

                            if let latest = updateService.latestVersion {
                                Text(updateService.hasNewVersion()
                                    ? L10n.text("v\(latest) available", zh: "发现新版本 v\(latest)", language: lang)
                                    : L10n.text("Up to date (v\(latest))", zh: "已是最新版本 (v\(latest))", language: lang))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(updateService.hasNewVersion() ? AppTheme.accent : AppTheme.textMuted)
                            } else {
                                Text(L10n.text("Automatic update check: Daily", zh: "自动检查更新：每日一次", language: lang))
                                    .font(.system(size: 11.5))
                                    .foregroundColor(AppTheme.textMuted)
                            }
                        }

                        Spacer()
                    }

                    if let error = updateService.checkError {
                        Text(error)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(AppTheme.danger)
                    }

                    HStack(spacing: 8) {
                        SettingsPrimaryButton(
                            title: updateService.isChecking
                                ? L10n.text("Checking...", zh: "正在检查...", language: lang)
                                : L10n.text("Check for Updates", zh: "检查更新", language: lang),
                            isDisabled: updateService.isChecking
                        ) {
                            Task {
                                await updateService.checkForUpdates(silent: false)
                            }
                        }

                        SettingsGhostButton(
                            title: L10n.text("Changelog", zh: "更新日志", language: lang),
                            showUnreadDot: changelogStore.hasUnread
                        ) {
                            NotificationCenter.default.post(name: .openChangelogWindow, object: nil)
                        }
                    }
                }
            }
        }
    }

    private func widthPresetButton(_ label: String, width: Double) -> some View {
        let isActive = abs(shortcutSettings.panelWidth - width) < 20
        return Button {
            shortcutSettings.panelWidth = width
            NotificationCenter.default.post(name: .windowBehaviorChanged, object: nil)
        } label: {
            Text("\(label) \(Int(width))")
                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                .foregroundColor(isActive ? AppTheme.accent : AppTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(isActive ? AppTheme.accentSoft : AppTheme.surfaceInput)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(isActive ? AppTheme.accentBorder : AppTheme.borderSubtle, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(AppTheme.textPrimary)

            Text(subtitle)
                .font(.system(size: 12))
                .foregroundColor(AppTheme.textMuted)
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(AppTheme.divider)
            .frame(height: 1)
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = L10n.text("Select a folder to store your notes", zh: "选择用于保存笔记的文件夹", language: lang)
        panel.prompt = L10n.text("Select", zh: "选择", language: lang)

        if panel.runModal() == .OK, let url = panel.url {
            currentPath = url.path
            FileStorageService.shared.storageDirectory = url
            showReloadAlert = true
        }
    }

    private func resetToDefault() {
        let defaultPath = Constants.defaultNotesDirectory()
        currentPath = defaultPath.path
        FileStorageService.shared.storageDirectory = defaultPath
        showReloadAlert = true
    }
}

private struct AppearanceOptionCard: View {
    let mode: AppAppearanceMode
    let language: AppLanguage
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                previewSwatch
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(isSelected ? AppTheme.accent : AppTheme.borderSubtle, lineWidth: isSelected ? 1.5 : 1)
                    )

                Text(mode.localizedName(for: language))
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? AppTheme.accentSoft.opacity(0.7) : AppTheme.surfaceSecondary)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelected ? AppTheme.accentBorder : AppTheme.borderSubtle, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var previewSwatch: some View {
        switch mode {
        case .light:
            miniMockup(sidebar: Color(hex: "F4F1EB"), canvas: Color(hex: "FCFBF9"), line: Color(hex: "1E1D1B"), accent: Color(hex: "0F766E"))
        case .dark:
            miniMockup(sidebar: Color(hex: "13171D"), canvas: Color(hex: "171B21"), line: Color(hex: "E6E9EF"), accent: Color(hex: "38BDB2"))
        case .system:
            HStack(spacing: 0) {
                miniMockup(sidebar: Color(hex: "F4F1EB"), canvas: Color(hex: "FCFBF9"), line: Color(hex: "1E1D1B"), accent: Color(hex: "0F766E"))
                miniMockup(sidebar: Color(hex: "13171D"), canvas: Color(hex: "171B21"), line: Color(hex: "E6E9EF"), accent: Color(hex: "38BDB2"))
            }
        }
    }

    private func miniMockup(sidebar: Color, canvas: Color, line: Color, accent: Color) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5).fill(accent).frame(width: 14, height: 3)
                RoundedRectangle(cornerRadius: 1.5).fill(line.opacity(0.25)).frame(width: 18, height: 2.5)
                RoundedRectangle(cornerRadius: 1.5).fill(line.opacity(0.15)).frame(width: 14, height: 2.5)
                Spacer()
            }
            .padding(6)
            .frame(width: 28)
            .background(sidebar)

            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5).fill(line.opacity(0.75)).frame(width: 34, height: 4)
                RoundedRectangle(cornerRadius: 1.5).fill(line.opacity(0.25)).frame(maxWidth: .infinity, maxHeight: 2.5)
                RoundedRectangle(cornerRadius: 1.5).fill(line.opacity(0.20)).frame(width: 44, height: 2.5)
                Spacer()
            }
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(canvas)
        }
    }
}

private struct SettingsGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(AppTheme.surfaceSecondary)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(AppTheme.borderSubtle, lineWidth: 1)
                )
        )
    }
}

private struct SettingsPrimaryButton: View {
    let title: String
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(AppTheme.accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(isDisabled ? AppTheme.accent.opacity(0.5) : AppTheme.accent)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

private struct SettingsGhostButton: View {
    let title: String
    var showUnreadDot: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.textPrimary)

                if showUnreadDot {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(AppTheme.surfaceInput)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(AppTheme.borderSubtle, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
