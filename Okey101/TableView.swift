import SwiftUI

/// Kastet masası: üç bot rakip, ortada ortak perler ve deste, altta oyuncunun ıstakası.
/// Oyun sırası saat yönünün tersine: sen (alt) → sağdaki → karşıdaki → soldaki.
struct TableView: View {
    /// Ana menüye dön.
    let onExit: () -> Void
    /// Aynı ayarlarla yeni oyun.
    let onRestart: (() -> Void)?

    @State private var model: GameModel

    /// Çevrimiçi masa: model sunucu bağlantısıyla dışarıda kurulur.
    init(model: GameModel, onExit: @escaping () -> Void) {
        self.onExit = onExit
        onRestart = nil
        _model = State(initialValue: model)
    }

    /// `resume`: kayıtlı oyun varsa ondan devam et.
    init(resume: Bool = false, onExit: @escaping () -> Void, onRestart: @escaping () -> Void) {
        self.onExit = onExit
        self.onRestart = onRestart
        let saved = resume ? SavedGame.load() : nil
        _model = State(initialValue: saved.map { GameModel(saved: $0) } ?? GameModel())
    }
    @State private var drag = DragController()
    @State private var flights = FlightController()
    @State private var confirmsExit = false
    @State private var showsMenu = false
    @State private var showsReactions = false
    /// Sıra bana geçince kısa süre görünen gösterge.
    @State private var showsTurnBanner = false
    @State private var showsScores = false
    /// Sıra bana her geçişte artar (titreşim için).
    @State private var turnSerial = 0
    /// Profili açılan rakibin koltuğu.
    @State private var shownProfile: Int?

