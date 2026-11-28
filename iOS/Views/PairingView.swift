import SwiftUI

/// Passcode-style pairing screen: six dots and a round keypad.
struct PairingView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var pin = ""
    @State private var shake = 0

    private var isWorking: Bool { connection.phase != .needsPIN }

    var body: some View {
        ZStack {
            UI.background.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Cancel") { connection.cancelPairing() }
                        .font(.system(size: 17))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)

                Spacer(minLength: 12)

                VStack(spacing: 10) {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.bottom, 6)
                    Text("Pair with \(connection.macName ?? "Mac")")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("Click the MacRemote icon in your Mac's menu bar and enter the 6-digit PIN shown there.")
                        .font(.system(size: 14))
                        .foregroundStyle(UI.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                HStack(spacing: 18) {
                    ForEach(0..<6, id: \.self) { index in
                        Circle()
                            .strokeBorder(Color.white, lineWidth: 1.5)
                            .background(Circle().fill(index < pin.count ? Color.white : Color.clear))
                            .frame(width: 14, height: 14)
                    }
                }
                .padding(.top, 28)
                .modifier(Shake(animatableData: CGFloat(shake)))

                Group {
                    if let error = connection.pinError {
                        Text(verbatim: error)
                            .foregroundStyle(UI.red)
                    } else if isWorking {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(.white)
                            Text(connection.phase == .pairing ? LocalizedStringKey("Pairing…") : LocalizedStringKey("Connecting…"))
                                .foregroundStyle(UI.secondary)
                        }
                    } else {
                        Text(verbatim: " ")
                    }
                }
                .font(.system(size: 14, weight: .medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .frame(minHeight: 44)
                .padding(.top, 10)

                Spacer(minLength: 12)

                keypad
                    .disabled(isWorking)
                    .opacity(isWorking ? 0.4 : 1)
                    .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: connection.pinError) { _, error in
            if error != nil {
                pin = ""
                withAnimation(.default) { shake += 1 }
            }
        }
        .sensoryFeedback(.error, trigger: shake)
    }

    private var keypad: some View {
        VStack(spacing: 16) {
            ForEach([[1, 2, 3], [4, 5, 6], [7, 8, 9]], id: \.self) { row in
                HStack(spacing: 26) {
                    ForEach(row, id: \.self) { number in
                        digitKey(String(number))
                    }
                }
            }
            HStack(spacing: 26) {
                Color.clear.frame(width: 78, height: 78)
                digitKey("0")
                Button {
                    if !pin.isEmpty { pin.removeLast() }
                } label: {
                    Image(systemName: "delete.left")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(.white)
                        .frame(width: 78, height: 78)
                }
                .buttonStyle(PressStyle(scale: 0.9))
                .accessibilityLabel(Text("Delete"))
            }
        }
    }

    private func digitKey(_ digit: String) -> some View {
        Button {
            guard pin.count < 6 else { return }
            pin.append(digit)
            if pin.count == 6 {
                connection.submitPIN(pin)
            }
        } label: {
            Text(verbatim: digit)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: 78, height: 78)
                .background(UI.cardRaised, in: Circle())
        }
        .buttonStyle(PressStyle(scale: 0.9))
    }
}

/// Horizontal shake for a wrong PIN.
private struct Shake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}
