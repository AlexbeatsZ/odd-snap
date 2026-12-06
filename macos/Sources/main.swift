import AppKit
import Carbon
import ScreenCaptureKit

@MainActor final class Hotkeys {
    private var references: [UInt32: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    var action: ((UInt32) -> Void)?
    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let hotkeys = Unmanaged<Hotkeys>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { hotkeys.action?(id.id) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    func register(_ id: UInt32, key: UInt32, modifiers: UInt32) throws {
        guard references[id] == nil else { return }
        var reference: EventHotKeyRef?
        let result = RegisterEventHotKey(key, modifiers, EventHotKeyID(signature: 0x4c534e50, id: id), GetApplicationEventTarget(), 0, &reference)
        guard result == noErr, let reference else { throw CaptureError.message("A screenshot shortcut is already in use (\(result)). Check System Settings → Keyboard → Keyboard Shortcuts → Screenshots.") }
        references[id] = reference
    }
    func unregister(_ id: UInt32) { if let reference = references.removeValue(forKey:id) { UnregisterEventHotKey(reference) } }
}

enum Destination { case clipboard, desktop }

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem!
    private var hotkeys: Hotkeys!
    private var selector: SelectionController?
    private var guide: NSPanel?
    private var session: CaptureSession?
    private var selectedScreen: NSScreen?
    private var previousApplication: NSRunningApplication?
    private let thumbnail = ThumbnailController()
    private var busy = false, finishing = false, finishRequested = false
    private var destination = Destination.clipboard
    func applicationDidFinishLaunching(_ notification: Notification) {
        let others=NSRunningApplication.runningApplications(withBundleIdentifier:"com.alexbeats.longsnaplite").filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if let existing=others.first { existing.activate(options:[]);NSApp.terminate(nil);return }
        NSApp.setActivationPolicy(.accessory)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "rectangle.dashed", accessibilityDescription: "LongSnapLite")
        let menu = NSMenu()
        menu.addItem(withTitle:"Capture to Clipboard", action:#selector(captureClipboard),keyEquivalent:"").target = self
        menu.addItem(withTitle:"Capture to Desktop", action:#selector(captureDesktop),keyEquivalent:"").target = self
        menu.addItem(.separator())
        let hint = NSMenuItem(title:"⌘⇧6 · Clipboard   /   ⌘⇧⌥6 · Desktop", action:nil,keyEquivalent:"")
        hint.isEnabled = false; menu.addItem(hint)
        menu.addItem(withTitle:"Esc finishes the capture",action:nil,keyEquivalent:"").isEnabled = false
        menu.addItem(.separator())
        menu.addItem(withTitle:"Quit LongSnapLite", action:#selector(quit),keyEquivalent:"q").target = self
        status.menu = menu
        hotkeys = Hotkeys(); hotkeys.action = { [weak self] id in
            guard let self else { return }
            if id == 3 { self.finishRequested = true; self.finish() }
            else { self.begin(id == 1 ? .clipboard : .desktop) }
        }
        do {
            try hotkeys.register(1,key:UInt32(kVK_ANSI_6),modifiers:UInt32(cmdKey | shiftKey))
            try hotkeys.register(2,key:UInt32(kVK_ANSI_6),modifiers:UInt32(cmdKey | shiftKey | optionKey))
        } catch { alert(error) }
        if CommandLine.arguments.contains("--preview-check") { previewCheck() }
        if let index=CommandLine.arguments.firstIndex(of:"--visual-check"),CommandLine.arguments.count>index+1 {
            do { try renderVisualChecks(directory:CommandLine.arguments[index+1]);NSApp.terminate(nil) }
            catch { fputs("\(error)\n",stderr);NSApp.terminate(nil) }
        }
        if CommandLine.arguments.contains("--capture-clipboard") { begin(.clipboard) }
        if CommandLine.arguments.contains("--capture-desktop") { begin(.desktop) }
    }
    @objc func captureClipboard() { begin(.clipboard) }
    @objc func captureDesktop() { begin(.desktop) }
    func begin(_ destination: Destination) {
        guard !busy else { return }
        // Request through the signed bundle. Never alter TCC records or other shortcuts.
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            let alert = NSAlert(); alert.messageText = "Allow LongSnapLite to capture the screen"
            alert.informativeText = "Enable LongSnapLite in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen LongSnapLite."
            alert.addButton(withTitle:"Open System Settings"); alert.addButton(withTitle:"Later")
            if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!) }
            return
        }
        busy = true; finishRequested = false; self.destination = destination; thumbnail.close()
        previousApplication = NSWorkspace.shared.frontmostApplication
        let selector = SelectionController(); self.selector = selector
        selector.begin { [weak self] screen, rect in
            guard let self else { return }; self.selector = nil
            self.previousApplication?.activate(options: [])
            guard let screen, let rect else { self.busy = false; return }
            self.selectedScreen = screen
            self.guide = showCaptureGuide(screen:screen,rectangle:rect)
            do { try self.hotkeys.register(3,key:UInt32(kVK_Escape),modifiers:0) }
            catch { self.guide?.close(); self.guide = nil; self.busy = false; self.alert(error); return }
            Task { [self] in
                let session = CaptureSession()
                session.onLimit = { [weak self] in Task { @MainActor in self?.finishRequested = true; self?.finish() } }
                session.onError = { [weak self] _ in Task { @MainActor in self?.finishRequested = true; self?.finish() } }
                do {
                    try await session.start(screen:screen,rectangle:rect)
                    self.session = session
                    if self.finishRequested { self.finish() }
                } catch {
                    self.guide?.close(); self.guide = nil; self.busy = false; self.hotkeys.unregister(3); self.alert(error)
                }
            }
        }
    }
    func finish() {
        guard let session, !finishing else { return }
        finishing = true
        hotkeys.unregister(3)
        Task {
            do {
                let result = try await session.finish()
                guide?.close(); guide = nil
                switch destination {
                case .clipboard:
                    NSPasteboard.general.clearContents()
                    guard NSPasteboard.general.setData(result.png,forType:.png) else { throw CaptureError.message("Could not copy the screenshot to the clipboard.") }
                case .desktop:
                    let desktop = FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]
                    let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss.SSS"
                    let file = desktop.appendingPathComponent("Long Screenshot \(formatter.string(from:Date())).png")
                    try await Task.detached(priority:.userInitiated) { try result.png.write(to:file,options:.atomic) }.value
                    thumbnail.show(file:file,png:result.png,screen:selectedScreen ?? NSScreen.main!)
                }
            } catch { guide?.close(); guide = nil; alert(error) }
            self.session = nil; finishing = false; busy = false; finishRequested = false
        }
    }
    private func alert(_ error: Error) {
        let alert = NSAlert(); alert.messageText = "LongSnapLite"; alert.informativeText = error.localizedDescription; alert.runModal()
    }
    @objc func quit() {
        if busy {
            finishRequested = true; finish()
            // Finish and output before exiting; no separate cancellation path.
            Task { while busy { try? await Task.sleep(for:.milliseconds(100)) }; NSApp.terminate(nil) }
        } else { NSApp.terminate(nil) }
    }
    private func previewCheck() {
        // A reversible UI fixture, never writes the real clipboard or Desktop.
        guard let screen = NSScreen.main else { return }
        let directory = ProcessInfo.processInfo.environment["LONGSNAP_CHECK_DIR"] ?? NSTemporaryDirectory()
        let image = NSImage(size:NSSize(width:700,height:1000),flipped:false) { rect in
            NSColor.white.setFill();rect.fill()
            for n in 0..<24 {
                let y = CGFloat(n)*40
                NSColor(calibratedHue:CGFloat(n)/24,saturation:0.5,brightness:0.8,alpha:1).setFill()
                NSBezierPath(rect:NSRect(x:30,y:y+5,width:640,height:22)).fill()
            }
            return true
        }
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data:tiff), let png = bitmap.representation(using:.png,properties:[:]) else { return }
        let file = URL(fileURLWithPath:directory).appendingPathComponent("preview-fixture.png")
        try? png.write(to:file)
        thumbnail.show(file:file,png:png,screen:screen)
    }
}
MainActor.assumeIsolated {
    if let index = CommandLine.arguments.firstIndex(of:"--self-check"), CommandLine.arguments.count > index + 1 {
        do { try runSelfChecks(directory:CommandLine.arguments[index+1]); exit(0) }
        catch { fputs("\(error)\n",stderr);exit(1) }
    }
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.run()
}
