import SwiftUI
import UIKit

struct KeyboardTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var isTyping = false
    @State private var typed = ""
    @State private var modifiers: Set<KeyModifier> = []

    private var isConnected: Bool { connection.phase == .connected }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                StatusDisplay(screen: "Keyboard")
                displayPanel
                if !isTyping {
                    modifierPlate
                    shortcutsPlate
                    navigationPlate
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, isTyping ? 16 : 120)
            .disabled(!isConnected)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if isTyping {
                typingStrip
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(
            KeyCapture(
                isActive: isTyping && isConnected,
                onText: handleText,
                onDelete: handleDelete,
                onResign: { withAnimation(.smooth) { isTyping = false } }
            )
            .frame(width: 1, height: 1)
            .opacity(0.01)
        )
        .animation(.smooth(duration: 0.3), value: isTyping)
        .onDisappear { isTyping = false }
    }

    // MARK: Display

    private var displayPanel: some View {
        Button {
            isTyping.toggle()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Typing to Mac")
                        .textCase(.uppercase)
                        .lcdText(size: 10, color: HW.orange.opacity(0.6))
                    Spacer()
                    HStack(spacing: 6) {
                        LED(isOn: isTyping, size: 6)
                        Text(isTyping ? LocalizedStringKey("Live") : LocalizedStringKey("Tap to type"))
                            .textCase(.uppercase)
                            .lcdText(size: 10, color: HW.orange.opacity(isTyping ? 1 : 0.6))
                    }
                }
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text(verbatim: typed.isEmpty ? "_" : String(typed.suffix(80)))
                        .lcdText(size: 20)
                        .lineLimit(3)
                        .truncationMode(.head)
                        .opacity(typed.isEmpty && !isTyping ? 0.3 : 1)
                    if isTyping { BlockCursor() }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 56, alignment: .topLeading)
                if !isTyping {
                    Text("Every key goes straight to your Mac. Dictation works too.")
                        .lcdText(size: 10, color: HW.orange.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .lcdScreen(padding: 16)
    }

    // MARK: Plates (keyboard hidden)

    private var modifierPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            Engraved("Modifiers")
            HStack(spacing: 10) {
                ForEach(KeyModifier.allCases, id: \.self) { modifier in
                    modifierKey(modifier, height: 54)
                }
            }
        }
        .metalPlate()
    }

    private var shortcutsPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            Engraved("Shortcuts")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(Shortcut.all) { shortcut in
                    Button {
                        fire(shortcut.stroke)
                    } label: {
                        VStack(spacing: 5) {
                            Text(verbatim: shortcut.keys)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                            Engraved(shortcut.title, size: 7.5)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                    }
                    .buttonStyle(MetalKeyStyle(shape: .rounded(13)))
                }
            }
        }
        .metalPlate()
    }

    private var navigationPlate: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 10) {
                smallKey(label: "esc") { fire(.key(.escape)) }
                smallKey(symbol: "arrow.right.to.line") { fire(.key(.tab)) }
                smallKey(symbol: "delete.left") { fire(.key(.delete)) }
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                arrowKey("chevron.up", .up)
                HStack(spacing: 8) {
                    arrowKey("chevron.left", .left)
                    arrowKey("chevron.down", .down)
                    arrowKey("chevron.right", .right)
                }
            }
            Spacer(minLength: 0)
            Button {
                fire(.key(.returnKey))
            } label: {
                Image(systemName: "return")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 70, height: 150)
            }
            .buttonStyle(MetalKeyStyle(shape: .rounded(18), accent: true))
        }
        .metalPlate()
    }

    // MARK: Strip above the keyboard

    private var typingStrip: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    ForEach(KeyModifier.allCases, id: \.self) { modifier in
                        modifierKey(modifier, height: 40, width: 44)
                    }
                    stripDivider
                    stripKey(label: "esc") { fire(.key(.escape)) }
                    stripKey(symbol: "arrow.right.to.line") { fire(.key(.tab)) }
                    stripDivider
                    stripKey(symbol: "arrow.left") { fire(.key(.left)) }
                    stripKey(symbol: "arrow.down") { fire(.key(.down)) }
                    stripKey(symbol: "arrow.up") { fire(.key(.up)) }
                    stripKey(symbol: "arrow.right") { fire(.key(.right)) }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)

            Button {
                isTyping = false
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 50, height: 40)
            }
            .buttonStyle(MetalKeyStyle(shape: .rounded(11), accent: true))
            .accessibilityLabel(Text("Hide keyboard"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            Rectangle()
                .fill(LinearGradient(colors: [HW.metalHigh, HW.metalLow], startPoint: .top, endPoint: .bottom))
                .overlay(BrushedTexture(intensity: 0.06, seed: 5))
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var stripDivider: some View {
        Rectangle()
            .fill(Color.black.opacity(0.45))
            .frame(width: 1, height: 26)
            .padding(.horizontal, 3)
    }

    // MARK: Keys

    private func modifierKey(_ modifier: KeyModifier, height: CGFloat, width: CGFloat? = nil) -> some View {
        let isOn = modifiers.contains(modifier)
        return Button {
            if isOn { modifiers.remove(modifier) } else { modifiers.insert(modifier) }
        } label: {
            VStack(spacing: 4) {
                LED(isOn: isOn, size: 5)
                Image(systemName: symbol(for: modifier))
                    .font(.system(size: height > 44 ? 17 : 14, weight: .semibold))
            }
            .frame(maxWidth: width ?? .infinity, minHeight: height)
            .frame(width: width)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(12), lit: isOn))
    }

    private func symbol(for modifier: KeyModifier) -> String {
        switch modifier {
        case .command: return "command"
        case .option: return "option"
        case .control: return "control"
        case .shift: return "shift"
        }
    }

    private func smallKey(label: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let label {
                    Text(verbatim: label.uppercased())
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .frame(width: 62, height: 44)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(12)))
        .buttonRepeatBehavior(.enabled)
    }

    private func stripKey(label: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let label {
                    Text(verbatim: label.uppercased())
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                }
            }
            .frame(width: 44, height: 40)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(11)))
        .buttonRepeatBehavior(.enabled)
    }

    private func arrowKey(_ symbol: String, _ key: SpecialKey) -> some View {
        Button {
            fire(.key(key))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 50, height: 50)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(13)))
        .buttonRepeatBehavior(.enabled)
    }

    // MARK: Sending

    /// Sends a key, adding any modifiers that are switched on (they reset after one use).
    private func fire(_ stroke: KeyStroke) {
        var combined = stroke
        let extra = modifiers.filter { !combined.modifiers.contains($0) }
        combined.modifiers.append(contentsOf: KeyModifier.allCases.filter { extra.contains($0) })
        modifiers.removeAll()
        connection.send(.keyStroke(combined))
    }

    private func handleText(_ text: String) {
        if !modifiers.isEmpty, text.count == 1 {
            fire(text == "\n" ? .key(.returnKey) : .char(text))
            return
        }
        connection.send(.typeText(text))
        typed += text == "\n" ? "⏎" : text
        if typed.count > 400 { typed = String(typed.suffix(200)) }
    }

    private func handleDelete() {
        if !modifiers.isEmpty {
            fire(.key(.delete))
            return
        }
        connection.send(.keyStroke(.key(.delete)))
        if !typed.isEmpty { typed.removeLast() }
    }
}

