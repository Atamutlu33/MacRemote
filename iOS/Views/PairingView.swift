import SwiftUI

struct PairingView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var pin = ""

    private var isWorking: Bool { connection.phase != .needsPIN }

    var body: some View {
        ZStack {
            HardwareBackground()
            VStack(spacing: 18) {
                HStack {
                    Button {
                        connection.cancelPairing()
                    } label: {
                        Engraved("Cancel", size: 10, color: HW.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                    }
                    .buttonStyle(MetalKeyStyle(shape: .rounded(11)))
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text("Pair with \(connection.macName ?? "Mac")")
                        .textCase(.uppercase)
                        .lcdText(size: 13, weight: .semibold)
                    Text("Click the MacRemote icon in your Mac's menu bar and enter the 6-digit PIN shown there.")
                        .lcdText(size: 10, color: HW.orange.opacity(0.6))
                    HStack(spacing: 8) {
                        ForEach(0..<6, id: \.self) { index in
                            digitCell(index)
                            if index == 2 { Spacer().frame(width: 4) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    statusLine
                }
                .lcdScreen(padding: 18)

                keypad
                    .disabled(isWorking)
                    .opacity(isWorking ? 0.5 : 1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
        }
        .preferredColorScheme(.dark)
        .onChange(of: connection.pinError) { _, error in
            if error != nil { pin = "" }
        }
    }

    private func digitCell(_ index: Int) -> some View {
        let digits = Array(pin)
        let isCurrent = index == digits.count && !isWorking
        return Text(verbatim: index < digits.count ? String(digits[index]) : "–")
            .lcdText(size: 30, weight: .bold, color: index < digits.count ? HW.orange : HW.orange.opacity(0.25))
            .frame(width: 40, height: 54)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(HW.orange.opacity(isCurrent ? 0.9 : 0.15))
                    .frame(height: 2)
                    .shadow(color: HW.orange.opacity(isCurrent ? 0.8 : 0), radius: 4)
            }
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = connection.pinError {
            HStack(spacing: 8) {
                LED(isOn: true, color: HW.red, size: 6)
                Text(verbatim: error.uppercased())
                    .lcdText(size: 10, color: HW.red)
            }
        } else if isWorking {
            HStack(spacing: 8) {
                LED(isOn: true, size: 6)
                Text(connection.phase == .pairing ? LocalizedStringKey("Pairing…") : LocalizedStringKey("Connecting…"))
                    .textCase(.uppercase)
                    .lcdText(size: 10)
            }
        }
    }

    private var keypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(1...9, id: \.self) { number in
                digitKey(String(number))
            }
            Button {
                pin = ""
            } label: {
                Engraved("Clear", size: 9, color: HW.ink)
                    .frame(maxWidth: .infinity, minHeight: 62)
            }
            .buttonStyle(MetalKeyStyle(shape: .rounded(18)))
            digitKey("0")
            Button {
                if !pin.isEmpty { pin.removeLast() }
            } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 62)
            }
            .buttonStyle(MetalKeyStyle(shape: .rounded(18)))
        }
        .metalPlate(padding: 16)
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
                .font(.system(size: 26, weight: .medium, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 62)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(18)))
    }
}
