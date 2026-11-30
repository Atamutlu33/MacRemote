import AVFoundation
import Combine
import CoreMedia
import UIKit

/// Plays the Mac's H.264 screen stream into whichever video views are on screen,
/// and passes on the Mac's pointer position.
final class ScreenFeed: ObservableObject {
    @Published var status: ScreenStatus?
    @Published private(set) var hasFrame = false
    /// Width / height of the Mac's display.
    @Published private(set) var aspect: CGFloat = 16.0 / 10.0
    /// Frames shown during the last second.
    @Published private(set) var fps = 0
    /// Nothing on the Mac's screen changed for a moment (the Mac only sends changes).
    @Published private(set) var isStill = false
    /// The Mac display's width in points (for drawing the pointer at its real size).
    private(set) var pointWidth: CGFloat = 1440
    /// Chosen in the Screen tab's quality menu.
    @Published var quality: ScreenQuality = ScreenQuality(rawValue: UserDefaults.standard.string(forKey: "screenQuality") ?? "") ?? .auto {
        didSet {
            UserDefaults.standard.set(quality.rawValue, forKey: "screenQuality")
            if isWatching { sendCommand?(.startScreen(quality)) }
        }
    }

    /// Mac pointer, 0...1 across the display (values outside mean it's on another display).
    let cursor = PassthroughSubject<CGPoint, Never>()
    private(set) var lastCursor: CGPoint?

    /// The Screen tab is open, so the stream should run (and restart after reconnecting).
    var isWatching = false
    /// Set by ConnectionManager.
    var sendCommand: ((Command) -> Void)?

    private let displays = NSHashTable<VideoDisplayView>.weakObjects()
    private var format: CMVideoFormatDescription?
    private var parameterSets: [Data] = []
    private var needsKeyframe = true
    private var lastKeyframeRequest = Date.distantPast
    private var frameCount = 0
    private var countStart = Date()
    private var lastFrameTime = Date.distantPast
    private var stillTimer: Timer?

    // MARK: - Views

    func attach(_ view: VideoDisplayView) {
        displays.add(view)
        view.displayLayer.sampleBufferRenderer.flush()
        // A new view can only start from a full frame.
        needsKeyframe = true
        requestKeyframe(force: true)
    }

    func detach(_ view: VideoDisplayView) {
        displays.remove(view)
    }

    // MARK: - Incoming (main queue)

