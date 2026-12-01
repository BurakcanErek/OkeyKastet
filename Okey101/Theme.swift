import SwiftUI

/// Oyunun görünümü: gece mavisi keçe, siyaha yakın paneller, turuncu vurgular, beyaz taşlar (diğer paletler de seçilebilir).
enum Theme {
    /// Renk paleti (varsayılan gece mavisi). Denemek için: `defaults write com.burakcanerek.okeykastet palette <ad>`.
    enum Palette: String, CaseIterable {
        /// Kahverengi ahşap, keçe, pirinç.
        case classic
        /// Canlı zümrüt keçe, koyu lacivert paneller, parlak altın.
        case emerald
        /// Petrol mavisi keçe, koyu arduvaz paneller, kehribar.
        case ocean
        /// Bordo kadife keçe, koyu şarap paneller, altın.
        case velvet
        /// Gece mavisi keçe, siyaha yakın paneller, turuncu.
        case midnight

        fileprivate var colors: Colors {
            switch self {
            case .classic:
                Colors(panelBase: 0x3B2414, panel: 0x4A2E18, edge: 0x8A6A3A, frame: 0x5A3A20,
                       felt: (0x2F6B3E, 0x1F4E2C, 0x163A20),
                       accent: (0xE2C27A, 0xF3D99A, 0xE9C981, 0xC8A24A), cream: 0xF3EBDD, muted: 0xCDBB97,
                       attention: 0xE2C27A, tile: (0xFBF4E4, 0xE9DCC0, 0xB9A57E))
            case .emerald:
                Colors(panelBase: 0x101A2C, panel: 0x16233A, edge: 0x34507A, frame: 0x22324F,
                       felt: (0x2A9A5A, 0x1E7A45, 0x12552F),
                       accent: (0xF5C542, 0xFFE08A, 0xFFD45E, 0xE0A920), cream: 0xF6F1E7, muted: 0xA9B8D0,
                       attention: 0xFF6B4A, tile: (0xFFFDF7, 0xF1EADB, 0xB8AE98))
            case .ocean:
                Colors(panelBase: 0x0C1A20, panel: 0x12262E, edge: 0x2F5866, frame: 0x1B3640,
                       felt: (0x2C8C96, 0x1D6A73, 0x114650),
                       accent: (0xF2B34A, 0xFFD58C, 0xFFC45E, 0xD9922A), cream: 0xF4F1EA, muted: 0x9FBAC2,
                       attention: 0xFF7A59, tile: (0xFFFDF8, 0xEFE9DC, 0xB3AC9C))
            case .velvet:
                Colors(panelBase: 0x22090F, panel: 0x2E0F16, edge: 0x6E3340, frame: 0x441A23,
                       felt: (0x8E2E40, 0x6E1F2E, 0x4A121D),
                       accent: (0xEBC66E, 0xFADFA0, 0xF2D282, 0xCDA448), cream: 0xF7EEE2, muted: 0xD2B3AE,
                       attention: 0xFFB347, tile: (0xFFFBF2, 0xF0E4CF, 0xBCA987))
            case .midnight:
                Colors(panelBase: 0x0B0F17, panel: 0x131A26, edge: 0x34405A, frame: 0x1E2738,
                       felt: (0x2D3E66, 0x1F2C4D, 0x141D35),
                       accent: (0xFF9A3D, 0xFFC285, 0xFFAD5C, 0xE57E1F), cream: 0xF2F4F8, muted: 0xA3AEC4,
                       attention: 0x5FD1C4, tile: (0xFFFFFF, 0xEDEFF3, 0xA8AEBB))
            }
        }
    }

    /// Bir paletin renkleri (onaltılık).
    fileprivate struct Colors {
        let panelBase: UInt32, panel: UInt32, edge: UInt32, frame: UInt32
        let felt: (UInt32, UInt32, UInt32)
        /// Vurgu: ana, açık, üst, alt (düğme degradesi).
        let accent: (UInt32, UInt32, UInt32, UInt32)
        let cream: UInt32, muted: UInt32, attention: UInt32
        let tile: (UInt32, UInt32, UInt32)
    }

