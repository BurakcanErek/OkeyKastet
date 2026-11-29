import SwiftUI

/// Tek bir taşın görünümü.
struct TileView: View {
    let tile: Tile
    let context: OkeyContext
    var size: CGFloat = 1
    var selected = false
    /// Masadaki okeyin temsil ettiği yüz (küçük not olarak gösterilir).
    var standsFor: Face?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6 * size)
                .fill(Color(white: 0.97))
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            content
        }
        .frame(width: 34 * size, height: 48 * size)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 6 * size).stroke(.cyan, lineWidth: 3)
            } else if context.isOkey(tile) {
                RoundedRectangle(cornerRadius: 6 * size).stroke(.orange, lineWidth: 2)
            }
        }
        .overlay(alignment: .topTrailing) {
            // Masadaki okeyin yerine geçtiği sayı (örn. "=8").
            if context.isOkey(tile), case let .number(color, value) = standsFor {
                Text("=\(value)")
                    .font(.system(size: 9 * max(size, 0.8), weight: .heavy))
                    .padding(.horizontal, 2)
                    .background(Capsule().fill(color.swiftUIColor))
                    .foregroundStyle(.white)
                    .offset(x: 4, y: -5)
            }
        }
        .offset(y: selected ? -6 : 0)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var content: some View {
        switch tile.face {
        case let .number(color, value):
            VStack(spacing: 2 * size) {
                Text("\(value)")
                    .font(.system(size: 20 * size, weight: .bold, design: .rounded))
                    .foregroundStyle(color.swiftUIColor)
                Circle().fill(color.swiftUIColor).frame(width: 6 * size, height: 6 * size)
            }
        case .falseJoker:
            Image(systemName: "star.fill")
                .font(.system(size: 18 * size))
                .foregroundStyle(.green)
        }
    }

    private var accessibilityText: String {
        switch tile.face {
        case let .number(color, value): return "\(color.name) \(value)" + (context.isOkey(tile) ? ", okey" : "")
        case .falseJoker: return "Sahte okey"
        }
    }
}

/// Kapalı taş (rakiplerin eli ve ortadaki deste).
struct TileBack: View {
    var size: CGFloat = 1
    var body: some View {
        RoundedRectangle(cornerRadius: 6 * size)
            .fill(Color(red: 0.93, green: 0.88, blue: 0.75))
            .overlay(RoundedRectangle(cornerRadius: 6 * size).stroke(.black.opacity(0.2)))
            .frame(width: 34 * size, height: 48 * size)
    }
}

extension TileColor {
    var swiftUIColor: Color {
        switch self {
        case .red: return Color(red: 0.82, green: 0.13, blue: 0.13)
        case .yellow: return Color(red: 0.85, green: 0.6, blue: 0.0)
        case .blue: return Color(red: 0.1, green: 0.35, blue: 0.8)
        case .black: return Color(white: 0.12)
        }
    }

    var name: String {
        switch self {
        case .red: return "Kırmızı"
        case .yellow: return "Sarı"
        case .blue: return "Mavi"
        case .black: return "Siyah"
        }
    }
}
