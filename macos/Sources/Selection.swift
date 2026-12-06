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
        // Like Command-Shift-4, the selection owns the pointer until it finishes.
        NSApp.activate(ignoringOtherApps: true)
        for screen in NSScreen.screens {
            let panel = OverlayPanel(screen: screen, interactive: true)
            let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.scale = screen.backingScaleFactor
            view.completed = { [weak self] rect in self?.finish(screen: screen, rect: rect) }
            panel.contentView = view; panel.orderFrontRegardless(); panels.append(panel)
            if screen.frame.contains(NSEvent.mouseLocation) { panel.makeKey(); panel.makeFirstResponder(view) }
        }
        SelectionView.screenshotCursor.set()
        panels.compactMap { $0.contentView as? SelectionView }.forEach { $0.refreshPointer() }
    }
    func finish(screen: NSScreen?, rect: NSRect?) {
        let callback = completion; completion = nil
        panels.forEach { $0.close() }; panels.removeAll()
        NSCursor.arrow.set()
        callback?(screen, rect)
    }
}

/// Reproduces the Command-Shift-4 area selection: nothing is dimmed, the system screenshot
/// crosshair shows global point coordinates, and a drag shades the area in translucent gray with
/// a one-point white edge while the label shows its size in points.
final class SelectionView: NSView {
    /// The cursor macOS itself uses for Command-Shift-4, loaded from the system at runtime.
    static let screenshotCursor: NSCursor = {
        let directory = "/System/Library/Frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/Versions/A/Resources/cursors/screenshotselection"
        guard let image = NSImage(contentsOfFile: directory + "/cursor.pdf") else { return .crosshair }
        var hotSpot = NSPoint(x: 15, y: 15)
        if let info = NSDictionary(contentsOfFile: directory + "/info.plist"),
           let x = info["hotx"] as? NSNumber, let y = info["hoty"] as? NSNumber { hotSpot = NSPoint(x: x.doubleValue, y: y.doubleValue) }
        return NSCursor(image: image, hotSpot: hotSpot)
    }()
    static let selectionFill = NSColor(srgbRed: 0.65, green: 0.65, blue: 0.65, alpha: 0.27)
    var scale: CGFloat = 1
    var completed: ((NSRect?) -> Void)?
    private var start: NSPoint?
    private var selection = NSRect.zero
    private var last = NSPoint.zero
    private var pointer: NSPoint?
    private var moving = false
    private var centered = false
    func setFixtureSelection(_ rectangle: NSRect) { start = rectangle.origin; selection = rectangle; pointer = NSPoint(x: rectangle.maxX, y: rectangle.minY); needsDisplay = true }
    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { false }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .inVisibleRect], owner: self))
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: Self.screenshotCursor) }
    override func cursorUpdate(with event: NSEvent) { Self.screenshotCursor.set() }
    func refreshPointer() {
        guard let window else { return }
        let local = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        pointer = bounds.contains(local) ? local : nil; needsDisplay = true
    }
    override func mouseMoved(with event: NSEvent) { Self.screenshotCursor.set(); pointer = convert(event.locationInWindow, from: nil); needsDisplay = true }
    override func mouseEntered(with event: NSEvent) { Self.screenshotCursor.set(); window?.makeKey(); window?.makeFirstResponder(self); mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { if start == nil { pointer = nil; needsDisplay = true } }
    override func mouseDown(with event: NSEvent) {
        window?.makeKey(); window?.makeFirstResponder(self)
        start = convert(event.locationInWindow, from: nil); last = start!; pointer = start; selection = NSRect(origin: start!, size: .zero)
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        guard var anchor = start else { return }
        Self.screenshotCursor.set()
        var point = convert(event.locationInWindow, from: nil)
        point.x = min(max(0, point.x), bounds.width); point.y = min(max(0, point.y), bounds.height)
        centered = event.modifierFlags.contains(.option)
        if moving {
            // Space moves the whole selection, as in Command-Shift-4.
            let dx = min(max(point.x - last.x, -selection.minX), bounds.width - selection.maxX)
            let dy = min(max(point.y - last.y, -selection.minY), bounds.height - selection.maxY)
            selection = selection.offsetBy(dx: dx, dy: dy); anchor.x += dx; anchor.y += dy; start = anchor
        } else if centered {
            // Option resizes around the starting point.
            let w = abs(point.x - anchor.x), h = abs(point.y - anchor.y)
            selection = NSRect(x: anchor.x - w, y: anchor.y - h, width: w * 2, height: h * 2).intersection(bounds).integral
        } else {
            selection = NSRect(x: min(anchor.x,point.x), y: min(anchor.y,point.y), width: abs(point.x-anchor.x), height: abs(point.y-anchor.y)).integral
        }
        last = point; pointer = point; needsDisplay = true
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
        // A nearly transparent wash keeps every point of the panel hit-testable without
        // visibly changing the screen, matching Command-Shift-4's undimmed desktop.
        NSColor(white: 0, alpha: 0.004).setFill(); bounds.fill()
        if start != nil, selection.width > 0, selection.height > 0 {
            Self.selectionFill.setFill(); selection.fill()
            let pixel = 1 / scale
            let edge = NSBezierPath(rect: selection.insetBy(dx: -pixel, dy: -pixel))
            edge.lineWidth = pixel * 2; NSColor.white.setStroke(); edge.stroke()
        }
        guard let pointer else { return }
        let lines: [String]
        if start != nil { lines = ["\(Int(selection.width.rounded()))", "\(Int(selection.height.rounded()))"] }
        else {
            let global = window.map { $0.convertPoint(toScreen: pointer) } ?? pointer
            let top = NSScreen.screens.first?.frame.maxY ?? bounds.height
            lines = ["\(Int(global.x.rounded()))", "\(Int((top - global.y).rounded()))"]
        }
        drawCoordinateLabel(lines, at: pointer, in: bounds)
    }
}

