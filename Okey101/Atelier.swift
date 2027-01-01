import SwiftUI

extension Atelier {
    var foil: [UInt32] {
        switch self {
        case .noir: [0x495563, 0xF7FDFF, 0x8396A3, 0xFFFFFF, 0x536675, 0xB1E9FE, 0xFFFFFF, 0x495365]
        case .iznik: [0x955120, 0xF5D487, 0xFFF6C2, 0xBD8336, 0xFFF4BB, 0xAF7120]
        default: [0x8F4913, 0xFFCF60, 0xFFF8B7, 0xCA791F, 0xF1B448, 0xFFEDA1, 0xB06322, 0xFFE095]
        }
    }
    var enamel: [UInt32] {
        switch self {
        case .court: [0x4A0013, 0xD00228, 0xFF7780, 0xFB122D]
        case .atlas: [0x081B61, 0x3677EF, 0xBDFFFF, 0x60C8FF]
        case .iznik: [0x003768, 0x037EAA, 0xA1FFFF, 0x00D3C5]
        case .noir: [0x132D46, 0x699BB8, 0xF3FFFF, 0x9DF8FB]
        }
    }
}

private typealias Ink = GraphicsContext.Shading
private func paint(_ value: UInt32, _ alpha: Double = 1) -> Ink { .color(Color(hex: value).opacity(alpha)) }
private func grad(_ colors: [UInt32], _ x: CGFloat, _ y: CGFloat, _ a: CGFloat = 0, _ b: CGFloat = 0) -> Ink {
    .linearGradient(
        Gradient(colors: colors.map { Color(hex: $0) }), startPoint: CGPoint(x: a, y: b), endPoint: CGPoint(x: x, y: y))
}
private func poly(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> Path {
    Path { path in
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
    }
}
private func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}
private func burst(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ n: Int = 4, _ inner: CGFloat = 0.25) -> Path {
    poly(
        (0..<(n * 2)).map { i in
            let a = .pi * CGFloat(i) / CGFloat(n)
            let d = i.isMultiple(of: 2) ? r : r * inner
            return (x + d * sin(a), y - d * cos(a))
        })
}

extension GraphicsContext {
    fileprivate func facet(_ design: Atelier, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        let palette = design.enamel
        let gold = grad(design.foil, x + r, y + r, x - r, y - r)
        let outer = poly([(x, y - r * 1.27), (x + r, y), (x, y + r * 1.27), (x - r, y)])
        stroke(outer, with: paint(0x040914, 0.7), lineWidth: r * 0.37)
        fill(outer, with: gold)
        let a = (x, y - r)
        let b = (x + r * 0.74, y)
        let c = (x, y + r)
        let d = (x - r * 0.74, y)
        let center = (x - r * 0.12, y + r * 0.18)
        for (i, edge) in [[a, b, center], [b, c, center], [c, d, center], [d, a, center]].enumerated() {
            fill(poly(edge), with: paint(palette[[1, 0, 3, 2][i]]))
        }
        fill(burst(x - r * 0.28, y - r * 0.28, r * 0.44), with: .color(.white))
    }

    fileprivate func tulip(x: CGFloat, y: CGFloat, scale: CGFloat) {
        var c = self
        c.translateBy(x: x, y: y)
        c.scaleBy(x: scale, y: scale)
        let blue = paint(0x00316F)
        let green = paint(0x008D91)
        let stem = poly([(0, 0), (0, 13)], closed: false)
        c.stroke(stem, with: blue, lineWidth: 1.25)
        c.fill(poly([(0, 5), (-4, -4), (0, -15), (4, -4)]), with: paint(0xE33028))
        for _ in 0..<2 {
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: 5))
            petal.addQuadCurve(to: CGPoint(x: 9, y: -12), control: CGPoint(x: 10, y: 4))
            petal.addLine(to: CGPoint(x: 0, y: 3))
            c.fill(petal, with: blue)
            var leaf = Path()
            leaf.move(to: CGPoint(x: 0, y: 14))
            leaf.addQuadCurve(to: CGPoint(x: 15, y: 0), control: CGPoint(x: 13, y: 13))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: 14), control: CGPoint(x: 5, y: 4))
            c.fill(leaf, with: green)
            c.scaleBy(x: -1, y: 1)
        }
    }
}

