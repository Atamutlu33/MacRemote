import SwiftUI

struct RemoteTab: View {
    @EnvironmentObject private var connection: ConnectionManager

    @State private var volume: Double = 0.5
    @State private var brightness: Double = 0.5
    @State private var isEditingVolume = false
    @State private var isEditingBrightness = false
    @State private var pendingPowerAction: PowerAction?

    enum PowerAction: Identifiable {
        case restart, shutDown
        var id: Self { self }
    }

    private var isConnected: Bool { connection.phase == .connected }
    private var state: MacState? { connection.state }
    private var canUnlock: Bool {
        guard let state else { return false }
        return state.unlockKeyRegistered && state.unlockPasswordSaved
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(screen: "Remote")
                    .padding(.bottom, 2)
                controls
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .onAppear(perform: syncFromState)
        .onChange(of: connection.state) { _, _ in syncFromState() }
        .confirmationDialog(confirmTitle, isPresented: confirmBinding, titleVisibility: .visible, presenting: pendingPowerAction) { action in
            switch action {
            case .restart:
                Button("Restart", role: .destructive) { connection.send(.restart) }
            case .shutDown:
                Button("Shut Down", role: .destructive) { connection.send(.shutDown) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Unsaved work on the Mac may be lost.")
        }
    }

    private var controls: some View {
        VStack(spacing: 16) {
            if state?.accessibilityGranted == false {
                accessibilityNotice
            }
            if let state, state.isLocked, canUnlock {
                unlockBanner
            }
            volumeCard
            if state == nil || state?.brightness != nil {
                brightnessCard
            }
            transport
            powerGrid
        }
        .disabled(!isConnected)
        .opacity(isConnected ? 1 : 0.5)
        .animation(.smooth, value: isConnected)
    }

    // MARK: Sections

    private var accessibilityNotice: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(UI.orange)
            Text("Mouse, keyboard and play/pause need the Accessibility permission on your Mac (System Settings → Privacy & Security → Accessibility → MacRemoteHelper).")
                .font(.system(size: 13))
                .foregroundStyle(UI.tertiary)
        }
        .card(padding: 14, radius: 20)
    }

    private var unlockBanner: some View {
        Button {
            connection.unlockMac()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: connection.isUnlocking ? "ellipsis" : "faceid")
                    .font(.system(size: 26, weight: .medium))
                    .symbolEffect(.pulse, isActive: connection.isUnlocking)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mac is locked")
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.8)
                    Text("Unlock with Face ID")
                        .font(.system(size: 17, weight: .semibold))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .opacity(0.7)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(UI.blue, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .disabled(connection.isUnlocking)
    }

    private var volumeCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Volume")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(UI.secondary)
                Spacer()
                Text(verbatim: volumeText)
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            HStack(spacing: 10) {
                FillSlider(
                    value: $volume,
                    icon: volumeIcon,
                    isEnabled: state?.volume != nil,
                    onEditingChanged: { editing in
                        isEditingVolume = editing
                        if !editing { connection.send(.setVolume(Int((volume * 100).rounded()))) }
                    },
                    onChange: { newValue in
                        connection.sendThrottled(.setVolume(Int((newValue * 100).rounded())))
                    }
                )
                Button {
                    connection.send(.toggleMute)
                } label: {
                    Image(systemName: state?.muted == true ? "speaker.slash.fill" : "speaker.slash")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(state?.muted == true ? UI.red : .white)
                        .frame(width: 54, height: 54)
                        .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(Text(state?.muted == true ? LocalizedStringKey("Unmute") : LocalizedStringKey("Mute")))
            }
        }
        .foregroundStyle(.white)
        .card()
    }

    private var brightnessCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Brightness")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(UI.secondary)
                Spacer()
                Text(verbatim: "\(Int((brightness * 100).rounded()))")
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            FillSlider(
                value: $brightness,
                icon: "sun.max.fill",
                isEnabled: state?.brightness != nil,
                onEditingChanged: { editing in
                    isEditingBrightness = editing
                    if !editing { connection.send(.setBrightness(brightness)) }
                },
                onChange: { newValue in
                    connection.sendThrottled(.setBrightness(newValue))
                }
            )
        }
        .foregroundStyle(.white)
        .card()
    }

    private var transport: some View {
        HStack(spacing: 28) {
            CircleButton(systemImage: "backward.fill", label: "Previous") { connection.send(.previousTrack) }
            CircleButton(systemImage: "playpause.fill", size: 88, iconSize: 32, prominent: true, label: "Play / Pause") {
                connection.send(.playPause)
            }
            CircleButton(systemImage: "forward.fill", label: "Next") { connection.send(.nextTrack) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var powerGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ActionTile(title: "Sleep", systemImage: "moon") { connection.send(.sleep) }
            ActionTile(title: "Display Off", systemImage: "display") { connection.send(.displayOff) }
            ActionTile(title: "Lock", systemImage: "lock") { connection.send(.lock) }
            ActionTile(title: "Unlock", systemImage: "faceid", style: canUnlock ? .prominent : .normal) {
                connection.unlockMac()
            }
            .opacity(canUnlock ? 1 : 0.45)
            .disabled(!canUnlock)
            ActionTile(title: "Restart", systemImage: "arrow.clockwise") { pendingPowerAction = .restart }
            ActionTile(title: "Shut Down", systemImage: "power", style: .destructive) { pendingPowerAction = .shutDown }
        }
    }

    // MARK: Helpers

    private var volumeIcon: String {
        if state?.muted == true { return "speaker.slash.fill" }
        switch volume {
        case ..<0.01: return "speaker.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    private var volumeText: String {
        guard let state, state.volume != nil else { return "–" }
        return state.muted ? String(localized: "Muted") : "\(Int((volume * 100).rounded()))"
    }

    private func syncFromState() {
        guard let state else { return }
        if !isEditingVolume, let value = state.volume {
            withAnimation(.smooth) { volume = Double(value) / 100 }
        }
        if !isEditingBrightness, let value = state.brightness {
            withAnimation(.smooth) { brightness = value }
        }
    }

    private var confirmBinding: Binding<Bool> {
        Binding(get: { pendingPowerAction != nil }, set: { if !$0 { pendingPowerAction = nil } })
    }

    private var confirmTitle: Text {
        switch pendingPowerAction {
        case .restart?: return Text("Restart the Mac?")
        case .shutDown?: return Text("Shut down the Mac?")
        case nil: return Text(verbatim: "")
        }
    }
}
