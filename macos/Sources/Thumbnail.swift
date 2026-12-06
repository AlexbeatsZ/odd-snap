import AppKit
import ImageIO

@MainActor final class ThumbnailController: NSObject {
    private var panel: NSPanel?
    private var timer: Timer?
    private var url: URL?
    private var png: Data?
    func show(file: URL, png: Data, screen: NSScreen) {
        close(); self.url = file; self.png = png
        let size = NSSize(width: 210, height: 144)
        let frame = NSRect(x: screen.visibleFrame.maxX - size.width - 20, y: screen.visibleFrame.minY + 20, width: size.width, height: size.height)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .floating; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        let view = ThumbnailView(frame: NSRect(origin: .zero, size: size))
        view.file = file
        // Decode a small display image. The complete long PNG remains the drag payload.
        if let source = CGImageSourceCreateWithData(png as CFData, nil),
           let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: 4096, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) {
            view.image = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        }
        view.entered = { [weak self] in self?.timer?.invalidate() }
        view.exited = { [weak self] in self?.scheduleClose() }
        view.clicked = { [weak self] in self?.open() }
        view.dragged = { [weak self] in self?.close() }
        let menu = NSMenu()
        menu.addItem(withTitle: "Open in Preview", action: #selector(open), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Show in Finder", action: #selector(reveal), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Copy", action: #selector(copyImage), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Dismiss", action: #selector(close), keyEquivalent: "").target = self
        view.menu = menu; panel.contentView = view
        self.panel = panel; panel.orderFrontRegardless(); scheduleClose()
    }
    private func scheduleClose() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
    }
    @objc private func open() { if let url { NSWorkspace.shared.open(url) }; close() }
    @objc private func reveal() { if let url { NSWorkspace.shared.activateFileViewerSelecting([url]) }; close() }
    @objc private func copyImage() { if let png { NSPasteboard.general.clearContents(); NSPasteboard.general.setData(png, forType: .png) }; close() }
    @objc func close() { timer?.invalidate(); timer = nil; panel?.close(); panel = nil; url = nil; png = nil }
}

final class ThumbnailView: NSView, NSDraggingSource {
    var file: URL?
    var image: NSImage?
    var entered: (() -> Void)?, exited: (() -> Void)?, clicked: (() -> Void)?, dragged: (() -> Void)?
    private var pressed: NSPoint?
    private var tracking: NSTrackingArea?
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "Long screenshot preview. Click to open, or drag to a document or folder." }
    override func accessibilityPerformPress() -> Bool { clicked?(); return true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(tracking!)
    }
    override func mouseEntered(with event: NSEvent) { entered?() }
    override func mouseExited(with event: NSEvent) { exited?() }
    override func mouseDown(with event: NSEvent) { pressed = event.locationInWindow; entered?() }
    override func mouseUp(with event: NSEvent) { if pressed != nil { pressed = nil; clicked?() } }
    override func mouseDragged(with event: NSEvent) {
        guard let pressed, hypot(event.locationInWindow.x - pressed.x, event.locationInWindow.y - pressed.y) > 4,
              let file, let image else { return }
        self.pressed = nil
        let item = NSDraggingItem(pasteboardWriter: file as NSURL)
        item.setDraggingFrame(bounds.insetBy(dx: 4, dy: 4), contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if !operation.isEmpty { dragged?() } else { exited?() }
    }
    override func scrollWheel(with event: NSEvent) { if event.scrollingDeltaX > 12 { dragged?() } }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2,dy: 2), xRadius: 8,yRadius: 8)
        NSColor.windowBackgroundColor.setFill(); path.fill()
        NSGraphicsContext.saveGraphicsState(); path.addClip()
        if let image {
            let target = bounds.insetBy(dx: 6,dy: 6)
            let factor = max(target.width/image.size.width, target.height/image.size.height)
            // Show the top portion at a readable size, without distorting a very long image.
            let draw = NSRect(x: target.minX, y: target.maxY - image.size.height * factor,
                              width: image.size.width * factor, height: image.size.height * factor)
            image.draw(in: draw)
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.9).setStroke(); path.lineWidth = 2; path.stroke()
    }
}
