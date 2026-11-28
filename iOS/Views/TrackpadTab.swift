import SwiftUI

struct TrackpadTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @AppStorage("trackpadSensitivity") private var sensitivity = 1.6
    @AppStorage("naturalScrolling") private var naturalScrolling = true
    @AppStorage("trackpadHintSeen") private var hintSeen = false

    @State private var lastGesture: TrackpadGesture?
    @State private var gestureID = 0
    @State private var showHelp = false

    private var isConnected: Bool { connection.phase == .connected }

    var body: some View {
        VStack(spacing: 14) {
            MacHeader(title: "Trackpad")

            ZStack {
                TrackpadSurface(
                    sensitivity: sensitivity,
                    naturalScrolling: naturalScrolling,
                    send: { connection.send($0) },
                    onGesture: { gesture in
                        lastGesture = gesture
                        gestureID += 1
                    },
                    onTouch: {
                        if !hintSeen { withAnimation { hintSeen = true } }
                        if showHelp { withAnimation { showHelp = false } }
                    }
                )

                if !hintSeen || showHelp {
                    helpOverlay
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                if let lastGesture {
                    GestureToast(gesture: lastGesture)
                        .id(gestureID)
                        .allowsHitTesting(false)
                        .transition(.scale.combined(with: .opacity))
                        .task(id: gestureID) {
                            try? await Task.sleep(for: .seconds(1.1))
                            withAnimation { self.lastGesture = nil }
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(.regular, in: .rect(cornerRadius: 34))
            .overlay(alignment: .topTrailing) { settingsMenu.padding(12) }
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.5)

            clickButtons
                .disabled(!isConnected)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 8)
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .animation(.spring(duration: 0.3), value: gestureID)
    }

    private var clickButtons: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                ClickButton(title: "Left Click", button: .left)
                ClickButton(title: "Right Click", button: .right)
            }
        }
        .frame(height: 64)
    }

    private var settingsMenu: some View {
        Menu {
            Section("Pointer speed") {
                Picker("Pointer speed", selection: $sensitivity) {
                    Text("Slow").tag(1.0)
                    Text("Normal").tag(1.6)
                    Text("Fast").tag(2.4)
                    Text("Very fast").tag(3.2)
                }
            }
            Toggle("Natural scrolling", isOn: $naturalScrolling)
            Button {
                withAnimation { showHelp.toggle() }
            } label: {
                Label(showHelp ? LocalizedStringKey("Hide gestures") : LocalizedStringKey("Show gestures"), systemImage: "hand.draw")
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
        }
        .glassEffect(.regular.interactive(), in: .circle)
    }

    private var helpOverlay: some View {
        VStack(alignment: .leading, spacing: 12) {
            HelpRow(symbol: "hand.point.up.left", text: "1 finger: move · tap: click · double tap: double click")
            HelpRow(symbol: "hand.tap", text: "Tap, then touch again and move: drag")
            HelpRow(symbol: "hand.point.up.left.and.text", text: "2 fingers: scroll · tap: right click · pinch: zoom")
            HelpRow(symbol: "arrow.left.arrow.right", text: "2 fingers, fast sideways: back / forward")
            HelpRow(symbol: "rectangle.3.group", text: "3 fingers: up Mission Control · down App Exposé · sideways Spaces · tap: Look Up")
            HelpRow(symbol: "square.grid.3x3", text: "4 fingers: pinch Launchpad · spread Show Desktop")
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

private struct HelpRow: View {
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(Theme.accent)
            Text(text)
                .foregroundStyle(.white.opacity(0.85))
        }
        .font(.footnote)
    }
}

private struct ClickButton: View {
    @EnvironmentObject private var connection: ConnectionManager
    let title: LocalizedStringKey
    let button: MouseButton
    @State private var isPressed = false

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .glassEffect(isPressed ? .regular.tint(Theme.accent.opacity(0.6)) : .regular, in: .rect(cornerRadius: 22))
            .scaleEffect(isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: isPressed)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        connection.send(.mouseButton(button, isDown: true))
                    }
                    .onEnded { _ in
                        isPressed = false
                        connection.send(.mouseButton(button, isDown: false))
                    }
            )
    }
}

private struct GestureToast: View {
    let gesture: TrackpadGesture

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .glassEffect(.regular.tint(Theme.accent.opacity(0.5)), in: .capsule)
    }

    private var title: LocalizedStringKey {
        switch gesture {
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .spaceLeft: return "Previous Space"
        case .spaceRight: return "Next Space"
        case .showDesktop: return "Show Desktop"
        case .launchpad: return "Launchpad"
        case .back: return "Back"
        case .forward: return "Forward"
        case .zoomIn: return "Zoom In"
        case .zoomOut: return "Zoom Out"
        case .lookUp: return "Look Up"
        }
    }

    private var symbol: String {
        switch gesture {
        case .missionControl: return "rectangle.3.group"
        case .appExpose: return "rectangle.stack"
        case .spaceLeft: return "arrow.left.square"
        case .spaceRight: return "arrow.right.square"
        case .showDesktop: return "menubar.dock.rectangle"
        case .launchpad: return "square.grid.3x3"
        case .back: return "chevron.backward"
        case .forward: return "chevron.forward"
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .lookUp: return "text.magnifyingglass"
        }
    }
}
