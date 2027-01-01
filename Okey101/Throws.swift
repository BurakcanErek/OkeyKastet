import SwiftUI

/// Masada çiple fırlatılanlar: görünüşleri, uçuşları ve çarpma anları.
/// Yalnızca görseldir; dokunuşları engellemez, rakibin kartında kısa süre kalıp silinir.
extension Throwable {
    var title: String {
        switch self {
        case .balloon: "Su balonu"
        case .tomato: "Domates"
        case .slipper: "Terlik"
        }
    }

    /// Sohbet akışındaki simge.
    var emoji: String {
        switch self {
        case .balloon: "🎈"
        case .tomato: "🍅"
        case .slipper: "🩴"
        }
    }

    fileprivate var sound: SoundEngine.Effect {
        switch self {
        case .balloon: .splash
        case .tomato: .splat
        case .slipper: .slap
        }
    }
}

/// Havadaki ya da az önce çarpmış bir fırlatma. Koltuklar bana göredir (0 = ben).
struct Toss: Identifiable, Equatable {
    /// Elden çıkıp hedefe varana kadar ve çarptıktan sonra ekranda kalma süresi (saniye).
    static let flight = 0.6
    static let splash = 1.8

    let id = UUID()
    let item: Throwable
    let from: Int
    let to: Int
    /// Fırlatanın adı (bana geldiyse yazılır).
    let thrower: String
    let start = Date.now
    let seed = UInt64.random(in: 0...UInt64.max)
}

/// Fırlatılan şeyin kendisi. Su balonu çizilir: 🎈 uçan balona benziyor.
struct ThrowableIcon: View {
    let item: Throwable
    var size: CGFloat = 26

    var body: some View {
        switch item {
        case .balloon:
            ZStack {
                BalloonShape()
                    .fill(RadialGradient(colors: [Color(hex: 0xA9E4FF), Color(hex: 0x3BA7F0), Color(hex: 0x1767BF)],
                                         center: UnitPoint(x: 0.35, y: 0.4), startRadius: 0, endRadius: size * 0.62))
                Ellipse().fill(.white.opacity(0.75))
                    .frame(width: size * 0.13, height: size * 0.24)
                    .rotationEffect(.degrees(28))
                    .offset(x: -size * 0.17, y: size * 0.02)
            }
            .frame(width: size, height: size)
        case .tomato, .slipper:
            Text(item.emoji).font(.system(size: size * 0.86))
                .fixedSize()
                .frame(width: size, height: size)
        }
    }
}

/// Su dolu balon: üstte düğüm, altta şişkin gövde.
private struct BalloonShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: point(0.5, 0.14))
        path.addCurve(to: point(0.5, 1), control1: point(0.62, 0.3), control2: point(1.12, 0.98))
        path.addCurve(to: point(0.5, 0.14), control1: point(-0.12, 0.98), control2: point(0.38, 0.3))
        path.move(to: point(0.5, 0.17))
        path.addLine(to: point(0.38, 0.02))
        path.addLine(to: point(0.62, 0.02))
        path.closeSubpath()
        return path
    }
}

/// Bütün fırlatmalar, masanın üstünde.
struct ThrowLayer: View {
    let model: GameModel
    let drag: DragController

