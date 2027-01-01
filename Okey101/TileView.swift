import SwiftUI

struct TileView: View {
    let tile: Tile
    let context: OkeyContext
    var size: CGFloat = 1
    @Environment(\.tileSkin) private var skin

    var body: some View {
        TileSurface(skin: skin, size: size, isOkey: context.isOkey(tile))
            .overlay {
                // Gerçek okeyin yüzü kapalı kalır. Sahte okey yalnızca yeşil yıldız taşır.
                if !context.isOkey(tile) { face }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var face: some View {
        switch tile.face {
        case let .number(color, value):
            let ink = color == .yellow ? Color(hex: 0xAD6800) : color.swiftUIColor
            VStack(spacing: 2 * size) {
                Text(verbatim: String(value))
                    .font(Theme.display(21 * size))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                    .frame(width: 29 * size, height: 25 * size)
                    .shadow(color: .white.opacity(0.9), radius: 0, y: 0.7 * size)
                Circle()
                    .fill(LinearGradient(colors: [ink.mix(with: .black, by: 0.35), ink, ink.mix(with: .white, by: 0.16)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay {
                        if skin.material == .atelier(.noir) {
                            Circle().strokeBorder(.white, lineWidth: 0.75 * size)
                        }
                    }
                    .frame(width: 6.3 * size, height: 6.3 * size)
                    .shadow(color: .white.opacity(skin.material == .atelier(.noir) ? 0 : 0.9), radius: 0, y: 0.85 * size)
            }
        case .falseJoker:
            Image(systemName: "star.fill")
                .font(.system(size: 18 * size))
                .foregroundStyle(Theme.star)
                .offset(y: skin.material == .atelier(.noir) ? -4 * size : 0)
        }
    }

    private var accessibilityText: String {
        switch tile.face {
        case let .number(color, value): return "\(color.name) \(value)" + (context.isOkey(tile) ? ", okey" : "")
        case .falseJoker: return "Sahte okey"
        }
    }
}

/// Her boyutta aynı 34 × 48 çizimi. Kabartma yerleşimi ve sürükleme alanını büyütmez.
private struct TileSurface: View {
    let skin: TileSkin
    let size: CGFloat
    var isOkey = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5.5 * size)
        ZStack {
            shape.fill(LinearGradient(colors: [skin.edge, skin.bottom, skin.edge],
                                      startPoint: .leading, endPoint: .trailing))
                .offset(y: 2.5 * size)
            shape.fill(skin.face)
                .overlay {
                    if case let .atelier(edition) = skin.material {
                        AtelierTile(design: edition).clipShape(shape)
                    } else if skin.material != .classic {
                        TileEngraving(skin: skin).clipShape(shape)
                    }
                }
                .overlay {
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.3), skin.edge.opacity(0.55)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1.1 * size)
                }
            if isOkey {
                shape.strokeBorder(Theme.brass, lineWidth: max(1, 2 * size))
                shape.inset(by: 3 * size).stroke(Theme.wood.opacity(0.6), lineWidth: size)
            }
        }
        .frame(width: 34 * size, height: 48 * size)
        .compositingGroup()
        .shadow(color: .black.opacity(0.36), radius: 1.8 * size, y: 2.4 * size)
    }
}

private struct TileEngraving: View {
    let skin: TileSkin

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 34, y: size.height / 48)
            if skin.material == .marble {
                // İnce çatallar baskının ortasına girmeden köşeleri keser.
                for _ in 0..<2 {
                    var vein = Path()
                    vein.move(to: CGPoint(x: -1, y: 21))
                    vein.addCurve(to: CGPoint(x: 19, y: -1), control1: CGPoint(x: 11, y: 11), control2: CGPoint(x: 2, y: 11))
                    vein.move(to: CGPoint(x: 6, y: 12))
                    vein.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 4, y: 6))
                    ctx.stroke(vein, with: .color(.white.opacity(0.7)), lineWidth: 2.3)
                    ctx.stroke(vein, with: .color(skin.edge.opacity(0.33)), lineWidth: 0.7)
                    ctx.translateBy(x: 34, y: 48)
                    ctx.rotate(by: .degrees(180))
                }
                return
            }
            guard let accent = skin.accent else { return }
            let gilt = skin.material == .gilt
            let line: GraphicsContext.Shading = gilt
                ? .linearGradient(Gradient(colors: [accent, .yellow, skin.edge, Color(hex: 0xFFE18E), accent]),
                                  startPoint: .zero, endPoint: CGPoint(x: 34, y: 46))
                : .color(accent.opacity(0.62))
            let border = Path(roundedRect: CGRect(x: 1.6, y: 1.6, width: 30.8, height: 44.8), cornerRadius: 4)
            ctx.stroke(border, with: line, lineWidth: gilt ? 2.5 : 0.8)
            for _ in 0..<2 {
                var mark = Path()
                switch skin.material {
                case .porcelain:
                    for angle in [-38.0, 0, 38] {
                        var leaf = Path(ellipseIn: CGRect(x: -0.9, y: -6, width: 1.8, height: 5))
                        leaf = leaf.applying(CGAffineTransform(translationX: 7, y: 42).rotated(by: angle * .pi / 180))
                        ctx.fill(leaf, with: .color(accent.opacity(0.85)))
                    }
                case .jade:
                    mark.move(to: CGPoint(x: 4, y: 36))
                    for point in [(4,44), (12,44), (12,41), (7,41), (7,38), (10,38)] {
                        mark.addLine(to: CGPoint(x: CGFloat(point.0), y: CGFloat(point.1)))
                    }
                case .gilt:
                    mark.move(to: CGPoint(x: 5, y: 39))
                    mark.addLine(to: CGPoint(x: 8, y: 43))
                    mark.addLine(to: CGPoint(x: 11, y: 39))
                    mark.addLine(to: CGPoint(x: 8, y: 41))
                    ctx.fill(mark, with: line)
                case .amber:
                    mark.move(to: CGPoint(x: 4, y: 36))
                    mark.addQuadCurve(to: CGPoint(x: 12, y: 44), control: CGPoint(x: 4, y: 44))
                    ctx.fill(Path(ellipseIn: CGRect(x: 6.5, y: 38.5, width: 2.6, height: 2.6)), with: line)
                default: break
                }
                ctx.stroke(mark, with: line, lineWidth: 1)
                ctx.translateBy(x: 34, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
        }
    }
}

/// Ortadaki destenin kapalı yüzünde de seçilen malzeme görünür.
struct TileBack: View {
    var size: CGFloat = 1
    @Environment(\.tileSkin) private var skin

    var body: some View {
        TileSurface(skin: skin, size: size)
            .background {
                RoundedRectangle(cornerRadius: 5.5 * size)
                    .fill(skin.edge)
                    .offset(x: 3 * size, y: 5 * size)
            }
    }
}
