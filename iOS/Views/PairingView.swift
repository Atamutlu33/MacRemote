import SwiftUI

struct PairingView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var pin = ""
    @FocusState private var isFocused: Bool

    private var isWorking: Bool { connection.phase != .needsPIN }

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 92, height: 92)
                    .glassEffect(.regular.tint(Theme.accent.opacity(0.6)), in: .circle)
                    .padding(.top, 28)

                VStack(spacing: 8) {
                    Text("Pair with \(connection.macName ?? "Mac")")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .multilineTextAlignment(.center)
                    Text("Click the MacRemote icon in your Mac's menu bar and enter the 6-digit PIN shown there.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                PINDigits(pin: pin)
                    .overlay {
                        TextField(text: $pin) { Text(verbatim: "") }
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .focused($isFocused)
                            .foregroundStyle(.clear)
                            .tint(.clear)
                            .disabled(isWorking)
                    }
                    .onTapGesture { isFocused = true }
                    .onChange(of: pin) { _, value in
                        let digits = String(value.filter(\.isNumber).prefix(6))
                        if digits != value {
                            pin = digits
                            return
                        }
                        if digits.count == 6 {
                            connection.submitPIN(digits)
                        }
                    }

                if let error = connection.pinError {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                }

                if isWorking {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(connection.phase == .pairing ? LocalizedStringKey("Pairing…") : LocalizedStringKey("Connecting…"))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { AppBackground() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { connection.cancelPairing() }
                }
            }
            .onAppear { isFocused = true }
            .onChange(of: connection.pinError) { _, error in
                if error != nil { pin = "" }
            }
            .onChange(of: connection.phase) { _, phase in
                if phase == .needsPIN { isFocused = true }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Six glass boxes showing the typed digits.
private struct PINDigits: View {
    let pin: String

    var body: some View {
        let digits = Array(pin)
        return GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { index in
                    Text(verbatim: index < digits.count ? String(digits[index]) : "")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 60)
                        .glassEffect(
                            index == digits.count ? .regular.tint(Theme.accent.opacity(0.45)) : .regular,
                            in: .rect(cornerRadius: 14)
                        )
                        .padding(.leading, index == 3 ? 8 : 0)
                }
            }
        }
    }
}
