import Cocoa
import SwiftUI

class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class PanelResizeHandleView: NSView {
    var onDragDelta: ((CGFloat) -> Void)?
    var onDragEnded: (() -> Void)?
    var onDoubleClick: (() -> Void)?

    private var lastScreenX: CGFloat?
    private var isHovering = false
    private var hoverTrackingArea: NSTrackingArea?

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isHovering || lastScreenX != nil else { return }
        let pillWidth: CGFloat = 3
        let pillHeight: CGFloat = 36
        let pillRect = NSRect(
            x: (bounds.width - pillWidth) / 2,
            y: (bounds.height - pillHeight) / 2,
            width: pillWidth,
            height: pillHeight
        )
        let path = NSBezierPath(roundedRect: pillRect, xRadius: pillWidth / 2, yRadius: pillWidth / 2)
        AppTheme.editorSyntaxMark.withAlphaComponent(lastScreenX != nil ? 0.72 : 0.45).setFill()
        path.fill()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        lastScreenX = NSEvent.mouseLocation.x
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let currentX = NSEvent.mouseLocation.x
        if let lastX = lastScreenX {
            let delta = currentX - lastX
            if abs(delta) >= 0.5 {
                onDragDelta?(delta)
            }
        }
        lastScreenX = currentX
    }

    override func mouseUp(with event: NSEvent) {
        lastScreenX = nil
        needsDisplay = true
        onDragEnded?()
    }
}

class SideNotesWindowController: NSWindowController {
    private var mouseMoveMonitor: Any?
    private var clickMonitor: Any?
    private var keyMonitor: Any?
    private var isShown = false
    private var lastAtTriggerEdge = false
    private var hideTimer: Timer?
    private var dummyWindow: NSWindow?
    private var isAnimating = false
    private var isResizing = false
    private var trackingArea: NSTrackingArea?
    private var activeScreenFrame: NSRect = .zero
    private var activeScreenBounds: NSRect = .zero
    private let settings = ShortcutSettings.shared

    private var containerView: NSView!
    private var resizeHandleView: PanelResizeHandleView!
    private var resizeHandleLeadingConstraint: NSLayoutConstraint?
    private var resizeHandleTrailingConstraint: NSLayoutConstraint?

    private var currentPanelWidth: CGFloat {
        CGFloat(ShortcutSettings.clampPanelWidth(settings.panelWidth))
    }

    init() {
        let initialScreen = Self.screenContainingMouse() ?? Self.fallbackScreen()
        let visibleFrame = initialScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = CGFloat(ShortcutSettings.clampPanelWidth(ShortcutSettings.shared.panelWidth))
        let dockSide = ShortcutSettings.shared.dockSide

        let initialRect = Self.hiddenFrame(in: visibleFrame, width: width, side: dockSide)
        let window = KeyableWindow(
            contentRect: initialRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.hasShadow = true
        window.ignoresMouseEvents = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isMovableByWindowBackground = false

        super.init(window: window)
        self.activeScreenFrame = visibleFrame
        self.activeScreenBounds = initialScreen?.frame ?? visibleFrame

        setupContentHierarchy(in: window, frame: NSRect(x: 0, y: 0, width: width, height: initialRect.height))
        setupDummyWindow()
        setupEventMonitors()
        setupTrackingArea()
        observeSettings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        hideTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)

        if let monitor = mouseMoveMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let trackingArea, let containerView {
            containerView.removeTrackingArea(trackingArea)
        }
    }

    private func setupContentHierarchy(in window: NSWindow, frame: NSRect) {
        let container = NSView(frame: frame)
        container.wantsLayer = true
        container.layer?.cornerRadius = 14
        container.layer?.masksToBounds = true
        self.containerView = container

        let hostingView = NSHostingView(rootView: ContentView())
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hostingView)

