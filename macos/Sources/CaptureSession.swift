import AppKit
import ScreenCaptureKit
import CoreMedia
import CoreVideo
import ImageIO
import UniformTypeIdentifiers

struct ScreenshotOutput: @unchecked Sendable {
    let png: Data
    let width: Int
    let height: Int
}

enum CaptureError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let message) = self { return message }; return nil }
}

// All native stitcher operations run on this serial sample queue, never on the main thread.
final class CaptureSession: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.alexbeats.longsnaplite.capture", qos: .userInitiated)
    private var stream: SCStream?
    private var filter: SCContentFilter?
    private var configuration: SCStreamConfiguration?
    private var core: UnsafeMutableRawPointer?
    private var width: Int = 0
    private var frameHeight: Int = 0
    private var failure: Error?
    private var reachedLimit = false
    var onLimit: (@Sendable () -> Void)?
    var onError: (@Sendable (Error) -> Void)?

    func start(screen: NSScreen, rectangle: NSRect) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.message("The selected display is no longer connected.") }
        let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        let scale = screen.backingScaleFactor
        configuration.sourceRect = CGRect(x: rectangle.minX - screen.frame.minX,
                                          y: screen.frame.maxY - rectangle.maxY,
                                          width: rectangle.width, height: rectangle.height)
        configuration.width = Int(rectangle.width * scale)
        configuration.height = Int(rectangle.height * scale)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 8)
        configuration.queueDepth = 3
        configuration.showsCursor = false
        configuration.capturesAudio = false
        self.filter = filter; self.configuration = configuration
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        self.stream = stream
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid, !reachedLimit, failure == nil,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let status = attachments.first?[.status] as? Int, status == SCFrameStatus.complete.rawValue,
              let buffer = sample.imageBuffer else { return }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        if core == nil {
            width = w; frameHeight = h
            core = ls_create(Int32(w), Int32(h), 50_000, 256 * 1024 * 1024)
            if core == nil { report(CaptureError.message("The selected area is too large. Select a smaller region.")); return }
        }
        guard w == width, h == frameHeight else { report(CaptureError.message("The display scale changed during capture. The existing screenshot will be saved.")); return }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let result = ls_append(core, CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self), Int32(CVPixelBufferGetBytesPerRow(buffer)))
        if result == 2 { reachedLimit = true; onLimit?() }
        else if result < -1 { report(CaptureError.message("There is not enough memory to continue this screenshot.")) }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { queue.async { self.report(error) } }
    private func report(_ error: Error) { failure = error; onError?(error) }

    func finish() async throws -> ScreenshotOutput {
        var finalImage: CGImage?
        if let filter, let configuration {
            finalImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        }
        if let stream { try? await stream.stopCapture() }
        let snapshot = finalImage
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                if let snapshot { self.appendSnapshot(snapshot) }
                defer { if let core = self.core { ls_destroy(core) }; self.core = nil }
                guard let core = self.core, ls_height(core) > 0 else {
                    continuation.resume(throwing: self.failure ?? CaptureError.message("No frame was captured. Try again after the display is ready.")); return
                }
                do { continuation.resume(returning: try Self.encode(core: core, width: self.width)) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }
    private func appendSnapshot(_ image: CGImage) {
        let w = image.width, h = image.height
        if core == nil { width = w; frameHeight = h; core = ls_create(Int32(w),Int32(h),50_000,256*1024*1024) }
        guard let core, w == width, h == frameHeight else { return }
        var pixels = Data(count:w*h*4)
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data:bytes.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
            context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
            _ = ls_append(core,bytes.baseAddress?.assumingMemoryBound(to:UInt8.self),Int32(w*4))
        }
    }
    static func encode(core: UnsafeMutableRawPointer, width: Int) throws -> ScreenshotOutput {
        let height = Int(ls_height(core)), stride = width * 4
        var pixels = Data(count: stride * height)
        let copied = pixels.withUnsafeMutableBytes { raw in ls_copy(core, raw.baseAddress?.assumingMemoryBound(to: UInt8.self), Int32(stride)) }
        guard copied == 1, let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            throw CaptureError.message("Could not compose the long screenshot.")
        }
        let data = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CaptureError.message("Could not create the PNG encoder.") }
        CGImageDestinationAddImage(encoder, image, nil)
        guard CGImageDestinationFinalize(encoder) else { throw CaptureError.message("Could not encode the PNG.") }
        return ScreenshotOutput(png: data as Data, width: width, height: height)
    }
}
