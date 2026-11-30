import AppKit
import CoreMedia
import Foundation
import ScreenCaptureKit
import VideoToolbox

/// Streams the main display as low-latency H.264 while at least one iPhone watches.
/// The pointer is not drawn into the video; it's sent separately so the iPhone can draw it instantly.
final class ScreenStreamer: NSObject, SCStreamOutput, SCStreamDelegate {
    /// Called on the main queue with every encoded frame.
    var onFrame: ((VideoFrame) -> Void)?
    /// Called on the main queue when the stream can't run.
    var onStatus: ((ScreenStatus) -> Void)?

    private(set) var isRunning = false
    private(set) var quality: ScreenQuality = .auto
    private var stream: SCStream?
    private var isStarting = false
    private var generation = 0

    private let sampleQueue = DispatchQueue(label: "MacRemote.screen", qos: .userInteractive)
    // Touched only on sampleQueue:
    private var encoder: VTCompressionSession?
    private var lastPixelBuffer: CVPixelBuffer?
    private var forceKeyframe = true
    private var frameSize = CGSize.zero
    private var bitRate = 0
    private var lastRaise = Date()
    private var seq: UInt32 = 0
    private var isPaused = false
    private var missedWhilePaused = false
    private var pointWidth: Double = 0

    var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    func requestPermission() {
        CGRequestScreenCaptureAccess()
    }

    /// The display the iPhone sees, in global screen coordinates (top-left origin).
    var displayBounds: CGRect { CGDisplayBounds(CGMainDisplayID()) }

    // MARK: - Settings per quality

    private struct Settings {
        let maxWidth: CGFloat
        let fps: Int
        let startBitRate: Int
        let minBitRate: Int
        let maxBitRate: Int
    }

    private static func settings(for quality: ScreenQuality) -> Settings {
        switch quality {
        case .auto: return Settings(maxWidth: 3840, fps: 60, startBitRate: 14_000_000, minBitRate: 2_000_000, maxBitRate: 30_000_000)
        case .sharp: return Settings(maxWidth: 3840, fps: 60, startBitRate: 24_000_000, minBitRate: 24_000_000, maxBitRate: 24_000_000)
        case .lowData: return Settings(maxWidth: 1280, fps: 30, startBitRate: 2_000_000, minBitRate: 800_000, maxBitRate: 2_500_000)
        }
    }

    // MARK: - Start / stop

    func start(quality: ScreenQuality) {
        if quality != self.quality, isRunning || isStarting {
            stop()
        }
        self.quality = quality
        guard !isRunning, !isStarting else {
            requestKeyframe()
            return
        }
        guard hasPermission else {
            requestPermission()
            onStatus?(.permissionNeeded)
            return
        }
        isStarting = true
        generation += 1
        let myGeneration = generation
        Task { [weak self] in
            await self?.startStream(generation: myGeneration)
        }
    }

    func stop() {
        isStarting = false
        generation += 1
        if let stream {
            self.stream = nil
            stream.stopCapture { _ in }
        }
        isRunning = false
        sampleQueue.async { [weak self] in self?.tearDownEncoder() }
    }

    /// Next frame is a full one (new viewer, lost frames). Re-sends the last picture when the screen is still.
    func requestKeyframe() {
        sampleQueue.async { [weak self] in
            guard let self else { return }
            self.forceKeyframe = true
            if let buffer = self.lastPixelBuffer {
                self.encode(buffer, time: CMClockGetTime(CMClockGetHostTimeClock()))
            }
        }
    }

    /// While paused, new screen pictures are not encoded (the iPhone is still catching up).
    /// On resume the latest picture is encoded, so nothing is lost.
    func setPaused(_ paused: Bool) {
        sampleQueue.async { [weak self] in
            guard let self, self.isPaused != paused else { return }
            self.isPaused = paused
            if !paused, self.missedWhilePaused, let buffer = self.lastPixelBuffer {
                self.missedWhilePaused = false
                self.encode(buffer, time: CMClockGetTime(CMClockGetHostTimeClock()))
            }
        }
    }

    /// The link is falling behind (auto quality only): lower the bit rate.
    func reportCongestion() {
        sampleQueue.async { [weak self] in
            guard let self, self.quality == .auto else { return }
            let settings = Self.settings(for: self.quality)
            self.setBitRate(max(settings.minBitRate, Int(Double(self.bitRate) * 0.65)))
            self.lastRaise = Date()
        }
    }

