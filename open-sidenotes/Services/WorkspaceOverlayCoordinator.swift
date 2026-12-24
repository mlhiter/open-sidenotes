import Foundation

/// Tracks active transient overlays inside the workspace so Escape can dismiss
/// the topmost overlay instead of unexpectedly hiding the entire side panel.
@MainActor
final class WorkspaceOverlayCoordinator: ObservableObject {
    static let shared = WorkspaceOverlayCoordinator()

    enum Overlay: Hashable {
        case drawer
        case tagPicker
        case quickOpen
        case findBar
        case slashMenu
        case languageSelector
        case imagePreview
    }

    @Published private(set) var activeOverlays: Set<Overlay> = []
    private var dismissHandlers: [Overlay: () -> Void] = [:]

    private init() {}

    var hasActiveOverlay: Bool {
        !activeOverlays.isEmpty
    }

    func setActive(_ overlay: Overlay, active: Bool, onDismiss: (() -> Void)? = nil) {
        if active {
            activeOverlays.insert(overlay)
            if let onDismiss {
                dismissHandlers[overlay] = onDismiss
            }
        } else {
            activeOverlays.remove(overlay)
            dismissHandlers.removeValue(forKey: overlay)
        }
    }

    /// Dismisses the highest-priority active overlay if any is open.
    /// Returns `true` if an overlay consumed the Escape key.
    @discardableResult
    func handleEscape() -> Bool {
        let priority: [Overlay] = [
            .imagePreview,
            .languageSelector,
            .slashMenu,
            .quickOpen,
            .tagPicker,
            .drawer,
            .findBar
        ]

        for overlay in priority where activeOverlays.contains(overlay) {
            if let handler = dismissHandlers[overlay] {
                handler()
            } else {
                activeOverlays.remove(overlay)
            }
            return true
        }

        return false
    }

    func reset() {
        activeOverlays.removeAll()
        dismissHandlers.removeAll()
    }
}
