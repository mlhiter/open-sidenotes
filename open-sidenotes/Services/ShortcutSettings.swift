import AppKit
import Carbon
import Foundation

struct KeyboardShortcut: Codable, Equatable {
    let keyCode: UInt16
    let modifiers: UInt32

    var description: String {
        var parts: [String] = []

        if modifiers & UInt32(controlKey) != 0 {
            parts.append("⌃")
        }
        if modifiers & UInt32(optionKey) != 0 {
            parts.append("⌥")
        }
        if modifiers & UInt32(shiftKey) != 0 {
            parts.append("⇧")
        }
        if modifiers & UInt32(cmdKey) != 0 {
            parts.append("⌘")
        }

        if let keyString = KeyCodeTranslator.shared.string(for: keyCode) {
            parts.append(keyString)
        }

        return parts.joined()
    }
}

class ShortcutSettings: ObservableObject {
    static let shared = ShortcutSettings()

    static let defaultPanelWidth: Double = 440
    static let minPanelWidth: Double = 340
    static let maxPanelWidth: Double = 1080
    static let splitViewThreshold: Double = 680

    @Published var toggleWindowShortcut: KeyboardShortcut? {
        didSet {
            saveShortcut()
        }
    }

    @Published var showDockIcon: Bool {
        didSet {
            UserDefaults.standard.set(showDockIcon, forKey: showDockIconKey)
            NotificationCenter.default.post(name: .dockIconSettingChanged, object: nil)
        }
    }

    @Published var autoHideOnMouseExit: Bool {
        didSet {
            UserDefaults.standard.set(autoHideOnMouseExit, forKey: autoHideOnMouseExitKey)
        }
    }

    @Published var hideDelay: Double {
        didSet {
            UserDefaults.standard.set(hideDelay, forKey: hideDelayKey)
        }
    }

    @Published var edgeActivationEnabled: Bool {
        didSet {
            UserDefaults.standard.set(edgeActivationEnabled, forKey: edgeActivationEnabledKey)
            NotificationCenter.default.post(name: .windowBehaviorChanged, object: nil)
        }
    }

    @Published var dockSide: EdgeDockSide {
        didSet {
            UserDefaults.standard.set(dockSide.rawValue, forKey: dockSideKey)
            NotificationCenter.default.post(name: .windowBehaviorChanged, object: nil)
        }
    }

    @Published var panelWidth: Double {
        didSet {
            let clamped = Self.clampPanelWidth(panelWidth)
            if clamped != panelWidth {
                panelWidth = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: panelWidthKey)
        }
    }

    @Published var isWindowPinned: Bool {
        didSet {
            UserDefaults.standard.set(isWindowPinned, forKey: isWindowPinnedKey)
        }
    }

    @Published var appearanceMode: AppAppearanceMode {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: appearanceModeKey)
            applyAppearance()
            NotificationCenter.default.post(name: .appearanceChanged, object: nil)
        }
    }

    @Published var appLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(appLanguage.rawValue, forKey: appLanguageKey)
            NotificationCenter.default.post(name: .languageChanged, object: nil)
        }
    }

    private let toggleWindowKey = "toggleWindowShortcut"
    private let toggleWindowClearedKey = "toggleWindowShortcutCleared"
    private let showDockIconKey = "showDockIcon"
    private let autoHideOnMouseExitKey = "autoHideOnMouseExit"
    private let hideDelayKey = "hideDelay"
    private let edgeActivationEnabledKey = "edgeActivationEnabled"
    private let dockSideKey = "edgeDockSide"
    private let panelWidthKey = "sidePanelWidth"
    private let isWindowPinnedKey = "isWindowPinned"
    private let appearanceModeKey = "appAppearanceMode"
    private let appLanguageKey = "appLanguage"

    private init() {
        let defaults = UserDefaults.standard
        showDockIcon = defaults.object(forKey: showDockIconKey) as? Bool ?? true
        autoHideOnMouseExit = defaults.object(forKey: autoHideOnMouseExitKey) as? Bool ?? true
        hideDelay = defaults.object(forKey: hideDelayKey) as? Double ?? 0.5
        edgeActivationEnabled = defaults.object(forKey: edgeActivationEnabledKey) as? Bool ?? true
        dockSide = EdgeDockSide(rawValue: defaults.string(forKey: dockSideKey) ?? "") ?? .right
        let storedWidth = defaults.object(forKey: panelWidthKey) as? Double ?? Self.defaultPanelWidth
        panelWidth = Self.clampPanelWidth(storedWidth)
        isWindowPinned = defaults.object(forKey: isWindowPinnedKey) as? Bool ?? false
        appearanceMode = AppAppearanceMode(rawValue: defaults.string(forKey: appearanceModeKey) ?? "") ?? .system
        appLanguage = AppLanguage(rawValue: defaults.string(forKey: appLanguageKey) ?? "") ?? .english
        loadShortcut()
    }

    static func clampPanelWidth(_ value: Double) -> Double {
        min(max(value, minPanelWidth), maxPanelWidth)
    }

    func applyAppearance() {
        DispatchQueue.main.async { [appearanceMode] in
            NSApp?.appearance = appearanceMode.nsAppearance
        }
    }

    func resetPanelWidth() {
        panelWidth = Self.defaultPanelWidth
        NotificationCenter.default.post(name: .windowBehaviorChanged, object: nil)
    }

    private func loadShortcut() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: toggleWindowClearedKey) {
            toggleWindowShortcut = nil
            return
        }
        if let data = defaults.data(forKey: toggleWindowKey),
           let shortcut = try? JSONDecoder().decode(KeyboardShortcut.self, from: data) {
            toggleWindowShortcut = shortcut
        } else {
            toggleWindowShortcut = KeyboardShortcut(
                keyCode: UInt16(kVK_Space),
                modifiers: UInt32(cmdKey | controlKey)
            )
        }
    }

    private func saveShortcut() {
        let defaults = UserDefaults.standard
        if let shortcut = toggleWindowShortcut,
           let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: toggleWindowKey)
            defaults.set(false, forKey: toggleWindowClearedKey)
        } else {
            defaults.removeObject(forKey: toggleWindowKey)
            defaults.set(true, forKey: toggleWindowClearedKey)
        }
    }
}