    static let palette = Palette(rawValue: UserDefaults.standard.string(forKey: "palette") ?? "") ?? .midnight
    private static let c = palette.colors

    // Paneller (klasikte ahşap)
    static let wood = Color(hex: c.panelBase)
    static let woodPanel = Color(hex: c.panel)
    static let woodEdge = Color(hex: c.edge)
    static let woodFrameLine = Color(hex: c.frame)
    // Istaka hep ahşap.
    static let rackLight = Color(hex: 0x7A4E29)
    static let rackMid = Color(hex: 0x6B4423)
    static let rackDark = Color(hex: 0x5E3B1E)

    // Keçe
    static let feltCenter = Color(hex: c.felt.0)
    static let feltMid = Color(hex: c.felt.1)
    static let feltEdge = Color(hex: c.felt.2)

    // Vurgu ve yazı
    static let brass = Color(hex: c.accent.0)
    static let brassLight = Color(hex: c.accent.1)
    static let brassTop = Color(hex: c.accent.2)
    static let brassBottom = Color(hex: c.accent.3)
    static let cream = Color(hex: c.cream)
    static let muted = Color(hex: c.muted)
    /// "Dikkat" vurgusu: ek süre, rozetler.
    static let coral = Color(hex: c.attention)

    // Taş
    static let tileTop = Color(hex: c.tile.0)
    static let tileBottom = Color(hex: c.tile.1)
    static let tileEdge = Color(hex: c.tile.2)
    static let star = Color(hex: 0x2E8B57)

