import SwiftUI

// MARK: - Palette

enum Theme {
    static let accent = Color(red: 0.55, green: 0.47, blue: 1.0)
    static let volume = Color(red: 0.40, green: 0.62, blue: 1.0)
    static let brightness = Color(red: 1.0, green: 0.78, blue: 0.35)
    static let battery = Color(red: 0.35, green: 0.90, blue: 0.55)
    static let cpu = Color(red: 0.98, green: 0.45, blue: 0.62)
    static let memory = Color(red: 0.45, green: 0.80, blue: 1.0)
    static let danger = Color(red: 1.0, green: 0.36, blue: 0.40)
}

// MARK: - Background

/// Slowly drifting deep purple → blue mesh behind every screen.
struct AppBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { context in
            let t = Float(context.date.timeIntervalSinceReferenceDate)
            let points: [SIMD2<Float>] = [
                SIMD2(0, 0), SIMD2(0.5, 0), SIMD2(1, 0),
                SIMD2(0, 0.5),
                SIMD2(0.5 + 0.12 * sin(t * 0.21), 0.5 + 0.10 * cos(t * 0.17)),
                SIMD2(1, 0.5),
                SIMD2(0, 1), SIMD2(0.5, 1), SIMD2(1, 1),
            ]
            let colors: [Color] = [
                Color(red: 0.10, green: 0.04, blue: 0.24),
                Color(red: 0.22, green: 0.08, blue: 0.45),
                Color(red: 0.08, green: 0.10, blue: 0.35),
                Color(red: 0.16, green: 0.06, blue: 0.40),
                Color(red: 0.30, green: 0.16, blue: 0.70),
                Color(red: 0.07, green: 0.20, blue: 0.55),
                Color(red: 0.03, green: 0.03, blue: 0.12),
                Color(red: 0.06, green: 0.10, blue: 0.32),
                Color(red: 0.02, green: 0.08, blue: 0.22),
            ]
            MeshGradient(width: 3, height: 3, points: points, colors: colors)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass building blocks

extension View {
    /// Frosted glass panel used for every card.
    func glassPanel(cornerRadius: CGFloat = 28, padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
}

struct SectionTitle: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.6))
    }
}

/// Big, thick capsule slider (Control Center style).
struct GlassSlider: View {
    @Binding var value: Double
    var tint: Color
    var minIcon: String
    var maxIcon: String
    var onEditingChanged: (Bool) -> Void = { _ in }
    var onChange: (Double) -> Void = { _ in }

    @State private var isDragging = false

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.06))
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.55), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(56, width * value))
                    .shadow(color: tint.opacity(0.5), radius: isDragging ? 14 : 6)
                HStack {
                    Image(systemName: minIcon)
                    Spacer()
                    Image(systemName: maxIcon)
                }
                .font(.headline)
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 18)
            }
            .clipShape(Capsule())
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged(true)
                        }
                        let newValue = min(max(gesture.location.x / width, 0), 1)
                        value = newValue
                        onChange(newValue)
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingChanged(false)
                    }
            )
        }
        .frame(height: 58)
        .glassEffect(.regular, in: .capsule)
        .scaleEffect(isDragging ? 1.015 : 1)
        .animation(.spring(duration: 0.25), value: isDragging)
        .sensoryFeedback(.selection, trigger: Int((value * 20).rounded()))
    }
}

/// Round glass button with an icon and a caption underneath.
struct GlassActionButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var tint: Color = .white
    var prominent = false
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(prominent ? .white : tint)
                    .frame(width: 64, height: 64)
            }
            .buttonStyle(.plain)
            .glassEffect(prominent ? .regular.tint(tint).interactive() : .regular.interactive(), in: .circle)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Activity-style ring gauge.
struct RingGauge: View {
    let value: Double
    let tint: Color
    let label: LocalizedStringKey
    let valueText: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(tint.opacity(0.18), lineWidth: 11)
                Circle()
                    .trim(from: 0, to: min(max(value, 0.001), 1))
                    .stroke(
                        AngularGradient(colors: [tint.opacity(0.6), tint], center: .center),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.5), radius: 6)
                VStack(spacing: 2) {
                    Image(systemName: systemImage)
                        .font(.caption)
                        .foregroundStyle(tint)
                    Text(verbatim: valueText)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
                .padding(10)
            }
            .frame(width: 84, height: 84)
            .animation(.spring(duration: 0.6), value: value)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
    }
}

/// Header shown at the top of every tab: Mac name and connection pill.
struct MacHeader: View {
    @EnvironmentObject private var connection: ConnectionManager
    let title: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.55))
            HStack(alignment: .center) {
                Text(verbatim: connection.macName ?? "Mac")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                ConnectionPill()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                    Circle().fill(Color.green).frame(width: 8, height: 8)
                        .shadow(color: .green, radius: 4)
                    Text(connection.isRemote ? LocalizedStringKey("Remote") : LocalizedStringKey("Connected"))
                case .unreachable:
                    Circle().fill(Color.orange).frame(width: 8, height: 8)
                    Text("Retry")
                default:
                    ProgressView().controlSize(.mini).tint(.white)
                    Text("Connecting…")
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Floating banner for notices from the Mac.
struct BannerView: View {
    @EnvironmentObject private var connection: ConnectionManager

    var body: some View {
        if let banner = connection.banner {
            HStack(spacing: 10) {
                Image(systemName: banner.isWarning ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(banner.isWarning ? Color.orange : Color.green)
                Text(verbatim: banner.text)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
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
