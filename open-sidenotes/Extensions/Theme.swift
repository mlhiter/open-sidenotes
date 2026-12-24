import AppKit
import SwiftUI

enum AppAppearanceMode: String, CaseIterable, Identifiable, Codable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        localizedName(for: ShortcutSettings.shared.appLanguage)
    }

    func localizedName(for language: AppLanguage) -> String {
        switch self {
        case .system: return L10n.text("System", zh: "跟随系统", language: language)
        case .light: return L10n.text("Warm Paper", zh: "暖纸浅色", language: language)
        case .dark: return L10n.text("Deep Slate", zh: "深石板墨", language: language)
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum EdgeDockSide: String, CaseIterable, Identifiable, Codable {
    case right
    case left

    var id: String { rawValue }

    var displayName: String {
        localizedName(for: ShortcutSettings.shared.appLanguage)
    }

    func localizedName(for language: AppLanguage) -> String {
        switch self {
        case .right: return L10n.text("Right", zh: "右侧", language: language)
        case .left: return L10n.text("Left", zh: "左侧", language: language)
        }
    }
}

enum AppMotion {
    /// Micro-feedback for hover states, focus borders, and subtle opacity changes.
    static let quick: Animation = .easeOut(duration: 0.14)
    /// Crisp critically-damped spring for selections, filters, list reflow, and toasts.
    static let standard: Animation = .spring(duration: 0.24, bounce: 0.0)
    /// Smooth spring for structural workspace transitions (split sidebar, drawer, find bar).
    static let panel: Animation = .spring(duration: 0.28, bounce: 0.0)
    /// Slightly lively spring for floating popovers (Quick Open, Slash Menu, Lightbox).
    static let popover: Animation = .spring(duration: 0.22, bounce: 0.06)
    /// Calm crossfade and micro-settle for switching notes or settings panes.
    static let contentSwitch: Animation = .easeOut(duration: 0.17)

    static var prefersReducedMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

enum AppTheme {
    // MARK: - Dynamic Color Builder

    static func dynamicNSColor(lightHex: String, darkHex: String, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> NSColor {
        let light = NSColor(hex: lightHex, alpha: lightAlpha)
        let dark = NSColor(hex: darkHex, alpha: darkAlpha)
        return NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? dark : light
        }
    }

    static func dynamicColor(lightHex: String, darkHex: String, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: dynamicNSColor(lightHex: lightHex, darkHex: darkHex, lightAlpha: lightAlpha, darkAlpha: darkAlpha))
    }

    // MARK: - SwiftUI Semantic Colors (1:1 Warm Paper / Deep Slate Ink Prototype Palette)

    static let canvasBackground = dynamicColor(lightHex: "FCFBF9", darkHex: "171B21")
    static let sidebarBackground = dynamicColor(lightHex: "F4F1EB", darkHex: "13171D")
    static let canvasGradientTop = dynamicColor(lightHex: "FCFBF9", darkHex: "171B21")
    static let canvasGradientBottom = dynamicColor(lightHex: "F4F1EB", darkHex: "13171D")

    static let surfacePrimary = dynamicColor(lightHex: "FCFBF9", darkHex: "171B21")
    static let surfaceSecondary = dynamicColor(lightHex: "F4F1EA", darkHex: "12161B")
    static let surfaceElevated = dynamicColor(lightHex: "FDFCFA", darkHex: "1B2028")
    static let surfaceMuted = dynamicColor(lightHex: "EFECE5", darkHex: "202630")
    static let surfaceHover = dynamicColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.045, darkAlpha: 0.055)
    static let surfaceSelected = dynamicColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.095, darkAlpha: 0.125)
    static let surfaceInput = dynamicColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.042, darkAlpha: 0.052)
    static let surfaceInputFocused = dynamicColor(lightHex: "FFFFFF", darkHex: "E2E8F0", lightAlpha: 0.92, darkAlpha: 0.08)

    static let borderSubtle = dynamicColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.075, darkAlpha: 0.075)
    static let borderStrong = dynamicColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.13, darkAlpha: 0.13)
    static let divider = dynamicColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.075, darkAlpha: 0.075)
    static let rimHighlight = dynamicColor(lightHex: "FFFFFF", darkHex: "FFFFFF", lightAlpha: 0.72, darkAlpha: 0.08)

    static let textPrimary = dynamicColor(lightHex: "1E1D1B", darkHex: "E6E9EF")
    static let textSecondary = dynamicColor(lightHex: "5B5750", darkHex: "9CA6B5")
    static let textMuted = dynamicColor(lightHex: "8B867D", darkHex: "6C7787")
    static let textPlaceholder = dynamicColor(lightHex: "B5AFA5", darkHex: "4A5463")

    static let accent = dynamicColor(lightHex: "0F766E", darkHex: "38BDB2")
    static let accentStrong = dynamicColor(lightHex: "0B5E58", darkHex: "63D6CB")
    static let accentSoft = dynamicColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.095, darkAlpha: 0.13)
    static let accentBorder = dynamicColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.24, darkAlpha: 0.30)
    static let accentHighlight = dynamicColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.20, darkAlpha: 0.24)
    static let accentForeground = dynamicColor(lightHex: "FCFBF9", darkHex: "082320")

    static let danger = dynamicColor(lightHex: "DC2626", darkHex: "F87171")
    static let dangerSoft = dynamicColor(lightHex: "EF4444", darkHex: "F87171", lightAlpha: 0.10, darkAlpha: 0.14)

    static let scrim = dynamicColor(lightHex: "1C1917", darkHex: "070A0E", lightAlpha: 0.10, darkAlpha: 0.42)

    // MARK: - AppKit / Editor Dynamic NSColors

    static let editorText = dynamicNSColor(lightHex: "1E1D1B", darkHex: "E6E9EF")
    static let editorSecondaryText = dynamicNSColor(lightHex: "5B5750", darkHex: "9CA6B5")
    static let editorSyntaxMark = dynamicNSColor(lightHex: "8B867D", darkHex: "6C7787", lightAlpha: 0.84, darkAlpha: 0.90)
    static let editorSyntaxMarkDimmed = dynamicNSColor(lightHex: "B5AFA5", darkHex: "4A5463", lightAlpha: 0.42, darkAlpha: 0.48)

    static let editorInlineCode = dynamicNSColor(lightHex: "0C6B63", darkHex: "6AD8CE")
    static let editorInlineCodeBackground = dynamicNSColor(lightHex: "F1EEE8", darkHex: "202630")
    static let editorInlineCodeBorder = dynamicNSColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.07, darkAlpha: 0.08)

    static let editorTagText = dynamicNSColor(lightHex: "0F766E", darkHex: "52CFC4")
    static let editorTagBackground = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.095, darkAlpha: 0.13)

    static let editorCodeBlockBackground = dynamicNSColor(lightHex: "F4F1EA", darkHex: "12161B")
    static let editorCodeBlockBorder = dynamicNSColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.08, darkAlpha: 0.075)
    static let editorCodeBlockHeaderText = dynamicNSColor(lightHex: "8B867D", darkHex: "6C7787")
    static let editorCodeBlockHeaderBackground = dynamicNSColor(lightHex: "ECE8DF", darkHex: "1A2028")

    static let editorTableBackground = dynamicNSColor(lightHex: "F7F4EE", darkHex: "12161B")
    static let editorTableHeaderBackground = dynamicNSColor(lightHex: "EFEBE2", darkHex: "1A2028")
    static let editorTableAlternateRowBackground = dynamicNSColor(lightHex: "F3F0E9", darkHex: "151A20")
    static let editorTableBorder = dynamicNSColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.085, darkAlpha: 0.075)
    static let editorTablePipe = dynamicNSColor(lightHex: "8B867D", darkHex: "6C7787", lightAlpha: 0.45, darkAlpha: 0.55)

    static let editorLink = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2")
    static let editorQuote = dynamicNSColor(lightHex: "5B5750", darkHex: "9CA6B5")
    static let editorQuoteBackground = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.042, darkAlpha: 0.055)
    static let editorQuoteBar = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.45, darkAlpha: 0.48)

    static let editorCompletedTask = dynamicNSColor(lightHex: "8B867D", darkHex: "6C7787")
    static let editorTaskCheckbox = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2")
    static let editorTaskCheckboxBorder = dynamicNSColor(lightHex: "B5AFA5", darkHex: "4A5463")
    static let editorTaskCheckmark = dynamicNSColor(lightHex: "FCFBF9", darkHex: "082320")
    static let editorBulletDot = dynamicNSColor(lightHex: "8B867D", darkHex: "6C7787")
    static let editorIndentGuide = dynamicNSColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.11, darkAlpha: 0.095)

    static let editorHorizontalRule = dynamicNSColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.09, darkAlpha: 0.09)
    static let editorSearchMatch = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2", lightAlpha: 0.20, darkAlpha: 0.24)
    static let editorSearchCurrentMatch = dynamicNSColor(lightHex: "D97706", darkHex: "FBBF24", lightAlpha: 0.36, darkAlpha: 0.42)
    static let editorCaret = dynamicNSColor(lightHex: "0F766E", darkHex: "38BDB2")
    static let editorInputBackground = dynamicNSColor(lightHex: "EFECE5", darkHex: "1E242D")
    static let windowBackground = dynamicNSColor(lightHex: "FCFBF9", darkHex: "171B21")
    static let windowEdgeBorder = dynamicNSColor(lightHex: "1C1917", darkHex: "E2E8F0", lightAlpha: 0.13, darkAlpha: 0.13)

    // Deterministic muted palette for subtle tag indicator dots
    static func tagDotColor(for tag: String) -> Color {
        let palette: [Color] = [
            dynamicColor(lightHex: "0F766E", darkHex: "38BDB2"),
            dynamicColor(lightHex: "2563EB", darkHex: "60A5FA"),
            dynamicColor(lightHex: "D97706", darkHex: "FBBF24"),
            dynamicColor(lightHex: "7C3AED", darkHex: "A78BFA"),
            dynamicColor(lightHex: "BE185D", darkHex: "F472B6"),
            dynamicColor(lightHex: "0E7490", darkHex: "22D3EE")
        ]
        var hash: UInt64 = 5381
        for byte in tag.lowercased().utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return palette[Int(hash % UInt64(palette.count))]
    }
}

extension NSColor {
    convenience init(hex: String, alpha: CGFloat = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (r, g, b) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (0, 0, 0)
        }
        self.init(
            srgbRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: alpha
        )
    }
}
