import AppKit
import SwiftUI

@main
struct open_sidenotesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var windowController: SideNotesWindowController?
    var onboardingWindowController: OnboardingWindowController?
    var settingsWindowController: SettingsWindowController?
    var changelogWindowController: ChangelogWindowController?
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        ShortcutSettings.shared.applyAppearance()
        updateDockIconVisibility()
        setupMenuBar()

        windowController = SideNotesWindowController()

        if let windowController = windowController {
            ShortcutManager.shared.setup(windowController: windowController)
        }

        if !OnboardingManager.hasCompletedOnboarding() {
            showOnboarding()
        } else {
            checkForUpdatesIfNeeded()
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(dockIconSettingChanged),
            name: .dockIconSettingChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenSettings),
            name: .openSettingsWindow,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenChangelog),
            name: .openChangelogWindow,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLanguageChanged),
            name: .languageChanged,
            object: nil
        )
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let action = AppURLAction.parse(url) else { continue }
            windowController?.showWindow()
            Task { @MainActor in
                AppURLActionRouter.shared.dispatch(action)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windowController?.showWindowFromDock()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.post(name: .flushActiveNoteDraft, object: nil)
    }

    private func showOnboarding() {
        onboardingWindowController = OnboardingWindowController { [weak self] in
            OnboardingManager.markOnboardingComplete()
            self?.onboardingWindowController = nil
        }
        onboardingWindowController?.show()
    }

    func showSettings() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                return
            }

            if self.settingsWindowController == nil {
                self.settingsWindowController = SettingsWindowController {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .flushActiveNoteDraft, object: nil)
                        NotificationCenter.default.post(name: .storageDirectoryChanged, object: nil)
                    }
                }
            }
            self.settingsWindowController?.show()
        }
    }

    @objc private func handleOpenSettings() {
        showSettings()
    }

    func showChangelog() {
        Task { @MainActor [weak self] in
            guard let self = self else {
                return
            }

            if self.changelogWindowController == nil {
                self.changelogWindowController = ChangelogWindowController()
            }
            self.changelogWindowController?.show()
        }
    }

    @objc private func handleOpenChangelog() {
        showChangelog()
    }

    @objc private func dockIconSettingChanged() {
        updateDockIconVisibility()
    }

    @objc private func handleLanguageChanged() {
        rebuildStatusMenu()
    }

    private func updateDockIconVisibility() {
        let showDockIcon = ShortcutSettings.shared.showDockIcon
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
    }

    private func checkForUpdatesIfNeeded() {
        Task { @MainActor in
            let updateService = GitHubUpdateService.shared
            if updateService.shouldAutoCheck() {
                await updateService.checkForUpdates(silent: true)
            }
        }
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem?.button {
            if let menuBarIcon = NSImage(named: NSImage.Name("MenuBarIcon")) {
                menuBarIcon.isTemplate = true
                menuBarIcon.size = NSSize(width: 18, height: 18)
                menuBarIcon.accessibilityDescription = "Open Sidenotes"
                button.image = menuBarIcon
            } else {
                button.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "Open Sidenotes")
            }
        }

        rebuildStatusMenu()
    }

    private func rebuildStatusMenu() {
        let lang = ShortcutSettings.shared.appLanguage
        let menu = NSMenu()

        menu.addItem(NSMenuItem(
            title: L10n.text("Toggle Window", zh: "显示 / 隐藏侧边栏", language: lang),
            action: #selector(toggleWindow),
            keyEquivalent: ""
        ))

        menu.addItem(NSMenuItem(
            title: L10n.text("Append Clipboard to Today", zh: "将剪贴板追加到今日笔记", language: lang),
            action: #selector(appendClipboardToToday),
            keyEquivalent: ""
        ))

        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(
            title: L10n.text("Settings...", zh: "设置...", language: lang),
            action: #selector(openSettings),
            keyEquivalent: ","
        ))

        menu.addItem(NSMenuItem(
            title: L10n.text("Changelog...", zh: "更新日志...", language: lang),
            action: #selector(openChangelog),
            keyEquivalent: ""
        ))

        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(
            title: L10n.text("Quit Open Sidenotes", zh: "退出 Open Sidenotes", language: lang),
            action: #selector(quitApp),
            keyEquivalent: "q"
        ))

        statusItem?.menu = menu
    }

    @objc private func toggleWindow() {
        windowController?.toggleWindow()
    }

    @objc private func appendClipboardToToday() {
        let clipboardText = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        windowController?.showWindow()
        Task { @MainActor in
            AppURLActionRouter.shared.dispatch(.daily(append: clipboardText?.isEmpty == false ? clipboardText : nil))
        }
    }

    @objc private func openSettings() {
        showSettings()
    }

    @objc private func openChangelog() {
        showChangelog()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
