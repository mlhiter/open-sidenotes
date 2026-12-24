import AppKit

class CustomScroller: NSScroller {
    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat {
        return 10
    }

    override class var isCompatibleWithOverlayScrollers: Bool {
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        drawKnob()
    }

    override func drawKnob() {
        var knobRect = rect(for: .knob)
        guard knobRect.width > 0 && knobRect.height > 0 else { return }

        knobRect = knobRect.insetBy(dx: 2, dy: 3)
        guard knobRect.width > 0 && knobRect.height > 0 else { return }

        let radius = knobRect.width / 2
        let knobPath = NSBezierPath(roundedRect: knobRect, xRadius: radius, yRadius: radius)
        let knobColor = AppTheme.dynamicNSColor(
            lightHex: "1C1917",
            darkHex: "E2E8F0",
            lightAlpha: 0.20,
            darkAlpha: 0.22
        )
        knobColor.setFill()
        knobPath.fill()
    }
}
