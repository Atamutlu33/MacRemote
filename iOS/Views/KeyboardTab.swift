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
                ScreenHeader(screen: "Keyboard")
                    .padding(.bottom, 2)
                typingCard
                if !isTyping {
                    modifierRow
                    shortcutsCard
                    navigationCard
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, isTyping ? 16 : 110)
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.5)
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

    // MARK: Typing card

    private var typingCard: some View {
        Button {
            isTyping.toggle()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Typing to Mac")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(UI.secondary)
                    Spacer()
                    Text(isTyping ? LocalizedStringKey("Hide keyboard") : LocalizedStringKey("Tap to type"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(UI.blue)
                }
                HStack(alignment: .lastTextBaseline, spacing: 1) {
                    Text(verbatim: typed.isEmpty ? " " : String(typed.suffix(80)))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .truncationMode(.head)
                    if isTyping { BlinkingCaret() }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 48, alignment: .topLeading)
                if typed.isEmpty && !isTyping {
                    Text("Every key goes straight to your Mac. Dictation works too.")
                        .font(.system(size: 13))
                        .foregroundStyle(UI.secondary)
                }
            }
            .card()
        }
        .buttonStyle(PressStyle(scale: 0.99))
    }

    // MARK: Cards (keyboard hidden)

    private var modifierRow: some View {
        HStack(spacing: 10) {
            ForEach(KeyModifier.allCases, id: \.self) { modifier in
                modifierKey(modifier, height: 54)
            }
        }
    }

    private var shortcutsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Shortcuts")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(UI.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Shortcut.all) { shortcut in
                    Button {
                        fire(shortcut.stroke)
                    } label: {
                        VStack(spacing: 4) {
                            Text(verbatim: shortcut.keys)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(shortcut.title)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(UI.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .card()
    }

    private var navigationCard: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 8) {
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
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 66, height: 146)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text(verbatim: "Return"))
        }
        .card()
    }

    // MARK: Strip above the keyboard

    private var typingStrip: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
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
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            Button {
                isTyping = false
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 50, height: 40)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text("Hide keyboard"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            UI.card
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var stripDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: 24)
            .padding(.horizontal, 3)
    }

    // MARK: Keys

    private func modifierKey(_ modifier: KeyModifier, height: CGFloat, width: CGFloat? = nil) -> some View {
        let isOn = modifiers.contains(modifier)
        return Button {
            if isOn { modifiers.remove(modifier) } else { modifiers.insert(modifier) }
        } label: {
            Image(systemName: symbol(for: modifier))
                .font(.system(size: height > 44 ? 18 : 15, weight: .semibold))
                .foregroundStyle(isOn ? Color.black : Color.white)
                .frame(maxWidth: width ?? .infinity, minHeight: height)
                .frame(width: width)
                .background(isOn ? Color.white : UI.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressStyle())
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
                    Text(verbatim: label)
                        .font(.system(size: 14, weight: .semibold))
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 60, height: 44)
            .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
    }

    private func stripKey(label: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let label {
                    Text(verbatim: label)
                        .font(.system(size: 13, weight: .semibold))
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 44, height: 40)
            .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
    }

    private func arrowKey(_ symbol: String, _ key: SpecialKey) -> some View {
        Button {
            fire(.key(key))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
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

private struct BlinkingCaret: View {
    @State private var visible = true

    var body: some View {
        Rectangle()
            .fill(UI.blue)
            .frame(width: 2, height: 22)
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
