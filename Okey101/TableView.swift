import SwiftUI

/// Oyun masası: üç bot rakip, ortada perler ve deste, altta oyuncunun ıstakası.
/// Oyun sırası saat yönünün tersine: Sen (alt) → Bot 1 (sağ) → Bot 2 (üst) → Bot 3 (sol).
struct TableView: View {
    @State private var model = GameModel()

    var body: some View {
        GeometryReader { geo in
            let rackScale = min(1, (geo.size.width - 190) / (CGFloat(GameModel.slotsPerRow) * 37 + 16))
            ZStack {
                Color(red: 0.05, green: 0.36, blue: 0.22).ignoresSafeArea()

                VStack(spacing: 6) {
                    HStack {
                        Text("El \(model.handNumber)").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        PlayerBadge(model: model, player: 2)
                        Spacer()
                        Text("Kalan: \(model.game.pile.count)").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                    }

                    HStack(alignment: .top, spacing: 8) {
                        PlayerBadge(model: model, player: 3, showsTakeHint: true)
                        center
                        PlayerBadge(model: model, player: 1)
                    }
                    .frame(maxHeight: .infinity)

                    HStack(alignment: .center, spacing: 8) {
                        rackInfo
                        RackView(model: model, tileSize: rackScale)
                        actions
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

                if let outcome = model.outcome {
                    ScoreOverlay(model: model, outcome: outcome)
                }
            }
        }
    }

    // MARK: - Orta alan

    private var center: some View {
        VStack(spacing: 6) {
            Group {
            if let message = model.message {
                Text(message)
                    .font(.caption)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .foregroundStyle(.white)
                    .onTapGesture { model.message = nil }
            } else {
                Text(statusText)
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.9))
            }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: 26)

            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 6) {
                    VStack(spacing: 2) {
                        Text("Gösterge").font(.caption2).foregroundStyle(.white.opacity(0.8))
                        TileView(tile: model.game.indicatorTile, context: model.game.context, size: 0.8)
                    }
                    Button { model.drawFromPile() } label: {
                        ZStack {
                            TileBack(size: 0.8)
                            Text("\(model.game.pile.count)").font(.caption.bold()).foregroundStyle(.black.opacity(0.6))
                        }
                    }
                    .disabled(!model.canDraw)
                    .overlay {
                        if model.canDraw {
                            RoundedRectangle(cornerRadius: 6).stroke(.yellow, lineWidth: 2)
                        }
                    }
                    .accessibilityLabel("Ortadan çek")
                }

                ScrollView {
                    FlowLayout(spacing: 8) {
                        ForEach(model.game.table) { meld in
                            HStack(spacing: 1) {
                                ForEach(Array(meld.tiles.enumerated()), id: \.element.id) { index, tile in
                                    TileView(tile: tile, context: model.game.context, size: 0.6,
                                             standsFor: meld.faces[index])
                                }
                            }
                            .padding(3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(.black.opacity(0.15)))
                            .onTapGesture { model.addSelected(to: meld.id) }
                        }
                    }
                    .padding(4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.08)))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var statusText: String {
        if model.game.isOver { return "El bitti" }
        guard model.isMyTurn else { return "\(model.names[model.game.current]) oynuyor…" }
        if model.game.phase == .draw { return "Sıra sende: ortadan çek ya da soldakinin taşını al" }
        if model.game.mustUse != nil { return "Aldığın taşı bir perde kullan, sonra bir taş at" }
        return "Per indir / işle, sonra bir taş seçip at"
    }

    // MARK: - Düğmeler