    var body: some View {
        GeometryReader { geo in
            ForEach(model.tosses) { toss in
                if let target = drag.playerFrames[toss.to] {
                    // Ben fırlatınca ekranın altından, kendi yerimden çıkar.
                    let origin = toss.from == GameModel.human
                        ? CGPoint(x: geo.size.width / 2, y: geo.size.height)
                        : drag.playerFrames[toss.from]?.center ?? CGPoint(x: geo.size.width / 2, y: 0)
                    TossView(toss: toss, from: origin, target: target, width: geo.size.width)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct TossView: View {
    let toss: Toss
    let from: CGPoint
    let target: CGRect
    let width: CGFloat
    private let splash: Splash
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(toss: Toss, from: CGPoint, target: CGRect, width: CGFloat) {
        self.toss = toss
        self.from = from
        self.target = target
        self.width = width
        // Yandaki kartlar büyük, üstteki haplar incedir.
        splash = Splash(item: toss.item, radius: target.height > 60 ? 42 : 29, seed: toss.seed)
    }

    var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSince(toss.start)
            let hit = time - Toss.flight
            ZStack {
                if hit < 0 {
                    if !reduceMotion { projectile(max(0, time) / Toss.flight) }
                } else {
                    Canvas { canvas, size in
                        canvas.translateBy(x: size.width / 2, y: size.height / 2)
                        // Hareket azaltılmışsa iz yerinde durur, yalnızca belirip silinir.
                        splash.draw(in: &canvas, time: reduceMotion ? 0.45 : hit)
                    }
                    .frame(width: splash.radius * 6, height: splash.radius * 6)
                    .opacity(opacity(hit))
                    .position(target.center)
                    if toss.item == .slipper, !reduceMotion { bouncing(hit) }
                    if toss.to == GameModel.human { caption.opacity(opacity(hit)) }
                }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(max(0, Toss.flight - Date.now.timeIntervalSince(toss.start))))
            guard !Task.isCancelled else { return }
            SoundEngine.shared.play(toss.item.sound)
            if toss.to == GameModel.human {
                Haptics.thud()
                AccessibilityNotification.Announcement("\(toss.thrower) sana \(toss.item.title.lowercased(with: Locale(identifier: "tr"))) attı").post()
            }
        }
    }

    /// Çarpınca hemen belirir, son yarım saniyede silinir.
    private func opacity(_ hit: Double) -> Double {
        min(1, max(0, (Toss.splash - hit) / 0.5)) * (reduceMotion ? min(1, hit / 0.2) : 1)
    }

    /// Kavis çizerek hedefe gider; terlik ve domates dönerek uçar.
    private func projectile(_ t: Double) -> some View {
        let to = target.center
        let apex = min(from.y, to.y) - 30
        let control = CGPoint(x: (from.x + to.x) / 2, y: max(-40, apex))
        let u = 1 - t
        let x = u * u * from.x + 2 * u * t * control.x + t * t * to.x
        let y = u * u * from.y + 2 * u * t * control.y + t * t * to.y
        let angle = switch toss.item {
        case .balloon: sin(t * 9) * 16
        case .tomato: t * 300
        case .slipper: t * 720
        }
        return ThrowableIcon(item: toss.item, size: 36)
            .scaleEffect(0.8 + 0.5 * sin(t * .pi))
            .rotationEffect(.degrees(to.x < from.x ? -angle : angle))
            .shadow(color: .black.opacity(0.35), radius: 5, y: 5)
            .position(x: x, y: y)
    }

    /// Terlik çarpınca seker ve döne döne düşer.
    private func bouncing(_ hit: Double) -> some View {
        let side: Double = target.midX < width / 2 ? 1 : -1
        return ThrowableIcon(item: .slipper, size: 34)
            .rotationEffect(.degrees(hit * 420 * side))
            .position(x: target.midX + side * hit * 46, y: target.midY - hit * 120 + hit * hit * 210)
            .opacity(min(1, max(0, (1 - hit) / 0.3)))
    }

    private var caption: some View {
        Text("\(toss.thrower) \(toss.item.title.lowercased(with: Locale(identifier: "tr"))) attı!")
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.wood)
            .lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Theme.cream))
            .overlay(Capsule().strokeBorder(Theme.brass, lineWidth: 1.5))
            .fixedSize()
            .position(x: min(width - 100, max(100, target.midX)), y: target.maxY + 24)
    }
}

/// Çarpma izi: su sıçraması, domates lekesi ya da terliğin yıldızı. Ortası (0, 0) olan bir tuvale çizilir.
private struct Splash {
    private struct Drop {
        let angle: Double
        let speed: Double
        let size: Double
    }

    let item: Throwable
    let radius: CGFloat
    private let drops: [Drop]
    private let lobes: [Double]

    init(item: Throwable, radius: CGFloat, seed: UInt64) {
        self.item = item
        self.radius = radius
        var random = SeededGenerator(seed: seed)
        drops = (0..<16).map { index in
            Drop(angle: (Double(index) + .random(in: -0.35...0.35, using: &random)) / 16 * 2 * .pi,
                 speed: .random(in: 0.75...1.5, using: &random), size: .random(in: 0.06...0.15, using: &random))
        }
        lobes = (0..<11).map { _ in .random(in: 0.72...1.12, using: &random) }
    }

