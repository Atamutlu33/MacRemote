import AVFoundation
import Combine
import SwiftUI
import UIKit

/// Portrait card: shows the Mac's screen. Tap = click there, hold = right click,
/// one-finger drag = move the pointer, two fingers = zoom and pan the picture.
/// Points are reported as 0...1 across the Mac's display.
struct ScreenViewer: UIViewRepresentable {
    let feed: ScreenFeed
    var fitToken: Int
    var onTap: (CGPoint, Int) -> Void
    var onLongPress: (CGPoint) -> Void
    var onHover: (CGPoint) -> Void
    var onZoom: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ScreenViewerView {
        let view = ScreenViewerView(feed: feed)
        context.coordinator.fitToken = fitToken
        return view
    }

    func updateUIView(_ view: ScreenViewerView, context: Context) {
        view.onTap = onTap
        view.onLongPress = onLongPress
        view.onHover = onHover
        view.onZoom = onZoom
        if context.coordinator.fitToken != fitToken {
            context.coordinator.fitToken = fitToken
            view.fit()
        }
    }

    final class Coordinator {
        var fitToken = 0
    }
}

final class ScreenViewerView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onTap: ((CGPoint, Int) -> Void)?
    var onLongPress: ((CGPoint) -> Void)?
    var onHover: ((CGPoint) -> Void)?
    var onZoom: ((CGFloat) -> Void)?

    private let scrollView = UIScrollView()
    private let videoView = VideoDisplayView()
    private let cursorLayer = CursorLayer()
    private weak var feed: ScreenFeed?
    private var aspect: CGFloat = 16.0 / 10.0
    private var laidOutBounds = CGRect.zero
    private var subscriptions: Set<AnyCancellable> = []

    private var cursorPoint: CGPoint?
    private var localCursorUntil = Date.distantPast
    private var lastTap: (time: Date, point: CGPoint, count: Int)?
    private var lastHoverSent = Date.distantPast

    init(feed: ScreenFeed) {
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = true

        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 6
        scrollView.bouncesZoom = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.decelerationRate = .fast
        // One finger is for the Mac (tap, hold, move); two fingers move the zoomed picture.
        scrollView.panGestureRecognizer.minimumNumberOfTouches = 2
        addSubview(scrollView)

        videoView.feed = feed
        self.feed = feed
        scrollView.addSubview(videoView)
        layer.addSublayer(cursorLayer)

        aspect = feed.aspect
        feed.$aspect
            .removeDuplicates()
            .sink { [weak self] value in
                guard let self else { return }
                self.aspect = value
                self.laidOutBounds = .zero
                self.setNeedsLayout()
            }
            .store(in: &subscriptions)
        cursorPoint = feed.lastCursor
        feed.cursor
            .sink { [weak self] point in
                guard let self, Date() > self.localCursorUntil else { return }
                self.cursorPoint = point
                self.updateCursor()
            }
            .store(in: &subscriptions)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.numberOfTouchesRequired = 1
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(handleHold(_:)))
        hold.minimumPressDuration = 0.45
        let hover = UIPanGestureRecognizer(target: self, action: #selector(handleHover(_:)))
        hover.maximumNumberOfTouches = 1
        hover.delegate = self
        for recognizer in [tap, hold, hover] as [UIGestureRecognizer] {
            scrollView.addGestureRecognizer(recognizer)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func fit() {
        scrollView.setZoomScale(1, animated: true)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        guard bounds != laidOutBounds, bounds.width > 0, bounds.height > 0 else { return }
        laidOutBounds = bounds
        scrollView.zoomScale = 1
        let fitted = AVMakeRect(aspectRatio: CGSize(width: aspect, height: 1), insideRect: CGRect(origin: .zero, size: bounds.size))
        videoView.transform = .identity
        videoView.frame = CGRect(origin: .zero, size: fitted.size)
        scrollView.contentSize = fitted.size
        centerContent()
        updateCursor()
        onZoom?(1)
    }

    private func centerContent() {
        let content = scrollView.contentSize
        let x = max(0, (bounds.width - content.width) / 2)
        let y = max(0, (bounds.height - content.height) / 2)
        scrollView.contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }

    private func updateCursor() {
        guard let point = cursorPoint, (0...1).contains(point.x), (0...1).contains(point.y) else {
            cursorLayer.place(at: nil)
            return
        }
        let size = videoView.bounds.size
        let inVideo = CGPoint(x: point.x * size.width, y: point.y * size.height)
        let inSelf = videoView.convert(inVideo, to: self)
        // Real size: the Mac pointer is ~18 Mac points tall, scaled like the picture (zoom included).
        let shownWidth = videoView.frame.width
        let height = 18 * shownWidth / max(feed?.pointWidth ?? 1440, 1)
        cursorLayer.place(at: bounds.contains(inSelf) ? inSelf : nil, height: height)
    }

    private func showLocalCursor(_ point: CGPoint) {
        cursorPoint = point
        localCursorUntil = Date().addingTimeInterval(0.3)
        updateCursor()
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { videoView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerContent()
        updateCursor()
        onZoom?(scrollView.zoomScale)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateCursor()
    }

    // MARK: Gestures

    private func normalized(_ recognizer: UIGestureRecognizer) -> CGPoint? {
        let point = recognizer.location(in: videoView)
        let size = videoView.bounds.size
        guard size.width > 0, size.height > 0,
              point.x >= 0, point.y >= 0, point.x <= size.width, point.y <= size.height else { return nil }
        return CGPoint(x: point.x / size.width, y: point.y / size.height)
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard let point = normalized(recognizer) else { return }
        let location = recognizer.location(in: self)
        var count = 1
        if let last = lastTap, Date().timeIntervalSince(last.time) < 0.35,
           hypot(location.x - last.point.x, location.y - last.point.y) < 30 {
            count = min(last.count + 1, 3)
        }
        lastTap = (Date(), location, count)
        showLocalCursor(point)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onTap?(point, count)
    }

    @objc private func handleHold(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let point = normalized(recognizer) else { return }
        showLocalCursor(point)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onLongPress?(point)
    }

    @objc private func handleHover(_ recognizer: UIPanGestureRecognizer) {
        guard let point = normalized(recognizer) else { return }
        showLocalCursor(point)
        let now = Date()
        if recognizer.state == .ended || now.timeIntervalSince(lastHoverSent) > 1.0 / 90 {
            lastHoverSent = now
            onHover?(point)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        false
    }
}