    /// Istakanın solu: son attığın taş ve açılış sayacı. Sabit genişlikte, düzen kaymasın.
    private var rackInfo: some View {
        VStack(spacing: 8) {
            VStack(spacing: 2) {
                Text("Attığın").font(.caption2).foregroundStyle(.white.opacity(0.7))
                if let last = model.me.discards.last {
                    TileView(tile: last, context: model.game.context, size: 0.6)
                } else {
                    RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.25), style: StrokeStyle(dash: [3]))
                        .frame(width: 34 * 0.6, height: 48 * 0.6)
                }
            }
            if model.me.opened == nil {
                VStack(spacing: 0) {
                    Text("\(model.rackSetPoints)").font(.callout.bold().monospacedDigit())
                        .foregroundStyle(model.rackSetPoints >= Opening.requiredPoints ? .yellow : .white)
                    Text("puan").font(.caption2)
                    Text("\(model.rackPairCount) çift").font(.caption2)
                        .foregroundStyle(model.rackPairCount >= Opening.requiredPairs ? .yellow : .white.opacity(0.85))
                }
                .foregroundStyle(.white.opacity(0.85))
            } else {
                Text(model.me.opened == .pairs ? "Çiftle\naçtın" : "Açtın")
                    .font(.caption2.bold())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.yellow)
            }
        }
        .frame(width: 52)
    }

    /// Istakanın sağı: üç sabit düğme (düzen kaymasın diye sayı değişmez).
    private var actions: some View {
        VStack(spacing: 6) {
            Button(model.me.opened == nil ? "Aç" : "İndir") { model.layMelds() }
                .buttonStyle(ActionButtonStyle(color: .blue))
                .disabled(!model.canPlay)
            Button("At") { model.discardSelected() }
                .buttonStyle(ActionButtonStyle(color: .orange))
                .disabled(!model.canPlay || model.selected == nil)
            if model.game.mustUse != nil && model.canPlay {
                Button("Geri bırak") { model.returnTakenDiscard() }
                    .buttonStyle(ActionButtonStyle(color: .purple))
            } else {
                Menu {
                    Button("Seri/grup diz") { withAnimation { model.arrangeBySets() } }
                    Button("Çift diz") { withAnimation { model.arrangeByPairs() } }
                } label: {
                    Text("Diz")
                }
                .buttonStyle(ActionButtonStyle(color: .teal))
            }
        }
        .frame(width: 96)
    }
}

// MARK: - Düğme stili

/// Yeşil masada kapalıyken de okunan düğme.
private struct ActionButtonStyle: ButtonStyle {
    let color: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 32)
            .foregroundStyle(isEnabled ? .white : .white.opacity(0.45))
            .background(Capsule().fill(isEnabled ? color : .black.opacity(0.25)))
            .overlay(Capsule().stroke(.white.opacity(isEnabled ? 0 : 0.2)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Rakip rozeti

private struct PlayerBadge: View {
    let model: GameModel
    let player: Int
    var showsTakeHint = false

    var body: some View {
        let state = model.game.players[player]
        let isTurn = model.game.current == player && !model.game.isOver
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Circle().fill(isTurn ? .yellow : .clear).frame(width: 7, height: 7)
                Text(model.names[player]).font(.caption.bold())
            }
            Text("\(state.hand.count) taş" + (state.opened == .pairs ? " · çift" : state.opened == .sets ? " · açtı" : ""))
                .font(.caption2)
            if state.penalties > 0 {
                Text("Ceza \(state.penalties)").font(.caption2).foregroundStyle(.red)
            }
            if let last = state.discards.last {
                let canTake = showsTakeHint && model.canDraw
                Button { model.takeDiscard() } label: {
                    TileView(tile: last, context: model.game.context, size: 0.7)
                }
                .disabled(!canTake)
                .overlay {
                    if canTake { RoundedRectangle(cornerRadius: 5).stroke(.yellow, lineWidth: 2) }
                }
                .accessibilityLabel(canTake ? "Yerdeki taşı al" : "Son atılan taş")
            }
        }
        .foregroundStyle(.white)
        .padding(6)
        .frame(minWidth: 70)
        .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(isTurn ? 0.3 : 0.15)))
    }
}

// MARK: - El sonu

private struct ScoreOverlay: View {
    let model: GameModel
    let outcome: DealOutcome

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 10) {
                Text(title).font(.headline)
                Grid(horizontalSpacing: 20, verticalSpacing: 6) {
                    GridRow {
                        Text("Oyuncu").bold()
                        Text("Bu el").bold()
                        Text("Toplam").bold()
                    }
                    ForEach(0..<4, id: \.self) { player in
                        GridRow {
                            Text(model.names[player])
                            Text("\(outcome.scores[player])")
                            Text("\(model.totals[player] + outcome.scores[player])")
                        }
                    }
                }
                .font(.callout.monospacedDigit())
                Text("En düşük toplam kazanır.").font(.caption).foregroundStyle(.secondary)
                Button("Yeni el") { model.newHand() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 14).fill(.regularMaterial))
        }
    }

    private var title: String {
        switch outcome {
        case let .finished(winner, _): winner == GameModel.human ? "Bitirdin!" : "\(model.names[winner]) bitirdi"
        case .abandoned: "Taşlar bitti — el puansız"
        }
    }
}

// MARK: - Akış düzeni

/// Öğeleri satıra sığdığı kadar dizer, sığmayanı alt satıra geçirir.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

#Preview(traits: .landscapeLeft) {
    TableView()
}
