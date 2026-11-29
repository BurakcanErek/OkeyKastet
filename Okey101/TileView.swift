import SwiftUI

/// Tek bir taşın görünümü.
struct TileView: View {
    let tile: Tile
    let context: OkeyContext

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(white: 0.97))
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            content
        }
        .frame(width: 34, height: 48)
        .overlay {
            if context.isOkey(tile) {
                RoundedRectangle(cornerRadius: 6).stroke(.orange, lineWidth: 2)
            }
        }
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var content: some View {
        switch tile.face {
        case let .number(color, value):
            VStack(spacing: 2) {
                Text("\(value)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(color.swiftUIColor)
                Circle().fill(color.swiftUIColor).frame(width: 6, height: 6)
            }
        case .falseJoker:
            Image(systemName: "star.fill")
                .font(.system(size: 18))
                .foregroundStyle(.green)
        }
    }

    private var accessibilityText: String {
        switch tile.face {
        case let .number(color, value): return "\(color.name) \(value)"
        case .falseJoker: return "Sahte okey"
        }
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
