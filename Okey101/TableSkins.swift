import SwiftUI

/// Masa keçesi görünüşleri; sıralar `Shop.items(.table)` ile aynıdır.
struct TableSkin {
    let center: Color
    let mid: Color
    let edge: Color

    static let storageKey = "tableStyle"

    static func skin(_ index: Int) -> TableSkin {
        switch index {
        case 1: TableSkin(center: Color(hex: 0x2F5688), mid: Color(hex: 0x1F3C64), edge: Color(hex: 0x132741))
        case 2: TableSkin(center: Color(hex: 0x82303C), mid: Color(hex: 0x5E1F29), edge: Color(hex: 0x3E121A))
        case 3: TableSkin(center: Color(hex: 0x2C7F7C), mid: Color(hex: 0x1D5C5A), edge: Color(hex: 0x113D3C))
        case 4: TableSkin(center: Color(hex: 0x3D4248), mid: Color(hex: 0x272B30), edge: Color(hex: 0x16181B))
        case 5: TableSkin(center: Color(hex: 0x62407F), mid: Color(hex: 0x452B5E), edge: Color(hex: 0x2A1A3B))
        case 6: TableSkin(center: Color(hex: 0x6E5524), mid: Color(hex: 0x4D3B17), edge: Color(hex: 0x2B200B))
        default: TableSkin(center: Theme.feltCenter, mid: Theme.feltMid, edge: Theme.feltEdge)
        }
    }

    /// Keçe: ortası açık, kenarları koyu.
    var felt: RadialGradient {
        RadialGradient(colors: [center, mid, edge], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 20, endRadius: 520)
    }
}

/// Taş görünüşleri; sıralar `Shop.items(.tiles)` ile aynıdır. Rakam renkleri okunurluk için hep aynıdır.
struct TileSkin: Equatable {
    let top: Color
    let bottom: Color
    let edge: Color
    /// Mermer damarları.
    var veins = false
    /// İnce altın çerçeve.
    var rim: Color?

    static let storageKey = "tileStyle"

    static func skin(_ index: Int) -> TileSkin {
        switch index {
        case 1: TileSkin(top: Color(hex: 0xFFFFFF), bottom: Color(hex: 0xE6ECF2), edge: Color(hex: 0xA3B1BF))
        case 2: TileSkin(top: Color(hex: 0xEDF6EA), bottom: Color(hex: 0xCDE3CB), edge: Color(hex: 0x8AAF8F))
        case 3: TileSkin(top: Color(hex: 0xF8F6F3), bottom: Color(hex: 0xE3DFD9), edge: Color(hex: 0xA6A199), veins: true)
        case 4: TileSkin(top: Color(hex: 0xFCEBC6), bottom: Color(hex: 0xF0CA84), edge: Color(hex: 0xB5863A))
        case 5: TileSkin(top: Theme.tileTop, bottom: Theme.tileBottom, edge: Color(hex: 0xA8873F), rim: Color(hex: 0xC8A24A))
        default: TileSkin(top: Theme.tileTop, bottom: Theme.tileBottom, edge: Theme.tileEdge)
        }
    }

    static let classic = skin(0)

    var face: LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }
}

extension EnvironmentValues {
    /// Seçili taş görünüşü (uygulamanın kökünde ayarlanır).
    @Entry var tileSkin = TileSkin.classic
}

/// Mermer damarları: birkaç ince, kıvrık gri çizgi.
struct MarbleVeins: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var vein = Path()
            vein.move(to: CGPoint(x: w * 0.1, y: h * 0.15))
            vein.addCurve(to: CGPoint(x: w * 0.9, y: h * 0.7), control1: CGPoint(x: w * 0.5, y: h * 0.1),
                          control2: CGPoint(x: w * 0.4, y: h * 0.75))
            context.stroke(vein, with: .color(.gray.opacity(0.28)), lineWidth: 0.8)
            var thin = Path()
            thin.move(to: CGPoint(x: w * 0.75, y: 0))
            thin.addQuadCurve(to: CGPoint(x: w * 0.2, y: h), control: CGPoint(x: w * 0.95, y: h * 0.5))
            context.stroke(thin, with: .color(.gray.opacity(0.18)), lineWidth: 0.6)
        }
        .allowsHitTesting(false)
    }
}

/// Mağazadaki masa önizlemesi: keçe üstünde küçük bir ıstaka.
struct TablePreview: View {
    let skin: TableSkin

    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(skin.felt)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodFrameLine, lineWidth: 3))
            .overlay(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.rackMid)
                    .frame(width: 90, height: 14).padding(.bottom, 8)
            }
            .overlay {
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2).fill(TileSkin.classic.face).frame(width: 10, height: 14)
                    }
                }
                .offset(y: -6)
            }
            .frame(width: 160)
    }
}

/// Mağazadaki taş önizlemesi: üç taş.
struct TilesPreview: View {
    let skin: TileSkin

    var body: some View {
        HStack(spacing: 6) {
            tile(7, .red)
            tile(8, .blue)
            tile(9, .black)
        }
    }

    private func tile(_ value: Int, _ color: TileColor) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(skin.edge).offset(y: 2.5)
            RoundedRectangle(cornerRadius: 6).fill(skin.face)
            if skin.veins { MarbleVeins().clipShape(RoundedRectangle(cornerRadius: 6)) }
            if let rim = skin.rim { RoundedRectangle(cornerRadius: 6).strokeBorder(rim, lineWidth: 1.5) }
            VStack(spacing: 3) {
                Text("\(value)").font(Theme.display(21)).foregroundStyle(color.swiftUIColor)
                Circle().fill(color.swiftUIColor).frame(width: 5.5, height: 5.5)
            }
        }
        .frame(width: 34, height: 48)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
    }
}
