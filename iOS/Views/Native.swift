import SwiftUI

// MARK: - Palette (design A · Apple Native)

enum UI {
    static let background = Color.black
    static let card = Color(red: 0.110, green: 0.110, blue: 0.118)      // #1C1C1E
    static let cardRaised = Color(red: 0.173, green: 0.173, blue: 0.180) // #2C2C2E
    static let fill = Color(red: 0.949, green: 0.949, blue: 0.969)       // #F2F2F7
    static let secondary = Color(red: 0.557, green: 0.557, blue: 0.576)  // #8E8E93
    static let tertiary = Color(red: 0.682, green: 0.682, blue: 0.698)   // #AEAEB2
    static let blue = Color(red: 0.039, green: 0.518, blue: 1.0)         // #0A84FF
    static let green = Color(red: 0.188, green: 0.820, blue: 0.345)      // #30D158
    static let red = Color(red: 1.0, green: 0.271, blue: 0.227)          // #FF453A
    static let orange = Color(red: 1.0, green: 0.624, blue: 0.039)       // #FF9F0A
}

// MARK: - Cards

extension View {
    /// Grouped dark card.
    func card(padding: CGFloat = 16, radius: CGFloat = 24) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(UI.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Subtle press feedback for every custom button: dims and shrinks a touch.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in isPressed }
    }
}

// MARK: - Header

struct ScreenHeader: View {
    @EnvironmentObject private var connection: ConnectionManager
    let screen: LocalizedStringKey
    var trailing: AnyView?

    init(screen: LocalizedStringKey, trailing: AnyView? = nil) {
        self.screen = screen
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(screen)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UI.secondary)
                Text(verbatim: connection.macName ?? "Mac")
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 12)
            if let trailing {
                trailing
            } else {
                ConnectionPill()
            }
        }
    }
}

struct ConnectionPill: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        Button {
            if connection.phase == .unreachable { connection.retry() }
        } label: {
            HStack(spacing: 6) {
                switch connection.phase {
                case .connected:
                    Circle().fill(UI.green).frame(width: 7, height: 7)
                    Text(connection.isRemote ? LocalizedStringKey("Remote") : LocalizedStringKey("Connected"))
                case .unreachable:
                    Circle().fill(UI.orange).frame(width: 7, height: 7)
                    Text("Retry")
                default:
                    ProgressView().controlSize(.mini).tint(.white)
                    Text("Connecting…")
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(UI.card, in: Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Slider

/// Thick Control Center–style slider. Drag anywhere; it moves relative to where you started.
struct FillSlider: View {
    @Binding var value: Double
    var icon: String
    var isEnabled = true
    var onEditingChanged: (Bool) -> Void = { _ in }
    var onChange: (Double) -> Void = { _ in }

    @State private var startValue: Double?

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            ZStack(alignment: .leading) {
                Rectangle().fill(UI.cardRaised)
                Rectangle()
                    .fill(UI.fill)
                    .frame(width: width * (isEnabled ? value : 0))
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(value > 0.12 && isEnabled ? Color(red: 0.11, green: 0.11, blue: 0.12) : .white)
                    .padding(.leading, 16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        if startValue == nil {
                            startValue = value
                            onEditingChanged(true)
                        }
                        let newValue = min(max((startValue ?? value) + gesture.translation.width / width, 0), 1)
                        if newValue != value {
                            value = newValue
                            onChange(newValue)
                        }
                    }
                    .onEnded { _ in
                        guard startValue != nil else { return }
                        startValue = nil
                        onEditingChanged(false)
                    }
            )
        }
        .frame(height: 54)
        .opacity(isEnabled ? 1 : 0.5)
        .sensoryFeedback(.selection, trigger: Int((value * 20).rounded()))
    }
}

// MARK: - Tiles

/// Square-ish action tile: icon on top, label underneath.
struct ActionTile: View {
    let title: LocalizedStringKey
    let systemImage: String
    var style: Style = .normal
    let action: () -> Void

    enum Style { case normal, prominent, destructive }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .medium))
                Text(title)
                    .font(.system(size: 12, weight: style == .prominent ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(style == .destructive ? UI.red : .white)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(style == .prominent ? UI.blue : UI.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressStyle())
    }
}

/// Round icon button.
struct CircleButton: View {
    let systemImage: String
    var size: CGFloat = 64
    var iconSize: CGFloat = 22
    var prominent = false
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(prominent ? .black : .white)
                .frame(width: size, height: size)
                .background(prominent ? Color.white : UI.card, in: Circle())
        }
        .buttonStyle(PressStyle(scale: 0.93))
        .accessibilityLabel(Text(label))
    }
}

// MARK: - Tab bar

struct FloatingTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: .medium))
                            .frame(height: 24)
                        Text(tab.title)
                            .font(.system(size: 10, weight: selection == tab ? .semibold : .medium))
                    }
                    .foregroundStyle(selection == tab ? Color.white : UI.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(scale: 0.92))
            }
        }
        .frame(height: 64)
        .background(UI.cardRaised.opacity(0.92), in: Capsule())
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.horizontal, 18)
        .padding(.bottom, 6)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Banner

struct BannerView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        if let banner = connection.banner {
            HStack(spacing: 10) {
                Image(systemName: banner.isWarning ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(banner.isWarning ? UI.orange : UI.green)
                Text(verbatim: banner.text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(UI.cardRaised, in: Capsule())
            .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: banner.id) {
                try? await Task.sleep(for: .seconds(banner.isWarning ? 5 : 2.5))
                withAnimation { connection.banner = nil }
            }
            .onTapGesture { withAnimation { connection.banner = nil } }
        }
    }
}