    var body: some View {
        GeometryReader { geo in
            let rackScale = min(1, (geo.size.width - 250) / (CGFloat(GameModel.slotsPerRow) * 37 + 20))
            FeltTable {
                VStack(spacing: 6) {
                    header
                    HStack(alignment: .top, spacing: 8) {
                        PlayerCard(model: model, drag: drag, player: 3, onTap: openProfile)
                        deckColumn
                        tableArea
                        PlayerCard(model: model, drag: drag, player: 1, onTap: openProfile)
                    }
                    .frame(maxHeight: .infinity)
                    HStack(alignment: .center, spacing: 8) {
                        leftActions
                        RackView(model: model, drag: drag, flights: flights, tileSize: rackScale)
                            .overlay { TurnGlow(active: model.isMyTurn && !model.game.isOver) }
                            // Sıra bana geçince ıstakanın hemen üstünde küçük bir işaret.
                            .overlay(alignment: .top) {
                                if showsTurnBanner {
                                    TurnBanner()
                                        .offset(y: -16)
                                        .allowsHitTesting(false)
                                        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                                }
                            }
                            .overlay(alignment: .top) {
                                ReactionBubble(model: model, seat: GameModel.human).offset(y: -30)
                            }
                        rightActions
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                FlightLayer(flights: flights, context: model.game.context)
                DragOverlay(drag: drag, context: model.game.context, tileSize: rackScale)

                if let outcome = model.outcome {
                    ScoreOverlay(model: model, outcome: outcome, onExit: exit, onRestart: restartAction)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }

                if showsMenu {
                    GamePanel(tabs: [.game, .settings, .rules], initial: .settings,
                              gameActions: .init(onRestart: restartAction, onExit: exit), online: model.isOnline) {
                        model.reloadOptions()
                        withAnimation(.snappy(duration: 0.25)) { showsMenu = false }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                if showsScores {
                    ScoreBoard(model: model) {
                        withAnimation(.snappy(duration: 0.25)) { showsScores = false }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                if let seat = shownProfile, let profile = model.profiles[seat] {
                    OpponentProfile(profile: profile) {
                        withAnimation(.snappy(duration: 0.25)) { shownProfile = nil }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                if confirmsExit {
                    ExitConfirm(ranked: model.isRanked, onExit: exit) {
                        withAnimation(.snappy(duration: 0.25)) { confirmsExit = false }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(.snappy(duration: 0.3), value: model.outcome == nil)
            .coordinateSpace(.named(DragController.space))
            .foregroundStyle(Theme.cream)
            .onAppear { model.begin() }
            .onChange(of: model.isMyTurn && !model.game.isOver) { _, mine in
                guard mine else { return }
                turnSerial += 1
                let serial = turnSerial
                withAnimation(.spring(duration: 0.35, bounce: 0.4)) { showsTurnBanner = true }
                Task {
                    try? await Task.sleep(for: .seconds(1.1))
                    if turnSerial == serial { withAnimation(.easeOut(duration: 0.3)) { showsTurnBanner = false } }
                }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: turnSerial)
            .onChange(of: model.eventSerial) {
                flights.handle(model.events, model: model, frames: drag)
            }
        }
    }

    private func exit() {
        model.stop()
        onExit()
    }

    /// Rakibin kartına dokununca profili (yalnızca çevrimiçinde, gerçek oyuncularda).
    private func openProfile(_ seat: Int) {
        guard model.profiles[seat] != nil else { return }
        withAnimation(.snappy(duration: 0.25)) { shownProfile = seat }
    }

    /// Yeni oyun düğmesinin işi; çevrimiçi masada yok.
    private var restartAction: (() -> Void)? {
        onRestart == nil ? nil : { restart() }
    }

    private func restart() {
        model.stop()
        onRestart?()
    }

    // MARK: - Üst şerit

    private var header: some View {
        HStack(spacing: 10) {
            exitButton
            menuButton
            Text("El \(model.handNumber) / \(model.handCount)")
                .font(Theme.display(14, weight: .semibold))
                .foregroundStyle(Theme.brass)
            Spacer()
            TopPlayerPill(model: model, drag: drag, player: 2, onTap: openProfile)
            Spacer()
            // Dokununca skor tablosu açılır.
            Button {
                withAnimation(.snappy(duration: 0.25)) { showsScores = true }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "list.number").foregroundStyle(Theme.brass)
                    Text("Skor").foregroundStyle(Theme.muted)
                    Text("\(model.totals[GameModel.human])").monospacedDigit().foregroundStyle(Theme.cream)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.muted)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .woodPanel(cornerRadius: 10, highlighted: showsScores)
            }
            .accessibilityLabel("Skor tablosu")
        }
        .frame(height: 34)
    }

    /// Sol üstteki çıkış düğmesi. Çevrimiçi masada geri dönülemediği için önce sorar;
    /// botlara karşı oyun kaydedildiği için doğrudan ana menüye döner.
    private var exitButton: some View {
        Button {
            if model.isOnline {
                withAnimation(.snappy(duration: 0.25)) { confirmsExit = true }
            } else {
                exit()
            }
        } label: {
            Image(systemName: "rectangle.portrait.and.arrow.right")
                .font(.system(size: 14, weight: .bold))
                .scaleEffect(x: -1, y: 1)
                .foregroundStyle(Theme.brass)
                .frame(width: 34, height: 30)
                .woodPanel(cornerRadius: 10)
        }
        .accessibilityLabel(model.isOnline ? "Masadan çık" : "Ana menüye dön")
    }

    /// Sol üstteki menü düğmesi: pirinç zeminli, panel Ayarlar sekmesinde açılır
    /// (Oyun ve Kurallar sekmeleri de panelde).
    private var menuButton: some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) { showsMenu = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "gearshape.fill").font(.system(size: 14, weight: .bold))
                Text("Ayarlar").font(.system(size: 13, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(Theme.wood)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.brassLight, lineWidth: 1))
        }
        .accessibilityLabel("Ayarlar ve menü")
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

    // MARK: - Masa (ortak perler)

    private var tableArea: some View {
        GeometryReader { geo in
            let showsPairs = !model.game.pairs.isEmpty || !model.draftPairs.isEmpty || model.pairsAllowed
            let tileSize = meldTileSize(in: geo.size, showsPairs: showsPairs)
            let spacing = 10 * tileSize / Self.maxMeldTileSize
            // Masa dolunca taşlar küçülür; yine sığmazsa kaydırılır.
            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    FlowLayout(spacing: spacing) {
                        ForEach(model.draft) { meld in
                            DraftMeldView(model: model, drag: drag, meld: meld, tileSize: tileSize)
                                .transition(.scale(scale: 0.5).combined(with: .opacity))
                        }
                        if model.isMyTurn && model.draft.count < KastetGame.seriesAreas {
                            NewMeldZone(drag: drag)
                        }
                    }
                    if showsPairs {
                        pairsRow
                    }
                }
                .padding(10)
                .padding(.top, 12) // sağ üstteki "Seri alanı" yazısına yer
                .padding(.bottom, 30)
            }
            .animation(.snappy, value: tileSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Theme.brass.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .overlay(alignment: .topTrailing) {
            Text("Seri alanı \(model.draft.count)/\(KastetGame.seriesAreas)")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.muted)
                .padding(6)
        }
        .overlay(alignment: .bottom) { statusPill.padding(.bottom, 6) }
        // Tepkiler: masanın sol alt köşesinde yüzen düğme, seçici üstünde açılır.
        .overlay(alignment: .bottomLeading) {
            if model.isOnline {
                ReactionCorner(isOpen: $showsReactions) { index in model.sendReaction(index) }
                    .padding(8)
            }
        }
    }

    static let maxMeldTileSize: CGFloat = 0.64
    static let roomyMeldTileSize: CGFloat = 0.85
    static let minMeldTileSize: CGFloat = 0.4

    /// Masadaki perlerin alana sığdığı en büyük taş ölçeği (FlowLayout'un dizişini tahmin eder).
    private func meldTileSize(in area: CGSize, showsPairs: Bool) -> CGFloat {
        let width = area.width - 20
        var height = area.height - 20 - 12 - 30
        if showsPairs {
            // Çift alanı: başlık + çift sıraları (çift 2 × 0.6 ölçekli taş).
            let pairCount = model.game.pairs.count + model.draftPairs.count + 1
            let pairWidth = 2 * 34 * 0.6 + 2 + 6 + 8
            let perRow = max(1, Int(width / pairWidth))
            let rows = (pairCount + perRow - 1) / perRow
            height -= 16 + CGFloat(rows) * (48 * 0.6 + 6 + 8) + 10
        }
        let counts = model.draft.map(\.tiles.count)
        let showsNewZone = model.isMyTurn && model.draft.count < KastetGame.seriesAreas
        // Masa alanı genişse (iPad) taşlar ıstakadakilere yakın büyüklüğe kadar büyüyebilir.
        var size = area.height > 300 ? Self.roomyMeldTileSize : Self.maxMeldTileSize
        while size > Self.minMeldTileSize {
            let spacing = 10 * size / Self.maxMeldTileSize
            var items = counts.map { CGSize(width: CGFloat($0) * (34 * size + 2) - 2 + 8, height: 48 * size + 8) }
            if showsNewZone { items.append(CGSize(width: 70, height: 40)) }
            var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
            for item in items {
                if x > 0 && x + item.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
                x += item.width + spacing
                rowHeight = max(rowHeight, item.height)
            }
            if y + rowHeight <= height { return size }
            size -= 0.02
        }
        return Self.minMeldTileSize
    }

    private var pairsRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ÇİFT ALANI")
                .font(.system(size: 8, weight: .bold)).tracking(1)
                .foregroundStyle(Theme.muted)
            FlowLayout(spacing: 8) {
                ForEach(model.game.pairs) { pair in
                    HStack(spacing: 2) {
                        ForEach(pair.tiles) { tile in
                            TileView(tile: tile, context: model.game.context, size: 0.6)
                        }
                    }
                }
                ForEach(model.draftPairs) { pair in
                    HStack(spacing: 2) {
                        ForEach(pair.tiles) { TileView(tile: $0, context: model.game.context, size: 0.6) }
                    }
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.brass, lineWidth: 1.5))
                }
                if model.isMyTurn && model.pairsAllowed {
                    PairsDropZone(drag: drag)
                }
            }
        }
    }

    private var statusPill: some View {
        HStack(spacing: 7) {
            if let deadline = model.turnDeadline, !model.game.isOver, model.online?.isReconnecting != true {
                TurnClock(deadline: deadline, limit: model.turnLimit, mine: model.isMyTurn)
            }
            if let message = model.message {
                Text(message)
                    .foregroundStyle(Theme.cream)
                    .onTapGesture { model.message = nil }
            } else {
                Text(statusText)
                    .foregroundStyle(myTurnPill ? Theme.wood : Theme.brass)
            }
        }
        .font(.system(size: 11, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 14).padding(.vertical, 5)
        .contentTransition(.opacity)
        .woodPanel(cornerRadius: 10, highlighted: model.message != nil)
        // Sıra bendeyken hap pirinç zemine döner.
        .background {
            if myTurnPill {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: myTurnPill)
        .padding(.horizontal, 8)
        .animation(.easeInOut(duration: 0.2), value: model.message ?? statusText)
    }

    private var myTurnPill: Bool {
        model.isMyTurn && !model.game.isOver && model.message == nil
    }

    private var statusText: String {
        if model.online?.isReconnecting == true { return "Bağlantı koptu — yeniden bağlanılıyor…" }
        if model.game.isOver { return "El bitti" }
        guard model.isMyTurn else { return "\(model.names[model.game.current]) oynuyor…" }
        if model.draftChanged {
            return model.draftIsValid ? "Hazırsan \"Tamam\"a bas" : "Kırmızı perleri düzelt ya da \"Geri al\""
        }
        if model.canDraw { return "Sıra sende — per aç, masaya işle ya da ortadan çek" }
        if model.canPass { return "Açacak taşın yok — pas geç" }
        return "Açabileceğin taş var — taşları masaya sürükle"
    }

    // MARK: - Istakanın iki yanı

    /// Istakanın solu: dizme düğmeleri ve el bilgisi.
    private var leftActions: some View {
        VStack(spacing: 7) {
            Button("Seri diz") { withAnimation(.snappy) { model.arrangeBySets() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 30))
            Button("Çift diz") { withAnimation(.snappy) { model.arrangeByPairs() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 30))
            Button { withAnimation(.snappy) { model.showHint() } } label: {
                // Çevrimiçinde kalan hak yanında görünür.
                Label(model.hintsLeft.map { "İpucu · \($0)" } ?? "İpucu", systemImage: "lightbulb.fill")
            }
            .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 30))
            .disabled(!model.isMyTurn || model.hintsLeft == 0)
            .opacity(model.hintsLeft == 0 ? 0.5 : 1)
            HStack(spacing: 3) {
                Text("\(model.rackTiles.count)")
                    .font(Theme.display(13))
                    .foregroundStyle(model.rackTiles.count >= KastetGame.maxHand ? Color(hex: 0xF08A7E) : Theme.cream)
                    .monospacedDigit()
                Text("taş").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
            }
        }
        .frame(width: 74)
    }

    /// Istakanın sağı: tur düğmeleri.
    private var rightActions: some View {
        VStack(spacing: 7) {
            if model.draftChanged {
                Button("Tamam") { withAnimation(.snappy) { model.commit() } }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                    .disabled(!model.canCommit || !model.draftIsValid)
            } else if model.canPass {
                Button("Pas") { model.pass() }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
            } else {
                Button("Çek") { model.drawFromPile() }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                    .disabled(!model.canDraw)
            }
            Button("İndir") { withAnimation(.snappy) { model.layRackGroups() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 30))
                .disabled(!model.isMyTurn)
            Button("Geri al") { withAnimation(.snappy) { model.undoDraft() } }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 30))
                .disabled(!model.draftChanged)
        }
        .frame(width: 100)
    }
}

