import SwiftUI

// MARK: - Palette

/// Brushed aluminium + orange accents, like a piece of studio hardware.
enum HW {
    static let orange = Color(red: 1.0, green: 0.43, blue: 0.09)
    static let orangeDeep = Color(red: 0.86, green: 0.30, blue: 0.03)
    static let green = Color(red: 0.36, green: 1.0, blue: 0.48)
    static let red = Color(red: 1.0, green: 0.27, blue: 0.22)
    static let ink = Color(white: 0.90)
    static let inkDim = Color(white: 0.56)
    static let inkFaint = Color(white: 0.34)
    static let lcd = Color(red: 0.035, green: 0.03, blue: 0.028)
    static let metalHigh = Color(red: 0.255, green: 0.26, blue: 0.275)
    static let metalLow = Color(red: 0.150, green: 0.155, blue: 0.165)
    static let keyHigh = Color(red: 0.31, green: 0.315, blue: 0.33)
    static let keyLow = Color(red: 0.185, green: 0.19, blue: 0.20)
}

// MARK: - Texture

/// Small deterministic random generator so the brushed texture never flickers.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &* 0x9E37_79B9_7F4A_7C15 | 1
    }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Fine horizontal grain of brushed aluminium.
struct BrushedTexture: View {
    var intensity: Double = 0.06
    var seed: UInt64 = 7

    var body: some View {
        Canvas { context, size in
            var random = SeededRandom(seed: seed)
            var y: CGFloat = 0
            while y < size.height {
                let height = CGFloat.random(in: 0.4...1.4, using: &random)
                let alpha = Double.random(in: 0...1, using: &random) * intensity
                let bright = Bool.random(using: &random)
                context.fill(
                    Path(CGRect(x: 0, y: y, width: size.width, height: height)),
                    with: .color(bright ? Color.white.opacity(alpha) : Color.black.opacity(alpha * 1.4))
                )
                y += height + CGFloat.random(in: 0...1.2, using: &random)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Full-screen anodised aluminium.
struct HardwareBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.19, green: 0.195, blue: 0.205), Color(red: 0.085, green: 0.088, blue: 0.095)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(colors: [Color.white.opacity(0.10), .clear], center: .top, startRadius: 0, endRadius: 520)
            BrushedTexture(intensity: 0.045, seed: 3)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Panels

/// Raised metal plate with a bevel, grain and optional corner screws.
struct MetalPlate: ViewModifier {
    var cornerRadius: CGFloat = 26
    var padding: CGFloat = 18
    var screws = true

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                ZStack {
                    shape.fill(LinearGradient(colors: [HW.metalHigh, HW.metalLow], startPoint: .top, endPoint: .bottom))
                    BrushedTexture(intensity: 0.07, seed: 11).clipShape(shape)
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.26), Color.white.opacity(0.03), Color.black.opacity(0.55)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    if screws {
                        GeometryReader { geometry in
                            let inset: CGFloat = 11
                            ForEach(0..<4, id: \.self) { index in
                                Screw()
                                    .position(
                                        x: index % 2 == 0 ? inset : geometry.size.width - inset,
                                        y: index < 2 ? inset : geometry.size.height - inset
                                    )
                            }
                        }
                    }
                }
                .shadow(color: .black.opacity(0.6), radius: 16, y: 10)
            }
    }
}

struct Screw: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.45), Color(white: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle()
                .strokeBorder(Color.black.opacity(0.6), lineWidth: 0.6)
            Capsule()
                .fill(Color.black.opacity(0.55))
                .frame(width: 5, height: 1.2)
                .rotationEffect(.degrees(35))
        }
        .frame(width: 7, height: 7)
    }
}

/// Black glass display with orange text.
struct LCDScreen: ViewModifier {
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                ZStack {
                    shape.fill(HW.lcd)
                    shape.fill(
                        LinearGradient(colors: [Color.white.opacity(0.07), .clear], startPoint: .top, endPoint: .center)
                    )
                    shape.strokeBorder(Color.black, lineWidth: 2)
                    shape.inset(by: 2).strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
                }
                .overlay {
                    // Machined bezel around the glass.
                    shape.inset(by: -3).strokeBorder(
                        LinearGradient(colors: [Color.black.opacity(0.7), Color.white.opacity(0.18)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 3
                    )
                }
            }
    }
}

extension View {
    func metalPlate(cornerRadius: CGFloat = 26, padding: CGFloat = 18, screws: Bool = true) -> some View {
        modifier(MetalPlate(cornerRadius: cornerRadius, padding: padding, screws: screws))
    }

    func lcdScreen(cornerRadius: CGFloat = 16, padding: CGFloat = 14) -> some View {
        modifier(LCDScreen(cornerRadius: cornerRadius, padding: padding))
    }

