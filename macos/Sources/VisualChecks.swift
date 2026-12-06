import AppKit

@MainActor func renderVisualChecks(directory: String) throws {
    let target = URL(fileURLWithPath:directory)
    try FileManager.default.createDirectory(at:target,withIntermediateDirectories:true)
    func render(_ view: NSView, name: String) throws {
        guard let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw CaptureError.message("Could not render native fixture") }
        view.cacheDisplay(in:view.bounds,to:bitmap)
        guard let png=bitmap.representation(using:.png,properties:[:]) else { throw CaptureError.message("Could not encode visual fixture") }
        try png.write(to:target.appendingPathComponent(name))
    }
    let thumbnail=ThumbnailView(frame:NSRect(x:0,y:0,width:210,height:144))
    thumbnail.image=NSImage(size:NSSize(width:700,height:1000),flipped:false) { rect in
        NSColor.white.setFill();rect.fill()
        for n in 0..<24 {
            let y=CGFloat(n)*40
            NSColor(calibratedHue:CGFloat(n)/24,saturation:0.5,brightness:0.8,alpha:1).setFill()
            NSBezierPath(rect:NSRect(x:30,y:y+5,width:640,height:22)).fill()
        }
        return true
    }
    try render(thumbnail,name:"macos-thumbnail.png")
    let selection=SelectionView(frame:NSRect(x:0,y:0,width:800,height:520))
    selection.scale=2;selection.setFixtureSelection(NSRect(x:90,y:65,width:610,height:380))
    try render(selection,name:"macos-selection.png")
    let guide=GuideView(frame:NSRect(x:0,y:0,width:800,height:520))
    guide.rectangle=NSRect(x:90,y:65,width:610,height:380);guide.scale=2
    try render(guide,name:"macos-guide.png")
}