    func draw(in canvas: inout GraphicsContext, time: Double) {
        switch item {
        case .balloon: water(&canvas, time)
        case .tomato: tomato(&canvas, time)
        case .slipper: star(&canvas, time)
        }
    }

    /// Hızlı başlayıp yavaşlayan ilerleme (0–1).
    private func ease(_ time: Double, over duration: Double) -> Double {
        let t = min(1, max(0, time / duration))
        return 1 - pow(1 - t, 3)
    }

    private func water(_ canvas: inout GraphicsContext, _ time: Double) {
        let spread = ease(time, over: 0.22)
        let fade = max(0, 1 - time / 1.3)
        let film = blob(scale: spread)
        canvas.fill(film, with: .radialGradient(
            Gradient(colors: [Color(hex: 0xBFEBFF).opacity(0.75), Color(hex: 0x4DB4F5).opacity(0.6), Color(hex: 0x1E78CF).opacity(0.5)]),
            center: CGPoint(x: -radius * 0.25, y: -radius * 0.3), startRadius: 0, endRadius: radius * 1.1))
        canvas.stroke(film, with: .color(.white.opacity(0.55)), lineWidth: 1.5)
        let ring = radius * (0.5 + 1.3 * ease(time, over: 0.5))
        canvas.stroke(Path(ellipseIn: CGRect(x: -ring, y: -ring, width: ring * 2, height: ring * 2)),
                      with: .color(Color(hex: 0xA9E4FF).opacity(0.7 * max(0, 1 - time / 0.5))), lineWidth: 3)
        drips(&canvas, time, color: Color(hex: 0x6CC6FA).opacity(0.75))
        spray(&canvas, time, color: Color(hex: 0x8FD8FF).opacity(fade))
    }

    private func tomato(_ canvas: inout GraphicsContext, _ time: Double) {
        let spread = ease(time, over: 0.18)
        canvas.fill(blob(scale: spread), with: .radialGradient(
            Gradient(colors: [Color(hex: 0xFF7A55), Color(hex: 0xE23B2A), Color(hex: 0xB3201A)]),
            center: CGPoint(x: -radius * 0.2, y: -radius * 0.25), startRadius: 0, endRadius: radius * 1.1))
        drips(&canvas, time, color: Color(hex: 0xC92A20))
        // Çekirdekler.
        for drop in drops.prefix(9) {
            let distance = radius * 0.62 * (drop.speed - 0.4) * spread
            let center = CGPoint(x: cos(drop.angle) * distance, y: sin(drop.angle) * distance)
            canvas.fill(Path(ellipseIn: CGRect(x: center.x - 2, y: center.y - 1.4, width: 4, height: 2.8)),
                        with: .color(Color(hex: 0xFFE2A0)))
        }
        spray(&canvas, time, color: Color(hex: 0xE23B2A).opacity(max(0, 1 - time / 1.1)))
    }