/// The small two-line label beside the Command-Shift-4 crosshair: black digits with a light
/// outline, so it reads on both light and dark content.
func drawCoordinateLabel(_ lines: [String], at pointer: NSPoint, in bounds: NSRect) {
    let font = NSFont.systemFont(ofSize: 8, weight: .regular)
    let outline: [NSAttributedString.Key: Any] = [.font: font, .strokeColor: NSColor(white: 0.72, alpha: 1), .strokeWidth: 6]
    let fill: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
    let width = lines.map { $0.size(withAttributes: fill).width }.max() ?? 0
    let pitch: CGFloat = 9.5
    var x = pointer.x + 8
    var top = pointer.y - 3.5
    if x + width + 2 > bounds.maxX { x = pointer.x - 8 - width }
    if top - pitch * CGFloat(lines.count) - 2 < bounds.minY { top = pointer.y + 3.5 + pitch * CGFloat(lines.count) }
    for (index, line) in lines.enumerated() {
        let size = line.size(withAttributes: fill)
        let origin = NSPoint(x: x + width - size.width, y: top - pitch * CGFloat(index + 1) - font.descender)
        line.draw(at: origin, withAttributes: outline)
        line.draw(at: origin, withAttributes: fill)
    }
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

/// Border kept on screen while the user scrolls: the same one-point white edge as the
/// selection, plus a faint outer hairline so it stays visible over white pages.
func drawCaptureBorder(_ rect: NSRect, scale: CGFloat) {
    let pixel = 1 / scale
    let shadow = NSBezierPath(rect: rect.insetBy(dx: -pixel * 2.5, dy: -pixel * 2.5))
    shadow.lineWidth = pixel; NSColor.black.withAlphaComponent(0.35).setStroke(); shadow.stroke()
    let edge = NSBezierPath(rect: rect.insetBy(dx: -pixel, dy: -pixel))
    edge.lineWidth = pixel * 2; NSColor.white.setStroke(); edge.stroke()
}
