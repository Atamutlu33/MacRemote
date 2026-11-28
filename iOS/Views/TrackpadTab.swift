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
            ScreenHeader(screen: "Trackpad", trailing: AnyView(settingsMenu))

            ZStack {
                TrackpadSurface(
                    sensitivity: sensitivity,
                    naturalScrolling: naturalScrolling,
                    send: { connection.send($0) },
                    onGesture: { gesture in
                        withAnimation(.spring(duration: 0.3)) {
                            lastGesture = gesture
                            gestureID += 1
                        }
                    },
                    onTouch: {
                        if !hintSeen { withAnimation { hintSeen = true } }
                        if showHelp { withAnimation { showHelp = false } }
                    }
                )

                if let lastGesture {
                    VStack {
                        Label(gestureTitle(lastGesture), systemImage: gestureSymbol(lastGesture))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(UI.cardRaised, in: Capsule())
                            .padding(.top, 16)
                        Spacer()
                    }
                    .id(gestureID)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .task(id: gestureID) {
                        try? await Task.sleep(for: .seconds(1.2))
                        withAnimation { self.lastGesture = nil }
                    }
                }

                if !hintSeen || showHelp {
                    helpOverlay
                        .allowsHitTesting(false)
                        .transition(.opacity)
                } else {
                    VStack {
                        Spacer()
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                HintChip(text: "1 finger · pointer")
                                HintChip(text: "2 fingers · scroll")
                            }
                            HintChip(text: "3 fingers · Mission Control")
                        }
                        .padding(.bottom, 16)
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(UI.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.5)

            HStack(spacing: 10) {
                ClickButton(title: "Left Click", button: .left)
                ClickButton(title: "Right Click", button: .right)
            }
            .frame(height: 58)
            .disabled(!isConnected)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 92)
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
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
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(UI.card, in: Circle())
        }
        .accessibilityLabel(Text("Trackpad settings"))
    }

    private var helpOverlay: some View {
        VStack(alignment: .leading, spacing: 14) {
            HelpRow(symbol: "hand.point.up.left", text: "1 finger: move · tap: click · double tap: double click")
            HelpRow(symbol: "hand.tap", text: "Tap, then touch again and move: drag")
            HelpRow(symbol: "arrow.up.and.down", text: "2 fingers: scroll · tap: right click · pinch: zoom")
            HelpRow(symbol: "arrow.left.arrow.right", text: "2 fingers, fast sideways: back / forward")
            HelpRow(symbol: "rectangle.3.group", text: "3 fingers: up Mission Control · down App Exposé · sideways Spaces · tap: Look Up")
            HelpRow(symbol: "square.grid.3x3", text: "4 fingers: pinch Launchpad · spread Show Desktop")
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(UI.card.opacity(0.94))
    }

    private func gestureTitle(_ gesture: TrackpadGesture) -> LocalizedStringKey {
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

    private func gestureSymbol(_ gesture: TrackpadGesture) -> String {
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

private struct HintChip: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(UI.tertiary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(UI.cardRaised, in: Capsule())
    }
}

private struct HelpRow: View {
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 24)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(UI.tertiary)
        }
    }
}

private struct ClickButton: View {
    @EnvironmentObject private var connection: ConnectionManager
    let title: LocalizedStringKey
    let button: MouseButton
    @State private var isPressed = false

    var body: some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isPressed ? UI.cardRaised : UI.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .scaleEffect(isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.15), value: isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: isPressed)
            .contentShape(Rectangle())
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
