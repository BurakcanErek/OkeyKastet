import SwiftUI

/// "Kahvehane" görünümü: ahşap çerçeve, keçe masa, krem taşlar, pirinç vurgular.
enum Theme {
    // Ahşap
    static let wood = Color(hex: 0x3B2414)
    static let woodPanel = Color(hex: 0x4A2E18)
    static let woodEdge = Color(hex: 0x8A6A3A)
    static let woodFrameLine = Color(hex: 0x5A3A20)
    static let rackLight = Color(hex: 0x7A4E29)
    static let rackMid = Color(hex: 0x6B4423)
    static let rackDark = Color(hex: 0x5E3B1E)

    // Keçe
    static let feltCenter = Color(hex: 0x2F6B3E)
    static let feltMid = Color(hex: 0x1F4E2C)
    static let feltEdge = Color(hex: 0x163A20)

    // Pirinç ve yazı
    static let brass = Color(hex: 0xE2C27A)
    static let brassLight = Color(hex: 0xF3D99A)
    static let brassTop = Color(hex: 0xE9C981)
    static let brassBottom = Color(hex: 0xC8A24A)
    static let cream = Color(hex: 0xF3EBDD)
    static let muted = Color(hex: 0xCDBB97)

    // Taş
    static let tileTop = Color(hex: 0xFBF4E4)
    static let tileBottom = Color(hex: 0xE9DCC0)
    static let tileEdge = Color(hex: 0xB9A57E)
    static let star = Color(hex: 0x2E8B57)

    static func display(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Keçe masa: ortası açık, kenarları koyu.
    static var felt: RadialGradient {
        RadialGradient(colors: [feltCenter, feltMid, feltEdge], center: UnitPoint(x: 0.5, y: 0.45),
                       startRadius: 20, endRadius: 520)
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
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Theme.wood.ignoresSafeArea()
            RoundedRectangle(cornerRadius: 22)
                .fill(Theme.felt)
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .strokeBorder(Theme.woodFrameLine, lineWidth: 2)
                )
                // Kenarlarda iç gölge: masa çerçevenin içine gömülü görünsün.
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(.black.opacity(0.45), lineWidth: 14)
                        .blur(radius: 12)
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                )
                .padding(6)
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
            .accessibilityHidden(true)
    }
}