    private func star(_ canvas: inout GraphicsContext, _ time: Double) {
        let pop = ease(time, over: 0.14)
        let shrink = 1 - 0.12 * ease(time - 0.14, over: 0.3)
        func burst(_ scale: CGFloat) -> Path {
            var path = Path()
            for index in 0..<(lobes.count * 2) {
                let angle = Double(index) / Double(lobes.count * 2) * 2 * .pi
                let length = radius * scale * (index.isMultiple(of: 2) ? 1.25 * lobes[index / 2] : 0.66)
                let point = CGPoint(x: cos(angle) * length, y: sin(angle) * length)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
        }
        canvas.fill(burst(pop * shrink), with: .color(Color(hex: 0xE0472F)))
        canvas.fill(burst(pop * shrink * 0.78), with: .color(Color(hex: 0xFFD24A)))
        let word = canvas.resolve(Text("ŞAK!").font(.system(size: radius * 0.52, weight: .black, design: .rounded))
            .foregroundStyle(Color(hex: 0x8E1F14)))
        canvas.rotate(by: .degrees(-10))
        canvas.scaleBy(x: max(0.01, pop), y: max(0.01, pop))
        canvas.draw(word, at: .zero)
    }

    /// Kenarı düzensiz, yumuşak leke.
    private func blob(scale: Double) -> Path {
        let points = lobes.indices.map { index in
            let angle = Double(index) / Double(lobes.count) * 2 * .pi
            return CGPoint(x: cos(angle) * radius * lobes[index] * scale, y: sin(angle) * radius * lobes[index] * scale)
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var path = Path()
        path.move(to: middle(points[points.count - 1], points[0]))
        for index in points.indices {
            path.addQuadCurve(to: middle(points[index], points[(index + 1) % points.count]), control: points[index])
        }
        path.closeSubpath()
        return path
    }

    /// Lekeden aşağı süzülen damlalar.
    private func drips(_ canvas: inout GraphicsContext, _ time: Double, color: Color) {
        for (index, offset) in [-0.5, -0.1, 0.38].enumerated() {
            let length = radius * (0.35 + 0.3 * lobes[index]) * ease(time - 0.15, over: 1.2)
            guard length > 0 else { continue }
            let width = radius * (0.11 + 0.04 * Double(index % 2))
            let top = radius * 0.55
            canvas.fill(Path(roundedRect: CGRect(x: radius * offset - width / 2, y: top, width: width, height: length + width * 2),
                             cornerRadius: width / 2), with: .color(color))
        }
    }

    /// Dört yana saçılıp düşen damlalar.
    private func spray(_ canvas: inout GraphicsContext, _ time: Double, color: Color) {
        let travel = ease(time, over: 0.7)
        for drop in drops {
            let distance = radius * (0.5 + 1.25 * drop.speed * travel)
            let size = radius * drop.size * 2 * (1 - 0.4 * travel)
            let center = CGPoint(x: cos(drop.angle) * distance, y: sin(drop.angle) * distance + radius * 0.9 * time * time)
            canvas.fill(Path(ellipseIn: CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)),
                        with: .color(color))
        }
    }
}

/// Vurulan oyuncunun kartı çarpma anında kısa süre sarsılır.
struct HitShake: ViewModifier {
    let toss: Toss?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let strength: Double = reduceMotion ? 0 : toss?.item == .slipper ? 9 : 5
        content.keyframeAnimator(initialValue: 0.0, trigger: toss?.id) { view, angle in
            view.rotationEffect(.degrees(angle))
        } keyframes: { _ in
            // Fırlatma bitip silinince (toss nil) de tetiklenir; o zaman kıpırdamaz.
            let swing = toss == nil ? 0 : strength
            LinearKeyframe(0, duration: toss == nil ? 0.01 : Toss.flight)
            LinearKeyframe(swing, duration: 0.05)
            LinearKeyframe(-swing * 0.8, duration: 0.08)
            LinearKeyframe(swing * 0.5, duration: 0.08)
            SpringKeyframe(0, duration: 0.25)
        }
    }
}

/// Rakibin profilinde fırlatma düğmeleri: her biri bir kez fırlatır ve çipini alır.
struct ThrowButtons: View {
    /// Çip bakiyem (bilinmiyorsa nil: sunucu denetler).
    let chips: Int?
    let onThrow: (Throwable) -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Fırlat").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Theme.brassLight)
                if let chips {
                    Text("\(chips.formatted()) çipin var")
                        .font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(width: 76, alignment: .leading)
            ForEach(Throwable.allCases, id: \.self) { item in
                let affordable = chips.map { $0 >= item.cost } ?? true
                Button { onThrow(item) } label: {
                    HStack(spacing: 6) {
                        ThrowableIcon(item: item, size: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).font(.system(size: 11, weight: .heavy, design: .rounded))
                            HStack(spacing: 3) {
                                ChipIcon(size: 10)
                                Text("\(item.cost)").font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                                    .foregroundStyle(affordable ? Theme.brass : Color(hex: 0xF08A7E))
                            }
                        }
                        .fixedSize()
                    }
                }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                .disabled(!affordable)
                .accessibilityLabel("\(item.title) fırlat, \(item.cost) çip")
            }
        }
    }
}
