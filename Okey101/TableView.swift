import SwiftUI

/// Oyun masası: üç bot rakip, ortada perler ve deste, altta oyuncunun ıstakası.
/// Oyun sırası saat yönünün tersine: sen (alt) → sağdaki → karşıdaki → soldaki.
struct TableView: View {
    /// Ana menüye dön.
    let onExit: () -> Void
    /// Aynı ayarlarla yeni oyun.
    let onRestart: () -> Void

    @State private var model = GameModel()
    @State private var drag = DragController()
    @State private var flights = FlightController()
    @State private var confirmsExit = false

    var body: some View {
        GeometryReader { geo in
            let rackScale = min(1, (geo.size.width - 260) / (CGFloat(GameModel.slotsPerRow) * 37 + 20))
            FeltTable {
                VStack(spacing: 6) {
                    header
                    HStack(alignment: .top, spacing: 8) {
                        PlayerCard(model: model, drag: drag, flights: flights, player: 3, showsTakeHint: true)
                        deckColumn
                        tableArea
                        PlayerCard(model: model, drag: drag, flights: flights, player: 1)
                    }
                    .frame(maxHeight: .infinity)
                    HStack(alignment: .center, spacing: 8) {
                        rackInfo
                        RackView(model: model, drag: drag, flights: flights, tileSize: rackScale)
                        actions
                        // Atma alanı en sağda: taş sağdaki oyuncuya (Ayşe) atılır.
                        DiscardZone(model: model, drag: drag, flights: flights)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                FlightLayer(flights: flights, context: model.game.context)
                DragOverlay(drag: drag, context: model.game.context, tileSize: rackScale)

                if let outcome = model.outcome {
                    ScoreOverlay(model: model, outcome: outcome, onExit: exit, onRestart: restart)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .animation(.snappy(duration: 0.3), value: model.outcome == nil)
            .coordinateSpace(.named(DragController.space))
            .onChange(of: model.eventSerial) {
                flights.handle(model.events, model: model, frames: drag)
            }
            .foregroundStyle(Theme.cream)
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

    // MARK: - Üst şerit

    private var header: some View {
        HStack(spacing: 10) {
            Button { confirmsExit = true } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.brass)
                    .frame(width: 36, height: 30)
                    .woodPanel(cornerRadius: 10)
            }
            .accessibilityLabel("Menü")
            Text("El \(model.handNumber) / \(model.options.handCount)")
                .font(Theme.display(14, weight: .semibold))
                .foregroundStyle(Theme.brass)
            Spacer()
            TopPlayerPill(model: model, drag: drag, flights: flights, player: 2)
            Spacer()
            HStack(spacing: 4) {
                Text("Toplam").foregroundStyle(Theme.muted)
                Text("\(model.totals[GameModel.human])").monospacedDigit()
            }
            .font(.system(size: 12, weight: .bold))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .woodPanel(cornerRadius: 10)
        }
        .frame(height: 34)
    }

    // MARK: - Gösterge ve deste

    private var deckColumn: some View {
        VStack(spacing: 8) {
            Text("GÖSTERGE")
                .font(.system(size: 8, weight: .bold)).tracking(1)
                .foregroundStyle(Theme.muted)
            TileView(tile: model.game.indicatorTile, context: model.game.context, size: 0.85)
            // Deste: dokununca ya da ıstakaya sürükleyince çeker.
            ZStack {
                TileBack(size: 0.85)
                Text("\(model.game.pile.count)")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Theme.brass)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(Theme.woodPanel))
            }
            .overlay {
                if model.canDraw {
                    RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.brass, lineWidth: 2).padding(-4)
                }
            }
            .opacity(drag.isDragging(.pile) ? 0.5 : 1)
            .reportFrame { drag.deckFrame = $0 }
            .onTapGesture { if model.canDraw { model.drawFromPile() } }
            .tileDrag(.pile, tile: nil, enabled: model.canDraw, drag: drag, model: model)
            .accessibilityLabel("Ortadan çek, \(model.game.pile.count) taş kaldı")
            .accessibilityAddTraits(.isButton)
            if model.canDraw {
                Text("Çek").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.brass)
            }
        }
        .frame(width: 54)
        .padding(.top, 2)
    }

    // MARK: - Masa

