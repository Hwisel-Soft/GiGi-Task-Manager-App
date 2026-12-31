import SwiftUI

struct CelebrationOverlay: View {
    @Environment(AppStore.self) var store

    var body: some View {
        ZStack {
            if let c = store.celebration {
                CelebrationContent(celebration: c)
                    .id(c.id)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.25), value: store.celebration)
        .task(id: store.celebration?.id) {
            guard let c = store.celebration else { return }
            try? await Task.sleep(for: .seconds(c.dayComplete ? 3.0 : 1.7))
            if store.celebration?.id == c.id { store.celebration = nil }
        }
    }
}

private struct CelebrationContent: View {
    let celebration: Celebration
    @Environment(AppStore.self) var store
    @State private var popped = false

    private let amber = Color(hex: "#F59E0B")
    private var C: GColors { store.C }

    private var starWord: String {
        String(localized: "\(celebration.stars) stars")
    }

    private var message: LocalizedStringKey {
        let lines: [LocalizedStringKey] = ["Nice.", "Done.", "One down.", "Well done.", "Keep it rolling."]
        return lines[abs(celebration.id.hashValue) % lines.count]
    }

    var body: some View {
        ZStack(alignment: .top) {
            if celebration.dayComplete {
                Confetti(colors: [C.primary, C.green, amber, C.pink, C.purple])
                dayCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                pill
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { popped = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(celebration.dayComplete
            ? "Day complete. Plus \(starWord)."
            : "Task done. Plus \(starWord).")
    }

    private var pill: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(0..<min(celebration.stars, 3), id: \.self) { _ in
                    StarIcon(size: 26)
                }
            }
            .scaleEffect(popped ? 1 : 0.3)
            Text("+\(celebration.stars)")
                .font(.callout.weight(.heavy))
                .foregroundColor(C.text)
            Text(message)
                .font(.callout.weight(.semibold))
                .foregroundColor(C.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)
        .offset(y: popped ? 0 : -30)
        .opacity(popped ? 1 : 0)
    }

    private var dayCard: some View {
        VStack(spacing: 10) {
            ArtBadge.make("star.fill", "#FFD84D", "#F59E0B", size: 84)
                .scaleEffect(popped ? 1 : 0.2)
            Text("Day complete")
                .font(.title2.weight(.heavy))
                .foregroundColor(C.text)
            Text(celebration.streak > 1
                 ? "\(celebration.streak)-day streak. Well earned."
                 : "Well earned.")
                .font(.callout)
                .foregroundColor(C.muted)
            Text("+\(starWord)")
                .font(.callout.weight(.bold))
                .foregroundColor(amber)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 20, x: 0, y: 8)
        .opacity(popped ? 1 : 0)
    }
}

private struct Confetti: View {
    let colors: [Color]
    @State private var fall = false

    private struct Piece: Identifiable {
        let id: Int
        let x: CGFloat
        let delay: Double
        let duration: Double
        let size: CGFloat
        let spin: Double
        let color: Int
        let symbol: Bool
    }

    private let pieces: [Piece] = (0..<34).map { i in
        Piece(id: i,
              x: .random(in: 0.02...0.98),
              delay: .random(in: 0...0.5),
              duration: .random(in: 1.6...2.6),
              size: .random(in: 8...16),
              spin: .random(in: -540...540),
              color: .random(in: 0...4),
              symbol: i % 4 == 0)
    }

    var body: some View {
        GeometryReader { geo in
            ForEach(pieces) { p in
                Group {
                    if p.symbol {
                        Image(systemName: "star.fill").font(.system(size: p.size + 4))
                    } else {
                        RoundedRectangle(cornerRadius: 2).frame(width: p.size * 0.6, height: p.size)
                    }
                }
                .foregroundColor(colors[p.color % colors.count])
                .rotationEffect(.degrees(fall ? p.spin : 0))
                .position(x: geo.size.width * p.x, y: fall ? geo.size.height + 40 : -30)
                .opacity(fall ? 0.9 : 1)
                .animation(.easeIn(duration: p.duration).delay(p.delay), value: fall)
            }
        }
        .ignoresSafeArea()
        .onAppear { fall = true }
    }
}
