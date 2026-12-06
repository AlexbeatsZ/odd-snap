import AppKit

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    init(screen: NSScreen, interactive: Bool) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        level = .screenSaver; collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        ignoresMouseEvents = !interactive; acceptsMouseMovedEvents = interactive
        sharingType = .none; isReleasedWhenClosed = false
    }
}

@MainActor final class SelectionController {
    private var panels: [NSPanel] = []
    private var completion: ((NSScreen?, NSRect?) -> Void)?
    func begin(completion: @escaping (NSScreen?, NSRect?) -> Void) {
        self.completion = completion
        for screen in NSScreen.screens {
            let panel = OverlayPanel(screen: screen, interactive: true)
            let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.scale = screen.backingScaleFactor
            view.completed = { [weak self] rect in self?.finish(screen: screen, rect: rect) }
            panel.contentView = view; panel.orderFrontRegardless(); panels.append(panel)
            if screen.frame.contains(NSEvent.mouseLocation) { panel.makeKey(); panel.makeFirstResponder(view) }
        }
    }
    func finish(screen: NSScreen?, rect: NSRect?) {
        let callback = completion; completion = nil
        panels.forEach { $0.close() }; panels.removeAll()
        callback?(screen, rect)
    }
}

final class SelectionView: NSView {
    var scale: CGFloat = 1
    var completed: ((NSRect?) -> Void)?
    private var start: NSPoint?
    private var selection = NSRect.zero
    private var last = NSPoint.zero
    private var moving = false
    func setFixtureSelection(_ rectangle: NSRect) { start = rectangle.origin; selection = rectangle; needsDisplay = true }
    override var acceptsFirstResponder: Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func mouseDown(with event: NSEvent) { window?.makeKey(); window?.makeFirstResponder(self); start = convert(event.locationInWindow, from: nil); last = start! }
    override func mouseDragged(with event: NSEvent) {
        guard var anchor = start else { return }
        var point = convert(event.locationInWindow, from: nil)
        point.x = min(max(0, point.x), bounds.width); point.y = min(max(0, point.y), bounds.height)
        if moving {
            let dx = min(max(point.x - last.x, -selection.minX), bounds.width - selection.maxX)
            let dy = min(max(point.y - last.y, -selection.minY), bounds.height - selection.maxY)
            selection = selection.offsetBy(dx: dx, dy: dy); anchor.x += dx; anchor.y += dy; start = anchor
        } else {
            selection = NSRect(x: min(anchor.x,point.x), y: min(anchor.y,point.y), width: abs(point.x-anchor.x), height: abs(point.y-anchor.y)).integral
        }
        last = point; needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        guard start != nil else { return }
        guard selection.width >= 8, selection.height >= 8, let window else { completed?(nil); return }
        completed?(window.convertToScreen(selection))
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { completed?(nil) }
        else if event.keyCode == 49 { moving = true }
    }
    override func keyUp(with event: NSEvent) { if event.keyCode == 49 { moving = false } }
    override func draw(_ dirtyRect: NSRect) {
        let mask = NSBezierPath(rect: bounds)
        if start != nil { mask.appendRect(selection) }
        mask.windingRule = .evenOdd; NSColor.black.withAlphaComponent(0.25).setFill(); mask.fill()
        guard start != nil else { return }
        drawCaptureBorder(selection, scale: scale)
        let label = "\(Int(selection.width * scale)) × \(Int(selection.height * scale))"
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white]
        let size = label.size(withAttributes: attributes)
        let origin = NSPoint(x: min(selection.maxX + 12, bounds.width - size.width - 14), y: max(8, selection.minY - 25))
        let badge = NSRect(x: origin.x - 6, y: origin.y - 4, width: size.width + 12, height: size.height + 8)
        NSColor.black.withAlphaComponent(0.72).setFill(); NSBezierPath(roundedRect: badge, xRadius: 5, yRadius: 5).fill()
        label.draw(at: origin, withAttributes: attributes)
    }
}

func drawCaptureBorder(_ rect: NSRect, scale: CGFloat) {
    let pixel = 1 / scale
    let outline = NSBezierPath(rect: rect.insetBy(dx: -pixel * 1.5, dy: -pixel * 1.5))
    outline.lineWidth = pixel * 3; NSColor.black.withAlphaComponent(0.55).setStroke(); outline.stroke()
    outline.lineWidth = pixel; NSColor.white.setStroke(); outline.stroke()
    // Four short corner grips keep the native macOS selection recognizable on light backgrounds.
    let corners = NSBezierPath(); corners.lineWidth = pixel * 2
    for x in [rect.minX - pixel, rect.maxX + pixel] {
        for y in [rect.minY - pixel, rect.maxY + pixel] {
            let dx: CGFloat = x < rect.midX ? 8 : -8, dy: CGFloat = y < rect.midY ? 8 : -8
            corners.move(to: NSPoint(x: x + dx, y: y)); corners.line(to: NSPoint(x:x,y:y)); corners.line(to:NSPoint(x:x,y:y + dy))
        }
    }
    NSColor.white.setStroke(); corners.stroke()
}

final class GuideView: NSView {
    var rectangle = NSRect.zero
    var scale: CGFloat = 1
    override func draw(_ dirtyRect: NSRect) { drawCaptureBorder(rectangle, scale: scale) }
}

@MainActor func showCaptureGuide(screen: NSScreen, rectangle: NSRect) -> NSPanel {
    let panel = OverlayPanel(screen: screen, interactive: false)
    let view = GuideView(frame: NSRect(origin: .zero, size: screen.frame.size))
    view.rectangle = rectangle.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY); view.scale = screen.backingScaleFactor
    panel.contentView = view; panel.orderFrontRegardless(); return panel
}
