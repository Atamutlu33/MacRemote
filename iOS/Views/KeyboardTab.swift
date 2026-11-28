import SwiftUI
import UIKit

struct KeyboardTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var isTyping = false
    @State private var typed = ""
    @State private var modifiers: Set<KeyModifier> = []
    @State private var tapCount = 0

    private var isConnected: Bool { connection.phase == .connected }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                MacHeader(title: "Keyboard")
                Group {
                    echoPanel
                    modifierRow
                    shortcutsPanel
                    navigationPanel
                }
                .disabled(!isConnected)
                .opacity(isConnected ? 1 : 0.55)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.never)
        .background(
            KeyCapture(
                isActive: isTyping && isConnected,
                onText: handleText,
                onDelete: handleDelete
            )
            .frame(width: 1, height: 1)
            .opacity(0.01)
        )
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .onDisappear { isTyping = false }
    }

    // MARK: Panels

    private var echoPanel: some View {
        Button {
            withAnimation(.smooth) { isTyping.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionTitle(title: "Typing to Mac", systemImage: "keyboard")
                    Spacer()
                    Text(isTyping ? LocalizedStringKey("Hide keyboard") : LocalizedStringKey("Show keyboard"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                HStack(spacing: 2) {
                    Text(verbatim: typed.isEmpty ? " " : String(typed.suffix(60)))
                        .font(.system(.title3, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .truncationMode(.head)
                    if isTyping {
                        BlinkingCaret()
                    }
                    Spacer(minLength: 0)
                }
                if typed.isEmpty {
                    Text("Tap here and type: every key goes straight to your Mac. Dictation works too.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .glassPanel()
    }

    private var modifierRow: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                modifierChip(.command, symbol: "command")
                modifierChip(.option, symbol: "option")
                modifierChip(.control, symbol: "control")
                modifierChip(.shift, symbol: "shift")
            }
        }
    }

    private func modifierChip(_ modifier: KeyModifier, symbol: String) -> some View {
        let isOn = modifiers.contains(modifier)
        return Button {
            if isOn { modifiers.remove(modifier) } else { modifiers.insert(modifier) }
            tapCount += 1
        } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.plain)
        .glassEffect(isOn ? .regular.tint(Theme.accent.opacity(0.8)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 18))
    }

    private var shortcutsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Shortcuts", systemImage: "command")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(Shortcut.all) { shortcut in
                    Button {
                        fire(shortcut.stroke)
                    } label: {
                        VStack(spacing: 4) {
                            Text(verbatim: shortcut.keys)
                                .font(.system(.callout, design: .rounded).weight(.bold))
                                .foregroundStyle(.white)
                            Text(shortcut.title)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
                }
            }
        }
        .glassPanel()
    }

    private var navigationPanel: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(spacing: 10) {
                keyButton("esc", stroke: .key(.escape))
                keyButton("⇥", stroke: .key(.tab))
                keyButton("⌫", stroke: .key(.delete))
            }
            Spacer()
            VStack(spacing: 8) {
                arrowButton("chevron.up", .up)
                HStack(spacing: 8) {
                    arrowButton("chevron.left", .left)
                    arrowButton("chevron.down", .down)
                    arrowButton("chevron.right", .right)
                }
            }
            Spacer()
            Button {
                fire(.key(.returnKey))
            } label: {
                Image(systemName: "return")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 150)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(Theme.accent.opacity(0.6)).interactive(), in: .rect(cornerRadius: 22))
        }
        .glassPanel()
    }

    private func keyButton(_ label: String, stroke: KeyStroke) -> some View {
        Button {
            fire(stroke)
        } label: {
            Text(verbatim: label)
                .font(.system(.callout, design: .rounded).weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 42)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    private func arrowButton(_ symbol: String, _ key: SpecialKey) -> some View {
        Button {
            fire(.key(key))
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        .buttonRepeatBehavior(.enabled)
    }

    // MARK: Sending

    /// Sends a key, adding any modifiers that are switched on (they reset after one use).
    private func fire(_ stroke: KeyStroke) {
        var combined = stroke
        let extra = modifiers.filter { !combined.modifiers.contains($0) }
        combined.modifiers.append(contentsOf: KeyModifier.allCases.filter { extra.contains($0) })
        modifiers.removeAll()
        tapCount += 1
        connection.send(.keyStroke(combined))
    }

    private func handleText(_ text: String) {
        if !modifiers.isEmpty, text.count == 1 {
            if text == "\n" {
                fire(.key(.returnKey))
            } else {
                fire(.char(text))
            }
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
            .fill(Theme.accent)
            .frame(width: 2, height: 22)
            .opacity(visible ? 1 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.55).repeatForever()) { visible = false }
            }
    }
}

// MARK: - Hidden key capture

/// Invisible view that shows the system keyboard and forwards every key.
final class KeyCaptureView: UIView, UIKeyInput {
    var onText: ((String) -> Void)?
    var onDelete: (() -> Void)?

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
}

struct KeyCapture: UIViewRepresentable {
    var isActive: Bool
    var onText: (String) -> Void
    var onDelete: () -> Void

    func makeUIView(context: Context) -> KeyCaptureView {
        let view = KeyCaptureView()
        view.onText = onText
        view.onDelete = onDelete
        return view
    }

    func updateUIView(_ view: KeyCaptureView, context: Context) {
        view.onText = onText
        view.onDelete = onDelete
        let shouldBeActive = isActive
        DispatchQueue.main.async {
            if shouldBeActive, !view.isFirstResponder {
                view.becomeFirstResponder()
            } else if !shouldBeActive, view.isFirstResponder {
                view.resignFirstResponder()
            }
        }
    }
}
