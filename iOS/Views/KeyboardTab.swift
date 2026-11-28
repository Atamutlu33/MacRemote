import SwiftUI
import UIKit

struct KeyboardTab: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Namespace private var segmentNamespace
    @State private var mode: Mode = .type
    @State private var isTyping = false
    @State private var typed = ""
    @State private var modifiers: Set<KeyModifier> = []

    enum Mode: CaseIterable {
        case type, shortcuts

        var title: LocalizedStringKey {
            switch self {
            case .type: return "Type"
            case .shortcuts: return "Shortcuts"
            }
        }
    }

    private var isConnected: Bool { connection.phase == .connected }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(screen: "Keyboard")
                    .padding(.bottom, 2)
                segmentedControl
                switch mode {
                case .type:
                    typingCard
                case .shortcuts:
                    shortcutSection("Editing", Shortcut.editing)
                    shortcutSection("Window & app", Shortcut.window)
                    navigationPad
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
        .animation(.smooth(duration: 0.3), value: mode)
        .onDisappear { isTyping = false }
    }

    // MARK: Segmented control

    private var segmentedControl: some View {
        HStack(spacing: 4) {
            ForEach(Mode.allCases, id: \.self) { item in
                Button {
                    select(item)
                } label: {
                    Text(item.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(mode == item ? Color.white : UI.secondary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if mode == item {
                                Capsule()
                                    .fill(Color(white: 0.23))
                                    .matchedGeometryEffect(id: "segment", in: segmentNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(UI.card, in: Capsule())
    }

    private func select(_ item: Mode) {
        guard item != mode else {
            if item == .type { isTyping.toggle() }
            return
        }
        withAnimation(.smooth(duration: 0.3)) {
            mode = item
            isTyping = item == .type
        }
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
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isTyping ? UI.green : UI.secondary)
                            .frame(width: 6, height: 6)
                        Text(isTyping ? LocalizedStringKey("Live") : LocalizedStringKey("Tap to type"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(UI.cardRaised, in: Capsule())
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
                .frame(minHeight: 56, alignment: .topLeading)
                if !isTyping {
                    Text("Every key goes straight to your Mac. Dictation works too.")
                        .font(.system(size: 13))
                        .foregroundStyle(UI.secondary)
                }
            }
            .card()
        }
        .buttonStyle(PressStyle(scale: 0.99))
    }

    // MARK: Shortcuts

    private func shortcutSection(_ title: LocalizedStringKey, _ items: [Shortcut]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(UI.secondary)
                .padding(.leading, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(items) { shortcut in
                    Button {
                        fire(shortcut.stroke)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: shortcut.symbol)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(height: 22)
                            Text(shortcut.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(verbatim: shortcut.keys)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(UI.secondary)
                        }
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .background(UI.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
    }

    private var navigationPad: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 6) {
                padKey(label: "esc") { fire(.key(.escape)) }
                padKey(symbol: "arrow.right.to.line") { fire(.key(.tab)) }
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                arrowKey("chevron.up", .up)
                HStack(spacing: 6) {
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
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 64, height: 98)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text(verbatim: "Return"))
        }
        .padding(.top, 6)
    }

    // MARK: Strip above the keyboard

    private var typingStrip: some View {
        HStack(spacing: 6) {
            stripGroup {
                ForEach(Array(KeyModifier.allCases.enumerated()), id: \.element) { index, modifier in
                    let isOn = modifiers.contains(modifier)
                    stripCell(width: 32, divider: index > 0, isOn: isOn) {
                        if isOn { modifiers.remove(modifier) } else { modifiers.insert(modifier) }
                    } content: {
                        Image(systemName: symbol(for: modifier))
                            .font(.system(size: 14, weight: .semibold))
                    }
                }
            }
            stripGroup {
                stripCell(width: 34, repeats: true) { fire(.key(.escape)) } content: {
                    Text(verbatim: "esc").font(.system(size: 13, weight: .semibold))
                }
                stripCell(width: 34, divider: true, repeats: true) { fire(.key(.tab)) } content: {
                    Image(systemName: "arrow.right.to.line").font(.system(size: 13, weight: .semibold))
                }
            }
            stripGroup {
                ForEach(Array(Self.stripArrows.enumerated()), id: \.offset) { index, arrow in
                    stripCell(width: 28, divider: index > 0, repeats: true) { fire(.key(arrow.key)) } content: {
                        Image(systemName: arrow.symbol).font(.system(size: 13, weight: .semibold))
                    }
                }
            }
            Button {
                isTyping = false
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 38, height: 40)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text("Hide keyboard"))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.vertical, 9)
        .background {
            UI.card
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private static let stripArrows: [(symbol: String, key: SpecialKey)] = [
        ("arrow.left", .left), ("arrow.down", .down), ("arrow.up", .up), ("arrow.right", .right),
    ]

    private func stripGroup<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 0) { content() }
            .background(UI.cardRaised)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func stripCell<Content: View>(
        width: CGFloat,
        divider: Bool = false,
        isOn: Bool = false,
        repeats: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: action) {
            content()
                .foregroundStyle(isOn ? Color.black : Color.white)
                .frame(width: width, height: 40)
                .background(isOn ? Color.white : Color.clear)
                .overlay(alignment: .leading) {
                    if divider {
                        Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 1))
        .buttonRepeatBehavior(repeats ? .enabled : .disabled)
    }

    // MARK: Keys

    private func symbol(for modifier: KeyModifier) -> String {
        switch modifier {
        case .command: return "command"
        case .option: return "option"
        case .control: return "control"
        case .shift: return "shift"
        }
    }

    private func padKey(label: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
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
            .frame(width: 64, height: 46)
            .background(UI.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                .frame(width: 52, height: 46)
                .background(UI.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
    let symbol: String
    let keys: String
    let title: LocalizedStringKey
    let stroke: KeyStroke

    static let editing: [Shortcut] = [
        Shortcut(symbol: "doc.on.doc", keys: "⌘C", title: "Copy", stroke: .char("c", [.command])),
        Shortcut(symbol: "doc.on.clipboard", keys: "⌘V", title: "Paste", stroke: .char("v", [.command])),
        Shortcut(symbol: "scissors", keys: "⌘X", title: "Cut", stroke: .char("x", [.command])),
        Shortcut(symbol: "arrow.uturn.backward", keys: "⌘Z", title: "Undo", stroke: .char("z", [.command])),
        Shortcut(symbol: "arrow.uturn.forward", keys: "⇧⌘Z", title: "Redo", stroke: .char("z", [.command, .shift])),
        Shortcut(symbol: "rectangle.dashed", keys: "⌘A", title: "Select All", stroke: .char("a", [.command])),
        Shortcut(symbol: "magnifyingglass", keys: "⌘F", title: "Find", stroke: .char("f", [.command])),
        Shortcut(symbol: "square.and.arrow.down", keys: "⌘S", title: "Save", stroke: .char("s", [.command])),
    ]

    static let window: [Shortcut] = [
        Shortcut(symbol: "plus.square.on.square", keys: "⌘T", title: "New Tab", stroke: .char("t", [.command])),
        Shortcut(symbol: "xmark.square", keys: "⌘W", title: "Close", stroke: .char("w", [.command])),
        Shortcut(symbol: "arrow.left.square", keys: "⌃⇧⇥", title: "Prev. Tab", stroke: .key(.tab, [.control, .shift])),
        Shortcut(symbol: "arrow.right.square", keys: "⌃⇥", title: "Next Tab", stroke: .key(.tab, [.control])),
        Shortcut(symbol: "square.stack", keys: "⌘⇥", title: "Switch App", stroke: .key(.tab, [.command])),
        Shortcut(symbol: "sparkle.magnifyingglass", keys: "⌘␣", title: "Spotlight", stroke: .key(.space, [.command])),
        Shortcut(symbol: "power", keys: "⌘Q", title: "Quit App", stroke: .char("q", [.command])),
        Shortcut(symbol: "delete.right", keys: "⌦", title: "Delete →", stroke: .key(.forwardDelete)),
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
