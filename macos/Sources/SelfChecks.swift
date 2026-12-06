import AppKit
import ImageIO

@MainActor func runSelfChecks(directory: String) throws {
    let w = 128, h = 96, step = 17
    func pixel(_ x: Int, _ y: Int) -> UInt32 {
        var value = UInt32(x) &* 2654435761 ^ UInt32(y) &* 2246822519
        value ^= value >> 13; value = value &* 3266489917
        return value | 0xff000000
    }
    guard let core = ls_create(Int32(w),Int32(h),50000,256*1024*1024) else { throw CaptureError.message("Core allocation failed") }
    defer { ls_destroy(core) }
    for frame in 0..<8 {
        var pixels = [UInt32](repeating:0,count:w*h)
        for y in 0..<h { for x in 0..<w { pixels[y*w+x] = pixel(x,y+frame*step) } }
        let result = pixels.withUnsafeBytes { ls_append(core,$0.baseAddress?.assumingMemoryBound(to:UInt8.self),Int32(w*4)) }
        guard result == 1 else { throw CaptureError.message("Swift/core append failed") }
    }
    let output = try CaptureSession.encode(core:core,width:w)
    guard output.height == h+7*step, let source=CGImageSourceCreateWithData(output.png as CFData,nil),
          let decoded=CGImageSourceCreateImageAtIndex(source,0,nil) else { throw CaptureError.message("PNG decode failed") }
    var actual=[UInt32](repeating:0,count:w*output.height)
    try actual.withUnsafeMutableBytes { bytes in
        guard let context=CGContext(data:bytes.baseAddress,width:w,height:output.height,bitsPerComponent:8,bytesPerRow:w*4,
            space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue) else { throw CaptureError.message("Decode context failed") }
        context.draw(decoded,in:CGRect(x:0,y:0,width:w,height:output.height))
    }
    for y in 0..<output.height { for x in 0..<w {
        guard actual[y*w+x] == pixel(x,y) else { throw CaptureError.message("Swift PNG pixel mismatch at \(x),\(y)") }
    } }
    // Preserve every original item and type while verifying PNG pasteboard interoperability.
    let pasteboard=NSPasteboard.general
    let backup=(pasteboard.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType:type).map { (type,$0) } } }
    pasteboard.clearContents();pasteboard.setData(output.png,forType:.png)
    let ownChange=pasteboard.changeCount
    let clipboardPassed=pasteboard.data(forType:.png)==output.png && NSImage(pasteboard:pasteboard) != nil
    if pasteboard.changeCount == ownChange {
        pasteboard.clearContents()
        let restored=backup.map { pairs -> NSPasteboardItem in let item=NSPasteboardItem();for (type,data) in pairs { item.setData(data,forType:type) };return item }
        pasteboard.writeObjects(restored)
    }
    guard clipboardPassed else { throw CaptureError.message("PNG clipboard interoperability failed") }
    let target=URL(fileURLWithPath:directory)
    try FileManager.default.createDirectory(at:target,withIntermediateDirectories:true)
    try output.png.write(to:target.appendingPathComponent("swift-native-encoded.png"))
    let result: [String:Any] = ["core":"passed","pngPixels":"passed","pngClipboard":"passed","clipboardRestored":true,"width":w,"height":output.height]
    let json=try JSONSerialization.data(withJSONObject:result,options:[.sortedKeys])
    try json.write(to:target.appendingPathComponent("swift-checks.json"));print(String(data:json,encoding:.utf8)!)
}
