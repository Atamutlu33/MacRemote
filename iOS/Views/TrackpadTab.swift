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
            StatusDisplay(screen: "Trackpad")

            VStack(spacing: 12) {
                HStack {
                    Engraved("Multi-touch")
                    Spacer()
                    if let lastGesture {
                        Text(gestureTitle(lastGesture))
                            .textCase(.uppercase)
                            .lcdText(size: 11)
                            .id(gestureID)
                            .transition(.opacity)
                    }
                    settingsMenu
                }

                ZStack {
                    TrackpadSurface(
                        sensitivity: sensitivity,
                        naturalScrolling: naturalScrolling,
                        send: { connection.send($0) },
                        onGesture: { gesture in
                            withAnimation(.easeOut(duration: 0.2)) {
                                lastGesture = gesture
                                gestureID += 1
                            }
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
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { TrackpadGlass() }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .disabled(!isConnected)
                .opacity(isConnected ? 1 : 0.5)

                HStack(spacing: 12) {
                    ClickKey(title: "Left Click", button: .left)
                    ClickKey(title: "Right Click", button: .right)
                }
                .frame(height: 62)
                .disabled(!isConnected)
            }
            .metalPlate(padding: 14)
            .task(id: gestureID) {
                guard lastGesture != nil else { return }
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation { lastGesture = nil }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 100)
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
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(HW.ink)
                .frame(width: 34, height: 30)
                .background { KeyCap(shape: .rounded(10)) }
        }
    }

    private var helpOverlay: some View {
        VStack(alignment: .leading, spacing: 12) {
            HelpRow(text: "1 finger: move · tap: click · double tap: double click")
            HelpRow(text: "Tap, then touch again and move: drag")
            HelpRow(text: "2 fingers: scroll · tap: right click · pinch: zoom")
            HelpRow(text: "2 fingers, fast sideways: back / forward")
            HelpRow(text: "3 fingers: up Mission Control · down App Exposé · sideways Spaces · tap: Look Up")
            HelpRow(text: "4 fingers: pinch Launchpad · spread Show Desktop")
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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
}

/// The touch surface: dark satin glass inset into the plate.
private struct TrackpadGlass: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Color(red: 0.11, green: 0.115, blue: 0.125), Color(red: 0.07, green: 0.072, blue: 0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            BrushedTexture(intensity: 0.035, seed: 41).clipShape(shape)
            RadialGradient(colors: [Color.white.opacity(0.06), .clear], center: .topLeading, startRadius: 0, endRadius: 420)
                .clipShape(shape)
            shape.strokeBorder(
                LinearGradient(colors: [Color.black.opacity(0.85), Color.white.opacity(0.14)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1.5
            )
        }
    }
}

private struct HelpRow: View {
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            LED(isOn: true, size: 5).padding(.top, 5)
            Text(text)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(HW.ink.opacity(0.75))
        }
    }
}

private struct ClickKey: View {
    @EnvironmentObject private var connection: ConnectionManager
    let title: LocalizedStringKey
    let button: MouseButton
    @State private var isPressed = false

    var body: some View {
        HStack(spacing: 8) {
            LED(isOn: isPressed, size: 6)
            Engraved(title, size: 10, color: HW.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { KeyCap(shape: .rounded(16), pressed: isPressed) }
        .scaleEffect(isPressed ? 0.975 : 1)
        .offset(y: isPressed ? 1.5 : 0)
        .animation(.spring(duration: 0.14), value: isPressed)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.8), trigger: isPressed)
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
