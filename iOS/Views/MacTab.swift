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
                StatusDisplay(screen: "Mac")
                metersDisplay
                faceIDPlate
                settingsPlate
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 120)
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

    // MARK: Meters

    private var metersDisplay: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let state {
                if let battery = state.battery {
                    MeterLine(
                        label: "Battery",
                        value: "\(battery.percent)%",
                        detail: batteryDetail(battery),
                        fraction: Double(battery.percent) / 100,
                        color: { position in position < 0.2 ? HW.red : (battery.isCharging ? HW.green : HW.orange) }
                    )
                }
                MeterLine(
                    label: "CPU",
                    value: "\(Int((state.cpu * 100).rounded()))%",
                    detail: nil,
                    fraction: state.cpu,
                    color: { position in position > 0.8 ? HW.red : (position > 0.6 ? HW.orange : HW.green) }
                )
                MeterLine(
                    label: "Memory",
                    value: String(format: "%.1f GB", Double(state.memoryUsed) / 1_073_741_824),
                    detail: String(format: "/ %.0f GB", Double(state.memoryTotal) / 1_073_741_824),
                    fraction: state.memoryTotal > 0 ? Double(state.memoryUsed) / Double(state.memoryTotal) : 0,
                    color: { position in position > 0.85 ? HW.red : HW.orange }
                )
                HStack {
                    readout("Uptime", uptimeText(state.uptime))
                    Spacer()
                    readout("Link", connection.isRemote ? String(localized: "Tailscale") : String(localized: "Wi-Fi"))
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(HW.orange)
                    Text("Waiting for the Mac…")
                        .textCase(.uppercase)
                        .lcdText(size: 12)
                }
                .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .lcdScreen(padding: 18)
    }

    private func readout(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .textCase(.uppercase)
                .lcdText(size: 9, color: HW.orange.opacity(0.55))
            Text(verbatim: value.uppercased())
                .lcdText(size: 15, weight: .semibold)
        }
    }

    // MARK: Face ID

    private var faceIDPlate: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Engraved("Unlock with Face ID")
                Spacer()
                LED(isOn: isFaceIDReady, color: HW.green, size: 7)
            }

            if !FaceUnlock.isAvailable {
                Text("This iPhone doesn't support Face ID unlock.")
                    .font(.footnote)
                    .foregroundStyle(HW.inkDim)
            } else if state?.unlockPasswordSaved != true {
                StepLine(number: 1, text: "On your Mac, open MacRemoteHelper and save your login password under \"Unlock with Face ID\".", done: false)
                StepLine(number: 2, text: "Then turn it on here.", done: false)
            } else if !isFaceIDReady {
                StepLine(number: 1, text: "Password saved on the Mac.", done: true)
                Button {
                    connection.enableFaceUnlock()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "faceid")
                        Text("Turn On Face ID Unlock")
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(MetalKeyStyle(shape: .rounded(16), accent: true))
                .disabled(connection.phase != .connected)
            } else {
                Text("Lock your Mac, then tap Unlock on the Remote tab. Face ID confirms it's you before the Mac types your password.")
                    .font(.footnote)
                    .foregroundStyle(HW.inkDim)
                HStack(spacing: 10) {
                    Button {
                        connection.unlockMac()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.open.fill")
                            Text(connection.isUnlocking ? LocalizedStringKey("Unlocking…") : LocalizedStringKey("Unlock Now"))
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(MetalKeyStyle(shape: .rounded(14), accent: true))
                    .disabled(connection.isUnlocking || connection.phase != .connected)

                    Button {
                        connection.enableFaceUnlock()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Engraved("Re-pair key", size: 9, color: HW.ink)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(MetalKeyStyle(shape: .rounded(14)))
                    .disabled(connection.phase != .connected)
                }
            }
        }
        .metalPlate()
    }

    private var isFaceIDReady: Bool {
        state?.unlockKeyRegistered == true && state?.unlockPasswordSaved == true && connection.hasFaceUnlockKey
    }

    // MARK: Settings

    private var settingsPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            Engraved("Settings")
            SettingsKey(symbol: "arrow.left.arrow.right", title: "Switch Mac") {
                connection.disconnect()
            }
            if let mac = connection.currentSavedMac {
                SettingsKey(symbol: "network", title: "Remote address…", detail: mac.remoteHost) {
                    hostDraft = mac.manualHost ?? ""
                    editingHost = true
                }
                SettingsKey(symbol: "trash", title: "Forget this Mac", destructive: true) {
                    confirmForget = true
                }
            }
        }
        .metalPlate()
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

private struct MeterLine: View {
    let label: LocalizedStringKey
    let value: String
    let detail: String?
    let fraction: Double
    let color: (Double) -> Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .textCase(.uppercase)
                    .lcdText(size: 10, color: HW.orange.opacity(0.6))
                Spacer()
                if let detail {
                    Text(verbatim: detail.uppercased())
                        .lcdText(size: 10, color: HW.orange.opacity(0.5))
                }
                Text(verbatim: value)
                    .lcdText(size: 16, weight: .semibold)
                    .contentTransition(.numericText())
            }
            SegmentMeter(value: fraction, segments: 26, color: color)
        }
    }
}

private struct StepLine: View {
    let number: Int
    let text: LocalizedStringKey
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                KeyCap(shape: .circle)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(HW.green)
                } else {
                    Text(verbatim: "\(number)").font(.system(size: 11, weight: .bold)).foregroundStyle(HW.ink)
                }
            }
            .frame(width: 24, height: 24)
            Text(text)
                .font(.footnote)
                .foregroundStyle(HW.ink.opacity(0.85))
        }
    }
}

private struct SettingsKey: View {
    let symbol: String
    let title: LocalizedStringKey
    var detail: String?
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 22)
                    .foregroundStyle(destructive ? HW.red : HW.ink)
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(destructive ? HW.red : HW.ink)
                Spacer()
                if let detail {
                    Text(verbatim: detail)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(HW.inkDim)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(HW.inkFaint)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(14)))
    }
}