class KeyCodeTranslator {
    static let shared = KeyCodeTranslator()

    private let keyCodeMap: [UInt16: String] = [
        UInt16(kVK_Return): "↩",
        UInt16(kVK_Tab): "⇥",
        UInt16(kVK_Space): "Space",
        UInt16(kVK_Delete): "⌫",
        UInt16(kVK_Escape): "⎋",
        UInt16(kVK_ForwardDelete): "⌦",
        UInt16(kVK_Home): "↖",
        UInt16(kVK_End): "↘",
        UInt16(kVK_PageUp): "⇞",
        UInt16(kVK_PageDown): "⇟",
        UInt16(kVK_LeftArrow): "←",
        UInt16(kVK_RightArrow): "→",
        UInt16(kVK_DownArrow): "↓",
        UInt16(kVK_UpArrow): "↑",
        UInt16(kVK_F1): "F1",
        UInt16(kVK_F2): "F2",
        UInt16(kVK_F3): "F3",
        UInt16(kVK_F4): "F4",
        UInt16(kVK_F5): "F5",
        UInt16(kVK_F6): "F6",
        UInt16(kVK_F7): "F7",
        UInt16(kVK_F8): "F8",
        UInt16(kVK_F9): "F9",
        UInt16(kVK_F10): "F10",
        UInt16(kVK_F11): "F11",
        UInt16(kVK_F12): "F12",
        UInt16(kVK_ANSI_A): "A",
        UInt16(kVK_ANSI_B): "B",
        UInt16(kVK_ANSI_C): "C",
        UInt16(kVK_ANSI_D): "D",
        UInt16(kVK_ANSI_E): "E",
        UInt16(kVK_ANSI_F): "F",
        UInt16(kVK_ANSI_G): "G",
        UInt16(kVK_ANSI_H): "H",
        UInt16(kVK_ANSI_I): "I",
        UInt16(kVK_ANSI_J): "J",
        UInt16(kVK_ANSI_K): "K",
        UInt16(kVK_ANSI_L): "L",
        UInt16(kVK_ANSI_M): "M",
        UInt16(kVK_ANSI_N): "N",
        UInt16(kVK_ANSI_O): "O",
        UInt16(kVK_ANSI_P): "P",
        UInt16(kVK_ANSI_Q): "Q",
        UInt16(kVK_ANSI_R): "R",
        UInt16(kVK_ANSI_S): "S",
        UInt16(kVK_ANSI_T): "T",
        UInt16(kVK_ANSI_U): "U",
        UInt16(kVK_ANSI_V): "V",
        UInt16(kVK_ANSI_W): "W",
        UInt16(kVK_ANSI_X): "X",
        UInt16(kVK_ANSI_Y): "Y",
        UInt16(kVK_ANSI_Z): "Z",
        UInt16(kVK_ANSI_0): "0",
        UInt16(kVK_ANSI_1): "1",
        UInt16(kVK_ANSI_2): "2",
        UInt16(kVK_ANSI_3): "3",
        UInt16(kVK_ANSI_4): "4",
        UInt16(kVK_ANSI_5): "5",
        UInt16(kVK_ANSI_6): "6",
        UInt16(kVK_ANSI_7): "7",
        UInt16(kVK_ANSI_8): "8",
        UInt16(kVK_ANSI_9): "9",
    ]

    func string(for keyCode: UInt16) -> String? {
        keyCodeMap[keyCode]
    }
}

extension Notification.Name {
    static let dockIconSettingChanged = Notification.Name("dockIconSettingChanged")
    static let openSettingsWindow = Notification.Name("openSettingsWindow")
    static let openChangelogWindow = Notification.Name("openChangelogWindow")
    static let flushActiveNoteDraft = Notification.Name("flushActiveNoteDraft")
    static let storageDirectoryChanged = Notification.Name("storageDirectoryChanged")
    static let appearanceChanged = Notification.Name("appearanceChanged")
    static let languageChanged = Notification.Name("languageChanged")
    static let windowBehaviorChanged = Notification.Name("windowBehaviorChanged")
    static let openNoteByURLAction = Notification.Name("openNoteByURLAction")
}
