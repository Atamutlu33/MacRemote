import SwiftUI
import AppKit
import ApplicationServices
import ServiceManagement

struct MenuView: View {
    @ObservedObject var server: RemoteServer
    @State private var accessibilityGranted = AXIsProcessTrusted()
    @State private var screenGranted = CGPreflightScreenCaptureAccess()
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var unlockPassword = ""
    @State private var unlockError: String?
    @State private var isSavingPassword = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            pinBox
            if !accessibilityGranted {
                accessibilityBox
            }
            if !screenGranted {
                screenBox
            }
            unlockSection
            addressesSection
            devicesSection
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            accessibilityGranted = AXIsProcessTrusted()
            screenGranted = CGPreflightScreenCaptureAccess()
        }
        .onAppear {
            accessibilityGranted = AXIsProcessTrusted()
            screenGranted = CGPreflightScreenCaptureAccess()
            launchAtLogin = SMAppService.mainApp.status == .enabled
            server.refreshAddresses()
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "MacRemote").font(.headline)
                Text(server.isListening ? LocalizedStringKey("Ready – waiting for your iPhone") : LocalizedStringKey("Starting…"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Circle()
                .fill(server.isListening ? Color.green : Color.orange)
                .frame(width: 9, height: 9)
        }
    }

    private var pinBox: some View {
        VStack(spacing: 6) {
            Text("Pairing PIN")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: formattedPIN)
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .textSelection(.enabled)
            Text("Enter this PIN on your iPhone. A new PIN is created after each pairing.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("New PIN") { server.regeneratePIN() }
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private var accessibilityBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility permission needed", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text("The trackpad, keyboard and play/pause need this. Turn on MacRemoteHelper in System Settings → Privacy & Security → Accessibility.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Settings") { server.system.requestAccessibility() }
                Button("Reset Permission") { server.system.resetAccessibility() }
            }
            .controlSize(.small)
            Text("Already switched on but still shown here? Click Reset Permission, then switch MacRemoteHelper on again in the list.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var screenBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Screen Recording for the Screen tab", systemImage: "rectangle.on.rectangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("To see your Mac's screen on the iPhone, turn on MacRemoteHelper in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen MacRemoteHelper.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Settings") {
                    server.screen.requestPermission()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Button("Quit & Reopen") { Self.relaunch() }
            }
            .controlSize(.small)
        }
    }

    private static func relaunch() {
        let path = Bundle.main.bundlePath
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", path]
        try? process.run()
        NSApp.terminate(nil)
    }

    private var unlockSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Unlock with Face ID", systemImage: "faceid")
                .font(.caption)
                .foregroundStyle(.secondary)
            if server.unlockPasswordSaved {
                HStack {
                    Label("Password saved", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                        .font(.callout)
                    Spacer()
                    Button("Remove") { server.deleteUnlockPassword() }
                        .controlSize(.small)
                }
                Text("On your iPhone, open the Mac tab and turn on Face ID unlock.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let attempt = server.lastUnlockAttempt {
                    Text("Last attempt: \(attempt)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Enter your Mac login password once. It stays in this Mac's Keychain and is typed into the lock screen only after Face ID succeeds on your iPhone.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    SecureField("Mac password", text: $unlockPassword)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(savePassword)
                    Button("Save", action: savePassword)
                        .disabled(unlockPassword.isEmpty || isSavingPassword)
                }
                if let unlockError {
                    Text(verbatim: unlockError).font(.caption2).foregroundStyle(.red)
                }
            }
        }
    }

    private func savePassword() {
        guard !unlockPassword.isEmpty else { return }
        isSavingPassword = true
        do {
            try server.saveUnlockPassword(unlockPassword)
            unlockError = nil
        } catch {
            unlockError = error.localizedDescription
        }
        unlockPassword = ""
        isSavingPassword = false
    }

    private var addressesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Addresses").font(.caption).foregroundStyle(.secondary)
            if server.addresses.isEmpty {
                Text("No network connection").font(.callout)
            }
            ForEach(server.addresses, id: \.self) { address in
                HStack {
                    Text(verbatim: address)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                    if isTailscaleAddress(address) {
                        Text("Tailscale – for remote use")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.blue.opacity(0.15), in: Capsule())
                    }
                    Spacer()
                }
            }
            Text(verbatim: "Port \(RemoteProtocol.defaultPort)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var devicesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Paired devices").font(.caption).foregroundStyle(.secondary)
            if server.devices.isEmpty {
                Text("None yet").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(server.devices) { device in
                HStack {
                    Image(systemName: "iphone")
                    Text(verbatim: device.name)
                    if server.connectedClientIDs.contains(device.id) {
                        Text("Connected")
                            .font(.caption2)
                            .foregroundStyle(.green)
                    }
                    Spacer()
                    Button {
                        server.unpair(device.id)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help(Text("Remove"))
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Open at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in
                    setLaunchAtLogin(enabled)
                }
            if let loginError {
                Text(verbatim: loginError).font(.caption2).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Quit MacRemote") { NSApp.terminate(nil) }
            }
        }
    }

    // MARK: Helpers

    private var formattedPIN: String {
        let pin = server.pin
        guard pin.count == 6 else { return pin }
        return "\(pin.prefix(3)) \(pin.suffix(3))"
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