// MARK: - Masadaki per

/// Taslaktaki bir per: taşları sürüklenebilir, üzerine taş bırakılabilir.
/// Geçersizse kırmızı çerçeveli; bu turda elden konan taşlar pirinç çerçeveli.
private struct DraftMeldView: View {
    let model: GameModel
    let drag: DragController
    let meld: GameModel.DraftMeld
    var tileSize: CGFloat = 0.64

    var body: some View {
        let arranged = model.arranged(meld)
        let tiles = arranged?.tiles ?? meld.tiles
        HStack(spacing: 2) {
            ForEach(tiles) { tile in
                TileView(tile: tile, context: model.game.context, size: tileSize)
                    .overlay {
                        if model.isPlacedThisTurn(tile.id) {
                            RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.brassLight, lineWidth: 1.5)
                        }
                    }
                    .opacity(drag.isDragging(tileID: tile.id) ? 0.25 : 1)
                    .tileDrag(.tableTile(tile.id), tile: tile, enabled: model.isMyTurn, drag: drag, model: model)
            }
        }
        .padding(4)
        .background { MeldHoverHighlight(drag: drag, meldID: meld.id, invalid: arranged == nil) }
        .reportFrame { drag.meldFrames[meld.id] = $0 }
        .onDisappear { drag.meldFrames[meld.id] = nil }
    }
}

