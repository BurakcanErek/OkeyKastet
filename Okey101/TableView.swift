import SwiftUI

/// Oyun masası: üç bot rakip, ortada perler ve deste, altta oyuncunun ıstakası.
/// Oyun sırası saat yönünün tersine: Sen (alt) → Bot 1 (sağ) → Bot 2 (üst) → Bot 3 (sol).
struct TableView: View {
    /// Ana menüye dön.
    let onExit: () -> Void
    /// Aynı ayarlarla yeni oyun.
    let onRestart: () -> Void

    @State private var model = GameModel()
    @State private var drag = DragController()
    @State private var confirmsExit = false

    var body: some View {
        GeometryReader { geo in
            let rackScale = min(1, (geo.size.width - 190) / (CGFloat(GameModel.slotsPerRow) * 37 + 16))
            ZStack {
                Color(red: 0.05, green: 0.36, blue: 0.22).ignoresSafeArea()

                VStack(spacing: 6) {
                    HStack {
                        Button { confirmsExit = true } label: {
                            Image(systemName: "line.3.horizontal")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 30)
                                .background(Capsule().fill(.black.opacity(0.25)))
                        }
                        .accessibilityLabel("Menü")
                        Text("El \(model.handNumber)/\(model.options.handCount)")
                            .font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        PlayerBadge(model: model, drag: drag, player: 2)
                        Spacer()
                        Text("Kalan: \(model.game.pile.count)").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                    }

                    HStack(alignment: .top, spacing: 8) {
                        PlayerBadge(model: model, drag: drag, player: 3, showsTakeHint: true)
                        center
                        PlayerBadge(model: model, drag: drag, player: 1)
                    }
                    .frame(maxHeight: .infinity)

                    HStack(alignment: .center, spacing: 8) {
                        rackInfo
                        RackView(model: model, drag: drag, tileSize: rackScale)
                        actions
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

                DragOverlay(drag: drag, context: model.game.context, tileSize: rackScale)

                if let outcome = model.outcome {
                    ScoreOverlay(model: model, outcome: outcome, onExit: exit, onRestart: restart)
                }
            }
            .coordinateSpace(.named(DragController.space))
            .confirmationDialog("Oyundan çıkılsın mı?", isPresented: $confirmsExit, titleVisibility: .visible) {
                Button("Ana menüye dön", role: .destructive, action: exit)
                Button("Yeni oyun başlat", action: restart)
                Button("Oyuna devam et", role: .cancel) {}
            } message: {
                Text("Bu oyunun ilerlemesi kaydedilmez.")
            }
        }
    }

    private func exit() {
        model.stop()
        onExit()
    }

    private func restart() {
        model.stop()
        onRestart()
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
                    // Deste: dokununca ya da ıstakaya sürükleyince çeker.
                    ZStack {
                        TileBack(size: 0.8)
                        Text("\(model.game.pile.count)").font(.caption.bold()).foregroundStyle(.black.opacity(0.6))
                    }
                    .overlay {
                        if model.canDraw {
                            RoundedRectangle(cornerRadius: 6).stroke(.yellow, lineWidth: 2)
                        }
                    }
                    .opacity(drag.isDragging(.pile) ? 0.5 : 1)
                    .onTapGesture { if model.canDraw { model.drawFromPile() } }
                    .tileDrag(.pile, tile: nil, enabled: model.canDraw, drag: drag, model: model)
                    .accessibilityLabel("Ortadan çek")
                    .accessibilityAddTraits(.isButton)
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
                            .overlay {
                                if drag.hovered == .meld(meld.id) {
                                    RoundedRectangle(cornerRadius: 5).stroke(.yellow, lineWidth: 2)
                                }
                            }
                            .onTapGesture { model.add(tileID: nil, to: meld.id) }
                            .reportFrame { drag.meldFrames[meld.id] = $0 }
                            .onDisappear { drag.meldFrames[meld.id] = nil }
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
        return "Per indir / işle, sonra bir taşı atma alanına sürükle"
    }

    // MARK: - Düğmeler

    /// Istakanın solu: atma alanı (son attığın taş da burada durur) ve açılış sayacı.
    private var rackInfo: some View {
        VStack(spacing: 6) {
            DiscardZone(model: model, drag: drag)
            if model.game.mustUse != nil && model.canPlay {
                Button("Geri\nbırak") { model.returnTakenDiscard() }
                    .font(.caption2.bold())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(.purple))
            } else if model.me.opened == nil {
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
            Button("Seri diz") { withAnimation(.snappy) { model.arrangeBySets() } }
                .buttonStyle(ActionButtonStyle(color: .teal))
            Button("Çift diz") { withAnimation(.snappy) { model.arrangeByPairs() } }
                .buttonStyle(ActionButtonStyle(color: .indigo))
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

// MARK: - Atma alanı

/// Taş buraya sürüklenince atılır. Seçili bir taş varken dokunmak da atar.
/// Son attığın taş burada görünür (sağdaki oyuncu onu alabilir).
private struct DiscardZone: View {
    let model: GameModel
    let drag: DragController
    private var isTargeted: Bool { drag.hovered == .discard }

    var body: some View {
        let active = model.canPlay
        VStack(spacing: 2) {
            Text(active ? "At" : "Attığın")
                .font(.caption2.bold())
                .foregroundStyle(active ? .orange : .white.opacity(0.7))
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(active ? Color.orange.opacity(isTargeted ? 0.5 : 0.2) : .clear)
                RoundedRectangle(cornerRadius: 6)
                    .stroke(active ? Color.orange : .white.opacity(0.25),
                            style: StrokeStyle(lineWidth: active ? 2 : 1, dash: active ? [] : [3]))
                if let last = model.me.discards.last {
                    TileView(tile: last, context: model.game.context, size: 0.6)
                        .opacity(active ? 0.5 : 1)
                }
            }
            .frame(width: 44, height: 52)
            .scaleEffect(isTargeted ? 1.1 : 1)
            .animation(.snappy(duration: 0.15), value: isTargeted)
            .contentShape(Rectangle())
            .onTapGesture { if active { model.discard(tileID: nil) } }
            .reportFrame { drag.discardFrame = $0 }
            .accessibilityLabel("Atma alanı")
        }
    }
}

// MARK: - Rakip rozeti

private struct PlayerBadge: View {
    let model: GameModel
    let drag: DragController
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
                let tile = TileView(tile: last, context: model.game.context, size: 0.7)
                    .overlay {
                        if canTake { RoundedRectangle(cornerRadius: 5).stroke(.yellow, lineWidth: 2) }
                    }
                    .accessibilityLabel(canTake ? "Yerdeki taşı al" : "Son atılan taş")
                if showsTakeHint {
                    // Soldakinin taşı: dokununca ya da ıstakaya sürükleyince alınır.
                    tile
                        .opacity(drag.isDragging(.discard) ? 0.4 : 1)
                        .onTapGesture { if canTake { model.takeDiscard() } }
                        .tileDrag(.discard, tile: last, enabled: canTake, drag: drag, model: model)
                } else {
                    tile
                }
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
    let onExit: () -> Void
    let onRestart: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 10) {
                VStack(spacing: 2) {
                    Text(title).font(.headline)
                    if model.isGameOver {
                        Text("Son el: " + handResult).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Grid(horizontalSpacing: 20, verticalSpacing: 6) {
                    GridRow {
                        Text("Oyuncu").bold()
                        Text("Bu el").bold()
                        Text("Toplam").bold()
                    }
                    ForEach(0..<4, id: \.self) { player in
                        let leading = model.isGameOver && model.leaders.contains(player)
                        GridRow {
                            Text(model.names[player])
                            Text("\(outcome.scores[player])")
                            Text("\(model.runningTotals[player])")
                        }
                        .fontWeight(leading ? .heavy : .regular)
                        .foregroundStyle(leading ? Color.orange : .primary)
                    }
                }
                .font(.callout.monospacedDigit())
                if model.isGameOver {
                    HStack(spacing: 12) {
                        Button("Ana menü", action: onExit)
                            .buttonStyle(.bordered)
                        Button("Yeni oyun", action: onRestart)
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    Text("El \(model.handNumber)/\(model.options.handCount) · En düşük toplam kazanır.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Sonraki el") { model.newHand() }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 14).fill(.regularMaterial))
        }
    }

    private var title: String {
        if model.isGameOver {
            let leaders = model.leaders
            if leaders == [GameModel.human] { return "Oyunu kazandın! 🎉" }
            if leaders.count == 4 { return "Oyun bitti — berabere" }
            if leaders.count > 1 { return "Oyun bitti — berabere: " + leaders.map { model.names[$0] }.joined(separator: ", ") }
            return "Oyun bitti — \(model.names[leaders[0]]) kazandı"
        }
        return handResult
    }

    /// Bu elin nasıl bittiği.
    private var handResult: String {
        switch outcome {
        case let .finished(winner, _): return winner == GameModel.human ? "Bitirdin!" : "\(model.names[winner]) bitirdi"
        case .abandoned: return "Taşlar bitti — el puansız"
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
    TableView(onExit: {}, onRestart: {})
}