    static func display(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension TileColor {
    var swiftUIColor: Color {
        switch self {
        case .red: Color(hex: 0xC0392B)
        case .yellow: Color(hex: 0xC98A0C)
        case .blue: Color(hex: 0x1F55B8)
        case .black: Color(hex: 0x26221D)
        }
    }

    var name: String {
        switch self {
        case .red: "Kırmızı"
        case .yellow: "Sarı"
        case .blue: "Mavi"
        case .black: "Siyah"
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Ahşap çerçeve içinde keçe masa; tüm ekranların zemini.
struct FeltTable<Content: View>: View {
    /// Oyun masasında true: mağazadan seçilen keçe kullanılır. Menü ve diğer ekranlar temanın kendi zeminini kullanır.
    var usesTableSkin = false
    @ViewBuilder var content: Content
    /// Mağazadan seçilen masa keçesi.
    @AppStorage(TableSkin.storageKey) private var style = 0

    var body: some View {
        ZStack {
            // Keçe ekranın kenarlarına kadar uzanır; çerçeve çizgisi yok, kenarlar yalnızca yumuşakça kararır.
            Rectangle()
                .fill(TableSkin.skin(usesTableSkin ? style : 0).felt)
                .overlay(
                    Rectangle()
                        .stroke(.black.opacity(0.35), lineWidth: 40)
                        .blur(radius: 30)
                )
                .clipped()
                .ignoresSafeArea()
            content
        }
    }
}

/// Ahşap panel (rakip kartları, ikincil düğmeler).
struct WoodPanel: ViewModifier {
    var cornerRadius: CGFloat = 12
    var highlighted = false

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: cornerRadius).fill(Theme.woodPanel.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(highlighted ? Theme.brass : Theme.woodEdge, lineWidth: highlighted ? 2 : 1))
    }
}

extension View {
    func woodPanel(cornerRadius: CGFloat = 12, highlighted: Bool = false) -> some View {
        modifier(WoodPanel(cornerRadius: cornerRadius, highlighted: highlighted))
    }
}

/// Pirinç ana düğme ve ahşap ikincil düğme.
struct KahvehaneButtonStyle: ButtonStyle {
    enum Kind { case brass, wood }
    var kind: Kind = .wood
    var height: CGFloat = 34
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(kind == .brass ? Theme.display(15) : .system(size: 13, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundStyle(kind == .brass ? Theme.wood : Theme.cream)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(kind == .brass
                          ? AnyShapeStyle(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Theme.woodPanel))
                    .shadow(color: kind == .brass ? Theme.woodEdge : .clear, radius: 0, y: configuration.isPressed ? 1 : 3)
            }
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(kind == .brass ? Theme.brassLight : Theme.woodEdge, lineWidth: 1))
            .offset(y: configuration.isPressed ? 2 : 0)
            .saturation(isEnabled ? 1 : 0.2)
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// Oyuncu avatarı: krem daire içinde baş harf.
struct Avatar: View {
    let name: String
    var size: CGFloat = 34
    var active = false
    /// Profilde seçilen renk (`Avatar.styles` sırası); nil ise krem zemin.
    var style: Int? = nil
    /// Reyting verilirse çevresinde seviye rengi halka ve köşede seviye rozeti (çevrimiçi).
    var rating: Int? = nil

    /// Seçilebilir avatar renkleri: kahvehane tonları.
    static let styles: [Color] = [
        Color(hex: 0xB8463A), Color(hex: 0x2E7D5B), Color(hex: 0x3D6A9E), Color(hex: 0x8E5BA8),
        Color(hex: 0xC98A2B), Color(hex: 0x2A8C8C), Color(hex: 0x7A4E29), Color(hex: 0x5C6470),
    ]

    var body: some View {
        let fill = style.map { Self.styles[$0 % Self.styles.count] }
        Text(String(name.prefix(1)).uppercased(with: Locale(identifier: "tr")))
            .font(Theme.display(size * 0.42))
            .foregroundStyle(fill == nil ? Theme.woodPanel : Theme.cream)
            .frame(width: size, height: size)
            .background(Circle().fill(fill ?? Theme.tileBottom))
            .overlay(Circle().strokeBorder(active ? Theme.brass : .clear, lineWidth: size > 30 ? 3 : 2).padding(size > 30 ? -4 : -1))
            // Sırası gelenin çevresinde yayılan halka.
            .background {
                if active {
                    Circle().stroke(Theme.brass, lineWidth: 2)
                        .phaseAnimator([false, true]) { ring, expanded in
                            ring.scaleEffect(expanded ? 1.45 : 1).opacity(expanded ? 0 : 0.8)
                        } animation: { expanded in expanded ? .easeOut(duration: 1.1) : .linear(duration: 0.01) }
                }
            }
            .overlay {
                if let rating {
                    let level = Level.of(rating)
                    Circle()
                        .strokeBorder(LevelStyle.color(level), lineWidth: max(1.5, size * 0.07))
                        .padding(-max(2, size * 0.08))
                        .overlay(alignment: .bottomTrailing) {
                            if size >= 26 { LevelBadge(level: level, size: max(14, size * 0.4)).offset(x: size * 0.1, y: size * 0.1) }
                        }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Seviye renkleri: 1 gri, 2–3 yeşil, 4–7 sarıdan turuncuya, 8–9 turuncu, 10 kırmızı.
enum LevelStyle {
    static func color(_ level: Int) -> Color {
        switch level {
        case 1: Color(hex: 0xB8BFCC)
        case 2: Color(hex: 0x7ED69A)
        case 3: Color(hex: 0x3FBF6A)
        case 4: Color(hex: 0xF2D24B)
        case 5: Color(hex: 0xF5C542)
        case 6: Color(hex: 0xF2B13A)
        case 7: Color(hex: 0xEF9A2E)
        case 8: Color(hex: 0xFF7F32)
        case 9: Color(hex: 0xFF5E2B)
        default: Color(hex: 0xE8423B)
        }
    }
}

/// Avatarın köşesindeki seviye numarası.
struct LevelBadge: View {
    let level: Int
    var size: CGFloat = 16

    var body: some View {
        Text("\(level)")
            .font(.system(size: size * 0.6, weight: .black, design: .rounded))
            .foregroundStyle(level == 1 ? Theme.wood : .white)
            .frame(width: size, height: size)
            .background(Circle().fill(LevelStyle.color(level)))
            .overlay(Circle().strokeBorder(Theme.wood, lineWidth: max(1, size * 0.1)))
            .accessibilityLabel("Seviye \(level)")
    }
}