/// Çift alanına bırakma kutusu (vurgusu kendi içinde okunur: masa yeniden çizilmesin).
private struct PairsDropZone: View {
    let drag: DragController

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .strokeBorder(Theme.brass.opacity(drag.hovered == .pairs ? 1 : 0.5),
                          style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .frame(width: 46, height: 34)
            .overlay(Text("+ Çift").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.brass))
            .reportFrame { drag.pairsFrame = $0 }
            .onDisappear { drag.pairsFrame = .zero }
    }
}

/// Bir perin sürükleme vurgusu (zemin ve çerçeve). Yalnızca bu küçük görünüm yeniden çizilir.
private struct MeldHoverHighlight: View {
    let drag: DragController
    let meldID: Int
    let invalid: Bool

    var body: some View {
        let hovered = drag.hovered == .meld(meldID)
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(hovered ? Theme.brass.opacity(0.25) : .black.opacity(0.08))
            if invalid {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0xF08A7E), lineWidth: 2)
            } else if hovered {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.brass, lineWidth: 2)
            }
        }
    }
}

/// Yeni per açma alanı: üzerine taş bırakılınca yeni bir per başlar.
private struct NewMeldZone: View {
    let drag: DragController

    var body: some View {
        let isTargeted = drag.hovered == .newMeld
        RoundedRectangle(cornerRadius: 8)
            .fill(Theme.brass.opacity(isTargeted ? 0.3 : 0.06))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Theme.brass.opacity(isTargeted ? 1 : 0.55), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])))
            .overlay(
                VStack(spacing: 1) {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                    Text("Yeni per").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(Theme.brass)
            )
            .frame(width: 70, height: 40)
            .reportFrame { drag.newMeldFrame = $0 }
            .onDisappear { drag.newMeldFrame = .zero }
            .accessibilityLabel("Yeni per alanı")
    }
}

