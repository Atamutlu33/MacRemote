import SwiftUI

struct PairingView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var pin = ""
    @FocusState private var isFocused: Bool

    private var isWorking: Bool { connection.phase != .needsPIN }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.tint)
                    .padding(.top, 24)

                Text("Pair with \(connection.macName ?? "Mac")")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)

                Text("Click the MacRemote icon in your Mac's menu bar and enter the 6-digit PIN shown there.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                TextField(text: $pin) {
                    Text(verbatim: "000000")
                }
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 38, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .disabled(isWorking)
                .padding(.vertical, 12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                        .foregroundStyle(.red)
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
    }
}
