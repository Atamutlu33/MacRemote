import SwiftUI

struct RemoteView: View {
    @EnvironmentObject private var connection: ConnectionManager

    @State private var volume: Double = 50
    @State private var isEditingVolume = false
    @State private var brightness: Double = 0.5
    @State private var isEditingBrightness = false
    @State private var pendingPowerAction: PowerAction?
    @State private var editingHost = false
    @State private var hostDraft = ""
    @State private var tapCount = 0

    enum PowerAction: Identifiable {
        case restart, shutDown
        var id: Self { self }
    }

    private var isConnected: Bool { connection.phase == .connected }
    private var state: MacState? { connection.state }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !isConnected {
                    ConnectionStatusView()
                }
                if state?.accessibilityGranted == false {
                    accessibilityHint
                }
                mediaCard
                if state == nil || state?.brightness != nil {
                    brightnessCard
                }
                powerCard
                statusCard
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text(verbatim: connection.macName ?? "Mac"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .overlay(alignment: .top) { BannerView() }
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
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
        .alert("Remote address", isPresented: $editingHost) {
            TextField("Tailscale name or IP", text: $hostDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Save") { connection.setManualHost(hostDraft) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Used when the Mac isn't on the same Wi-Fi. Leave empty to use the Tailscale address the Mac reports automatically.")
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                connection.disconnect()
            } label: {
                Label("Macs", systemImage: "chevron.backward")
                    .labelStyle(.titleAndIcon)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if let mac = connection.currentSavedMac {
                    Button {
                        hostDraft = mac.manualHost ?? ""
                        editingHost = true
                    } label: {
                        Label("Remote address…", systemImage: "network")
                    }
                    Button(role: .destructive) {
                        connection.forget(mac)
                    } label: {
                        Label("Forget this Mac", systemImage: "trash")
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    if isConnected && connection.isRemote {
                        Image(systemName: "globe")
                            .accessibilityLabel(Text("Connected remotely"))
                    }
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    // MARK: Cards

    private var accessibilityHint: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("Play/pause needs the Accessibility permission on your Mac. Click the MacRemote icon in the menu bar and choose Open Settings.")
                .font(.footnote)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var mediaCard: some View {
        Card("Media", systemImage: "music.note") {
            HStack {
                Spacer()
                Button {
                    fire(.playPause)
                } label: {
                    Image(systemName: "playpause.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 88, height: 88)
                        .background(Color.accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Play / Pause"))
                Spacer()
            }

            HStack(spacing: 12) {
                IconButton(systemImage: "speaker.minus.fill", label: "Volume down") {
                    fire(.changeVolume(-6))
                }
                Slider(value: $volume, in: 0...100, step: 1) { editing in
                    isEditingVolume = editing
                    if !editing { connection.send(.setVolume(Int(volume))) }
                }
                .onChange(of: volume) { _, newValue in
                    if isEditingVolume { connection.sendThrottled(.setVolume(Int(newValue))) }
                }
                .disabled(state?.volume == nil && isConnected)
                IconButton(systemImage: "speaker.plus.fill", label: "Volume up") {
                    fire(.changeVolume(6))
                }
            }

            HStack {
                Text(verbatim: volumeText)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    fire(.toggleMute)
                } label: {
                    Label(state?.muted == true ? LocalizedStringKey("Unmute") : LocalizedStringKey("Mute"),
                          systemImage: state?.muted == true ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.callout.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(state?.muted == true ? .red : .accentColor)
            }
        }
        .disabled(!isConnected)
        .opacity(isConnected ? 1 : 0.5)
    }

    private var brightnessCard: some View {
        Card("Brightness", systemImage: "sun.max.fill") {
            HStack(spacing: 12) {
                IconButton(systemImage: "sun.min.fill", label: "Brightness down") {
                    fire(.changeBrightness(-0.0625))
                }
                Slider(value: $brightness, in: 0...1) { editing in
                    isEditingBrightness = editing
                    if !editing { connection.send(.setBrightness(brightness)) }
                }
                .onChange(of: brightness) { _, newValue in
                    if isEditingBrightness { connection.sendThrottled(.setBrightness(newValue)) }
                }
                IconButton(systemImage: "sun.max.fill", label: "Brightness up") {
                    fire(.changeBrightness(0.0625))
                }
            }
            Text(verbatim: "\(Int((brightness * 100).rounded()))%")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .disabled(!isConnected)
        .opacity(isConnected ? 1 : 0.5)
    }

    private var powerCard: some View {
        Card("Power", systemImage: "power") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ActionTile(title: "Sleep", systemImage: "moon.zzz.fill") { fire(.sleep) }
                ActionTile(title: "Display Off", systemImage: "display") { fire(.displayOff) }
                ActionTile(title: "Lock", systemImage: "lock.fill") { fire(.lock) }
                ActionTile(title: "Restart", systemImage: "arrow.clockwise", tint: .orange) {
                    pendingPowerAction = .restart
                }
                ActionTile(title: "Shut Down", systemImage: "power", tint: .red) {
                    pendingPowerAction = .shutDown
                }
            }
        }
        .disabled(!isConnected)
        .opacity(isConnected ? 1 : 0.5)
    }

    private var statusCard: some View {
        Card("Mac Status", systemImage: "gauge.with.dots.needle.33percent") {
            if let state {
                VStack(spacing: 14) {
                    if let battery = state.battery {
                        MeterRow(
                            title: "Battery",
                            systemImage: batterySymbol(battery),
                            value: "\(battery.percent)%",
                            fraction: Double(battery.percent) / 100,
                            tint: battery.percent <= 20 && !battery.onAC ? .red : .green
                        )
                        if let detail = batteryDetail(battery) {
                            Text(verbatim: detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, -8)
                        }
                    }
                    MeterRow(
                        title: "CPU",
                        systemImage: "cpu",
                        value: "\(Int((state.cpu * 100).rounded()))%",
                        fraction: state.cpu,
                        tint: state.cpu > 0.8 ? .orange : .accentColor
                    )
                    MeterRow(
                        title: "Memory",
                        systemImage: "memorychip",
                        value: memoryText(state),
                        fraction: state.memoryTotal > 0 ? Double(state.memoryUsed) / Double(state.memoryTotal) : nil,
                        tint: .purple
                    )
                    MeterRow(
                        title: "Uptime",
                        systemImage: "clock",
                        value: uptimeText(state.uptime),
                        fraction: nil
                    )
                }
            } else {
                Text("Waiting for the Mac…")
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(isConnected ? 1 : 0.5)
    }

    // MARK: Helpers

    private func fire(_ command: Command) {
        tapCount += 1
        connection.send(command)
    }

    private func syncFromState() {
        guard let state else { return }
        if !isEditingVolume, let value = state.volume {
            volume = Double(value)
        }
        if !isEditingBrightness, let value = state.brightness {
            brightness = value
        }
    }

    private var volumeText: String {
        guard let state else { return "—" }
        guard let value = state.volume else { return String(localized: "No volume control") }
        return state.muted ? String(localized: "Muted") : "\(value)%"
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

    private func batterySymbol(_ battery: BatteryInfo) -> String {
        if battery.isCharging { return "battery.100percent.bolt" }
        switch battery.percent {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    private func batteryDetail(_ battery: BatteryInfo) -> String? {
        if battery.isCharging { return String(localized: "Charging") }
        if battery.onAC { return String(localized: "Plugged in") }
        if let minutes = battery.minutesRemaining {
            let formatter = DateComponentsFormatter()
            formatter.allowedUnits = [.hour, .minute]
            formatter.unitsStyle = .abbreviated
            let remaining = formatter.string(from: TimeInterval(minutes * 60)) ?? ""
            return String(localized: "On battery · \(remaining) left")
        }
        return String(localized: "On battery")
    }

    private func memoryText(_ state: MacState) -> String {
        let gb = 1_073_741_824.0
        return String(format: "%.1f / %.0f GB", Double(state.memoryUsed) / gb, Double(state.memoryTotal) / gb)
    }

    private func uptimeText(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 86_400 ? [.day, .hour] : [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: seconds) ?? "—"
    }
}

// MARK: - Connection status

private struct ConnectionStatusView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        HStack(spacing: 12) {
            switch connection.phase {
            case .unreachable:
                Image(systemName: "wifi.exclamationmark")
                    .font(.title3)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Can't reach the Mac")
                        .font(.subheadline.weight(.semibold))
                    Text("It may be asleep, turned off or on another network. Retrying automatically.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Retry") { connection.retry() }
                    .buttonStyle(.bordered)
            default:
                ProgressView()
                Text("Connecting…")
                    .font(.subheadline)
                Spacer()
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Banner

private struct BannerView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        if let banner = connection.banner {
            HStack(spacing: 10) {
                Image(systemName: banner.isWarning ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(banner.isWarning ? Color.orange : Color.green)
                Text(verbatim: banner.text)
                    .font(.footnote.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: banner.id) {
                try? await Task.sleep(for: .seconds(banner.isWarning ? 5 : 2.5))
                withAnimation { connection.banner = nil }
            }
            .onTapGesture { withAnimation { connection.banner = nil } }
        }
    }
}