// MARK: - Shortcut list

private struct Shortcut: Identifiable {
    let id = UUID()
    let keys: String
    let title: LocalizedStringKey
    let stroke: KeyStroke

    static let all: [Shortcut] = [
        Shortcut(keys: "⌘C", title: "Copy", stroke: .char("c", [.command])),
        Shortcut(keys: "⌘V", title: "Paste", stroke: .char("v", [.command])),
        Shortcut(keys: "⌘X", title: "Cut", stroke: .char("x", [.command])),
        Shortcut(keys: "⌘Z", title: "Undo", stroke: .char("z", [.command])),
        Shortcut(keys: "⇧⌘Z", title: "Redo", stroke: .char("z", [.command, .shift])),
        Shortcut(keys: "⌘A", title: "Select All", stroke: .char("a", [.command])),
        Shortcut(keys: "⌘F", title: "Find", stroke: .char("f", [.command])),
        Shortcut(keys: "⌘S", title: "Save", stroke: .char("s", [.command])),
        Shortcut(keys: "⌘T", title: "New Tab", stroke: .char("t", [.command])),
        Shortcut(keys: "⌘W", title: "Close", stroke: .char("w", [.command])),
        Shortcut(keys: "⌃⇥", title: "Next Tab", stroke: .key(.tab, [.control])),
        Shortcut(keys: "⌃⇧⇥", title: "Prev. Tab", stroke: .key(.tab, [.control, .shift])),
        Shortcut(keys: "⌘⇥", title: "Switch App", stroke: .key(.tab, [.command])),
        Shortcut(keys: "⌘␣", title: "Spotlight", stroke: .key(.space, [.command])),
        Shortcut(keys: "⌘Q", title: "Quit App", stroke: .char("q", [.command])),
        Shortcut(keys: "⌦", title: "Delete →", stroke: .key(.forwardDelete)),
    ]
}

private struct BlockCursor: View {
    @State private var visible = true

    var body: some View {
        Rectangle()
            .fill(HW.orange)
            .frame(width: 11, height: 20)
            .shadow(color: HW.orange.opacity(0.7), radius: 4)
            .opacity(visible ? 1 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.5).repeatForever()) { visible = false }
            }
    }
}

// MARK: - Hidden key capture

/// Invisible view that shows the system keyboard and forwards every key.
final class KeyCaptureView: UIView, UIKeyInput {
    var onText: ((String) -> Void)?
    var onDelete: (() -> Void)?
    var onResign: (() -> Void)?

    var hasText: Bool { true }
    override var canBecomeFirstResponder: Bool { true }

    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var keyboardAppearance: UIKeyboardAppearance = .dark
    var returnKeyType: UIReturnKeyType = .default

    func insertText(_ text: String) {
        onText?(text)
    }

    func deleteBackward() {
        onDelete?()
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onResign?() }
        return resigned
    }
}

struct KeyCapture: UIViewRepresentable {
    var isActive: Bool
    var onText: (String) -> Void
    var onDelete: () -> Void
    var onResign: () -> Void

    func makeUIView(context: Context) -> KeyCaptureView {
        let view = KeyCaptureView()
        configure(view)
        return view
    }

    func updateUIView(_ view: KeyCaptureView, context: Context) {
        configure(view)
        let shouldBeActive = isActive
        DispatchQueue.main.async {
            if shouldBeActive, !view.isFirstResponder {
                view.becomeFirstResponder()
            } else if !shouldBeActive, view.isFirstResponder {
                _ = view.resignFirstResponder()
            }
        }
    }

    private func configure(_ view: KeyCaptureView) {
        view.onText = onText
        view.onDelete = onDelete
        view.onResign = onResign
    }
}
