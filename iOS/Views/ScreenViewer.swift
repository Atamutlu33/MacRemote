import AVFoundation
import Combine
import SwiftUI
import UIKit

/// Shows the Mac's screen. Tap = click there, hold = right click, one-finger drag = move the pointer,
/// two fingers = zoom and pan. Points are reported as 0...1 across the Mac's display.
struct ScreenViewer: UIViewRepresentable {
    let feed: ScreenFeed
    var fitToken: Int
    var onTap: (CGPoint, Int) -> Void
    var onLongPress: (CGPoint) -> Void
    var onHover: (CGPoint) -> Void
    var onZoom: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ScreenViewerView {
        let view = ScreenViewerView()
        if let image = feed.latest { view.setImage(image) }
        context.coordinator.subscription = feed.frames
            .sink { [weak view] image in view?.setImage(image) }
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
        var subscription: AnyCancellable?
        var fitToken = 0
    }
}

final class ScreenViewerView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onTap: ((CGPoint, Int) -> Void)?
    var onLongPress: ((CGPoint) -> Void)?
    var onHover: ((CGPoint) -> Void)?
    var onZoom: ((CGFloat) -> Void)?

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private var imageSize = CGSize(width: 16, height: 10)
    private var laidOutBounds = CGRect.zero

    private var lastTap: (time: Date, point: CGPoint, count: Int)?
    private var lastHoverSent = Date.distantPast

    override init(frame: CGRect) {
        super.init(frame: frame)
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

        imageView.contentMode = .scaleToFill
        imageView.backgroundColor = UIColor(white: 0.08, alpha: 1)
        imageView.layer.minificationFilter = .trilinear
        scrollView.addSubview(imageView)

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

    func setImage(_ image: UIImage) {
        imageView.image = image
        if abs(image.size.width / max(image.size.height, 1) - imageSize.width / max(imageSize.height, 1)) > 0.01 {
            imageSize = image.size
            laidOutBounds = .zero
            setNeedsLayout()
        }
    }

    func fit() {
        scrollView.setZoomScale(1, animated: true)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        guard bounds != laidOutBounds, bounds.width > 0, bounds.height > 0 else { return }
        laidOutBounds = bounds
        scrollView.zoomScale = 1
        let fitted = AVMakeRect(aspectRatio: imageSize, insideRect: CGRect(origin: .zero, size: bounds.size))
        imageView.frame = CGRect(origin: .zero, size: fitted.size)
        scrollView.contentSize = fitted.size
        centerImage()
        onZoom?(1)
    }

    private func centerImage() {
        let content = scrollView.contentSize
        let x = max(0, (bounds.width - content.width) / 2)
        let y = max(0, (bounds.height - content.height) / 2)
        scrollView.contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerImage()
        onZoom?(scrollView.zoomScale)
    }

    // MARK: Gestures

    private func normalized(_ recognizer: UIGestureRecognizer) -> CGPoint? {
        let point = recognizer.location(in: imageView)
        let size = imageView.bounds.size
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
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onTap?(point, count)
    }

    @objc private func handleHold(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let point = normalized(recognizer) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onLongPress?(point)
    }

    @objc private func handleHover(_ recognizer: UIPanGestureRecognizer) {
        guard let point = normalized(recognizer) else { return }
        let now = Date()
        if recognizer.state == .ended || now.timeIntervalSince(lastHoverSent) > 1.0 / 30 {
            lastHoverSent = now
            onHover?(point)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        false
    }
}