        let handle = PanelResizeHandleView(frame: .zero)
        handle.translatesAutoresizingMaskIntoConstraints = false
        handle.onDragDelta = { [weak self] delta in
            self?.handleResizeDrag(deltaX: delta)
        }
        handle.onDragEnded = { [weak self] in
            self?.isResizing = false
        }
        handle.onDoubleClick = { [weak self] in
            self?.settings.resetPanelWidth()
        }
        container.addSubview(handle)
        self.resizeHandleView = handle

        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: container.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            handle.topAnchor.constraint(equalTo: container.topAnchor),
            handle.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            handle.widthAnchor.constraint(equalToConstant: 7)
        ])

        resizeHandleLeadingConstraint = handle.leadingAnchor.constraint(equalTo: container.leadingAnchor)
        resizeHandleTrailingConstraint = handle.trailingAnchor.constraint(equalTo: container.trailingAnchor)

        window.contentView = container
        applyDockSideAppearance()
    }

    private func applyDockSideAppearance() {
        switch settings.dockSide {
        case .right:
            containerView.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner]
            resizeHandleTrailingConstraint?.isActive = false
            resizeHandleLeadingConstraint?.isActive = true
        case .left:
            containerView.layer?.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
            resizeHandleLeadingConstraint?.isActive = false
            resizeHandleTrailingConstraint?.isActive = true
        }
        containerView.window?.invalidateCursorRects(for: resizeHandleView)
    }

    private func observeSettings() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWindowBehaviorChanged),
            name: .windowBehaviorChanged,
            object: nil
        )
    }

    @objc private func handleWindowBehaviorChanged() {
        applyDockSideAppearance()
        guard isShown, let window else { return }
        guard let targetScreen = Self.screenContaining(frame: window.frame) ?? Self.screenContainingMouse() ?? Self.fallbackScreen() else { return }
        let visibleFrame = targetScreen.visibleFrame
        activeScreenFrame = visibleFrame
        activeScreenBounds = targetScreen.frame
        let targetFrame = Self.shownFrame(in: visibleFrame, width: currentPanelWidth, side: settings.dockSide)
        window.setFrame(targetFrame, display: true, animate: true)
    }

    private func handleResizeDrag(deltaX: CGFloat) {
        guard isShown, let window else { return }
        isResizing = true
        cancelHideTimer()

        let currentWidth = window.frame.width
        let proposedWidth: CGFloat
        switch settings.dockSide {
        case .right:
            // Dragging left edge left (negative delta) expands panel width.
            proposedWidth = currentWidth - deltaX
        case .left:
            // Dragging right edge right (positive delta) expands panel width.
            proposedWidth = currentWidth + deltaX
        }

        let clampedWidth = CGFloat(ShortcutSettings.clampPanelWidth(Double(proposedWidth)))
        settings.panelWidth = Double(clampedWidth)

        let visibleFrame = activeScreenFrame.isEmpty
            ? (Self.screenContaining(frame: window.frame)?.visibleFrame ?? window.frame)
            : activeScreenFrame
        let updatedFrame = Self.shownFrame(in: visibleFrame, width: clampedWidth, side: settings.dockSide)
        window.setFrame(updatedFrame, display: true)
    }

    private func setupDummyWindow() {
        let dummy = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        dummy.isOpaque = false
        dummy.backgroundColor = .clear
        dummy.alphaValue = 0
        dummy.ignoresMouseEvents = true
        dummy.level = .floating
        dummy.collectionBehavior = [.stationary, .ignoresCycle]
        dummy.orderBack(nil)
        dummyWindow = dummy
    }

    private func setupEventMonitors() {
        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.handleMouseMove()
        }

        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handleClickOutside(event)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleLocalKeyDown(event)
        }
    }

    private func setupTrackingArea() {
        guard let containerView else { return }

        trackingArea = NSTrackingArea(
            rect: containerView.bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        containerView.addTrackingArea(trackingArea!)
    }

    override func mouseExited(with event: NSEvent) {
        guard isShown, !isResizing, !settings.isWindowPinned, settings.autoHideOnMouseExit else { return }
        if settings.hideDelay == 0 {
            hideWindow()
        } else {
            startHideTimer()
        }
    }

    override func mouseEntered(with event: NSEvent) {
        cancelHideTimer()
    }

    private func handleMouseMove() {
        let mouseLocation = NSEvent.mouseLocation
        let allScreens = NSScreen.screens
        guard let screen = Self.screenContaining(point: mouseLocation, in: allScreens) ?? Self.fallbackScreen() else { return }
        let allScreenFrames = allScreens.map(\.frame)

        let atTriggerEdge = Self.isPointAtTriggerEdge(
            mouseLocation,
            in: screen.frame,
            allScreenFrames: allScreenFrames,
            dockSide: settings.dockSide
        )

        if settings.edgeActivationEnabled && atTriggerEdge && !lastAtTriggerEdge {
            if !isShown {
                showWindow(on: screen)
            }
            cancelHideTimer()
        } else if isShown && !isResizing && !settings.isWindowPinned && !isMouseInWindow() && settings.autoHideOnMouseExit {
            startHideTimer()
        }

        lastAtTriggerEdge = atTriggerEdge
    }

    private func handleClickOutside(_ event: NSEvent) {
        guard isShown, !isResizing, !settings.isWindowPinned else { return }
        if !isMouseInWindow() {
            hideWindow()
        }
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        guard event.keyCode == 53, isShown, event.window === self.window else {
            return event
        }

        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard modifiers.isEmpty else { return event }

        // Give active overlays (image preview, slash menu, quick open, drawer, find bar) priority.
        if MainActor.assumeIsolated({ WorkspaceOverlayCoordinator.shared.handleEscape() }) {
            return nil
        }

        hideWindow()
        return nil
    }

    private func isMouseInWindow() -> Bool {
        guard let window = self.window else { return false }
        let mouseLocation = NSEvent.mouseLocation
        return window.frame.contains(mouseLocation)
    }

    private func startHideTimer() {
        cancelHideTimer()
        hideTimer = Timer.scheduledTimer(withTimeInterval: settings.hideDelay, repeats: false) { [weak self] _ in
            guard let self, self.isShown, !self.isResizing, !self.settings.isWindowPinned, !self.isMouseInWindow() else {
                return
            }
            self.hideWindow()
        }
    }

    private func cancelHideTimer() {
        hideTimer?.invalidate()
        hideTimer = nil
    }

    func showWindow(on preferredScreen: NSScreen? = nil) {
        guard let window = self.window, !isAnimating else { return }
        if isShown {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        guard let targetScreen = preferredScreen ?? Self.screenContainingMouse() ?? Self.fallbackScreen() else { return }
        let visibleFrame = targetScreen.visibleFrame
        let width = currentPanelWidth
        let side = settings.dockSide
        let slideFromEdge = !Self.hasAdjacentScreen(
            to: targetScreen.frame,
            in: NSScreen.screens.map(\.frame),
            on: side
        )

        activeScreenFrame = visibleFrame
        activeScreenBounds = targetScreen.frame
        applyDockSideAppearance()

        isShown = true
        isAnimating = true

        let targetFrame = Self.shownFrame(in: visibleFrame, width: width, side: side)
        let startFrame = slideFromEdge
            ? Self.hiddenFrame(in: visibleFrame, width: width, side: side)
            : targetFrame

        window.setFrame(startFrame, display: false)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        if AppMotion.prefersReducedMotion {
            window.alphaValue = 1.0
            window.setFrame(targetFrame, display: true)
            isAnimating = false
            return
        }

        window.alphaValue = slideFromEdge ? 0.88 : 0.0
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = slideFromEdge ? 0.24 : 0.16
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            if slideFromEdge {
                window.animator().setFrame(targetFrame, display: true)
            }
            window.animator().alphaValue = 1.0
        }, completionHandler: { [weak self] in
            window.alphaValue = 1.0
            self?.isAnimating = false
        })
    }

    func hideWindow() {
        guard let window = self.window, isShown, !isAnimating else { return }
        isShown = false
        isAnimating = true
        NotificationCenter.default.post(name: .flushActiveNoteDraft, object: nil)
        cancelHideTimer()

        let resolvedScreen = Self.screenContaining(frame: window.frame) ?? Self.fallbackScreen()
        let visibleFrame = activeScreenFrame.isEmpty
            ? (resolvedScreen?.visibleFrame ?? window.frame)
            : activeScreenFrame
        let screenBounds = activeScreenBounds.isEmpty
            ? (resolvedScreen?.frame ?? visibleFrame)
            : activeScreenBounds
        let slideToEdge = !Self.hasAdjacentScreen(
            to: screenBounds,
            in: NSScreen.screens.map(\.frame),
            on: settings.dockSide
        )
        let targetFrame = Self.hiddenFrame(in: visibleFrame, width: window.frame.width, side: settings.dockSide)

        if AppMotion.prefersReducedMotion {
            window.setFrame(targetFrame, display: false)
            window.orderOut(nil)
            window.alphaValue = 1.0
            isAnimating = false
            return
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = slideToEdge ? 0.18 : 0.14
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 1.0, 1.0)
            if slideToEdge {
                window.animator().setFrame(targetFrame, display: true)
                window.animator().alphaValue = 0.92
            } else {
                window.animator().alphaValue = 0.0
            }
        }, completionHandler: { [weak self] in
            window.orderOut(nil)
            window.alphaValue = 1.0
            self?.isAnimating = false
        })
    }

    func toggleWindow() {
        if isShown {
            hideWindow()
        } else {
            showWindow()
        }
    }

    func showWindowFromDock() {
        showWindow()
    }

    // MARK: - Multi-Screen Geometry Helpers

    /// Floating vertical margin from the top menu bar and bottom screen edge for a refined hovering panel feel.
    static let verticalScreenInset: CGFloat = 10
    static let edgeTriggerThreshold: CGFloat = 2
    static let screenAdjacencyTolerance: CGFloat = 2

    /// Returns true when another display shares an edge with `screenFrame` on `side`
    /// (with positive vertical overlap), meaning that entire edge is an internal multi-display
    /// seam rather than an outer physical screen edge.
    static func hasAdjacentScreen(
        to screenFrame: NSRect,
        in allScreenFrames: [NSRect],
        on side: EdgeDockSide,
        tolerance: CGFloat = screenAdjacencyTolerance
    ) -> Bool {
        allScreenFrames.contains { other in
            guard other != screenFrame else { return false }

            let verticalOverlap = min(screenFrame.maxY, other.maxY) - max(screenFrame.minY, other.minY)
            guard verticalOverlap > 0 else { return false }

            switch side {
            case .right:
                return other.minX <= screenFrame.maxX + tolerance &&
                    other.maxX > screenFrame.maxX + tolerance
            case .left:
                return other.maxX >= screenFrame.minX - tolerance &&
                    other.minX < screenFrame.minX - tolerance
            }
        }
    }

    /// Determines whether `mouseLocation` hits an eligible outer trigger edge of `screenFrame`.
    /// Shared edges bordering another display are disabled across the entire edge to prevent
    /// accidental triggers while moving the pointer between displays.
    static func isPointAtTriggerEdge(
        _ mouseLocation: NSPoint,
        in screenFrame: NSRect,
        allScreenFrames: [NSRect],
        dockSide: EdgeDockSide
    ) -> Bool {
        guard !hasAdjacentScreen(to: screenFrame, in: allScreenFrames, on: dockSide) else {
            return false
        }

        switch dockSide {
        case .right:
            return mouseLocation.x >= screenFrame.maxX - edgeTriggerThreshold
        case .left:
            return mouseLocation.x <= screenFrame.minX + edgeTriggerThreshold
        }
    }

    static func screenFrameContaining(point: NSPoint, in screenFrames: [NSRect]) -> NSRect? {
        if let exact = screenFrames.first(where: { NSMouseInRect(point, $0, false) }) {
            return exact
        }
        return screenFrames.first {
            point.x >= $0.minX && point.x <= $0.maxX &&
                point.y >= $0.minY && point.y <= $0.maxY
        }
    }

    static func shownFrame(in visibleFrame: NSRect, width: CGFloat, side: EdgeDockSide) -> NSRect {
        let clampedWidth = min(width, max(280, visibleFrame.width - 40))
        let inset = min(verticalScreenInset, max(0, (visibleFrame.height - 320) / 2))
        let height = visibleFrame.height - inset * 2
        let y = visibleFrame.minY + inset
        switch side {
        case .right:
            return NSRect(x: visibleFrame.maxX - clampedWidth, y: y, width: clampedWidth, height: height)
        case .left:
            return NSRect(x: visibleFrame.minX, y: y, width: clampedWidth, height: height)
        }
    }

    static func hiddenFrame(in visibleFrame: NSRect, width: CGFloat, side: EdgeDockSide) -> NSRect {
        let clampedWidth = min(width, max(280, visibleFrame.width - 40))
        let inset = min(verticalScreenInset, max(0, (visibleFrame.height - 320) / 2))
        let height = visibleFrame.height - inset * 2
        let y = visibleFrame.minY + inset
        switch side {
        case .right:
            return NSRect(x: visibleFrame.maxX, y: y, width: clampedWidth, height: height)
        case .left:
            return NSRect(x: visibleFrame.minX - clampedWidth, y: y, width: clampedWidth, height: height)
        }
    }

    private static func screenContainingMouse() -> NSScreen? {
        screenContaining(point: NSEvent.mouseLocation)
    }

    private static func screenContaining(point: NSPoint, in screens: [NSScreen] = NSScreen.screens) -> NSScreen? {
        if let exact = screens.first(where: { NSMouseInRect(point, $0.frame, false) }) {
            return exact
        }
        return screens.first {
            let frame = $0.frame
            return point.x >= frame.minX && point.x <= frame.maxX &&
                point.y >= frame.minY && point.y <= frame.maxY
        }
    }

    private static func screenContaining(frame: NSRect) -> NSScreen? {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        return screenContaining(point: center)
    }

    private static func fallbackScreen() -> NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }
}
