import SwiftUI

struct MacTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var editingHost = false
    @State private var hostDraft = ""
    @State private var confirmForget = false

    private var state: MacState? { connection.state }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(screen: "Mac")
                    .padding(.bottom, 2)
                statusCard
                detailsCard
                faceIDCard
                settingsCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 110)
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

    // MARK: Status

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Status")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(UI.secondary)
            if let state {
                if let battery = state.battery {
                    StatBar(
                        title: "Battery",
                        value: "\(battery.percent)%",
                        fraction: Double(battery.percent) / 100,
                        tint: battery.percent <= 20 && !battery.onAC ? UI.red : (battery.isCharging ? UI.green : .white)
                    )
                }
                StatBar(
                    title: "CPU",
                    value: "\(Int((state.cpu * 100).rounded()))%",
                    fraction: state.cpu,
                    tint: state.cpu > 0.85 ? UI.orange : .white
                )
                StatBar(
                    title: "Memory",
                    value: String(format: "%.1f / %.0f GB", Double(state.memoryUsed) / 1_073_741_824, Double(state.memoryTotal) / 1_073_741_824),
                    fraction: state.memoryTotal > 0 ? Double(state.memoryUsed) / Double(state.memoryTotal) : 0,
                    tint: .white
                )
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("Waiting for the Mac…")
                        .foregroundStyle(UI.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 100)
            }
        }
        .foregroundStyle(.white)
        .card()
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            if let battery = state?.battery {
                InfoRow(title: "Power", value: batteryDetail(battery))
                RowDivider()
            }
            if let state {
                InfoRow(title: "Uptime", value: uptimeText(state.uptime))
                RowDivider()
            }
            InfoRow(
                title: "Connection",
                value: connection.phase == .connected
                    ? (connection.isRemote ? String(localized: "Remote via Tailscale") : String(localized: "On this Wi-Fi"))
                    : String(localized: "Not connected")
            )
        }
        .card(padding: 0)
    }

    // MARK: Face ID

    private var faceIDCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Unlock with Face ID")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(UI.secondary)
                Spacer()
                if isFaceIDReady {
                    Label("Ready", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(UI.green)
                }
            }

            if !FaceUnlock.isAvailable {
                Text("This iPhone doesn't support Face ID unlock.")
                    .font(.system(size: 14))
                    .foregroundStyle(UI.tertiary)
            } else if state?.unlockPasswordSaved != true {
                StepRow(number: 1, text: "On your Mac, open MacRemoteHelper and save your login password under \"Unlock with Face ID\".", done: false)
                StepRow(number: 2, text: "Then turn it on here.", done: false)
            } else if !isFaceIDReady {
                StepRow(number: 1, text: "Password saved on the Mac.", done: true)
                Button {
                    connection.enableFaceUnlock()
                } label: {
                    Label("Turn On Face ID Unlock", systemImage: "faceid")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(UI.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressStyle())
                .disabled(connection.phase != .connected)
            } else {
                Text("Lock your Mac, then tap Unlock on the Remote tab. Face ID confirms it's you before the Mac types your password.")
                    .font(.system(size: 14))
                    .foregroundStyle(UI.tertiary)
                HStack(spacing: 10) {
                    Button {
                        connection.unlockMac()
                    } label: {
                        Label(connection.isUnlocking ? LocalizedStringKey("Unlocking…") : LocalizedStringKey("Unlock Now"), systemImage: "lock.open")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(UI.blue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(connection.isUnlocking || connection.phase != .connected)

                    Button {
                        connection.enableFaceUnlock()
                    } label: {
                        Label("Re-pair key", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(connection.phase != .connected)
                }
            }
        }
        .card()
    }

    private var isFaceIDReady: Bool {
        state?.unlockKeyRegistered == true && state?.unlockPasswordSaved == true && connection.hasFaceUnlockKey
    }

    // MARK: Settings

    private var settingsCard: some View {
        VStack(spacing: 0) {
            SettingsRow(symbol: "arrow.left.arrow.right", title: "Switch Mac") {
                connection.disconnect()
            }
            if let mac = connection.currentSavedMac {
                RowDivider()
                SettingsRow(symbol: "network", title: "Remote address…", detail: mac.remoteHost) {
                    hostDraft = mac.manualHost ?? ""
                    editingHost = true
                }
                RowDivider()
                SettingsRow(symbol: "trash", title: "Forget this Mac", destructive: true) {
                    confirmForget = true
                }
            }
        }
        .card(padding: 0)
    }

    // MARK: Formatting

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

// MARK: - Pieces

private struct StatBar: View {
    let title: LocalizedStringKey
    let value: String
    let fraction: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                Spacer()
                Text(verbatim: value)
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(UI.cardRaised)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(8, geometry.size.width * min(max(fraction, 0), 1)))
                }
            }
            .frame(height: 8)
            .animation(.smooth(duration: 0.5), value: fraction)
        }
    }
}

private struct InfoRow: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            Text(verbatim: value)
                .foregroundStyle(UI.secondary)
                .monospacedDigit()
        }
        .font(.system(size: 15))
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
    }
}

private struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, 16)
    }
}

private struct StepRow: View {
    let number: Int
    let text: LocalizedStringKey
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(done ? UI.green : UI.cardRaised)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                } else {
                    Text(verbatim: "\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                }
            }
            .frame(width: 24, height: 24)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(UI.tertiary)
        }
    }
}

private struct SettingsRow: View {
    let symbol: String
    let title: LocalizedStringKey
    var detail: String?
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 15))
                Spacer()
                if let detail {
                    Text(verbatim: detail)
                        .font(.system(size: 14))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
            .foregroundStyle(destructive ? UI.red : .white)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.99))
    }
}
