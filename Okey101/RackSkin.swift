import SwiftUI

/// Ürün numaraları ve saklanan seçim Shop ile ortaktır.
struct RackSkin {
    enum Finish { case wood, lacquer, pearl, gold, glass, diamond }
    let finish: Finish
    let light: Color
    let base: Color
    let dark: Color
    let trim: Color?
    let corner: CGFloat
    let insignia: String?
    private(set) var atelier: Atelier?

    static let storageKey = "rackStyle"

    private init(_ finish: Finish, _ light: UInt32, _ base: UInt32, _ dark: UInt32,
                 trim: UInt32? = nil, corner: CGFloat = 10, insignia: String? = nil) {
        self.finish = finish
        self.light = Color(hex: light)
        self.base = Color(hex: base)
        self.dark = Color(hex: dark)
        self.trim = trim.map { Color(hex: $0) }
        self.corner = corner
        self.insignia = insignia
    }

    static func skin(_ id: Int) -> RackSkin {
        guard let design = Shop.item(ShopRef(kind: .rack, index: id))?.atelier else {
            return standard(id)
        }
        // Pervaz renklerini mevcut kaplamalardan al. Gövdeyi takımın kendi motifiyle çiz.
        var skin: RackSkin
        switch design {
        case .iznik: skin = standard(7)
        case .atlas: skin = standard(11)
        case .court: skin = standard(10)
        case .noir: skin = standard(9)
        }
        skin.atelier = design
        return skin
    }

    private static func standard(_ id: Int) -> RackSkin {
        switch id {
        case 1: RackSkin(.wood, 0xFFDE9A, 0xD49855, 0x84451D)
        case 2: RackSkin(.wood, 0xE28154, 0x8D321F, 0x430F09)
        case 3: RackSkin(.wood, 0x655048, 0x30241F, 0x100D0C, trim: 0xD6AE6D, corner: 6)
        case 4: RackSkin(.lacquer, 0x2CC294, 0x026448, 0x042920, trim: 0xF4CE76, corner: 14)
        case 5: RackSkin(.pearl, 0x96633D, 0x582F1E, 0x271007, trim: 0xF2DBAC)
        case 6: RackSkin(.gold, 0xFFF1AA, 0xE5A135, 0x8A490F, trim: 0xFFE999)
        case 7: RackSkin(.lacquer, 0xFFF9E6, 0xE1D2AF, 0x9D8153, trim: 0xAD7525, corner: 14)
        case 8: RackSkin(.glass, 0xD8FFFF, 0x71C2E6, 0x245697, trim: 0xEDFFFF, corner: 12)
        case 9: RackSkin(.diamond, 0x4460A5, 0x172B58, 0x070F26, trim: 0xB4DEFF)
        case 10: RackSkin(.lacquer, 0xFF6050, 0x9E151E, 0x47070D, trim: 0xFFCC76, insignia: "crown.fill")
        case 11: RackSkin(.lacquer, 0x567AD1, 0x233D7C, 0x081433, trim: 0xFFDB81, corner: 6, insignia: "star.fill")
        default: RackSkin(.wood, 0xCE8751, 0x884924, 0x421D0F)
        }
    }

    var metal: LinearGradient {
        let color = trim ?? light
        let shine = color.mix(with: .white, by: 0.8)
        let low = color.mix(with: dark, by: 0.5)
        return LinearGradient(colors: [low, shine, color, low, color, shine, low],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Pervaz, kenar çıkıntısı ve yuvaların gölgesi hem masada hem vitrinde aynı.
struct RackLedge: View {
    let skin: RackSkin

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [skin.light, skin.base, skin.dark], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                if skin.trim != nil { Capsule().fill(skin.metal).frame(height: 1) }
            }
            .shadow(color: .black.opacity(0.65), radius: 1, y: 1)
            .allowsHitTesting(false)
    }
}

struct RackBody: View {
    let skin: RackSkin
    var compact = false

    var body: some View {
        if let design = skin.atelier {
            AtelierRack(design: design)
                .clipShape(RoundedRectangle(cornerRadius: compact ? 6 : 10))
                .shadow(color: .black.opacity(compact ? 0.32 : 0.6), radius: compact ? 2 : 8, y: compact ? 2 : 6)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            standardBody
        }
    }