    private var tableArea: some View {
        ScrollView {
            FlowLayout(spacing: 10) {
                ForEach(model.game.table) { meld in
                    HStack(spacing: 2) {
                        ForEach(Array(meld.tiles.enumerated()), id: \.element.id) { index, tile in
                            TileView(tile: tile, context: model.game.context, size: 0.64,
                                     standsFor: meld.faces[index])
                        }
                    }
                    .padding(4)
                    .background {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(drag.hovered == .meld(meld.id) ? Theme.brass.opacity(0.25) : .clear)
                    }
                    .overlay {
                        if drag.hovered == .meld(meld.id) {
                            RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.brass, lineWidth: 2)
                        }
                    }
                    .onTapGesture { model.add(tileID: nil, to: meld.id) }
                    .reportFrame { drag.meldFrames[meld.id] = $0 }
                    .onDisappear { drag.meldFrames[meld.id] = nil }
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .padding(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Theme.brass.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .overlay(alignment: .bottom) { statusPill.padding(.bottom, 6) }
    }

    private var statusPill: some View {
        Group {
            if let message = model.message {
                Text(message)
                    .foregroundStyle(Theme.cream)
                    .onTapGesture { model.message = nil }
            } else {
                Text(statusText)
                    .foregroundStyle(Theme.brass)
            }
        }
        .font(.system(size: 11, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 14).padding(.vertical, 5)
        .woodPanel(cornerRadius: 10, highlighted: model.message != nil)
        .padding(.horizontal, 8)
        // Yazı değişirken eskisiyle üst üste binmesin.
        .transaction { $0.animation = nil }
    }

    private var statusText: String {
        if model.game.isOver { return "El bitti" }
        guard model.isMyTurn else { return "\(model.names[model.game.current]) oynuyor…" }
        let left = model.names[(GameModel.human + 3) % 4]
        if model.game.phase == .draw { return "Sıra sende — ortadan çek ya da \(left)'in taşını al" }
        if model.game.mustUse != nil { return "Aldığın taşı bir perde kullan, sonra bir taş at" }
        return "Per indir ya da işle, sonra bir taşı atma alanına sürükle"
    }

    // MARK: - Istakanın iki yanı

    /// Istakanın solu: açılış sayacı (yerden alınan taş kullanılamazsa "Geri bırak").
    private var rackInfo: some View {
        VStack(spacing: 6) {
            if model.game.mustUse != nil && model.canPlay {
                Button("Geri bırak") { model.returnTakenDiscard() }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 26))
            } else if model.me.opened == nil {
                VStack(spacing: 0) {
                    Text("\(model.rackSetPoints)")
                        .font(Theme.display(19))
                        .foregroundStyle(model.rackSetPoints >= Opening.requiredPoints ? Theme.brassLight : Theme.cream)
                        .monospacedDigit()
                    Text(model.rackSetPoints >= Opening.requiredPoints ? "açabilirsin" : "puan")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(model.rackSetPoints >= Opening.requiredPoints ? Theme.brass : Theme.muted)
                    Text("\(model.rackPairCount) çift")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(model.rackPairCount >= Opening.requiredPairs ? Theme.brassLight : Theme.muted)
                }
                .multilineTextAlignment(.center)
            } else {
                Text(model.me.opened == .pairs ? "Çiftle\naçtın" : "Açtın")
                    .font(Theme.display(13))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.brass)
            }
        }
        .frame(width: 60)
    }

    /// Istakanın sağı: üç sabit düğme (düzen kaymasın diye sayı değişmez).
    private var actions: some View {
        VStack(spacing: 8) {
            Button(model.me.opened == nil ? "Aç" : "İndir") { withAnimation(.snappy) { model.layMelds() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                .disabled(!model.canPlay)
            Button("Seri diz") { withAnimation(.snappy) { model.arrangeBySets() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood))
            Button("Çift diz") { withAnimation(.snappy) { model.arrangeByPairs() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood))
        }
        .frame(width: 100)
    }
}

// MARK: - Atma alanı

/// Taş buraya sürüklenince atılır. Seçili bir taş varken dokunmak da atar.
/// Son attığın taş burada görünür (sağdaki oyuncu onu alabilir).
private struct DiscardZone: View {
    let model: GameModel
    let drag: DragController
    let flights: FlightController
    private var isTargeted: Bool { drag.hovered == .discard }

    var body: some View {
        let active = model.canPlay
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Theme.brass.opacity(active ? (isTargeted ? 0.4 : 0.12) : 0))
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(active ? Theme.brass : Theme.brass.opacity(0.3),
                              style: StrokeStyle(lineWidth: active ? 2 : 1, dash: [5, 3]))
            if let last = model.me.discards.last, !active {
                TileView(tile: last, context: model.game.context, size: 0.62)
                    .opacity(flights.hiddenDiscards.contains(GameModel.human) ? 0 : 1)
            } else {
                Text(active ? "At" : "")
                    .font(Theme.display(15))
                    .foregroundStyle(Theme.brass)
            }
        }
        .frame(width: 52, height: 60)
        .scaleEffect(isTargeted ? 1.1 : 1)
        .animation(.snappy(duration: 0.15), value: isTargeted)
        .contentShape(Rectangle())
        .onTapGesture { if active { model.discard(tileID: nil) } }
        .reportFrame { drag.discardFrame = $0 }
        .accessibilityLabel(active ? "Atma alanı" : "Son attığın taş")
    }
}

// MARK: - Oyuncular

/// Yandaki rakip kartı: avatar, isim, taş sayısı ve son attığı taş.
private struct PlayerCard: View {
    let model: GameModel
    let drag: DragController
    let flights: FlightController
    let player: Int
    var showsTakeHint = false

