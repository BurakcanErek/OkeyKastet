import SwiftUI

/// Mağazadaki sabit masa numarası, üç çizimin de anahtarıdır.
struct TableSkin {
    static let storageKey = "tableStyle"
    let index: Int

    init(_ index: Int) {
        self.index = Shop.item(ShopRef(kind: .table, index: index))?.index ?? 0
    }

    /// Menü ve açılış ekranında kişisel masa yerine uygulama paleti kullanılır.
    static var menuFelt: RadialGradient {
        RadialGradient(colors: [Theme.feltCenter, Theme.feltMid, Theme.feltEdge],
                       center: UnitPoint(x: 0.5, y: 0.45), startRadius: 20, endRadius: 520)
    }

    var cloth: Image { Image("KastetCloth\(index)") }
    var swatch: Image { Image("KastetSwatch\(index)") }

    /// Seri alanı ekran oranına ve güvenli alanlara göre değişir.
    /// Motif bu alanla birlikte boyutlanır ve taşlarla kaymaz.
    var inlay: some View {
        GeometryReader { geo in
            Image("KastetInlay\(index)")
                .resizable()
                .scaledToFill()
                .opacity(geo.size.height * 2 > geo.size.width ? 0.72 : 1)
                .frame(width: geo.size.width, height: geo.size.height)
                .background(Color(hex: 0x020612).opacity(0.22))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(.black.opacity(0.13), lineWidth: 3)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Kimlikler mağazadaki sırayla sabit. Kenar ve desen değişir, sayıların renkleri korunur.
struct TileSkin: Equatable {
    enum Material: Equatable { case classic, porcelain, jade, marble, amber, gilt, atelier(Atelier) }
    let material: Material
    let top: Color
    let bottom: Color
    let edge: Color
    let accent: Color?

    private init(_ material: Material, _ top: Color, _ bottom: Color, _ edge: Color, _ accent: Color? = nil) {
        self.material = material
        self.top = top
        self.bottom = bottom
        self.edge = edge
        self.accent = accent
    }

    static let storageKey = "tileStyle"
    static let classic = TileSkin(.classic, Theme.tileTop, Theme.tileBottom, Theme.tileEdge)

    static func skin(_ index: Int) -> TileSkin {
        switch index {
        case 1: TileSkin(.porcelain, Color(hex: 0xFFFFFF), Color(hex: 0xDAEEFF), Color(hex: 0x6387B7), Color(hex: 0x235AA1))
        case 2: TileSkin(.jade, Color(hex: 0xF2FFF7), Color(hex: 0xA1E3C8), Color(hex: 0x317863), Color(hex: 0x147A59))
        case 3: TileSkin(.marble, Color(hex: 0xFFFEFB), Color(hex: 0xD9D5D3), Color(hex: 0x787882))
        case 4: TileSkin(.amber, Color(hex: 0xFFF7DA), Color(hex: 0xFFC069), Color(hex: 0xA9580B), Color(hex: 0xAE5600))
        case 5: TileSkin(.gilt, Color(hex: 0xFFFEF3), Color(hex: 0xF5E6C6), Color(hex: 0x8D5714), Color(hex: 0xB98123))
        default:
            if let design = Shop.item(ShopRef(kind: .tiles, index: index))?.atelier {
                luxury(design)
            } else {
                classic
            }
        }
    }

    private static func luxury(_ edition: Atelier) -> TileSkin {
        let palette: (UInt32, UInt32, UInt32)
        switch edition {
        case .court: palette = (0xFFFEF0, 0xF5D8AB, 0x924A0B)
        case .atlas: palette = (0xFBFEFF, 0xBCD8FF, 0x334780)
        case .iznik: palette = (0xFFFFFC, 0xD9F1EF, 0x0E647A)
        case .noir: palette = (0x344052, 0x040914, 0x778EA1)
        }
        return TileSkin(.atelier(edition), Color(hex: palette.0), Color(hex: palette.1), Color(hex: palette.2))
    }

    var face: LinearGradient {
        LinearGradient(colors: [top, top.mix(with: bottom, by: 0.28), bottom],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension EnvironmentValues {
    @Entry var tileSkin = TileSkin.classic
}

/// Küçük kartlarda tam boy oyun dokusunu belleğe yüklemeyiz.
struct TablePreview: View {
    let skin: TableSkin

    var body: some View {
        skin.swatch.resizable()
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            }
            .overlay(alignment: .bottom) {
                Label("Dene", systemImage: "magnifyingglass")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.black.opacity(0.66), in: Capsule())
                    .padding(.bottom, 4)
            }
    }
}

/// Mağaza da oyunla aynı kabartmayı, baskıyı ve yüzey desenini kullanır.
struct TilesPreview: View {
    let skin: TileSkin

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                SampleTile(color: [.red, .blue, .black][i], value: i + 7, size: 1.18)
                    .rotationEffect(.degrees(Double(i - 1) * 6))
                    .offset(y: i == 1 ? -4 : 0)
            }
        }
        .environment(\.tileSkin, skin)
        .accessibilityHidden(true)
    }
}

/// Yalnızca mağaza vitrininde kullanılan örnek taş. Sarı 13 örnek dizilerde yer almaz.
struct SampleTile: View {
    let color: TileColor
    let value: Int
    let size: CGFloat

    var body: some View {
        TileView(tile: Tile(id: 0, face: .number(color, value)),
                 context: OkeyContext(indicator: .number(.yellow, 12)), size: size)
    }
}