    /// Glowing orange display text.
    func lcdText(size: CGFloat, weight: Font.Weight = .medium, color: Color = HW.orange) -> some View {
        self
            .font(.system(size: size, weight: weight, design: .monospaced))
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.55), radius: 5)
    }
}

// MARK: - Labels & LEDs

/// Small uppercase "engraved" label.
struct Engraved: View {
    let text: LocalizedStringKey
    var size: CGFloat = 10
    var color: Color = HW.inkDim

    init(_ text: LocalizedStringKey, size: CGFloat = 10, color: Color = HW.inkDim) {
        self.text = text
        self.size = size
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .tracking(1.6)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.8), radius: 0, y: -0.5)
            .shadow(color: .white.opacity(0.08), radius: 0, y: 0.6)
    }
}

struct LED: View {
    var isOn: Bool
    var color: Color = HW.orange
    var size: CGFloat = 6

    var body: some View {
        Circle()
            .fill(isOn ? color : Color.black.opacity(0.55))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.6), lineWidth: 0.5))
            .overlay(
                Circle()
                    .fill(Color.white.opacity(isOn ? 0.6 : 0.08))
                    .frame(width: size * 0.35, height: size * 0.35)
                    .offset(x: -size * 0.15, y: -size * 0.15)
            )
            .frame(width: size, height: size)
            .shadow(color: isOn ? color.opacity(0.9) : .clear, radius: isOn ? 5 : 0)
            .animation(.easeOut(duration: 0.2), value: isOn)
    }
}

// MARK: - Keys

enum KeyShape {
    case rounded(CGFloat)
    case circle
}

/// Physical key: raised metal cap that sinks when pressed, with a firm haptic click.
struct MetalKeyStyle: ButtonStyle {
    var shape: KeyShape = .rounded(16)
    var accent = false
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .foregroundStyle(accent ? Color.white : (lit ? HW.orange : HW.ink))
            .background { KeyCap(shape: shape, accent: accent, pressed: pressed) }
            .scaleEffect(pressed ? 0.965 : 1)
            .offset(y: pressed ? 1.5 : 0)
            .animation(.spring(duration: 0.14), value: pressed)
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.75), trigger: pressed) { _, isPressed in isPressed }
    }
}

struct KeyCap: View {
    var shape: KeyShape
    var accent = false
    var pressed = false

    private var anyShape: AnyShape {
        switch shape {
        case .rounded(let radius): return AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        case .circle: return AnyShape(Circle())
        }
    }

    var body: some View {
        let top = accent ? HW.orange : HW.keyHigh
        let bottom = accent ? HW.orangeDeep : HW.keyLow
        ZStack {
            anyShape.fill(LinearGradient(colors: pressed ? [bottom, top] : [top, bottom], startPoint: .top, endPoint: .bottom))
            if !accent {
                BrushedTexture(intensity: 0.06, seed: 21).clipShape(anyShape)
            }
            anyShape.stroke(
                LinearGradient(
                    colors: [Color.white.opacity(pressed ? 0.05 : 0.32), Color.black.opacity(0.6)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        }
        .shadow(color: .black.opacity(pressed ? 0.35 : 0.65), radius: pressed ? 1.5 : 6, y: pressed ? 1 : 5)
        .shadow(color: accent ? HW.orange.opacity(pressed ? 0.15 : 0.35) : .clear, radius: 10)
    }
}

/// Icon + engraved caption key used across the app.
struct HardwareKey: View {
    let title: LocalizedStringKey
    let systemImage: String
    var accent = false
    var lit = false
    var height: CGFloat = 74
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .semibold))
                Engraved(title, size: 9, color: accent ? .white.opacity(0.9) : HW.inkDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(16), accent: accent, lit: lit))
    }
}

// MARK: - Rotary dial

/// Big machined knob with an orange tick ring. Drag around it to turn; it clicks at every step.
struct RotaryDial: View {
    @Binding var value: Double
    var steps = 32
    var label: LocalizedStringKey
    var readout: String
    var accent: Color = HW.orange
    var isEnabled = true
    var onEditingChanged: (Bool) -> Void = { _ in }
    var onChange: (Double) -> Void = { _ in }

    @State private var lastAngle: Double?

    private let sweep: Double = 270

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let knob = size * 0.70

            ZStack {
                // Tick ring
                ForEach(0...steps, id: \.self) { index in
                    let fraction = Double(index) / Double(steps)
                    let isLit = fraction <= value + 0.0001 && isEnabled
                    Capsule()
                        .fill(isLit ? accent : Color.white.opacity(0.16))
                        .frame(width: index % 4 == 0 ? 3 : 2, height: index % 4 == 0 ? size * 0.065 : size * 0.04)
                        .shadow(color: isLit ? accent.opacity(0.8) : .clear, radius: 3)
                        .offset(y: -size / 2 + size * 0.045)
                        .rotationEffect(.degrees(-sweep / 2 + fraction * sweep))
                }

                // Knurled edge
                ForEach(0..<72, id: \.self) { index in
                    Rectangle()
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 1, height: knob * 0.06)
                        .offset(y: -knob / 2 + knob * 0.03)
                        .rotationEffect(.degrees(Double(index) * 5))
                }
                .frame(width: knob, height: knob)

