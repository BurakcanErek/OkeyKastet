import SwiftUI

/// Tek bir taşın görünümü: krem, hafif kabartmalı, alt kenarı gölgeli; rakamlar tırnaklı yazı tipiyle.
struct TileView: View {
    let tile: Tile
    let context: OkeyContext
    var size: CGFloat = 1
    var selected = false
    /// Masadaki okeyin temsil ettiği yüz (küçük not olarak gösterilir).
    var standsFor: Face?

    var body: some View {
        let radius = 6 * size
        ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(Theme.tileEdge)
                .offset(y: 2.5 * size)
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [Theme.tileTop, Theme.tileBottom], startPoint: .top, endPoint: .bottom))
            content
        }
        .frame(width: 34 * size, height: 48 * size)
        .shadow(color: .black.opacity(0.35), radius: 3 * size, y: 3 * size)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.brassLight, lineWidth: 2.5)
            } else if context.isOkey(tile) {
                RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.brass, lineWidth: 2)
            }
        }
        .overlay(alignment: .topTrailing) {
            // Masadaki okeyin yerine geçtiği sayı (örn. "=8").
            if context.isOkey(tile), case let .number(color, value) = standsFor {
                Text("=\(value)")
                    .font(.system(size: 9 * max(size, 0.8), weight: .heavy))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 3)
                    .background(Capsule().fill(color.swiftUIColor))
                    .foregroundStyle(.white)
                    .offset(x: 5, y: -6)
            }
        }
        .offset(y: selected ? -7 : 0)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var content: some View {
        switch tile.face {
        case let .number(color, value):
            VStack(spacing: 3 * size) {
                Text("\(value)")
                    .font(Theme.display(21 * size))
                    .foregroundStyle(color.swiftUIColor)
                    .shadow(color: .white.opacity(0.8), radius: 0, y: 1)
                Circle().fill(color.swiftUIColor).frame(width: 5.5 * size, height: 5.5 * size)
            }
        case .falseJoker:
            Image(systemName: "star.fill")
                .font(.system(size: 18 * size))
                .foregroundStyle(Theme.star)
        }
    }

    private var accessibilityText: String {
        switch tile.face {
        case let .number(color, value): return "\(color.name) \(value)" + (context.isOkey(tile) ? ", okey" : "")
        case .falseJoker: return "Sahte okey"
        }
    }
}

/// Ortadaki deste: üst üste kapalı taşlar.
struct TileBack: View {
    var size: CGFloat = 1

    var body: some View {
        let radius = 6 * size
        ZStack {
            RoundedRectangle(cornerRadius: radius).fill(Theme.tileEdge).offset(x: 3 * size, y: 5 * size)
            RoundedRectangle(cornerRadius: radius).fill(Color(hex: 0xD8C8A4)).offset(x: 1.5 * size, y: 2.5 * size)
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [Theme.tileTop, Theme.tileBottom], startPoint: .top, endPoint: .bottom))
        }
        .frame(width: 34 * size, height: 48 * size)
        .shadow(color: .black.opacity(0.35), radius: 4 * size, y: 4 * size)
    }
}