// MARK: - Çıkış onayı

/// Çevrimiçi masadan çıkmadan önce sorulan, masaya uygun ahşap panel.
private struct ExitConfirm: View {
    /// Hızlı maç: çıkan sonuncu sayılır, giriş çipi geri gelmez.
    let ranked: Bool
    let onExit: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
            VStack(spacing: 12) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 26, weight: .bold))
                    .scaleEffect(x: -1, y: 1)
                    .foregroundStyle(Theme.brass)
                Text("Masadan çıkılsın mı?")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.brassLight)
                Text(ranked
                     ? "Yerine bot oynar ve sonuncu sayılırsın; giriş çipin geri gelmez."
                     : "Yerine bot oynar; bu oyuna geri dönemezsin.")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button("Vazgeç", action: onCancel)
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 42))
                    Button("Masadan çık", action: onExit)
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24).padding(.vertical, 20)
            .frame(width: 330)
            .woodPanel(cornerRadius: 18)
        }
    }
}

// MARK: - Tur süresi

/// Çevrimiçinde sıradaki oyuncunun kalan süresi: azalan halka ve saniye. Son 10 saniyede kırmızı.
private struct TurnClock: View {
    let deadline: Date
    let limit: Double
    /// Sıra bende mi (son saniyelerde titreşim/vurgu için).
    let mine: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let left = max(0, deadline.timeIntervalSince(context.date))
            let urgent = left <= 10
            let color = urgent ? Color(hex: 0xF08A7E) : Theme.brass
            ZStack {
                Circle().stroke(color.opacity(0.25), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: limit > 0 ? left / limit : 0)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(left.rounded(.up)))")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                    .monospacedDigit()
            }
            .frame(width: 20, height: 20)
            .scaleEffect(urgent && mine ? 1.12 : 1)
            .animation(.easeInOut(duration: 0.25), value: urgent)
        }
        .accessibilityLabel("Kalan süre")
    }
}

// MARK: - Oyuncular

/// Yandaki rakip kartı: avatar, isim ve taş sayısı.
private struct PlayerCard: View {
    let model: GameModel
    let drag: DragController
    let player: Int
    var onTap: (Int) -> Void = { _ in }

