import SwiftUI

struct RemoteTab: View {
    @EnvironmentObject private var connection: ConnectionManager

    enum DialMode { case volume, brightness }

    @State private var dialMode: DialMode = .volume
    @State private var volume: Double = 0.5
    @State private var brightness: Double = 0.5
    @State private var isTurning = false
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
                StatusDisplay(screen: "Remote")
                if state?.accessibilityGranted == false {
                    accessibilityNotice
                }
                if let state, state.isLocked, canUnlock {
                    unlockKey
                }
                dialPlate
                transportPlate
                powerPlate
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 120)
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

    // MARK: Plates

    private var accessibilityNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            LED(isOn: true, size: 8).padding(.top, 3)
            Text("Mouse, keyboard and play/pause need the Accessibility permission on your Mac (System Settings → Privacy & Security → Accessibility → MacRemoteHelper).")
                .lcdText(size: 11)
        }
        .lcdScreen()
    }

    private var unlockKey: some View {
        Button {
            connection.unlockMac()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: connection.isUnlocking ? "ellipsis" : "faceid")
                    .font(.system(size: 28, weight: .semibold))
                    .symbolEffect(.pulse, isActive: connection.isUnlocking)
                VStack(alignment: .leading, spacing: 3) {
                    Engraved("Mac is locked", size: 10, color: .white.opacity(0.85))
                    Text("Unlock with Face ID")
                        .font(.system(size: 17, weight: .semibold))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 74)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(20), accent: true))
        .disabled(connection.isUnlocking || !isConnected)
    }

    private var dialPlate: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                modeKey("Volume", mode: .volume)
                modeKey("Brightness", mode: .brightness)
                    .disabled(state != nil && state?.brightness == nil)
                Spacer()
                Button {
                    connection.send(.toggleMute)
                } label: {
                    HStack(spacing: 7) {
                        LED(isOn: state?.muted == true, color: HW.red, size: 6)
                        Image(systemName: state?.muted == true ? "speaker.slash.fill" : "speaker.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Engraved("Mute", size: 9)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                }
                .buttonStyle(MetalKeyStyle(shape: .rounded(11), lit: state?.muted == true))
                .disabled(dialMode != .volume || !isConnected)
                .opacity(dialMode == .volume ? 1 : 0.4)
            }

            HStack(spacing: 4) {
                stepKey(systemImage: "minus") { step(-1) }
                RotaryDial(
                    value: dialMode == .volume ? $volume : $brightness,
                    steps: 32,
                    label: dialMode == .volume ? LocalizedStringKey("Volume") : LocalizedStringKey("Brightness"),
                    readout: readout,
                    isEnabled: isConnected && dialAvailable,
                    onEditingChanged: { editing in
                        isTurning = editing
                        if !editing { sendDialValue(throttled: false) }
                    },
                    onChange: { _ in sendDialValue(throttled: true) }
                )
                .frame(maxWidth: 260)
                stepKey(systemImage: "plus") { step(1) }
            }
            .frame(maxWidth: .infinity)
        }
        .metalPlate()
    }

    private func modeKey(_ title: LocalizedStringKey, mode: DialMode) -> some View {
        Button {
            withAnimation(.spring(duration: 0.3)) { dialMode = mode }
        } label: {
            HStack(spacing: 7) {
                LED(isOn: dialMode == mode, size: 6)
                Engraved(title, size: 9, color: dialMode == mode ? HW.ink : HW.inkDim)
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(11)))
    }

    private func stepKey(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 46, height: 46)
        }
        .buttonStyle(MetalKeyStyle(shape: .circle))
        .buttonRepeatBehavior(.enabled)
        .disabled(!isConnected || !dialAvailable)
    }

    private var transportPlate: some View {
        VStack(alignment: .leading, spacing: 14) {
            Engraved("Transport")
            HStack(spacing: 12) {
                transportKey("backward.fill", label: "Previous") { connection.send(.previousTrack) }
                Button {
                    connection.send(.playPause)
                } label: {
                    Image(systemName: "playpause.fill")
                        .font(.system(size: 26, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 74)
                }
                .buttonStyle(MetalKeyStyle(shape: .rounded(18), accent: true))
                .accessibilityLabel(Text("Play / Pause"))
                transportKey("forward.fill", label: "Next") { connection.send(.nextTrack) }
            }
        }
        .metalPlate()
        .disabled(!isConnected)
    }

    private func transportKey(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 74)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(18)))
        .accessibilityLabel(Text(label))
    }

    private var powerPlate: some View {
        VStack(alignment: .leading, spacing: 14) {
            Engraved("Power")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                HardwareKey(title: "Sleep", systemImage: "moon.zzz.fill") { connection.send(.sleep) }
                HardwareKey(title: "Display Off", systemImage: "display") { connection.send(.displayOff) }
                HardwareKey(title: "Lock", systemImage: "lock.fill") { connection.send(.lock) }
                HardwareKey(title: "Unlock", systemImage: "faceid", lit: state?.isLocked == true) {
                    connection.unlockMac()
                }
                .disabled(!canUnlock)
                .opacity(canUnlock ? 1 : 0.45)
                HardwareKey(title: "Restart", systemImage: "arrow.clockwise") { pendingPowerAction = .restart }
                HardwareKey(title: "Shut Down", systemImage: "power") { pendingPowerAction = .shutDown }
            }
        }
        .metalPlate()
        .disabled(!isConnected)
    }

    // MARK: Dial logic

    private var dialAvailable: Bool {
        guard let state else { return false }
        return dialMode == .volume ? state.volume != nil : state.brightness != nil
    }

    private var readout: String {
        guard state != nil, dialAvailable else { return "--" }
        if dialMode == .volume, state?.muted == true { return "MUTE" }
        let value = dialMode == .volume ? volume : brightness
        return String(format: "%02d", Int((value * 100).rounded()))
    }

    private func step(_ direction: Double) {
        let delta = direction / 16
        if dialMode == .volume {
            volume = min(max(volume + delta, 0), 1)
        } else {
            brightness = min(max(brightness + delta, 0), 1)
        }
        sendDialValue(throttled: false)
    }

    private func sendDialValue(throttled: Bool) {
        let command: Command = dialMode == .volume
            ? .setVolume(Int((volume * 100).rounded()))
            : .setBrightness(brightness)
        if throttled {
            connection.sendThrottled(command)
        } else {
            connection.send(command)
        }
    }

    private func syncFromState() {
        guard let state, !isTurning else { return }
        if let value = state.volume {
            withAnimation(.smooth) { volume = Double(value) / 100 }
        }
        if let value = state.brightness {
            withAnimation(.smooth) { brightness = value }
        }
        if state.brightness == nil, dialMode == .brightness {
            dialMode = .volume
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
