import SwiftUI

// MARK: - Flame

struct FlameShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        var p = Path()
        p.move(to: P(0.56, 0.0))
        p.addCurve(to: P(0.90, 0.60), control1: P(0.58, 0.26), control2: P(0.90, 0.36))
        p.addCurve(to: P(0.50, 1.0), control1: P(0.90, 0.84), control2: P(0.72, 1.0))
        p.addCurve(to: P(0.10, 0.62), control1: P(0.28, 1.0), control2: P(0.10, 0.84))
        p.addCurve(to: P(0.30, 0.30), control1: P(0.10, 0.48), control2: P(0.18, 0.38))
        p.addCurve(to: P(0.34, 0.52), control1: P(0.30, 0.38), control2: P(0.30, 0.46))
        p.addCurve(to: P(0.56, 0.0), control1: P(0.38, 0.30), control2: P(0.50, 0.14))
        p.closeSubpath()
        return p
    }
}

struct FlameIcon: View {
    var size: CGFloat = 24
    var lit: Bool = true
    var animated: Bool = false
    @State private var flicker = false

    var body: some View {
        ZStack {
            if lit {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "#FF8A00").opacity(0.5), .clear],
                                         center: .center, startRadius: 0, endRadius: size * 0.8))
                    .frame(width: size * 1.7, height: size * 1.7)
            }
            FlameShape()
                .fill(LinearGradient(
                    colors: lit ? [Color(hex: "#FF3D2E"), Color(hex: "#FF9A1F")]
                                : [Color.gray.opacity(0.55), Color.gray.opacity(0.35)],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.8, height: size)
            FlameShape()
                .fill(LinearGradient(
                    colors: lit ? [Color(hex: "#FFE066"), Color(hex: "#FFB703")]
                                : [Color.gray.opacity(0.3), Color.gray.opacity(0.2)],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.38, height: size * 0.52)
                .offset(y: size * 0.22)
        }
        .frame(width: size, height: size)
        .scaleEffect(x: 1, y: flicker ? 1.05 : 0.97, anchor: .bottom)
        .animation(animated && lit ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default,
                   value: flicker)
        .onAppear { if animated { flicker = true } }
        .accessibilityHidden(true)
    }
}

// MARK: - Star

struct StarShape: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let outer = min(r.width, r.height) / 2
        let inner = outer * 0.5
        var p = Path()
        for i in 0..<10 {
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let rad = i % 2 == 0 ? outer : inner
            let pt = CGPoint(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct StarIcon: View {
    var size: CGFloat = 24
    var lit: Bool = true

    private var gradient: LinearGradient {
        LinearGradient(colors: lit ? [Color(hex: "#FFD84D"), Color(hex: "#F59E0B")]
                                   : [Color.gray.opacity(0.4), Color.gray.opacity(0.3)],
                       startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let pad = size * 0.1
        ZStack {
            StarShape()
                .fill(gradient)
                .overlay(StarShape().stroke(gradient, style: StrokeStyle(lineWidth: size * 0.14, lineJoin: .round)))
                .padding(pad + size * 0.07)
            StarShape()
                .fill(LinearGradient(colors: [.white.opacity(lit ? 0.6 : 0.2), .clear],
                                     startPoint: .topLeading, endPoint: .center))
                .padding(pad + size * 0.07)
        }
        .frame(width: size, height: size)
        .shadow(color: lit ? Color(hex: "#F59E0B").opacity(0.45) : .clear, radius: size * 0.12, y: size * 0.05)
        .accessibilityHidden(true)
    }
}

// MARK: - Badge (empty states, celebrations)

struct ArtBadge: View {
    let symbol: String
    var colors: [Color] = [Color(hex: "#4F6BFF"), Color(hex: "#1547CC")]
    var size: CGFloat = 96

    var body: some View {
        ZStack {
            Circle()
                .fill(colors.last ?? .blue)
                .opacity(0.25)
                .frame(width: size * 1.25, height: size * 1.25)
                .blur(radius: size * 0.16)
            Circle()
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .overlay(
                    Circle().stroke(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.0)],
                                                   startPoint: .top, endPoint: .bottom),
                                    lineWidth: size * 0.03)
                )
                .overlay(
                    Ellipse()
                        .fill(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: size * 0.7, height: size * 0.38)
                        .offset(y: -size * 0.27)
                )
                .shadow(color: (colors.last ?? .blue).opacity(0.4), radius: size * 0.1, y: size * 0.06)
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.2), radius: size * 0.02, y: size * 0.02)
        }
        .frame(width: size * 1.25, height: size * 1.25)
        .accessibilityHidden(true)
    }
}

extension ArtBadge {
    static func make(_ symbol: String, _ a: String, _ b: String, size: CGFloat = 96) -> ArtBadge {
        ArtBadge(symbol: symbol, colors: [Color(hex: a), Color(hex: b)], size: size)
    }

    /// One badge per weekday (0 = Sunday) for the calendar's empty days.
    static func forWeekday(_ day: Int, size: CGFloat = 96) -> ArtBadge {
        let table: [(String, String, String)] = [
            ("sun.max.fill", "#FFC83D", "#F97316"),
            ("moon.stars.fill", "#7C83FF", "#4338CA"),
            ("bolt.fill", "#5B8CFF", "#7C3AED"),
            ("leaf.fill", "#4ADE80", "#15803D"),
            ("mountain.2.fill", "#2DD4BF", "#0E7490"),
            ("flame.fill", "#FF8A3D", "#E11D48"),
            ("sparkles", "#F472B6", "#9333EA"),
        ]
        let e = table[((day % 7) + 7) % 7]
        return .make(e.0, e.1, e.2, size: size)
    }

    static func celebrate(size: CGFloat = 96) -> ArtBadge { .make("party.popper.fill", "#FFC83D", "#EC4899", size: size) }
    static func fresh(size: CGFloat = 96) -> ArtBadge { .make("sparkles", "#7C83FF", "#1547CC", size: size) }
    static func done(size: CGFloat = 96) -> ArtBadge { .make("checkmark", "#4ADE80", "#15803D", size: size) }
    static func trash(size: CGFloat = 96) -> ArtBadge { .make("trash.fill", "#94A3B8", "#475569", size: size) }
}
