import SwiftUI

/// İlk iskelet ekran: bir el dağıtır, göstergeyi ve oyuncunun ıstakasını gösterir.
/// Sürükle-bırak, botlar ve tur akışı sonraki aşamada gelecek.
struct TableView: View {
    @State private var deal = Deal.make(dealer: 3)
    private let me = 0

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.36, blue: 0.22).ignoresSafeArea()

            VStack(spacing: 16) {
                HStack(spacing: 24) {
                    VStack(spacing: 4) {
                        Text("Gösterge").font(.caption).foregroundStyle(.white.opacity(0.8))
                        TileView(tile: deal.indicatorTile, context: deal.context)
                    }
                    VStack(spacing: 4) {
                        Text("Ortada").font(.caption).foregroundStyle(.white.opacity(0.8))
                        Text("\(deal.pile.count)")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 48)
                            .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.15)))
                    }
                    Button("Yeniden dağıt") {
                        deal = Deal.make(dealer: (deal.dealer + 1) % Deal.playerCount)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }

                Spacer()

                Rack(tiles: deal.hands[me], context: deal.context)
            }
            .padding()
        }
    }
}

/// Oyuncunun ıstakası (iki sıra).
private struct Rack: View {
    let tiles: [Tile]
    let context: OkeyContext

    var body: some View {
        let half = (tiles.count + 1) / 2
        VStack(spacing: 6) {
            row(Array(tiles.prefix(half)))
            row(Array(tiles.dropFirst(half)))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.55, green: 0.36, blue: 0.2)))
    }

    private func row(_ tiles: [Tile]) -> some View {
        HStack(spacing: 4) {
            ForEach(tiles) { TileView(tile: $0, context: context) }
        }
        .frame(minHeight: 48)
    }
}

#Preview(traits: .landscapeLeft) {
    TableView()
}
