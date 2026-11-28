import SwiftUI

struct MacTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var editingHost = false
    @State private var hostDraft = ""
    @State private var confirmForget = false

    private var state: MacState? { connection.state }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                MacHeader(title: "Mac")
                gaugesPanel
                detailsPanel
                faceIDPanel
                settingsPanel
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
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
        .confirmationDialog("Forget this Mac?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget", role: .destructive) {
                if let mac = connection.currentSavedMac { connection.forget(mac) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll need the PIN to pair again.")
        }
    }

    // MARK: Gauges

    private var gaugesPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "Status", systemImage: "gauge.with.dots.needle.67percent")
            if let state {
                HStack(spacing: 8) {
                    if let battery = state.battery {
                        RingGauge(
                            value: Double(battery.percent) / 100,
                            tint: battery.percent <= 20 && !battery.onAC ? Theme.danger : Theme.battery,
                            label: "Battery",
                            valueText: "\(battery.percent)%",
                            systemImage: batterySymbol(battery)
                        )
                    }
                    RingGauge(
                        value: state.cpu,
                        tint: Theme.cpu,
                        label: "CPU",
                        valueText: "\(Int((state.cpu * 100).rounded()))%",
                        systemImage: "cpu"
                    )
                    RingGauge(
                        value: state.memoryTotal > 0 ? Double(state.memoryUsed) / Double(state.memoryTotal) : 0,
                        tint: Theme.memory,
                        label: "Memory",
                        valueText: String(format: "%.1f GB", Double(state.memoryUsed) / 1_073_741_824),
                        systemImage: "memorychip"
                    )
                }
            } else {
                HStack {
                    ProgressView().tint(.white)
                    Text("Waiting for the Mac…")
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, minHeight: 110)
            }
        }
        .glassPanel()
    }

    private var detailsPanel: some View {
        VStack(spacing: 12) {
            if let battery = state?.battery {
                InfoRow(symbol: "bolt.fill", title: "Power", value: batteryDetail(battery))
            }
            if let state {
                InfoRow(symbol: "clock", title: "Uptime", value: uptimeText(state.uptime))
                InfoRow(
                    symbol: "memorychip",
                    title: "Memory",
                    value: String(format: "%.1f / %.0f GB", Double(state.memoryUsed) / 1_073_741_824, Double(state.memoryTotal) / 1_073_741_824)
                )
            }
            InfoRow(
                symbol: connection.isRemote ? "globe" : "wifi",
                title: "Connection",
                value: connection.phase == .connected
                    ? (connection.isRemote ? String(localized: "Remote via Tailscale") : String(localized: "On this Wi-Fi"))
                    : String(localized: "Not connected")
            )
        }
        .glassPanel()
    }

    // MARK: Face ID

    private var faceIDPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Unlock with Face ID", systemImage: "faceid")

            if !FaceUnlock.isAvailable {
                Text("This iPhone doesn't support Face ID unlock.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            } else if state?.unlockPasswordSaved != true {
                StepRow(number: 1, text: "On your Mac, open MacRemoteHelper and save your login password under \"Unlock with Face ID\".", done: false)
                StepRow(number: 2, text: "Then turn it on here.", done: false)
            } else if state?.unlockKeyRegistered != true || !connection.hasFaceUnlockKey {
                StepRow(number: 1, text: "Password saved on the Mac.", done: true)
                Button {
                    connection.enableFaceUnlock()
                } label: {
                    Label("Turn On Face ID Unlock", systemImage: "faceid")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(Theme.accent.opacity(0.75)).interactive(), in: .capsule)
            } else {
                HStack {
                    Label("Ready", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.battery)
                        .font(.headline)
                    Spacer()
                    Button {
                        connection.unlockMac()
                    } label: {
                        Label(connection.isUnlocking ? LocalizedStringKey("Unlocking…") : LocalizedStringKey("Unlock Now"), systemImage: "lock.open.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(Theme.battery.opacity(0.5)).interactive(), in: .capsule)
                    .disabled(connection.isUnlocking)
                }
                Text("Lock your Mac, then tap Unlock on the Remote tab. Face ID confirms it's you before the Mac types your password.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .glassPanel()
    }

    // MARK: Settings

    private var settingsPanel: some View {
        VStack(spacing: 4) {
            SettingsButton(symbol: "arrow.left.arrow.right", title: "Switch Mac") {
                connection.disconnect()
            }
            if let mac = connection.currentSavedMac {
                Divider().overlay(.white.opacity(0.1))
                SettingsButton(symbol: "network", title: "Remote address…", detail: mac.remoteHost) {
                    hostDraft = mac.manualHost ?? ""
                    editingHost = true
                }
                Divider().overlay(.white.opacity(0.1))
                SettingsButton(symbol: "trash", title: "Forget this Mac", tint: Theme.danger) {
                    confirmForget = true
                }
            }
        }
        .glassPanel(padding: 10)
    }

    // MARK: Formatting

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

    private func batteryDetail(_ battery: BatteryInfo) -> String {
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

    private func uptimeText(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 86_400 ? [.day, .hour] : [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: seconds) ?? "—"
    }
}

// MARK: - Rows

private struct InfoRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        HStack {
            Label(title, systemImage: symbol)
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text(verbatim: value)
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .font(.callout)
    }
}

private struct StepRow: View {
    let number: Int
    let text: LocalizedStringKey
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(done ? Theme.battery.opacity(0.3) : .white.opacity(0.12))
                if done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold))
                } else {
                    Text(verbatim: "\(number)").font(.caption.weight(.bold))
                }
            }
            .frame(width: 24, height: 24)
            .foregroundStyle(.white)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

private struct SettingsButton: View {
    let symbol: String
    let title: LocalizedStringKey
    var detail: String?
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: symbol)
                    .frame(width: 26)
                Text(title)
                Spacer()
                if let detail {
                    Text(verbatim: detail)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