    func receive(_ frame: VideoFrame) {
        guard isWatching else { return }
        sendCommand?(.frameAck(frame.seq))

        if frame.keyframe, let sets = frame.parameterSets, !sets.isEmpty, sets != parameterSets || format == nil {
            parameterSets = sets
            format = Self.makeFormat(sets)
        }
        if needsKeyframe {
            guard frame.keyframe else {
                requestKeyframe(force: false)
                return
            }
            needsKeyframe = false
        }
        if let points = frame.pointWidth, points > 0 { pointWidth = CGFloat(points) }
        guard let format, let sample = Self.makeSample(frame.data, format: format) else { return }

        for display in displays.allObjects {
            let renderer = display.displayLayer.sampleBufferRenderer
            if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
                renderer.flush()
                needsKeyframe = true
                requestKeyframe(force: true)
                continue
            }
            renderer.enqueue(sample)
        }
        noteFrame(width: frame.width, height: frame.height)
    }

    func receiveCursor(x: Double, y: Double) {
        let point = CGPoint(x: x, y: y)
        lastCursor = point
        cursor.send(point)
    }

    func reset() {
        hasFrame = false
        status = nil
        fps = 0
        frameCount = 0
        countStart = Date()
        needsKeyframe = true
        lastCursor = nil
        for display in displays.allObjects {
            display.displayLayer.sampleBufferRenderer.flush(removingDisplayedImage: true, completionHandler: nil)
        }
    }

    private func checkStill() {
        guard isWatching else {
            stillTimer?.invalidate()
            stillTimer = nil
            return
        }
        if Date().timeIntervalSince(lastFrameTime) > 1, !isStill {
            isStill = true
            fps = 0
            frameCount = 0
            countStart = Date()
        }
    }

    private func requestKeyframe(force: Bool) {
        guard force || Date().timeIntervalSince(lastKeyframeRequest) > 0.5 else { return }
        lastKeyframeRequest = Date()
        sendCommand?(.requestKeyframe)
    }

    private func noteFrame(width: Int, height: Int) {
        lastFrameTime = Date()
        if isStill { isStill = false }
        if stillTimer == nil {
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.checkStill() }
            RunLoop.main.add(timer, forMode: .common)
            stillTimer = timer
        }
        if !hasFrame { hasFrame = true }
        if status != nil { status = nil }
        if height > 0 {
            let newAspect = CGFloat(width) / CGFloat(height)
            if abs(newAspect - aspect) > 0.01 { aspect = newAspect }
        }
        frameCount += 1
        let elapsed = Date().timeIntervalSince(countStart)
        if elapsed >= 1 {
            let value = Int((Double(frameCount) / elapsed).rounded())
            if value != fps { fps = value }
            frameCount = 0
            countStart = Date()
        }
    }

    // MARK: - H.264 plumbing

    private static func makeFormat(_ sets: [Data]) -> CMVideoFormatDescription? {
        let buffers = sets.map { data -> UnsafeMutablePointer<UInt8> in
            let pointer = UnsafeMutablePointer<UInt8>.allocate(capacity: max(data.count, 1))
            data.copyBytes(to: pointer, count: data.count)
            return pointer
        }
        defer { buffers.forEach { $0.deallocate() } }
        let pointers = buffers.map { UnsafePointer($0) }
        let sizes = sets.map(\.count)
        var format: CMFormatDescription?
        let status = pointers.withUnsafeBufferPointer { pointerList in
            sizes.withUnsafeBufferPointer { sizeList in
                CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: sets.count,
                    parameterSetPointers: pointerList.baseAddress!,
                    parameterSetSizes: sizeList.baseAddress!,
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &format
                )
            }
        }
        return status == noErr ? format : nil
    }

    private static func makeSample(_ data: Data, format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: data.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
            dataLength: data.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
        ) == noErr, let block else { return nil }
        let copied = data.withUnsafeBytes { raw -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: data.count)
        }
        guard copied == noErr else { return nil }

        var sample: CMSampleBuffer?
        var size = data.count
        guard CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
            sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample
        ) == noErr, let sample else { return nil }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dictionary,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sample
    }
}

/// A view that shows the Mac's video. It joins the feed while it's on screen.
final class VideoDisplayView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }

    weak var feed: ScreenFeed?

    override init(frame: CGRect) {
        super.init(frame: frame)
        displayLayer.videoGravity = .resize
        backgroundColor = UIColor(white: 0.08, alpha: 1)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            feed?.attach(self)
        } else {
            feed?.detach(self)
        }
    }
}

/// The Mac pointer, drawn by the iPhone so it moves without waiting for the video.
final class CursorLayer: CAShapeLayer {
    override init() {
        super.init()
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 0, y: 17))
        path.addLine(to: CGPoint(x: 4.2, y: 13))
        path.addLine(to: CGPoint(x: 7.2, y: 19.6))
        path.addLine(to: CGPoint(x: 10, y: 18.4))
        path.addLine(to: CGPoint(x: 7.1, y: 12))
        path.addLine(to: CGPoint(x: 12.4, y: 12))
        path.close()
        self.path = path.cgPath
        fillColor = UIColor.black.cgColor
        strokeColor = UIColor.white.cgColor
        lineWidth = 1.4
        lineJoin = .round
        bounds = CGRect(x: 0, y: 0, width: 13, height: 20)
        anchorPoint = .zero
        shadowColor = UIColor.black.cgColor
        shadowOpacity = 0.35
        shadowRadius = 1.5
        shadowOffset = CGSize(width: 0, height: 1)
        isHidden = true
        zPosition = 10
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Moves the tip to `point` (in the superlayer's coordinates) without animation.
    /// `height` is the pointer's height on screen; the Mac's pointer is about 18 points tall,
    /// so callers scale it like the rest of the picture.
    func place(at point: CGPoint?, height: CGFloat = 20) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let point {
            let scale = min(max(height, 8), 22) / 20
            setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            position = point
            isHidden = false
        } else {
            isHidden = true
        }
        CATransaction.commit()
    }
}