    private var standardBody: some View {
        let scale: CGFloat = compact ? 0.62 : 1
        let shape = RoundedRectangle(cornerRadius: skin.corner * scale)
        return shape.fill(skin.dark)
            .overlay {
                shape.fill(surface)
                    .overlay { texture }
                    .overlay {
                        // Gömme yüzey: iç gölge ve kenarda ince, kesintisiz bir kakma.
                        shape.inset(by: 5 * scale)
                            .strokeBorder(.black.opacity(0.4), lineWidth: 3 * scale)
                            .blur(radius: 2.5 * scale)
                        shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .clear, .black.opacity(0.43)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 2 * scale)
                        if skin.trim != nil {
                            shape.inset(by: 3 * scale).strokeBorder(skin.metal, lineWidth: 1.6 * scale)
                        }
                    }
                    .overlay {
                        if let insignia = skin.insignia {
                            VStack(spacing: 0) {
                                ForEach(0..<2, id: \.self) { _ in
                                    HStack(spacing: 6 * scale) {
                                        ForEach(0..<3, id: \.self) { index in
                                            Image(systemName: insignia)
                                                .font(.system(size: (index == 1 ? 16 : 9) * scale))
                                        }
                                    }
                                    .frame(maxHeight: .infinity)
                                }
                            }
                            .foregroundStyle(skin.metal)
                            .opacity(0.52)
                        }
                    }
                    .accessibilityHidden(true)
                    .clipShape(shape)
                    .padding(.bottom, 4 * scale)
            }
            .shadow(color: .black.opacity(compact ? 0.32 : 0.48), radius: compact ? 2 : 8, y: compact ? 2 : 6)
            .allowsHitTesting(false)
    }