/// Her ıstakada iki sıranın motifleri aynı Canvas üzerinde çizilir.
struct AtelierRack: View {
    let design: Atelier
    var body: some View {
        Canvas { ctx, size in
            guard size.width > 0, size.height > 0 else { return }
            let w = size.width * 129 / size.height
            guard w > 16 else { return }
            ctx.scaleBy(x: size.height / 129, y: size.height / 129)
            let metal = grad(design.foil, w, 110)
            let rim = grad(design.foil, 0, 129)
            let colors: [UInt32]
            switch design {
            case .court: colors = [0x320715, 0x9F1838, 0x6D0826, 0x2A020E]
            case .atlas: colors = [0x030E2D, 0x143382, 0x17235C, 0x050B30]
            case .iznik: colors = [0x8ACDD7, 0xFBFAED, 0xE6F3ED, 0x97CFDC]
            case .noir: colors = [0x080B12, 0x2E3847, 0x101522, 0x04060D]
            }
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: 129)), with: rim)
            for y in [32.0, 90.0] as [CGFloat] {
                var row = ctx
                row.translateBy(x: w / 2, y: y)
                let rect = CGRect(x: -w / 2 + 6, y: -27, width: w - 12, height: 54)
                let window = Path(roundedRect: rect, cornerRadius: 5)
                row.fill(window, with: grad(colors, 0, 27, 0, -27))
                row.stroke(window, with: paint(0x120E22, 0.85), lineWidth: 1.8)
                row.clip(to: window)
                let count = max(3, Int(w / 108))
                let span = w / CGFloat(count)
                for index in 0..<count {
                    var ornament = row
                    let center = (CGFloat(index) + 0.5) * span - w / 2
                    ornament.translateBy(x: center, y: 0)
                    ornament.scaleBy(x: span / 110, y: 1)
                    switch design {
                    case .court: filigree(ornament)
                    case .atlas: sky(ornament, index: index)
                    case .iznik: ceramic(ornament)
                    case .noir: deco(ornament)
                    }
                }
                row.fill(
                    Path(rect),
                    with: .linearGradient(
                        Gradient(colors: [.black.opacity(0.46), .clear, .clear, .black.opacity(0.4)]),
                        startPoint: CGPoint(x: 0, y: -27), endPoint: CGPoint(x: 0, y: 27)))
            }
            for y in [3.5, 61, 119.5, 125.5] as [CGFloat] {
                let p = poly([(7, y), (w - 7, y)], closed: false)
                ctx.stroke(p, with: paint(0x170E15, 0.95), lineWidth: 3)
                ctx.stroke(p, with: metal, lineWidth: 1.8)
            }
            let bar = Path(roundedRect: CGRect(x: 7, y: 121, width: w - 14, height: 3), cornerRadius: 1)
            ctx.fill(bar, with: paint(colors[0]))
            for i in 1..<Int((w - 9) / 6) {
                let x = CGFloat(i) * 6 + 4
                ctx.fill(disc(x, 122.5, 0.72), with: metal)
            }
            for x in [5, w - 5] {
                for y in [12, 61, 112] as [CGFloat] { ctx.facet(design, x, y, 4.35) }
            }
        }
    }

    private func filigree(_ ctx: GraphicsContext) {
        let gold = grad(design.foil, 47, 18, -54, -18)
        for x in stride(from: -55, to: 56, by: 11) {
            let a = CGFloat(x)
            for sign: CGFloat in [-1, 1] {
                ctx.stroke(
                    poly([(a - 27 * sign, -27), (a + 27 * sign, 27)], closed: false), with: paint(0xFFB76C, 0.15),
                    lineWidth: 0.55)
            }
        }
        for sign: CGFloat in [-1, 1] {
            var c = ctx
            c.scaleBy(x: sign, y: 1)
            for _ in 0..<2 {
                var scroll = Path()
                scroll.move(to: CGPoint(x: 9, y: 0))
                scroll.addCurve(
                    to: CGPoint(x: 50, y: -13), control1: CGPoint(x: 28, y: -29), control2: CGPoint(x: 50, y: -23))
                scroll.addCurve(
                    to: CGPoint(x: 37, y: -10), control1: CGPoint(x: 50, y: -4), control2: CGPoint(x: 36, y: -2))
                scroll.addQuadCurve(to: CGPoint(x: 43, y: -12), control: CGPoint(x: 38, y: -15))
                c.stroke(scroll, with: paint(0x260313), lineWidth: 2.8)
                c.stroke(scroll, with: gold, lineWidth: 1.35)
                c.fill(disc(43, -12, 1.8), with: gold)
                for j in 0...2 {
                    var petal = c
                    petal.translateBy(x: 19 + 4 * CGFloat(j), y: -10 - CGFloat(j) * 2.4)
                    petal.rotate(by: .degrees(Double(j) * 14 - 28))
                    var line = Path()
                    line.move(to: .zero)
                    line.addQuadCurve(to: CGPoint(x: 0, y: -10), control: CGPoint(x: -4, y: -4))
                    line.addQuadCurve(to: .zero, control: CGPoint(x: 3, y: -8))
                    petal.fill(line, with: grad(design.foil, 0, 0, 0, -10))
                }
                c.scaleBy(x: 1, y: -1)
            }
            c.fill(burst(55, 0, 6), with: gold)
            c.fill(burst(29, 0, 4), with: gold)
            c.fill(disc(21, 0, 1.3), with: gold)
        }
        let rosette = burst(0, 0, 20, 12, 0.66)
        ctx.fill(rosette, with: paint(0x590F25))
        ctx.stroke(rosette, with: gold, lineWidth: 1.1)
        ctx.stroke(disc(0, 0, 11.6), with: gold, lineWidth: 1.1)
        ctx.facet(design, 0, 0, 8.7)
    }

    private func sky(_ c: GraphicsContext, index: Int) {
        let gold = grad(design.foil, 40, 19, -39, -20)
        for j in 0..<50 {
            let v = Double(j + 83 * index)
            let x = CGFloat(sin(v * 44.19) * 55)
            let y = CGFloat(cos(v * 13.09) * 26)
            c.fill(disc(x, y, j % 6 == 0 ? 0.72 : 0.38), with: paint(0xF0FAFF, 0.84))
        }
        for s: CGFloat in [-1, 1] {
            var side = c
            side.scaleBy(x: s, y: s)
            let points: [(CGFloat, CGFloat)] = [(21, 3), (29, -12), (40, -6), (47, 9), (55, 4)]
            side.stroke(poly(points, closed: false), with: paint(0xEBC580, 0.57), lineWidth: 0.65)
            for (x, y) in points { side.fill(burst(x, y, x == 40 ? 5 : 2.6), with: gold) }
        }
        c.stroke(disc(0, 0, 21), with: gold, lineWidth: 0.8)
        c.stroke(disc(0, 0, 17), with: gold, lineWidth: 0.55)
        for i in 0..<36 {
            var ray = c
            ray.rotate(by: .degrees(Double(i) * 10))
            ray.stroke(
                poly([(0, 18), (0, i % 3 == 0 ? 22 : 20)], closed: false), with: paint(0xFFDE8B), lineWidth: 0.75)
        }
        if index % 2 == 1 {
            var moon = disc(0, 0, 13)
            moon.addPath(disc(5, -3, 11))
            var clipped = c
            clipped.clip(to: disc(0, 0, 13))
            clipped.fill(moon, with: gold, style: FillStyle(eoFill: true))
            c.fill(burst(6, -3, 6), with: .color(.white))
        } else {
            c.fill(burst(0, 0, 17, 8, 0.32), with: gold)
            c.facet(design, 0, 0, 6)
        }
    }

    private func ceramic(_ c: GraphicsContext) {
        for x in [-55, 0, 55] as [CGFloat] {
            var t = c
            t.translateBy(x: x, y: 0)
            for _ in 0..<2 {
                var arc = Path()
                arc.move(to: CGPoint(x: -26, y: 0))
                arc.addQuadCurve(to: CGPoint(x: 0, y: -23), control: CGPoint(x: -9, y: -5))
                arc.addQuadCurve(to: CGPoint(x: 26, y: 0), control: CGPoint(x: 9, y: -5))
                t.stroke(arc, with: paint(0x03659D), lineWidth: 2.3)
                t.stroke(arc, with: paint(0x75F7E7), lineWidth: 0.62)
                t.rotate(by: .degrees(180))
            }
            if x == 0 {
                t.tulip(x: 0, y: 0, scale: 1)
            } else {
                t.fill(burst(0, 0, 13, 8, 0.66), with: paint(0x003477))
                t.fill(burst(0, 0, 9, 8, 0.53), with: paint(0x14BBB9))
                t.fill(disc(0, 0, 3.7), with: paint(0xFFF2B3))
                t.fill(disc(0, 0, 2.2), with: paint(0xD0291A))
            }
        }
        for x in [-27.5, 27.5] as [CGFloat] {
            for y in [-16, 16] as [CGFloat] {
                c.fill(burst(x, y, 13.5, 8, 0.65), with: paint(0x058F98))
                c.fill(burst(x, y, 10.2, 8, 0.6), with: paint(0x093475))
                c.fill(burst(x, y, 5.5), with: paint(0xFAF6D2))
            }
        }
    }

    private func deco(_ c: GraphicsContext) {
        let silver = grad(design.foil, 48, 20, -52, -15)
        for sign: CGFloat in [-1, 1] {
            var side = c
            side.scaleBy(x: sign, y: 1)
            for j in 0..<6 {
                let x = CGFloat(j) * 6 + 12
                let y = CGFloat(j) * 4 - 12
                side.stroke(poly([(0, y + 12), (x, y - 6), (x, -24)], closed: false), with: silver, lineWidth: 0.86)
                side.stroke(
                    poly([(x, -24), (x + 15, -9), (x + 15, 25)], closed: false), with: paint(0x74BCD5, 0.27),
                    lineWidth: 1)
            }
            side.fill(
                poly([(45, -13), (55, -23), (55, 19), (45, 10)]),
                with: grad([0x394B60, 0x020609, 0x334658], 45, 21, 45, -20))
            side.stroke(poly([(48, -12), (54, -18), (54, 15), (48, 9)], closed: false), with: silver, lineWidth: 1)
        }
        c.fill(burst(0, 0, 23, 4, 0.68), with: paint(0x050B14))
        c.stroke(burst(0, 0, 23, 4, 0.68), with: silver, lineWidth: 1.5)
        c.facet(design, 0, 0, 14)
    }
}

