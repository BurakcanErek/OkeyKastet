import SwiftUI

/// Istaka görünüşleri; kimlikler `Shop.racks` ile aynıdır. Seçili ıstaka cihazda saklanır,
/// böylece çevrimdışı oyunda da kullanılır.
struct RackSkin {
    enum Finish {
        /// Düz ahşap damarı.
        case grain
        /// Parlak cilalı boya.
        case lacquer
        /// Ahşap üstüne sedef baklava kakma.
        case pearl
        /// Kazınmış altın varak.
        case gold
    }

    let base: Color
    let light: Color
    let dark: Color
    let finish: Finish
    /// İçten geçen ince pirinç çıta.
    var trim: Color?
    var corner: CGFloat = 12
    /// Taşların dayandığı pervaz.
    var ledge: Color

    static let storageKey = "rackStyle"

    static func skin(_ id: Int) -> RackSkin {
        switch id {
        case 1:
            RackSkin(base: Color(hex: 0xC79A62), light: Color(hex: 0xDDB57E), dark: Color(hex: 0xA97B45),
                     finish: .grain, ledge: Color(hex: 0x8A5F30))
        case 2:
            RackSkin(base: Color(hex: 0x7A2F1F), light: Color(hex: 0x94402B), dark: Color(hex: 0x5E2216),
                     finish: .grain, corner: 10, ledge: Color(hex: 0x42160D))
        case 3:
            RackSkin(base: Color(hex: 0x231A16), light: Color(hex: 0x3A2C25), dark: Color(hex: 0x150F0C),
                     finish: .grain, trim: Theme.brass, corner: 6, ledge: Color(hex: 0x0D0907))
        case 4:
            RackSkin(base: Color(hex: 0x1E5E45), light: Color(hex: 0x2E7D5E), dark: Color(hex: 0x123D2C),
                     finish: .lacquer, trim: Theme.brass, corner: 16, ledge: Color(hex: 0x0C2A1E))
        case 5:
            RackSkin(base: Color(hex: 0x4A2E18), light: Color(hex: 0xF4EFE6), dark: Color(hex: 0xBCD3DE),
                     finish: .pearl, trim: Theme.brassLight, ledge: Color(hex: 0x2A190C))
        case 6:
            RackSkin(base: Color(hex: 0xC8A24A), light: Color(hex: 0xF3D99A), dark: Color(hex: 0x9C7A2E),
                     finish: .gold, corner: 14, ledge: Color(hex: 0x7A5C1E))
        default:
            RackSkin(base: Theme.rackMid, light: Theme.rackLight, dark: Theme.rackDark,
                     finish: .grain, ledge: Theme.woodPanel)
        }
    }
}

/// Istaka gövdesi: seçili görünüşe göre ahşap, cila, sedef ya da altın.
struct RackBody: View {
    let skin: RackSkin
    var shadow = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: skin.corner)
        shape
            .fill(fill)
            .overlay { pattern.clipShape(shape) }
            .overlay {
                if let trim = skin.trim {
                    RoundedRectangle(cornerRadius: max(skin.corner - 3, 2))
                        .strokeBorder(trim.opacity(0.85), lineWidth: 1.5)
                        .padding(3)
                }
            }
            // Üstte ışık, altta gölge: kalın bir tahta hissi.
            .overlay(alignment: .top) {
                shape.fill(.white.opacity(0.12)).frame(height: 2).padding(.horizontal, 6)
            }
            .overlay(alignment: .bottom) {
                UnevenRoundedRectangle(bottomLeadingRadius: skin.corner, bottomTrailingRadius: skin.corner)
                    .fill(.black.opacity(0.3)).frame(height: 5)
            }
            .shadow(color: .black.opacity(shadow ? 0.45 : 0), radius: 10, y: 8)
    }

    private var fill: AnyShapeStyle {
        switch skin.finish {
        case .grain, .pearl:
            AnyShapeStyle(skin.base)
        case .lacquer:
            AnyShapeStyle(LinearGradient(colors: [skin.light, skin.base, skin.dark], startPoint: .top, endPoint: .bottom))
        case .gold:
            AnyShapeStyle(LinearGradient(colors: [skin.light, skin.base, skin.dark, skin.base],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    @ViewBuilder private var pattern: some View {
        switch skin.finish {
        case .grain:
            Grain(light: skin.light, dark: skin.dark)
        case .lacquer:
            // Cilanın parlaması.
            VStack {
                LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
                Spacer()
            }
        case .pearl:
            ZStack {
                Grain(light: Color(hex: 0x5A3A20), dark: Color(hex: 0x3B2414))
                Canvas { context, size in
                    let step: CGFloat = 14
                    var row = 0
                    var y: CGFloat = 4
                    while y < size.height {
                        var x: CGFloat = row % 2 == 0 ? 4 : 4 + step / 2
                        while x < size.width {
                            var diamond = Path()
                            diamond.move(to: CGPoint(x: x, y: y))
                            diamond.addLine(to: CGPoint(x: x + 3, y: y + 4))
                            diamond.addLine(to: CGPoint(x: x, y: y + 8))
                            diamond.addLine(to: CGPoint(x: x - 3, y: y + 4))
                            diamond.closeSubpath()
                            let shade = Int(x + y) % 3 == 0 ? skin.dark : skin.light
                            context.fill(diamond, with: .color(shade.opacity(0.75)))
                            x += step
                        }
                        y += 10
                        row += 1
                    }
                }
            }
        case .gold:
            // Kazıma: ince çapraz çizgiler.
            Canvas { context, size in
                var x: CGFloat = -size.height
                while x < size.width {
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: size.height))
                    line.addLine(to: CGPoint(x: x + size.height, y: 0))
                    context.stroke(line, with: .color(skin.dark.opacity(0.25)), lineWidth: 1)
                    x += 9
                }
            }
        }
    }
}

/// Ahşap damarları: ince, düzensiz aralıklı dikey çizgiler.
private struct Grain: View {
    let light: Color
    let dark: Color

    var body: some View {
        Canvas { context, size in
            var x: CGFloat = 0
            var step = 0
            while x < size.width {
                let width: CGFloat = [1.5, 3, 2, 4, 1][step % 5]
                let color = step % 3 == 0 ? light : dark
                context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)),
                             with: .color(color.opacity(0.55)))
                x += width + [4, 6, 3, 7, 5][step % 5]
                step += 1
            }
        }
    }
}

/// Mağazadaki küçük ıstaka önizlemesi: iki sıra, arada boşluklu birkaç taş.
struct RackPreview: View {
    let skin: RackSkin

    var body: some View {
        VStack(spacing: 5) {
            row([1, 1, 1, 0, 1, 1, 0, 0, 1, 1, 1])
            row([0, 1, 1, 1, 1, 0, 1, 1, 0, 0, 1])
        }
        .padding(.horizontal, 7)
        .padding(.top, 6)
        .padding(.bottom, 9)
        .background(RackBody(skin: skin, shadow: false))
    }

    private func row(_ filled: [Int]) -> some View {
        HStack(spacing: 2) {
            ForEach(filled.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(filled[index] == 1
                          ? AnyShapeStyle(LinearGradient(colors: [Theme.tileTop, Theme.tileBottom], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(.black.opacity(0.1)))
                    .frame(width: 11, height: 15)
            }
        }
        .padding(.bottom, 2)
        .overlay(alignment: .bottom) { Rectangle().fill(skin.ledge).frame(height: 2) }
    }
}
