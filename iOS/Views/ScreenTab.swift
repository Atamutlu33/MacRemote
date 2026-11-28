import SwiftUI
import UIKit

/// Live view of the Mac's screen (design S1 · card + tools). Turning the phone sideways opens full screen.
struct ScreenTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @ObservedObject var feed: ScreenFeed
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var tapButton: MouseButton = .left
    @State private var zoom: CGFloat = 1
    @State private var fitToken = 0
    @State private var isTyping = false

    private var isConnected: Bool { connection.phase == .connected }
    private var isLandscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            if isLandscape {
                fullScreen
            } else {
                portrait
            }
        }
        .background(
            KeyCapture(
                isActive: isTyping && isConnected,
                onText: { connection.send(.typeText($0)) },
                onDelete: { connection.send(.keyStroke(.key(.delete))) },
                onResign: { withAnimation(.smooth) { isTyping = false } }
            )
            .frame(width: 1, height: 1)
            .opacity(0.01)
        )
        .onAppear(perform: startWatching)
        .onDisappear(perform: stopWatching)
        .onChange(of: connection.phase) { _, phase in
            if phase != .connected { feed.reset() }
        }
    }

    // MARK: Portrait

    private var portrait: some View {
        VStack(spacing: 16) {
            ScreenHeader(screen: "Screen")
                .padding(.bottom, 2)

            viewer(cornerRadius: 14)
                .aspectRatio(feed.aspect, contentMode: .fit)
                .frame(maxWidth: .infinity)

            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(feed.hasFrame ? UI.green : UI.secondary)
                        .frame(width: 6, height: 6)
                    Text("Live · \(feed.fps) fps")
                }
                Spacer()
                Text("Zoom \(zoomText)")
            }
            .font(.system(size: 12))
            .foregroundStyle(UI.secondary)
            .padding(.horizontal, 2)
            .padding(.top, -6)

            if !isTyping {
                tapCard
                tools
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, isTyping ? 8 : 110)
        .safeAreaInset(edge: .bottom) {
            if isTyping { typingBar }
        }
        .animation(.smooth(duration: 0.3), value: isTyping)
    }

    private var tapCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("When you tap")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(UI.secondary)
            buttonPicker(height: 36)
            VStack(alignment: .leading, spacing: 6) {
                Text("**Tap** to click there · **twice** to double-click")
                Text("**Hold** to right-click · **drag** to move the pointer")
                Text("**Two fingers** to zoom and move around")
            }
            .font(.system(size: 13))
            .foregroundStyle(UI.secondary)
            .tint(.white)
        }
        .card()
    }

    private func buttonPicker(height: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach([MouseButton.left, .right], id: \.self) { button in
                Button {
                    tapButton = button
                } label: {
                    Text(button == .left ? LocalizedStringKey("Left click") : LocalizedStringKey("Right click"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tapButton == button ? Color.black : UI.secondary)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(tapButton == button ? Color.white : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(UI.cardRaised, in: Capsule())
        .animation(.smooth(duration: 0.2), value: tapButton)
    }

    private var tools: some View {
        HStack(spacing: 8) {
            toolTile("Fit", symbol: "arrow.down.right.and.arrow.up.left") { fitToken += 1 }
            toolTile("Keyboard", symbol: "keyboard") { isTyping = true }
            toolTile("Full screen", symbol: "arrow.up.left.and.arrow.down.right", highlighted: true) {
                OrientationLock.enterLandscape()
            }
        }
    }

    private func toolTile(_ title: LocalizedStringKey, symbol: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .frame(height: 22)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(highlighted ? Color.black : Color.white)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(highlighted ? Color.white : UI.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .disabled(!isConnected)
    }

    private var typingBar: some View {
        HStack(spacing: 6) {
            barKey(label: "esc") { connection.send(.keyStroke(.key(.escape))) }
            barKey(symbol: "arrow.right.to.line") { connection.send(.keyStroke(.key(.tab))) }
            barKey(symbol: "arrow.left") { connection.send(.keyStroke(.key(.left))) }
            barKey(symbol: "arrow.down") { connection.send(.keyStroke(.key(.down))) }
            barKey(symbol: "arrow.up") { connection.send(.keyStroke(.key(.up))) }
            barKey(symbol: "arrow.right") { connection.send(.keyStroke(.key(.right))) }
            Spacer(minLength: 0)
            Button {
                isTyping = false
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 44, height: 40)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text("Hide keyboard"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background {
            UI.card
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func barKey(label: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let label {
                    Text(verbatim: label).font(.system(size: 13, weight: .semibold))
                } else if let symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 38, height: 40)
            .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
    }

    // MARK: Full screen (landscape)

    private var fullScreen: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            viewer(cornerRadius: 0)
                .ignoresSafeArea()

            HStack(alignment: .top) {
                Button {
                    OrientationLock.leaveLandscape()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(UI.cardRaised.opacity(0.92), in: Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(Text("Close"))
                Spacer()
                VStack(spacing: 8) {
                    sideButton(text: "Left", isOn: tapButton == .left) { tapButton = .left }
                    sideButton(text: "Right", isOn: tapButton == .right) { tapButton = .right }
                    sideButton(symbol: "arrow.down.right.and.arrow.up.left") { fitToken += 1 }
                    sideButton(symbol: "keyboard") { isTyping.toggle() }
                }
                .padding(6)
                .background(UI.cardRaised.opacity(0.92), in: Capsule())
                .frame(maxHeight: .infinity)
            }
            .padding(12)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func sideButton(text: LocalizedStringKey? = nil, symbol: String? = nil, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let text {
                    Text(text).font(.system(size: 11, weight: .bold))
                } else if let symbol {
                    Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                }
            }
            .foregroundStyle(isOn ? Color.black : Color.white)
            .frame(width: 44, height: 44)
            .background(isOn ? Color.white : Color.clear, in: Circle())
        }
        .buttonStyle(PressStyle())
    }

    // MARK: Viewer

    private func viewer(cornerRadius: CGFloat) -> some View {
        ZStack {
            ScreenViewer(
                feed: feed,
                fitToken: fitToken,
                onTap: { point, count in
                    connection.send(.clickAt(x: point.x, y: point.y, button: tapButton, count: count))
                },
                onLongPress: { point in
                    connection.send(.clickAt(x: point.x, y: point.y, button: .right, count: 1))
                },
                onHover: { point in
                    connection.send(.moveTo(x: point.x, y: point.y))
                },
                onZoom: { zoom = $0 }
            )
            if !feed.hasFrame {
                placeholder
            }
        }
        .background(UI.card)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var placeholder: some View {
        VStack(spacing: 12) {
            switch feed.status {
            case .permissionNeeded?:
                Image(systemName: "rectangle.dashed.badge.record")
                    .font(.system(size: 26))
                Text("Turn on Screen Recording for MacRemoteHelper on your Mac. Its menu bar window shows how.")
                    .font(.system(size: 13))
                    .multilineTextAlignment(.center)
                retryButton
            case .failed?, .stopped?:
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 24))
                Text("The Mac couldn't share its screen.")
                    .font(.system(size: 13))
                retryButton
            case nil:
                if isConnected {
                    ProgressView()
                    Text("Connecting to the screen…")
                        .font(.system(size: 13))
                } else {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 24))
                    Text("Not connected")
                        .font(.system(size: 13))
                }
            }
        }
        .foregroundStyle(UI.secondary)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var retryButton: some View {
        Button {
            feed.status = nil
            connection.send(.startScreen)
        } label: {
            Text("Try Again")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Color.white, in: Capsule())
        }
        .buttonStyle(PressStyle())
    }

    private var zoomText: String {
        zoom < 1.05 ? "1×" : String(format: "%.1f×", zoom)
    }

    // MARK: Lifecycle

    private func startWatching() {
        feed.isWatching = true
        OrientationLock.allowRotation()
        if isConnected { connection.send(.startScreen) }
    }

    private func stopWatching() {
        feed.isWatching = false
        isTyping = false
        connection.send(.stopScreen)
        feed.reset()
        OrientationLock.portraitOnly()
    }
}

// MARK: - Orientation

/// The app is portrait-only, except the Screen tab, which may turn sideways for full screen.
enum OrientationLock {
    static var mask: UIInterfaceOrientationMask = .portrait

    static func allowRotation() {
        apply(.allButUpsideDown, rotateTo: nil)
    }

    static func portraitOnly() {
        apply(.portrait, rotateTo: .portrait)
    }

    static func enterLandscape() {
        apply(.landscape, rotateTo: .landscapeRight)
        // After the turn, let the phone's own orientation take over again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if mask == .landscape { apply(.allButUpsideDown, rotateTo: nil) }
        }
    }

    static func leaveLandscape() {
        apply(.portrait, rotateTo: .portrait)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if mask == .portrait { apply(.allButUpsideDown, rotateTo: nil) }
        }
    }

    private static func apply(_ newMask: UIInterfaceOrientationMask, rotateTo: UIInterfaceOrientationMask?) {
        mask = newMask
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        for window in scene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        if let rotateTo {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: rotateTo)) { _ in }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.mask
    }
}