    var body: some View {
        let isTurn = model.game.current == player && !model.game.isOver
        VStack(spacing: 5) {
            Avatar(name: model.names[player], active: isTurn, style: model.avatars[player])
            Text(model.names[player])
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
        }
        .padding(.vertical, 8)
        .frame(width: 74)
        .woodPanel(cornerRadius: 14, highlighted: isTurn)
        .animation(.snappy, value: isTurn)
        .contentShape(Rectangle())
        .onTapGesture { onTap(player) }
        .reportFrame { drag.playerFrames[player] = $0 }
        // Tepki balonu kartın masaya bakan yanında.
        .overlay(alignment: player == 1 ? .leading : .trailing) {
            ReactionBubble(model: model, seat: player)
                .fixedSize()
                .offset(x: player == 1 ? -8 : 8)
                .alignmentGuide(player == 1 ? .leading : .trailing) { d in player == 1 ? d.width : 0 }
        }
    }
}

/// Karşıdaki rakip: üst şeritte küçük bir hap.
private struct TopPlayerPill: View {
    let model: GameModel
    let drag: DragController
    let player: Int
    var onTap: (Int) -> Void = { _ in }

    var body: some View {
        let isTurn = model.game.current == player && !model.game.isOver
        HStack(spacing: 8) {
            Avatar(name: model.names[player], size: 26, active: isTurn, style: model.avatars[player])
            Text(model.names[player]).font(.system(size: 12, weight: .bold))
        }
        .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 3)
        .woodPanel(cornerRadius: 18, highlighted: isTurn)
        .animation(.snappy, value: isTurn)
        .contentShape(Rectangle())
        .onTapGesture { onTap(player) }
        .reportFrame { drag.playerFrames[player] = $0 }
        .overlay(alignment: .bottom) {
            ReactionBubble(model: model, seat: player).fixedSize().offset(y: 34)
        }
    }
}

// MARK: - El sonu

private struct ScoreOverlay: View {
    let model: GameModel
    let outcome: KastetOutcome
    let onExit: () -> Void
    let onRestart: (() -> Void)?
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                VStack(spacing: 3) {
                    Text(title).font(Theme.display(20)).foregroundStyle(Theme.brass)
                    if model.isGameOver {
                        Text("Son el: " + handResult).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                    }
                    if model.isGameOver && model.isRanked {
                        matchResult.padding(.top, 4)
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
                                Avatar(name: model.names[player], size: 22, style: model.avatars[player])
                                Text(model.names[player])
                            }
                            .gridColumnAlignment(.leading)
                            Text("\(outcome.scores[player])")
                            Text("\(model.runningTotals[player])")
                        }
                        .font(.system(size: 14, weight: leading ? .heavy : .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(leading ? Theme.brassLight : Theme.cream)
                        // Satırlar sırayla kayarak gelir.
                        .opacity(appeared ? 1 : 0)
                        .offset(x: appeared ? 0 : -14)
                        .animation(.snappy.delay(0.15 + 0.08 * Double(player)), value: appeared)
                    }
                }
                if model.isGameOver {
                    HStack(spacing: 12) {
                        Button("Ana menü", action: onExit)
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 38))
                        if let onRestart {
                            Button("Yeni oyun", action: onRestart)
                                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                        }
                    }
                    .frame(width: 260)
                } else {
                    Text("El \(model.handNumber) / \(model.handCount) · En düşük toplam kazanır")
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
        .onAppear { appeared = true }
    }

    /// Hızlı maç sonucu: sıra, çip ve reyting değişimi.
    @ViewBuilder private var matchResult: some View {
        if let result = model.matchResult {
            HStack(spacing: 14) {
                Text("\(result.place). sıra")
                Label(Self.signed(result.chips) + " çip", systemImage: "circle.circle.fill")
                    .foregroundStyle(result.chips >= 0 ? Theme.brassLight : Color(hex: 0xF08A7E))
                Label(Self.signed(result.rating) + " reyting", systemImage: "chart.line.uptrend.xyaxis")
                    .foregroundStyle(result.rating >= 0 ? Theme.brassLight : Color(hex: 0xF08A7E))
            }
            .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(.black.opacity(0.25)))
            .transition(.scale.combined(with: .opacity))
        } else {
            Text("Çipler hesaplanıyor…").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
        }
    }

    private static func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }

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
        case .abandoned: return "El kapandı — kimse bitiremedi"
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

// MARK: - Tepkiler ve profil

/// Bir koltuğun tepki balonu (3 saniye görünür).
private struct ReactionBubble: View {
    let model: GameModel
    let seat: Int