                // Knob body (highlights stay fixed like a real light source)
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [
                                Color(white: 0.62), Color(white: 0.28), Color(white: 0.52),
                                Color(white: 0.22), Color(white: 0.66), Color(white: 0.30), Color(white: 0.62),
                            ],
                            center: .center
                        )
                    )
                    .overlay(
                        Circle()
                            .fill(RadialGradient(colors: [Color(white: 0.30), Color(white: 0.17)], center: .topLeading, startRadius: 0, endRadius: knob))
                            .padding(knob * 0.07)
                    )
                    .overlay(
                        Circle().strokeBorder(
                            LinearGradient(colors: [Color.white.opacity(0.45), Color.black.opacity(0.7)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1.5
                        )
                    )
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.75), radius: 16, y: 12)

                // Indicator
                Capsule()
                    .fill(accent)
                    .frame(width: 4, height: knob * 0.13)
                    .shadow(color: accent, radius: 5)
                    .offset(y: -knob / 2 + knob * 0.15)
                    .rotationEffect(.degrees(-sweep / 2 + value * sweep))
                    .opacity(isEnabled ? 1 : 0.3)

                // Readout
                VStack(spacing: 4) {
                    Text(verbatim: readout)
                        .lcdText(size: size * 0.13, weight: .semibold)
                        .contentTransition(.numericText())
                    Engraved(label, size: 9)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        let angle = Double(atan2(gesture.location.y - center.y, gesture.location.x - center.x)) * 180 / Double.pi
                        if let last = lastAngle {
                            var delta = angle - last
                            if delta > 180 { delta -= 360 }
                            if delta < -180 { delta += 360 }
                            let newValue = min(max(value + delta / sweep, 0), 1)
                            if newValue != value {
                                value = newValue
                                onChange(newValue)
                            }
                        } else {
                            onEditingChanged(true)
                        }
                        lastAngle = angle
                    }
                    .onEnded { _ in
                        guard lastAngle != nil else { return }
                        lastAngle = nil
                        onEditingChanged(false)
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .sensoryFeedback(.selection, trigger: Int((value * Double(steps)).rounded()))
    }
}

// MARK: - Meters

/// LED segment bar like a VU meter.
struct SegmentMeter: View {
    let value: Double
    var segments = 24
    var color: (Double) -> Color = { _ in HW.orange }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<segments, id: \.self) { index in
                let position = (Double(index) + 0.5) / Double(segments)
                let isLit = position <= value
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(isLit ? color(position) : Color.white.opacity(0.07))
                    .shadow(color: isLit ? color(position).opacity(0.7) : .clear, radius: 3)
            }
        }
        .frame(height: 12)
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

// MARK: - Shared chrome

/// Top display: Mac name, link LED and the screen name.
struct StatusDisplay: View {
    @EnvironmentObject private var connection: ConnectionManager
    let screen: LocalizedStringKey

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: (connection.macName ?? "Mac").uppercased())
                    .lcdText(size: 17, weight: .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 6) {
                    Text(screen)
                        .textCase(.uppercase)
                        .lcdText(size: 10, color: HW.orange.opacity(0.65))
                    Text(verbatim: "·").lcdText(size: 10, color: HW.orange.opacity(0.4))
                    Text(statusText)
                        .textCase(.uppercase)
                        .lcdText(size: 10, color: HW.orange.opacity(0.65))
                }
            }
            Spacer()
            Button {
                if connection.phase == .unreachable { connection.retry() }
            } label: {
                VStack(spacing: 5) {
                    LED(isOn: connection.phase == .connected, color: HW.green, size: 9)
                    LED(isOn: connection.phase != .connected, color: connection.phase == .unreachable ? HW.red : HW.orange, size: 9)
                }
                .padding(6)
            }
            .buttonStyle(.plain)
        }
        .lcdScreen()
    }

    private var statusText: LocalizedStringKey {
        switch connection.phase {
        case .connected: return connection.isRemote ? "Remote link" : "Online"
        case .unreachable: return "Offline – tap to retry"
        default: return "Connecting…"
        }
    }
}

/// Banner that drops in from the top for notices from the Mac.
struct BannerView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        if let banner = connection.banner {
            HStack(spacing: 10) {
                LED(isOn: true, color: banner.isWarning ? HW.orange : HW.green, size: 8)
                Text(verbatim: banner.text.uppercased())
                    .lcdText(size: 11, color: banner.isWarning ? HW.orange : HW.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .lcdScreen(cornerRadius: 14, padding: 12)
            .shadow(color: .black.opacity(0.6), radius: 14, y: 8)
            .padding(.horizontal, 18)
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