    var body: some View {
        let state = model.game.players[player]
        let isTurn = model.game.current == player && !model.game.isOver
        VStack(spacing: 5) {
            Avatar(name: model.names[player], active: isTurn)
            Text(model.names[player])
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
            Text("\(state.hand.count) taş" + (state.opened == .pairs ? " · çift" : state.opened == .sets ? " · açtı" : ""))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.muted)
            if state.penalties > 0 {
                Text("Ceza \(state.penalties)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: 0xF08A7E))
            }
            if let last = state.discards.last {
                let canTake = showsTakeHint && model.canDraw
                let tile = TileView(tile: last, context: model.game.context, size: 0.66)
                    .opacity(flights.hiddenDiscards.contains(player) ? 0 : 1)
                    .reportFrame { drag.playerDiscardFrames[player] = $0 }
                    .overlay {
                        if canTake {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.brass, lineWidth: 2).padding(-4)
                        }
                    }
                    .accessibilityLabel(canTake ? "Yerdeki taşı al" : "Son atılan taş")
                if showsTakeHint {
                    // Soldakinin taşı: dokununca ya da ıstakaya sürükleyince alınır.
                    tile
                        .opacity(drag.isDragging(.discard) ? 0.4 : 1)
                        .onTapGesture { if canTake { model.takeDiscard() } }
                        .tileDrag(.discard, tile: last, enabled: canTake, drag: drag, model: model)
                    if canTake {
                        Text("Al").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.brass)
                    }
                } else {
                    tile
                }
            }
        }
        .padding(.vertical, 8)
        .frame(width: 74)
        .woodPanel(cornerRadius: 14, highlighted: isTurn)
        .animation(.snappy, value: isTurn)
        .reportFrame { drag.playerFrames[player] = $0 }
    }
}

/// Karşıdaki rakip: üst şeritte küçük bir hap.
private struct TopPlayerPill: View {
    let model: GameModel
    let drag: DragController
    let flights: FlightController
    let player: Int

    var body: some View {
        let state = model.game.players[player]
        let isTurn = model.game.current == player && !model.game.isOver
        HStack(spacing: 8) {
            Avatar(name: model.names[player], size: 26, active: isTurn)
            Text(model.names[player]).font(.system(size: 12, weight: .bold))
            Text("\(state.hand.count) taş" + (state.opened != nil ? " · açtı" : ""))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
            if let last = state.discards.last {
                TileView(tile: last, context: model.game.context, size: 0.48)
                    .opacity(flights.hiddenDiscards.contains(player) ? 0 : 1)
                    .reportFrame { drag.playerDiscardFrames[player] = $0 }
            }
        }
        .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 3)
        .woodPanel(cornerRadius: 18, highlighted: isTurn)
        .animation(.snappy, value: isTurn)
        .reportFrame { drag.playerFrames[player] = $0 }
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
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                VStack(spacing: 3) {
                    Text(title).font(Theme.display(20)).foregroundStyle(Theme.brass)
                    if model.isGameOver {
                        Text("Son el: " + handResult).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                    }
                }
                Grid(horizontalSpacing: 24, verticalSpacing: 7) {
                    GridRow {
                        Text("Oyuncu")
                        Text("Bu el")
                        Text("Toplam")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    ForEach(0..<4, id: \.self) { player in
                        let leading = model.isGameOver && model.leaders.contains(player)
                        GridRow {
                            HStack(spacing: 6) {
                                Avatar(name: model.names[player], size: 22)
                                Text(model.names[player])
                            }
                            .gridColumnAlignment(.leading)
                            Text("\(outcome.scores[player])")
                            Text("\(model.runningTotals[player])")
                        }
                        .font(.system(size: 14, weight: leading ? .heavy : .semibold).monospacedDigit())
                        .foregroundStyle(leading ? Theme.brassLight : Theme.cream)
                    }
                }
                if model.isGameOver {
                    HStack(spacing: 12) {
                        Button("Ana menü", action: onExit)
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 38))
                        Button("Yeni oyun", action: onRestart)
                            .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                    }
                    .frame(width: 260)
                } else {
                    Text("El \(model.handNumber) / \(model.options.handCount) · En düşük toplam kazanır")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                    Button("Sonraki el") { model.newHand() }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                        .frame(width: 180)
                }
            }
            .padding(.horizontal, 28).padding(.vertical, 20)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.wood))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.woodEdge, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        }
    }

    private var title: String {
        if model.isGameOver {
            let leaders = model.leaders
            if leaders == [GameModel.human] { return "Oyunu kazandın!" }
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
