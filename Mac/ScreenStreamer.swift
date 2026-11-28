import Foundation
import ScreenCaptureKit
import CoreImage
import CoreMedia
import ImageIO
import AppKit

/// Streams the main display as small JPEG frames while at least one iPhone watches.
final class ScreenStreamer: NSObject, SCStreamOutput, SCStreamDelegate {
    /// Called on the main queue with every new frame.
    var onFrame: ((ScreenFrame) -> Void)?
    /// Called on the main queue when the stream can't run.
    var onStatus: ((ScreenStatus) -> Void)?

    private(set) var isRunning = false
    private var stream: SCStream?
    private var isStarting = false
    private let sampleQueue = DispatchQueue(label: "MacRemote.screen", qos: .userInteractive)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static let maxWidth = 1440
    static let framesPerSecond = 15

    var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    func requestPermission() {
        CGRequestScreenCaptureAccess()
    }

    /// The display the iPhone sees, in global screen coordinates (top-left origin).
    var displayBounds: CGRect { CGDisplayBounds(CGMainDisplayID()) }

    func start() {
        guard !isRunning, !isStarting else { return }
        guard hasPermission else {
            requestPermission()
            onStatus?(.permissionNeeded)
            return
        }
        isStarting = true
        Task { [weak self] in
            await self?.startStream()
        }
    }

    func stop() {
        isStarting = false
        guard let stream else { return }
        self.stream = nil
        isRunning = false
        stream.stopCapture { _ in }
    }

    private func startStream() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let mainID = CGMainDisplayID()
            guard let display = content.displays.first(where: { $0.displayID == mainID }) ?? content.displays.first else {
                await MainActor.run { self.failed(.failed) }
                return
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            let bounds = CGDisplayBounds(display.displayID)
            // Points → pixels: up to 2× on Retina, but never wider than maxWidth.
            let pixelWidth = min(CGFloat(Self.maxWidth), bounds.width * 2)
            let scale = pixelWidth / bounds.width
            config.width = Int((bounds.width * scale).rounded())
            config.height = Int((bounds.height * scale).rounded())
            config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(Self.framesPerSecond))
            config.pixelFormat = kCVPixelFormatType_32BGRA
            config.showsCursor = true
            config.queueDepth = 3

            let stream = SCStream(filter: filter, configuration: config, delegate: self)
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
            try await stream.startCapture()
            await MainActor.run {
                guard self.isStarting else {
                    stream.stopCapture { _ in }
                    return
                }
                self.isStarting = false
                self.stream = stream
                self.isRunning = true
            }
        } catch {
            await MainActor.run { self.failed(self.hasPermission ? .failed : .permissionNeeded) }
        }
    }

    private func failed(_ status: ScreenStatus) {
        isStarting = false
        isRunning = false
        stream = nil
        onStatus?(status)
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: statusRaw) == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer else { return }

        let image = CIImage(cvPixelBuffer: pixelBuffer)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = ciContext.jpegRepresentation(
                of: image,
                colorSpace: colorSpace,
                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.5]
              ) else { return }
        let frame = ScreenFrame(jpeg: jpeg, width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        DispatchQueue.main.async { [weak self] in
            self?.onFrame?(frame)
        }
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.stream === stream else { return }
            self.failed(.stopped)
        }
    }
}