    var body: some View {
        ZStack {
            if let shown = model.reactions[seat] {
                Text(Reactions.all[shown.index])
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.wood)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(Theme.cream))
                    .overlay(Capsule().strokeBorder(Theme.brass, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                    .id(shown.id)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0.4), value: model.reactions[seat]?.id)
        .allowsHitTesting(false)
    }
}

/// Masanın köşesindeki tepki düğmesi ve açılan seçici.
private struct ReactionCorner: View {
    @Binding var isOpen: Bool
    let onPick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isOpen {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(66), spacing: 6), count: 4), spacing: 6) {
                    ForEach(Reactions.all.indices, id: \.self) { index in
                        let parts = Self.split(Reactions.all[index])
                        Button {
                            onPick(index)
                            withAnimation(.snappy(duration: 0.2)) { isOpen = false }
                        } label: {
                            VStack(spacing: 1) {
                                Text(parts.emoji).font(.system(size: 20))
                                Text(parts.text)
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.cream)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.07)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.woodPanel.opacity(0.96)))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.woodEdge, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                .transition(.scale(scale: 0.5, anchor: .bottomLeading).combined(with: .opacity))
            }
            Button {
                withAnimation(.spring(duration: 0.3, bounce: 0.3)) { isOpen.toggle() }
            } label: {
                Text(isOpen ? "✕" : "😊")
                    .font(.system(size: isOpen ? 15 : 20, weight: .bold))
                    .foregroundStyle(Theme.wood)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom],
                                                             startPoint: .top, endPoint: .bottom)))
                    .overlay(Circle().strokeBorder(Theme.brassLight, lineWidth: 1))
                    .shadow(color: .black.opacity(0.4), radius: 5, y: 2)
            }
            .accessibilityLabel(isOpen ? "Tepkileri kapat" : "Tepki gönder")
        }
        .task(id: isOpen) {
            // Açık unutulursa kendiliğinden kapanır.
            guard isOpen else { return }
            try? await Task.sleep(for: .seconds(6))
            withAnimation(.snappy(duration: 0.2)) { isOpen = false }
        }
    }

    /// "👏 Bravo" → ("👏", "Bravo")
    private static func split(_ reaction: String) -> (emoji: String, text: String) {
        let parts = reaction.split(separator: " ", maxSplits: 1).map(String.init)
        return (parts.first ?? "", parts.count > 1 ? parts[1] : "")
    }
}

/// Rakibin profili: reyting, istatistik, kullandığı süsler ve rozetleri.
private struct OpponentProfile: View {
    let profile: PublicProfile
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Avatar(name: profile.name, size: 56, style: profile.avatar)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(profile.name).font(Theme.display(22)).foregroundStyle(Theme.brassLight)
                        if !badges.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(badges, id: \.id) { item in
                                    Label(item.name, systemImage: "rosette")
                                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Theme.wood)
                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(Capsule().fill(Theme.brass))
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    stat("Reyting", profile.rating)
                    stat("Oyun", profile.games)
                    stat("Galibiyet", profile.wins)
                    stat("Kazanma %", profile.games == 0 ? 0 : profile.wins * 100 / profile.games)
                }
                HStack(spacing: 14) {
                    RackPreview(skin: RackSkin.skin(equipped(.rack))).frame(height: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        detail("Istaka", .rack)
                        detail("Masa", .table)
                        detail("Taşlar", .tiles)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.22)))
            }
            .padding(20)
            .frame(width: 440)
            .woodPanel(cornerRadius: 18)
        }
    }

    private var badges: [ShopItem] {
        profile.badges.compactMap { id in Shop.items.first { $0.id == id } }
    }

    private func equipped(_ kind: ShopKind) -> Int { profile.equipped[kind.rawValue] ?? 0 }

    private func detail(_ title: String, _ kind: ShopKind) -> some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(Theme.muted)
            Text(Shop.item(ShopRef(kind: kind, index: equipped(kind)))?.name ?? "—").foregroundStyle(Theme.cream)
        }
        .font(.system(size: 12, weight: .bold, design: .rounded))
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(value, format: .number)
                .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.cream)
            Text(title).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.22)))
    }
}

// MARK: - Sıra göstergesi

/// Sıra bendeyken ıstakanın çevresinde yavaşça nabız gibi atan pirinç çerçeve.
private struct TurnGlow: View {
    let active: Bool