    private func startStream(generation myGeneration: Int) async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let mainID = CGMainDisplayID()
            guard let display = content.displays.first(where: { $0.displayID == mainID }) ?? content.displays.first else {
                await MainActor.run { self.failed(.failed) }
                return
            }
            let settings = Self.settings(for: quality)
            let bounds = CGDisplayBounds(display.displayID)
            let displayID = display.displayID
            let backing: CGFloat = await MainActor.run {
                NSScreen.screens.first {
                    ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == displayID
                }?.backingScaleFactor ?? 2
            }
            let pixelWidth = min(settings.maxWidth, bounds.width * backing)
            let scale = pixelWidth / bounds.width
            // Even sizes keep the encoder happy.
            let width = Int((bounds.width * scale / 2).rounded()) * 2
            let height = Int((bounds.height * scale / 2).rounded()) * 2

            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.width = width
            config.height = height
            config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(settings.fps))
            config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            config.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
            config.showsCursor = false
            config.queueDepth = 5

            let points = Double(bounds.width)
            sampleQueue.sync {
                self.pointWidth = points
                self.setUpEncoder(width: width, height: height, settings: settings)
            }

            let stream = SCStream(filter: filter, configuration: config, delegate: self)
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
            try await stream.startCapture()
            await MainActor.run {
                guard self.isStarting, self.generation == myGeneration else {
                    stream.stopCapture { _ in }
                    return
                }
                self.isStarting = false
                self.stream = stream
                self.isRunning = true
            }
        } catch {
            await MainActor.run {
                guard self.generation == myGeneration else { return }
                self.failed(self.hasPermission ? .failed : .permissionNeeded)
            }
        }
    }

    private func failed(_ status: ScreenStatus) {
        isStarting = false
        isRunning = false
        stream = nil
        onStatus?(status)
    }

    // MARK: - Encoder (sampleQueue)

    private func setUpEncoder(width: Int, height: Int, settings: Settings) {
        tearDownEncoder()
        let spec: [CFString: Any] = [
            kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true,
            kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder: true,
        ]
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil,
            width: Int32(width),
            height: Int32(height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: spec as CFDictionary,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else { return }
        let set: (CFString, CFTypeRef) -> Void = { key, value in
            _ = VTSessionSetProperty(session, key: key, value: value)
        }
        set(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue)
        set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse)
        set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_High_AutoLevel)
        set(kVTCompressionPropertyKey_ExpectedFrameRate, settings.fps as CFNumber)
        // The link never loses frames (TCP), so full frames are only needed for new viewers;
        // they're the biggest frames, so keep them rare.
        set(kVTCompressionPropertyKey_MaxKeyFrameInterval, (settings.fps * 30) as CFNumber)
        set(kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, 30 as CFNumber)
        set(kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality, kCFBooleanTrue)
        VTCompressionSessionPrepareToEncodeFrames(session)
        encoder = session
        frameSize = CGSize(width: width, height: height)
        setBitRate(settings.startBitRate)
        forceKeyframe = true
        lastRaise = Date()
    }

    private func setBitRate(_ value: Int) {
        bitRate = value
        guard let encoder else { return }
        _ = VTSessionSetProperty(encoder, key: kVTCompressionPropertyKey_AverageBitRate, value: value as CFNumber)
    }

    private func tearDownEncoder() {
        if let encoder {
            VTCompressionSessionCompleteFrames(encoder, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(encoder)
        }
        encoder = nil
        lastPixelBuffer = nil
        isPaused = false
        missedWhilePaused = false
    }

    private func encode(_ buffer: CVPixelBuffer, time: CMTime) {
        guard let encoder else { return }
        // Auto: creep the bit rate back up while the link keeps up.
        if quality == .auto, Date().timeIntervalSince(lastRaise) > 2 {
            let settings = Self.settings(for: quality)
            if bitRate < settings.maxBitRate { setBitRate(min(settings.maxBitRate, Int(Double(bitRate) * 1.15))) }
            lastRaise = Date()
        }
        var options: CFDictionary?
        if forceKeyframe {
            options = [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
            forceKeyframe = false
        }
        let size = frameSize
        let points = pointWidth
        VTCompressionSessionEncodeFrame(
            encoder,
            imageBuffer: buffer,
            presentationTimeStamp: time,
            duration: .invalid,
            frameProperties: options,
            infoFlagsOut: nil
        ) { [weak self] status, _, sampleBuffer in
            guard status == noErr, let sampleBuffer, let self else { return }
            self.deliver(sampleBuffer, size: size, pointWidth: points)
        }
    }

    /// Runs on VideoToolbox's thread.
    private func deliver(_ sampleBuffer: CMSampleBuffer, size: CGSize, pointWidth: Double) {
        guard let block = sampleBuffer.dataBuffer else { return }
        var keyframe = true
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]],
           let notSync = attachments.first?[kCMSampleAttachmentKey_NotSync] as? Bool {
            keyframe = !notSync
        }
        var parameterSets: [Data]?
        if keyframe, let format = sampleBuffer.formatDescription {
            var count = 0
            CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil, parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)
            var sets: [Data] = []
            for index in 0..<count {
                var pointer: UnsafePointer<UInt8>?
                var length = 0
                if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: &pointer, parameterSetSizeOut: &length, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr, let pointer {
                    sets.append(Data(bytes: pointer, count: length))
                }
            }
            parameterSets = sets
        }
        var data = Data(count: block.dataLength)
        let copied = data.withUnsafeMutableBytes { raw -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: block.dataLength, destination: base)
        }
        guard copied == noErr else { return }

        sampleQueue.async { [weak self] in
            guard let self else { return }
            self.seq &+= 1
            let frame = VideoFrame(seq: self.seq, data: data, keyframe: keyframe, parameterSets: parameterSets,
                                   width: Int(size.width), height: Int(size.height),
                                   pointWidth: pointWidth > 0 ? pointWidth : nil)
            DispatchQueue.main.async {
                self.onFrame?(frame)
            }
        }
    }

    // MARK: - SCStreamOutput (sampleQueue)

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: statusRaw) == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer else { return }
        lastPixelBuffer = pixelBuffer
        if isPaused && !forceKeyframe {
            missedWhilePaused = true
            return
        }
        encode(pixelBuffer, time: sampleBuffer.presentationTimeStamp)
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.stream === stream else { return }
            self.failed(.stopped)
            self.sampleQueue.async { self.tearDownEncoder() }
        }
    }
}