/// Sayı ve işaretler için orta alan açık kalır. Kenar detayları küçük taşlarda sadeleşir.
struct AtelierTile: View {
    let design: Atelier
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 34, y: size.height / 48)
            let gold = grad(design.foil, 29, 43, 4, 5)
            let edge = Path(roundedRect: CGRect(x: 1.3, y: 1.3, width: 31.4, height: 45.4), cornerRadius: 4.6)
            ctx.stroke(edge, with: gold, lineWidth: 2.4)
            ctx.stroke(edge, with: paint(0x47230D, 0.35), lineWidth: 0.45)
            if design == .atlas {
                ctx.fill(poly([(2, 2), (32, 2), (32, 11), (26, 7), (17, 6), (8, 7), (2, 11)]), with: paint(0x152860))
                ctx.stroke(
                    poly([(2, 11), (8, 7), (17, 6), (26, 7), (32, 11)], closed: false), with: gold, lineWidth: 0.8)
                ctx.fill(burst(17, 4, 2.4), with: paint(0xFFF4CE))
            }
            if design == .court {
                ctx.facet(design, 17, 3.3, 2.1)
            }
            if design == .noir {
                let slab = poly([(3, 12), (9, 6), (25, 6), (31, 12), (31, 26), (26, 31), (8, 31), (3, 26)])
                ctx.fill(slab, with: grad([0xAECDDC, 0xFFFFFF, 0xCFD9E2], 28, 35))
                ctx.stroke(slab, with: gold, lineWidth: 0.85)
            }
            if size.width < 21 { return }
            for _ in 0..<2 {
                switch design {
                case .court:
                    var border = Path()
                    border.move(to: CGPoint(x: 2, y: 13))
                    border.addQuadCurve(to: CGPoint(x: 13, y: 2), control: CGPoint(x: 4, y: 4))
                    border.addLine(to: CGPoint(x: 2, y: 2))
                    ctx.fill(border, with: paint(0x81112D))
                    ctx.facet(design, 5, 5, 1.55)
                    var curl = Path()
                    curl.move(to: CGPoint(x: 3, y: 31))
                    curl.addCurve(
                        to: CGPoint(x: 12, y: 45), control1: CGPoint(x: 5, y: 44), control2: CGPoint(x: 11, y: 39))
                    ctx.stroke(curl, with: gold, lineWidth: 1.45)
                    ctx.facet(design, 8, 37, 3.15)
                case .atlas:
                    let arc = Path(ellipseIn: CGRect(x: -10, y: 33, width: 54, height: 27))
                    ctx.stroke(arc, with: gold, lineWidth: 0.6)
                    let side = poly([(2, 36), (8, 39), (13, 46), (2, 46)])
                    ctx.fill(side, with: paint(0x152860))
                    ctx.stroke(side, with: gold, lineWidth: 0.5)
                    ctx.fill(burst(6, 42, 2.5), with: paint(0xFFE596))
                    ctx.fill(burst(8, 34, 2.8), with: paint(0x2453A1))
                case .iznik:
                    ctx.tulip(x: 7.5, y: 38.5, scale: 0.36)
                    ctx.fill(burst(5, 5, 3.8, 8, 0.64), with: paint(0x00519D))
                    ctx.fill(disc(5, 5, 1.7), with: paint(0x02D4DC))
                    ctx.stroke(poly([(2, 14), (2, 2), (14, 2)], closed: false), with: paint(0x00519D), lineWidth: 1.2)
                case .noir:
                    for j in 0...2 {
                        let d = CGFloat(j) * 2.5
                        ctx.stroke(
                            poly([(3 + d, 30 + d), (3 + d, 38), (11 + d, 46)], closed: false), with: gold,
                            lineWidth: 0.75)
                    }
                    ctx.facet(design, 5, 6, 2.3)
                }
                ctx.translateBy(x: 34, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
        }
    }
}
