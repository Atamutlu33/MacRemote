import SwiftUI

struct RemoteTab: View {
    @EnvironmentObject private var connection: ConnectionManager

    @State private var volume: Double = 0.5
    @State private var isEditingVolume = false
    @State private var brightness: Double = 0.5
    @State private var isEditingBrightness = false
    @State private var pendingPowerAction: PowerAction?
    @State private var tapCount = 0

    enum PowerAction: Identifiable {
        case restart, shutDown
        var id: Self { self }
    }

    private var isConnected: Bool { connection.phase == .connected }
    private var state: MacState? { connection.state }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                MacHeader(title: "Remote")
                controls
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapCount)
        .onAppear(perform: syncFromState)
        .onChange(of: connection.state) { _, _ in syncFromState() }
        .confirmationDialog(confirmTitle, isPresented: confirmBinding, titleVisibility: .visible, presenting: pendingPowerAction) { action in
            switch action {
            case .restart:
                Button("Restart", role: .destructive) { fire(.restart) }
            case .shutDown:
                Button("Shut Down", role: .destructive) { fire(.shutDown) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Unsaved work on the Mac may be lost.")
        }
    }

    private var controls: some View {
            VStack(spacing: 18) {
                if state?.accessibilityGranted == false {
                    accessibilityHint
                }
                if let state, state.isLocked, state.unlockKeyRegistered, state.unlockPasswordSaved {
                    unlockHero
                }

                mediaPanel
                volumePanel
                if state == nil || state?.brightness != nil {
                    brightnessPanel
                }
                actionsPanel
            }
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.55)
            .animation(.smooth, value: isConnected)
    }

    // MARK: Panels

    private var accessibilityHint: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(.orange)
            Text("Mouse, keyboard and play/pause need the Accessibility permission on your Mac (System Settings → Privacy & Security → Accessibility → MacRemoteHelper).")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.9))
        }
        .glassPanel(cornerRadius: 22, padding: 14)
    }

    private var unlockHero: some View {
        Button {
            connection.unlockMac()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: connection.isUnlocking ? "ellipsis" : "faceid")
                    .font(.system(size: 30, weight: .semibold))
                    .symbolEffect(.pulse, isActive: connection.isUnlocking)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mac is locked")
                        .font(.headline)
                    Text("Unlock with Face ID")
                        .font(.subheadline)
                        .opacity(0.8)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundStyle(.white)
            .padding(18)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Theme.accent.opacity(0.7)).interactive(), in: .rect(cornerRadius: 26))
        .disabled(connection.isUnlocking)
    }

    private var mediaPanel: some View {
        VStack(spacing: 16) {
            HStack {
                SectionTitle(title: "Media", systemImage: "music.note")
                Spacer()
            }
            GlassEffectContainer(spacing: 24) {
                HStack(spacing: 26) {
                    mediaButton("backward.fill", size: 60, label: "Previous") { fire(.previousTrack) }
                    Button {
                        fire(.playPause)
                    } label: {
                        Image(systemName: "playpause.fill")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 96, height: 96)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(Theme.accent.opacity(0.75)).interactive(), in: .circle)
                    .accessibilityLabel(Text("Play / Pause"))
                    mediaButton("forward.fill", size: 60, label: "Next") { fire(.nextTrack) }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .glassPanel()
    }

    private func mediaButton(_ symbol: String, size: CGFloat, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text(label))
    }

    private var volumePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(title: "Volume", systemImage: "speaker.wave.2.fill")
                Spacer()
                Text(verbatim: volumeText)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            HStack(spacing: 12) {
                GlassSlider(
                    value: $volume,
                    tint: state?.muted == true ? .gray : Theme.volume,
                    minIcon: "speaker.fill",
                    maxIcon: "speaker.wave.3.fill",
                    onEditingChanged: { editing in
                        isEditingVolume = editing
                        if !editing { connection.send(.setVolume(Int((volume * 100).rounded()))) }
                    },
                    onChange: { newValue in
                        connection.sendThrottled(.setVolume(Int((newValue * 100).rounded())))
                    }
                )
                Button {
                    fire(.toggleMute)
                } label: {
                    Image(systemName: state?.muted == true ? "speaker.slash.fill" : "speaker.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(state?.muted == true ? Theme.danger : .white)
                        .frame(width: 58, height: 58)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(Text(state?.muted == true ? LocalizedStringKey("Unmute") : LocalizedStringKey("Mute")))
            }
            .disabled(state != nil && state?.volume == nil)
        }
        .glassPanel()
    }

    private var brightnessPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(title: "Brightness", systemImage: "sun.max.fill")
                Spacer()
                Text(verbatim: "\(Int((brightness * 100).rounded()))%")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            GlassSlider(
                value: $brightness,
                tint: Theme.brightness,
                minIcon: "sun.min.fill",
                maxIcon: "sun.max.fill",
                onEditingChanged: { editing in
                    isEditingBrightness = editing
                    if !editing { connection.send(.setBrightness(brightness)) }
                },
                onChange: { newValue in
                    connection.sendThrottled(.setBrightness(newValue))
                }
            )
        }
        .glassPanel()
    }

    private var actionsPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "Power", systemImage: "power")
            GlassEffectContainer(spacing: 18) {
                VStack(spacing: 18) {
                    HStack(spacing: 8) {
                        GlassActionButton(title: "Sleep", systemImage: "moon.zzz.fill", tint: Theme.accent) { fire(.sleep) }
                        GlassActionButton(title: "Display Off", systemImage: "display", tint: Theme.memory) { fire(.displayOff) }
                        GlassActionButton(title: "Lock", systemImage: "lock.fill", tint: Theme.brightness) { fire(.lock) }
                    }
                    HStack(spacing: 8) {
                        if let state, state.unlockKeyRegistered, state.unlockPasswordSaved {
                            GlassActionButton(title: "Unlock", systemImage: "faceid", tint: Theme.battery) {
                                connection.unlockMac()
                            }
                        }
                        GlassActionButton(title: "Restart", systemImage: "arrow.clockwise", tint: .orange) {
                            pendingPowerAction = .restart
                        }
                        GlassActionButton(title: "Shut Down", systemImage: "power", tint: Theme.danger) {
                            pendingPowerAction = .shutDown
                        }
                    }
                }
            }
        }
        .glassPanel()
    }

    // MARK: Helpers

    private func fire(_ command: Command) {
        tapCount += 1
        connection.send(command)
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

    private var volumeText: String {
        guard let state else { return "—" }
        guard state.volume != nil else { return "—" }
        return state.muted ? String(localized: "Muted") : "\(Int((volume * 100).rounded()))%"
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