    private var surface: LinearGradient {
        switch skin.finish {
        case .glass, .gold:
            LinearGradient(colors: [skin.dark, skin.base, skin.light, skin.base, skin.dark, skin.base, skin.light, skin.base],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        default:
            LinearGradient(colors: [skin.light, skin.base, skin.dark, skin.base, skin.dark],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    @ViewBuilder private var texture: some View {
        switch skin.finish {
        case .wood, .pearl:
            Grain(skin: skin)
            if skin.finish == .pearl { Inlay(skin: skin) }
        case .diamond:
            Inlay(skin: skin)
        case .lacquer, .gold, .glass:
            Canvas { ctx, size in
                let h = size.height
                let glossy = skin.finish == .lacquer
                let span = glossy ? h * 1.6 : h * 0.76
                for x in stride(from: 0.0 as CGFloat, to: size.width + h, by: span) {
                    var band = Path()
                    band.move(to: CGPoint(x: x, y: 0))
                    band.addLine(to: CGPoint(x: x + span * 0.37, y: 0))
                    band.addLine(to: CGPoint(x: x - h * 0.67 + span * 0.37, y: h))
                    band.addLine(to: CGPoint(x: x - h * 0.67, y: h))
                    band.closeSubpath()
                    ctx.fill(band, with: .linearGradient(Gradient(colors: [.white.opacity(glossy ? 0.12 : 0.38), .clear]),
                                                        startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                    if skin.finish == .glass {
                        var facet = Path()
                        facet.move(to: CGPoint(x: x, y: 0))
                        facet.addLine(to: CGPoint(x: x + span, y: h))
                        facet.addLine(to: CGPoint(x: x - span, y: h))
                        ctx.fill(facet, with: .color(.white.opacity(0.13)))
                    }
                }
                if skin.finish == .gold {
                    for x in stride(from: -h, to: size.width + h, by: 7) {
                        for sign: CGFloat in [-1, 1] {
                            var line = Path()
                            line.move(to: CGPoint(x: x, y: 0))
                            line.addLine(to: CGPoint(x: x + h * sign, y: h))
                            ctx.stroke(line, with: .color(skin.dark.opacity(0.22)), lineWidth: 0.6)
                        }
                    }
                }
            }
        }
    }
}

/// Yatay damarların aralığı ve kıvrımı sabit. Taşlar hareket ederken doku değişmez.
private struct Grain: View {
    let skin: RackSkin

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let step = size.height / 46
            for i in -3...49 {
                let t = CGFloat(i)
                let y = (t + 0.4 * sin(3.7 * t)) * step
                let bend = step * (3 + sin(t * 0.2) * 6)
                var grain = Path()
                grain.move(to: CGPoint(x: 0, y: y))
                grain.addCurve(to: CGPoint(x: w * 0.55, y: y + step * sin(t)),
                               control1: CGPoint(x: w * 0.23, y: y + bend),
                               control2: CGPoint(x: w * 0.37, y: y - bend))
                grain.addQuadCurve(to: CGPoint(x: w, y: y), control: CGPoint(x: w * 0.76, y: y + bend * 0.6))
                let tone = i.isMultiple(of: 3) ? skin.light : skin.dark
                ctx.stroke(grain, with: .color(tone.opacity(0.26)), lineWidth: step * (0.48 + 0.29 * cos(t)))
            }
        }
    }
}

/// Sedefte sekiz yapraklı rozetler, lacivert üstünde kesme elmaslar.
private struct Inlay: View {
    let skin: RackSkin

    var body: some View {
        Canvas { ctx, size in
            let columns = max(1, Int((size.width / (size.height * 0.38)).rounded()))
            let step = size.width / CGFloat(columns)
            let unit = size.height / 4
            let gem = skin.finish == .diamond
            let colors = gem ? [Color.white, Color(hex: 0x8AD9FF), Color(hex: 0x6381ED)] :
                               [Color(hex: 0xFFF6CB), Color(hex: 0xE3FFF8), Color(hex: 0xBAA6B4)]
            for row in 0..<2 {
                for col in 0..<columns {
                    var stamp = ctx
                    stamp.translateBy(x: (CGFloat(col) + 0.5) * step, y: (CGFloat(row) * 2 + 1) * unit)
                    if col < columns - 1 {
                        let dot = CGRect(x: step / 2 - unit * 0.05, y: -unit * 0.05, width: unit * 0.1, height: unit * 0.1)
                        stamp.fill(Path(ellipseIn: dot), with: .color(colors[0].opacity(0.6)))
                    }
                    for i in 0..<8 {
                        var leaf = Path()
                        leaf.move(to: CGPoint(x: 0, y: -unit * 0.06))
                        leaf.addLine(to: CGPoint(x: -unit * 0.075, y: -unit * 0.18))
                        leaf.addLine(to: CGPoint(x: 0, y: -unit * (gem && i % 2 == 1 ? 0.19 : 0.34)))
                        leaf.addLine(to: CGPoint(x: unit * 0.075, y: -unit * 0.18))
                        leaf.closeSubpath()
                        stamp.fill(leaf, with: .color(colors[i % 3].opacity(0.68)))
                        stamp.rotate(by: .degrees(45))
                    }
                }
            }
        }
    }
}

/// Aynı malzemeleri kullanan küçük vitrin örneği ve 15 yuvalı deneme ıstakası.
struct RackPreview: View {
    let skin: RackSkin
    var compact = true

    private typealias Piece = (TileColor, Int)
    private static let upper: [Piece?] = [
        (.red, 5), (.red, 6), (.red, 7), nil, nil, (.blue, 9), (.black, 9), (.red, 9),
        nil, nil, nil, nil, (.yellow, 11), (.yellow, 12), nil
    ]
    private static let lower: [Piece?] = [
        nil, nil, (.blue, 10), (.blue, 11), (.blue, 12), nil, nil, nil,
        (.black, 2), (.yellow, 2), (.blue, 2), nil, nil, nil, nil
    ]

    var body: some View {
        VStack(spacing: compact ? 4 : 7) {
            row(Self.upper)
            row(Self.lower)
        }
        .padding(.horizontal, compact ? 7 : 10)
        .padding(.top, compact ? 5 : 8)
        .padding(.bottom, compact ? 8 : 12)
        .background(RackBody(skin: skin, compact: compact))
        .accessibilityHidden(true)
    }

    private func row(_ tiles: [Piece?]) -> some View {
        let scale: CGFloat = compact ? 0.5 : 1
        let height: CGFloat = compact ? 2 : 3
        return HStack(spacing: compact ? 2 : 3) {
            ForEach(0..<(compact ? 8 : tiles.count), id: \.self) { index in
                if let (color, value) = tiles[index] {
                    SampleTile(color: color, value: value, size: scale)
                } else {
                    Color.clear.frame(width: 34 * scale, height: 48 * scale)
                }
            }
        }
        .padding(.bottom, height)
        .overlay(alignment: .bottom) { RackLedge(skin: skin).frame(height: height) }
    }
}