    var body: some View {
        if active {
            PhaseAnimator([0.35, 1.0]) { phase in
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Theme.brassLight, lineWidth: 2.5)
                    .shadow(color: Theme.brass.opacity(0.8 * phase), radius: 10)
                    .opacity(phase)
                    .padding(-3)
            } animation: { _ in .easeInOut(duration: 0.9) }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

/// Sıra bana geçince ortada kısa süre görünen işaret.
private struct TurnBanner: View {
    var body: some View {
        Label("Sıra sende", systemImage: "arrowtriangle.down.fill")
            .labelStyle(TrailingIcon())
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.wood)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom],
                                                      startPoint: .top, endPoint: .bottom)))
            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
    }

    /// Yazı önce, küçük ok sonra.
    private struct TrailingIcon: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.title
                configuration.icon.font(.system(size: 8, weight: .heavy))
            }
        }
    }
}

// MARK: - Skor tablosu

/// Oyun sırasında açılan skor tablosu: her elin puanı ve toplam, en düşük toplam önde.
private struct ScoreBoard: View {
    let model: GameModel
    let onClose: () -> Void

    var body: some View {
        let totals = model.totals
        let history = model.handHistory
        // Kayıttan devam ya da masaya dönüş: kaydı olmayan eller tek sütunda.
        let missing = zip(totals, history.reduce([0, 0, 0, 0]) { zip($0, $1).map(+) }).map(-)
        let hasMissing = missing.contains { $0 != 0 }
        let order = (0..<4).sorted { (totals[$0], $0) < (totals[$1], $1) }
        let best = totals.min() ?? 0

        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(spacing: 12) {
                HStack {
                    Text("Skor tablosu").font(Theme.display(20)).foregroundStyle(Theme.brass)
                    Spacer()
                    Text("El \(model.handNumber) / \(model.handCount)")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.white.opacity(0.08)))
                    }
                    .accessibilityLabel("Kapat")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Grid(alignment: .center, horizontalSpacing: 16, verticalSpacing: 8) {
                        GridRow {
                            Text("Oyuncu").gridColumnAlignment(.leading)
                            if hasMissing { Text("Önceki") }
                            ForEach(history.indices, id: \.self) { index in
                                Text("\(model.handNumber - history.count + index). el")
                            }
                            Text("Toplam")
                        }
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Theme.muted)
                        Divider().overlay(Theme.woodEdge)
                        ForEach(order, id: \.self) { player in
                            let leading = totals[player] == best
                            GridRow {
                                HStack(spacing: 8) {
                                    Text("\(order.firstIndex(of: player)! + 1)")
                                        .font(.system(size: 11, weight: .heavy))
                                        .foregroundStyle(leading ? Theme.wood : Theme.muted)
                                        .frame(width: 20, height: 20)
                                        .background(Circle().fill(leading ? Theme.brass : .clear))
                                    Avatar(name: model.names[player], size: 24, style: model.avatars[player])
                                    Text(player == GameModel.human ? "\(model.names[player]) (sen)" : model.names[player])
                                        .lineLimit(1)
                                }
                                if hasMissing { Text("\(missing[player])").foregroundStyle(Theme.muted) }
                                ForEach(history.indices, id: \.self) { index in
                                    Text("\(history[index][player])").foregroundStyle(score(history[index][player]))
                                }
                                Text("\(totals[player])")
                                    .font(.system(size: 16, weight: .heavy, design: .rounded).monospacedDigit())
                                    .foregroundStyle(leading ? Theme.brassLight : Theme.cream)
                            }
                            .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                        }
                    }
                    .padding(.horizontal, 4)
                }
                Text(history.isEmpty && !hasMissing
                     ? "İlk el sürüyor; eller bittikçe puanlar burada birikir. En düşük toplam kazanır."
                     : "En düşük toplam kazanır; eli bitiren eksi puan alır, ötekilere elinde kalan taşlar yazılır.")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            .padding(18)
            .frame(maxWidth: 560)
            .woodPanel(cornerRadius: 18)
            .padding(.horizontal, 30)
        }
    }

    /// Eksi puan iyi (yeşil), yüksek puan kötü (kırmızımsı).
    private func score(_ value: Int) -> Color {
        value < 0 ? Color(hex: 0x7FD39A) : value >= 100 ? Color(hex: 0xF08A7E) : Theme.cream
    }
}
