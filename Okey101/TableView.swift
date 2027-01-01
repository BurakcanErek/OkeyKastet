import StoreKit
import SwiftUI

/// Kastet masası: üç bot rakip, ortada ortak perler ve deste, altta oyuncunun ıstakası.
/// Oyun sırası saat yönünün tersine: sen (alt) → sağdaki → karşıdaki → soldaki.
struct TableView: View {
    /// Ana menüye dön.
    let onExit: () -> Void
    /// Aynı ayarlarla yeni oyun.
    let onRestart: (() -> Void)?

    @State private var model: GameModel
    @AppStorage(TableSkin.storageKey) private var tableStyle = 0
    @Environment(\.shopLook) private var shopLook
    private var tableSkin: TableSkin { TableSkin(shopLook?.table ?? tableStyle) }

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
    @State private var showsScores = false
    /// Çevrimiçi hesap (masada rakibi arkadaş eklemek ya da engellemek için); botlara karşı yok.
    @Environment(Account.self) private var account: Account?
    /// Sıra bana her geçişte artar (titreşim için).
    @State private var turnSerial = 0
    /// Profili açılan rakibin koltuğu.
    @State private var shownProfile: Int?

    var body: some View {
        ZStack {
            table
            if model.isChatOpen {
                TableChatView(model: model, account: account) {
                    withAnimation(.snappy(duration: 0.25)) { model.isChatOpen = false }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        // Klavye (masa sohbeti) masayı küçültmesin; sohbet kartı klavyenin üstüne kendisi kayar.
        .ignoresSafeArea(.keyboard)
        .preference(key: HandlesKeyboardKey.self, value: true)
    }

    private var table: some View {
        GeometryReader { geo in
            let rackScale = min(1, (geo.size.width - 250) / (CGFloat(GameModel.slotsPerRow) * 37 + 20))
            // Istakanın gerçek genişliği (yuva 34 × ölçek, aralık 3, yan boşluk 10 + 10).
            let rackWidth = CGFloat(GameModel.slotsPerRow) * 34 * rackScale + CGFloat(GameModel.slotsPerRow - 1) * 3 + 20
            FeltTable(table: tableSkin) {
                VStack(spacing: 6) {
                    header
                    HStack(alignment: .top, spacing: 8) {
                        PlayerCard(model: model, drag: drag, player: 3, onTap: openProfile)
                        deckColumn
                        tableArea
                        PlayerCard(model: model, drag: drag, player: 1, onTap: openProfile)
                    }
                    .frame(maxHeight: .infinity)
                    // Alta hizalı: yan sütunlar ıstakadan uzun, artan yer ıstakanın üstünde toplanır;
                    // durum hapı oraya, masanın hemen dışına oturur.
                    HStack(alignment: .bottom, spacing: 8) {
                        leftActions
                        VStack(spacing: 12) { // arada süre çubuğuna yer
                        statusRow
                        RackView(model: model, drag: drag, flights: flights, tileSize: rackScale)
                            .overlay { TurnGlow(active: model.isMyTurn && !model.game.isOver) }
                            // Sıra bendeyken kalan süre ıstakanın hemen üstünde çubuk olarak.
                            .overlay(alignment: .top) {
                                if model.isMyTurn, let deadline = model.turnDeadline, !model.game.isOver {
                                    TurnBar(deadline: deadline, limit: model.turnLimit, height: 5)
                                        .padding(.horizontal, 12)
                                        .offset(y: -9)
                                        .transition(.opacity)
                                }
                            }
                        }
                        // Durum satırı ıstakadan (ve süre çubuğundan) geniş olmasın.
                        .frame(width: rackWidth)
                        rightActions
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                // Tepki balonları en üst katmanda: masanın ya da kartların arkasında kalmaz.
                if model.isOnline {
                    ThrowLayer(model: model, drag: drag)
                    ReactionLayer(model: model, drag: drag)
                }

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
                    OpponentProfile(profile: profile, account: account, throwsLeft: model.canThrow(at: seat) ? model.throwsLeft : nil,
                                    onThrow: { item in
                                        model.throwItem(item, at: seat)
                                        withAnimation(.snappy(duration: 0.2)) { shownProfile = nil }
                                    },
                                    onBlocked: { model.muteBlocked(id: $0) }) {
                        withAnimation(.snappy(duration: 0.25)) { shownProfile = nil }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                if confirmsExit {
                    ExitConfirm(ranked: model.isRanked, paired: model.isPaired, onExit: exit) {
                        withAnimation(.snappy(duration: 0.25)) { confirmsExit = false }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(.snappy(duration: 0.3), value: model.outcome == nil)
            .coordinateSpace(.named(DragController.space))
            .foregroundStyle(Theme.cream)
            .onAppear { if shopLook == nil { model.begin() } }
            .onChange(of: model.isMyTurn && !model.game.isOver) { _, mine in
                guard mine else { return }
                turnSerial += 1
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
            MyRatingPill(model: model, drag: drag)
            // Dokununca skor tablosu açılır.
            Button {
                withAnimation(.snappy(duration: 0.25)) { showsScores = true }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "list.number").foregroundStyle(Theme.brass)
                    if model.isPaired {
                        let totals = KastetTeams.totals(model.runningTotals)
                        Text("Biz \(totals[0])").foregroundStyle(Theme.coral)
                        Text("Rakip \(totals[1])").foregroundStyle(Theme.brassLight)
                    } else {
                        Text("Skor").foregroundStyle(Theme.muted)
                        Text("\(model.totals[GameModel.human])").monospacedDigit().foregroundStyle(Theme.cream)
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.muted)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .woodPanel(cornerRadius: 10, highlighted: showsScores)
            }
            .accessibilityLabel(model.isPaired ? "Takım puanları" : "Skor tablosu")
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
            }
            .animation(.snappy, value: tileSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { tableSkin.inlay }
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
    }

    /// Durum kutusu ve +30 sn: süre çubuğuyla aynı genişlikte (ıstakanın iki yanından 12 nk içeride).
    private var statusRow: some View {
        HStack(spacing: 6) {
            statusPill
            if model.canExtendTurn {
                extendButton
                    .fixedSize()
                    .layoutPriority(1)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: model.canExtendTurn)
        .padding(.horizontal, 12)
    }

    static let maxMeldTileSize: CGFloat = 0.64
    static let roomyMeldTileSize: CGFloat = 0.85
    static let minMeldTileSize: CGFloat = 0.4

    /// Masadaki perlerin alana sığdığı en büyük taş ölçeği (FlowLayout'un dizişini tahmin eder).
    private func meldTileSize(in area: CGSize, showsPairs: Bool) -> CGFloat {
        let width = area.width - 20
        var height = area.height - 20 - 12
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
                TurnSeconds(deadline: deadline, limit: model.turnLimit, mine: model.isMyTurn, onBrass: myTurnPill)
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
        // Hepsi aynı punto, küçülmez; uzun bildirimler iki satıra iner.
        .font(.system(size: 12, weight: .bold))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        // Istaka genişliğini doldurur (+30 sn düğmesi varsa yanında tam boyutunda kalır).
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18).padding(.vertical, 5)
        .contentTransition(.opacity)
        // Sıra bendeyken hap pirinç zemine döner (ahşap panelin üstünde; altta kalırsa yazı okunmaz).
        .background {
            if myTurnPill {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
            }
        }
        .woodPanel(cornerRadius: 10, highlighted: model.message != nil)
        .animation(.easeInOut(duration: 0.25), value: myTurnPill)
        .animation(.easeInOut(duration: 0.2), value: model.message ?? statusText)
    }

    /// Çiple ek süre: "+30 sn · 50 çip".
    private var extendButton: some View {
        Button { model.extendTurn() } label: {
            HStack(spacing: 4) {
                Image(systemName: "timer").font(.system(size: 11, weight: .heavy))
                Text("+\(TurnTime.extraSeconds) sn")
                Text("·").opacity(0.5)
                ChipIcon(size: 12)
                Text("\(TurnTime.cost)")
            }
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.cream)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .woodPanel(cornerRadius: 10, highlighted: true)
        }
        .accessibilityLabel("\(TurnTime.extraSeconds) saniye ek süre al, \(TurnTime.cost) çip")
    }

    private var myTurnPill: Bool {
        model.isMyTurn && !model.game.isOver && model.message == nil
    }

    private var statusText: String {
        if let shopLook {
            return shopLook.showsControls
                ? "Önizleme · Tam ekran için masaya dokun"
                : "Önizleme · Seçenekler için masaya dokun"
        }
        if model.online?.isReconnecting == true { return "Bağlantı koptu — yeniden bağlanılıyor…" }
        if model.game.isOver { return "El bitti" }
        guard model.isMyTurn else { return "\(model.names[model.game.current]) oynuyor…" }
        if model.draftChanged {
            return model.draftIsValid ? "Hazırsan \"Tamam\"a bas" : "Kırmızı perleri düzelt ya da \"Geri al\""
        }
        if model.canDraw { return "Sıra sende — per aç, işle ya da çek" }
        if model.canPass { return "Sıra sende — per aç, işle ya da pas geç" }
        return "Sıra sende — per aç ya da işle"
    }

    // MARK: - Istakanın iki yanı

    /// Istakanın solu: dizme düğmeleri ve el bilgisi.
    private var leftActions: some View {
        VStack(spacing: 7) {
            // Tepki düğmesi (çevrimiçinde): seçici yukarı, masanın üstüne açılır.
            if model.isOnline {
                HStack(spacing: 8) {
                    ReactionCorner(isOpen: $showsReactions, sent: model.reactions[GameModel.human]?.text) { index in
                        model.sendReaction(index)
                    }
                    ChatButton(unread: model.unreadChat) {
                        showsReactions = false
                        withAnimation(.snappy(duration: 0.25)) { model.isChatOpen = true }
                    }
                }
                .reportFrame { drag.socialButtonsFrame = $0 }
            }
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
            .padding(.horizontal, 9)
            .background(Capsule().fill(Theme.woodPanel.opacity(0.92)).padding(.vertical, -2))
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
    /// Hızlı maç: çıkan sonuncu sayılır, ödül alamaz.
    let ranked: Bool
    let paired: Bool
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
                Text(ranked && paired ? "Yerine bot oynar. Takımın kazansa da ödül alamazsın."
                     : ranked ? "Yerine bot oynar ve sonuncu sayılırsın. Ödül alamazsın."
                     : "Yerine bot oynar. Bu oyuna geri dönemezsin.")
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
/// Kalan sürenin rengi: bol süre yeşil, yarıya inince sarı, son demlerde kırmızı (yumuşak geçişle).
enum TurnColor {
    static let calm = Color(hex: 0x5FD17A)
    static let warn = Color(hex: 0xE8B53C)
    static let alarm = Color(hex: 0xE0574A)

    static func color(for fraction: Double) -> Color {
        let f = min(1, max(0, fraction))
        if f > 0.5 { return warn.mix(with: calm, by: (f - 0.5) / 0.5) }
        if f > 0.2 { return alarm.mix(with: warn, by: (f - 0.2) / 0.3) }
        return alarm
    }
}

/// Kalan süre çubuğu: soldan sağa kısalır, rengi yeşilden kırmızıya döner.
private struct TurnBar: View {
    let deadline: Date
    let limit: Double
    var height: CGFloat = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { context in
            let left = max(0, deadline.timeIntervalSince(context.date))
            let fraction = limit > 0 ? min(1, left / limit) : 0
            let color = TurnColor.color(for: fraction)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.black.opacity(0.35))
                    Capsule()
                        .fill(LinearGradient(colors: [color.mix(with: .white, by: 0.25), color],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: max(height, geo.size.width * fraction))
                        .shadow(color: color.opacity(fraction < 0.2 ? 0.8 : 0.4), radius: fraction < 0.2 ? 4 : 2)
                }
            }
            .frame(height: height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Durum yazısının yanındaki saniye sayısı (çubukla aynı renkte).
private struct TurnSeconds: View {
    let deadline: Date
    let limit: Double
    /// Sıra bende mi (son saniyelerde vurgu için).
    let mine: Bool
    /// Pirinç zeminde koyu yazı (renkli rakam pirinçte okunmaz).
    var onBrass = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let left = max(0, deadline.timeIntervalSince(context.date))
            let fraction = limit > 0 ? left / limit : 0
            let urgent = fraction < 0.2
            HStack(spacing: 2) {
                Image(systemName: "timer").font(.system(size: 9, weight: .heavy))
                Text("\(Int(left.rounded(.up)))").monospacedDigit()
            }
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(onBrass ? Theme.wood : TurnColor.color(for: fraction))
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
            Avatar(name: model.names[player], active: isTurn, style: model.avatars[player], rating: model.profiles[player]?.rating)
            Text(model.names[player])
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
            if let rating = model.profiles[player]?.rating {
                RatingTag(rating: rating)
            }
        }
        .padding(.vertical, 8)
        .frame(width: 74)
        .overlay(alignment: .bottom) {
            if isTurn, let deadline = model.turnDeadline {
                TurnBar(deadline: deadline, limit: model.turnLimit, height: 4)
                    .padding(.horizontal, 10).padding(.bottom, 4)
            }
        }
        .woodPanel(cornerRadius: 14, highlighted: isTurn)
        .animation(.snappy, value: isTurn)
        .modifier(HitShake(toss: model.tosses.last { $0.to == player }))
        .contentShape(Rectangle())
        .onTapGesture { onTap(player) }
        .reportFrame { drag.playerFrames[player] = $0 }
    }
}

/// Karşıdaki oyuncu eşli masada takım arkadaşındır.
private struct TopPlayerPill: View {
    let model: GameModel
    let drag: DragController
    let player: Int
    var onTap: (Int) -> Void = { _ in }

    var body: some View {
        let isTurn = model.game.current == player && !model.game.isOver
        HStack(spacing: 8) {
            Avatar(name: model.names[player], size: 26, active: isTurn, style: model.avatars[player], rating: model.profiles[player]?.rating)
            Text(model.names[player]).font(.system(size: 12, weight: .bold)).lineLimit(1)
            if model.isPaired {
                Label("Eşin", systemImage: "person.2.fill")
                    .font(Theme.display(11, weight: .bold)).foregroundStyle(Theme.coral)
                    .fixedSize()
            } else if let rating = model.profiles[player]?.rating {
                RatingTag(rating: rating)
            }
        }
        .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 3)
        .overlay(alignment: .bottom) {
            if isTurn, let deadline = model.turnDeadline {
                TurnBar(deadline: deadline, limit: model.turnLimit, height: 3)
                    .padding(.horizontal, 14).padding(.bottom, 1)
            }
        }
        .woodPanel(cornerRadius: 18, highlighted: isTurn)
        .animation(.snappy, value: isTurn)
        .modifier(HitShake(toss: model.tosses.last { $0.to == player }))
        .contentShape(Rectangle())
        .onTapGesture { onTap(player) }
        .reportFrame { drag.playerFrames[player] = $0 }
    }
}

/// Kendi seviyem ve reytingim: rakip kartlarındaki etiketin aynısı, skorumun yanında (çevrimiçinde).
/// Bana fırlatılanlar da buraya çarpar: taşlarımın üstü kapanmaz.
private struct MyRatingPill: View {
    let model: GameModel
    let drag: DragController

    var body: some View {
        let me = GameModel.human
        if let rating = model.profiles[me]?.rating {
            HStack(spacing: 8) {
                Avatar(name: model.names[me], size: 26, style: model.avatars[me], rating: rating)
                RatingTag(rating: rating)
            }
            .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 3)
            .woodPanel(cornerRadius: 18)
            .fixedSize()
            .modifier(HitShake(toss: model.tosses.last { $0.to == me }))
            .reportFrame { drag.playerFrames[me] = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Senin reytingin \(rating), seviye \(Level.of(rating))")
        }
    }
}

// MARK: - El sonu

/// Yerel koltuk 0 daima biziz. Aynı etiket hem el sonunda hem de maç boyunca kullanılır.
private struct TeamLabel: View {
    let model: GameModel
    let side: Int
    var scores: [Int]? = nil

    var body: some View {
        let partner = KastetTeams.partner(of: side)
        let color = side == 0 ? Theme.coral : Theme.brassLight
        HStack(spacing: 9) {
            Text(side == 0 ? "Biz" : "Rakip")
                .font(Theme.display(12)).foregroundStyle(color)
                .frame(width: 53, height: 27)
                .background(color.opacity(0.13), in: Capsule())
            VStack(alignment: .leading, spacing: 3) {
                ForEach([side, partner], id: \.self) { player in
                    HStack(spacing: 6) {
                        Avatar(name: model.names[player], size: 19, style: model.avatars[player])
                        Text(player == GameModel.human ? "Sen" : model.names[player])
                            .font(Theme.display(12, weight: .bold)).lineLimit(1)
                        if let scores {
                            Text("\(scores[player])").monospacedDigit().foregroundStyle(Theme.muted)
                                .font(Theme.display(12, weight: .semibold))
                        }
                    }
                }
            }
        }
    }
}

private struct ScoreOverlay: View {
    let model: GameModel
    let outcome: KastetOutcome
    let onExit: () -> Void
    let onRestart: (() -> Void)?
    @Environment(\.requestReview) private var requestReview

    /// Oyunu kazandı ya da hızlı maçta ilk ikiye girdi: puan istemek için iyi an.
    private var happyEnd: Bool {
        guard model.isGameOver else { return false }
        if model.isPaired {
            if model.isRanked {
                guard let result = model.matchResult, result.inactive != true, result.practice != true else { return false }
            }
            return model.leaders == [0, 2]
        }
        if model.isRanked {
            guard let result = model.matchResult else { return false }
            return result.inactive != true && result.practice != true && result.place <= 2
        }
        return model.leaders.contains(GameModel.human)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 9) {
                VStack(spacing: 3) {
                    Text(title).font(Theme.display(21)).foregroundStyle(Theme.brassLight)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(subtitle)
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if model.isGameOver && model.isRanked {
                        matchResult.padding(.top, 2)
                    }
                }
                standings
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
                    Button("Sonraki el") { model.newHand() }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                        .frame(width: 180)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .frame(maxWidth: model.isPaired ? 496 : 430)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.wood))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.woodEdge, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        }
        .task(id: happyEnd) {
            guard happyEnd, ReviewGate.shouldAsk() else { return }
            try? await Task.sleep(for: .seconds(1.5))
            requestReview()
        }
    }

    private var standings: some View {
        let hand = model.isPaired ? KastetTeams.totals(outcome.scores) : outcome.scores
        return VStack(spacing: 4) {
            HStack(spacing: 10) {
                Text("Sıra").frame(width: 52)
                Text(model.isPaired ? "Takım" : "Oyuncu").frame(maxWidth: .infinity, alignment: .leading)
                if model.handCount > 1 { Text("Bu el").frame(width: 54, alignment: .trailing) }
                Text(model.handCount > 1 ? "Toplam" : "Puan").frame(width: 64, alignment: .trailing)
            }
            .font(Theme.display(12, weight: .bold)).foregroundStyle(Theme.muted)
            .padding(.leading, 6).padding(.trailing, 14)
            ForEach(model.standings) { row in
                resultRow(row, hand: hand[row.id])
            }
        }
    }

    private func resultRow(_ row: KastetStanding, hand: Int) -> some View {
        let first = row.place == 1
        let name = model.names[row.id]
        let mine = row.id == GameModel.human
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return HStack(spacing: 10) {
            HStack(spacing: 4) {
                if first { Image(systemName: "trophy.fill").font(.system(size: 14)).accessibilityHidden(true) }
                if let place = row.place {
                    Text("\(place).").font(Theme.display(17))
                        .accessibilityLabel("\(place). sıra")
                } else {
                    Text(model.profiles[row.id] == nil ? "Bot" : "—").font(Theme.display(12))
                }
            }
            .frame(width: 52, height: 24)
            .foregroundStyle(first ? Theme.wood : Theme.muted)
            .background(first ? Theme.brassLight : .clear, in: Capsule())

            if model.isPaired {
                TeamLabel(model: model, side: row.id, scores: outcome.scores)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 8) {
                    Avatar(name: name, size: 22, style: model.avatars[row.id], rating: model.profiles[row.id]?.rating)
                        .accessibilityHidden(true)
                    Text(name).font(Theme.display(15, weight: first ? .heavy : .semibold))
                        .foregroundStyle(first ? Theme.brassLight : (mine ? Theme.coral : Theme.cream))
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if mine && name != "Sen" {
                        Text("Sen").font(Theme.display(11)).fixedSize()
                            .foregroundStyle(Theme.coral)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Theme.coral.opacity(0.15), in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if model.handCount > 1 {
                Text("\(hand)").font(Theme.display(14, weight: .semibold))
                    .foregroundStyle(Theme.muted).frame(width: 54, alignment: .trailing)
                    .accessibilityLabel("Bu el \(hand) puan")
            }
            Text("\(row.total)").font(Theme.display(first ? 19 : 16))
                .frame(width: 64, alignment: .trailing)
                .accessibilityLabel("Toplam \(row.total) puan")
        }
        .monospacedDigit()
        .foregroundStyle(first ? Theme.brassLight : Theme.cream)
        .padding(.leading, 6).padding(.trailing, 14).padding(.vertical, 4)
        .background(first ? Theme.brass.opacity(0.16) : Theme.woodPanel, in: shape)
        .overlay(shape.strokeBorder(first ? Theme.brass.opacity(0.8) : .clear, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// Hızlı maç sonucu: sıra, çip ve reyting değişimi.
    @ViewBuilder private var matchResult: some View {
        if let result = model.matchResult, result.inactive == true || result.practice == true {
            Text(result.inactive == true ? "Hamle yapmadın · Çip ve reyting değişmedi"
                                         : "Alıştırma maçı · Çip ve reyting değişmedi")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(.black.opacity(0.25)))
        } else if let result = model.matchResult {
            HStack(spacing: 14) {
                Text(model.isPaired ? (model.leaders.count == 4 ? "Berabere" : "\(result.place). takım")
                                    : "\(result.place). sıra")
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
            if model.isRanked && model.matchResult == nil { return "Maç tamamlandı" }
            let leaders = model.leaders
            if model.isPaired {
                if leaders.count == 4 { return "Takımlar berabere" }
                return leaders.contains(GameModel.human) ? "Takımın kazandı!" : "Rakip takım kazandı"
            }
            if leaders.count > 1 {
                return leaders.contains(GameModel.human) ? "Birinciliği paylaştın!" : "Birincilik paylaşıldı"
            }
            guard let winner = leaders.first else { return "Oyun bitti" }
            return winner == GameModel.human ? "Birinci oldun!" : "\(model.names[winner]) birinci oldu"
        }
        return handResult
    }

    private var subtitle: String {
        if !model.isGameOver { return "El \(model.handNumber) / \(model.handCount) · En düşük toplam önde" }
        if model.isPaired && model.isRanked {
            if model.matchResult?.practice == true { return "Ödül için iki takımda da birer oyuncu hamle yapmalı" }
            return "Eşlerin puanları toplanır · En düşük toplam kazanır"
        }
        if model.isRanked, let result = model.matchResult, result.seatPlaces != nil {
            if result.practice == true { return "Derece için en az iki oyuncu hamle yapmalı" }
            if model.standings.contains(where: { $0.place == nil }) {
                return "Sıralamaya yalnızca hamle yapan oyuncular girer"
            }
        }
        if model.handCount > 1 { return "Son el · " + handResult }
        if model.isRanked && model.standings.contains(where: { $0.place == nil }) {
            return "En düşük puan kazanır · Botlar sıralamaya dahil değil"
        }
        if outcome.winner == nil { return "Kimse bitiremedi · En düşük puan kazanır" }
        return model.isPaired ? "En düşük toplamı yapan takım kazanır" : "En düşük puan kazanır"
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

/// Bütün koltukların tepki balonları, sahibinin kartının yanında (3 saniye görünür).
private struct ReactionLayer: View {
    let model: GameModel
    let drag: DragController

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(0..<4, id: \.self) { seat in
                if let shown = model.reactions[seat], let place = placement(seat) {
                    // Balonun en geniş hâli kadar, 1 nokta yüksekliğinde bir çapa; balon ona göre hizalanır
                    // ve bu genişliği aşınca alt satıra geçer.
                    Color.clear.frame(width: place.maxWidth, height: 1)
                        .overlay(alignment: place.alignment) {
                            bubble(shown.text)
                                .id(shown.id)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                        .position(anchorCenter(place))
                }
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0.4), value: model.reactions.mapValues(\.id))
        .allowsHitTesting(false)
    }

    /// Balonun çapası ve hangi yöne açılacağı. Balonlar masanın (per alanının) üstüne taşmaz:
    /// yan rakiplerinki kartlarının altında, karşıdakininki üst şeritte hapın sağında,
    /// benimki sol alttaki tepki/sohbet düğmelerinin sağında (durum şeridinin başında, kısa süre).
    private func placement(_ seat: Int) -> (point: CGPoint, alignment: Alignment, maxWidth: CGFloat)? {
        if seat == GameModel.human {
            let buttons = drag.socialButtonsFrame
            guard buttons != .zero else { return nil }
            return (CGPoint(x: buttons.maxX + 8, y: buttons.midY), .leading, 220)
        }
        guard let frame = drag.playerFrames[seat] else { return nil }
        switch seat {
        case 1, 3: return (CGPoint(x: frame.midX, y: frame.maxY + 8), .top, frame.width + 36)
        default: return (CGPoint(x: frame.maxX + 8, y: frame.midY), .leading, 280)
        }
    }

    /// Çapanın ortası: balon sola hizalıysa çapa noktadan sağa, sağa hizalıysa sola uzanır.
    private func anchorCenter(_ place: (point: CGPoint, alignment: Alignment, maxWidth: CGFloat)) -> CGPoint {
        let half = place.maxWidth / 2
        switch place.alignment.horizontal {
        case .leading: return CGPoint(x: place.point.x + half, y: place.point.y)
        case .trailing: return CGPoint(x: place.point.x - half, y: place.point.y)
        default: return place.point
        }
    }

    private func bubble(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.wood)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cream))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.brass, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
    }
}

/// Tepki düğmesi (sol alttaki düğmelerin üstünde); seçici düğmenin üstüne açılır, düzeni itmez.
private struct ReactionCorner: View {
    @Binding var isOpen: Bool
    /// Az önce gönderdiğim tepki: birkaç saniye düğmede emojisi görünür.
    var sent: String?
    let onPick: (Int) -> Void

    var body: some View {
        Button {
            withAnimation(.spring(duration: 0.3, bounce: 0.3)) { isOpen.toggle() }
        } label: {
            Text(isOpen ? "✕" : sent.map { Self.split($0).emoji } ?? "😊")
                .font(.system(size: isOpen ? 11 : 15, weight: .bold))
                .id(sent)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .foregroundStyle(Theme.cream)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.woodPanel.opacity(0.9)))
                .overlay(Circle().strokeBorder(isOpen || sent != nil ? Theme.brass : Theme.woodEdge, lineWidth: 1))
                .animation(.spring(duration: 0.3, bounce: 0.4), value: sent)
        }
        .accessibilityLabel(isOpen ? "Tepkileri kapat" : "Tepki gönder")
        .overlay(alignment: .bottomLeading) {
            if isOpen {
                palette
                    .fixedSize()
                    .offset(y: -38)
                    .transition(.scale(scale: 0.5, anchor: .bottomLeading).combined(with: .opacity))
            }
        }
        .task(id: isOpen) {
            // Açık unutulursa kendiliğinden kapanır.
            guard isOpen else { return }
            try? await Task.sleep(for: .seconds(6))
            withAnimation(.snappy(duration: 0.2)) { isOpen = false }
        }
    }

    private var palette: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 5), count: 4), spacing: 5) {
            ForEach(Reactions.palette, id: \.self) { index in
                let parts = Self.split(Reactions.all[index])
                Button {
                    onPick(index)
                    withAnimation(.snappy(duration: 0.2)) { isOpen = false }
                } label: {
                    VStack(spacing: 1) {
                        Text(parts.emoji).font(.system(size: 17))
                        Text(parts.text)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.cream)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.horizontal, 4)
                    }
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.07)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.woodPanel.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.woodEdge, lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
    }

    /// "👏 Bravo" → ("👏", "Bravo")
    private static func split(_ reaction: String) -> (emoji: String, text: String) {
        let parts = reaction.split(separator: " ", maxSplits: 1).map(String.init)
        return (parts.first ?? "", parts.count > 1 ? parts[1] : "")
    }
}

/// Masa sohbetini açan düğme; okunmamış mesaj varsa köşesinde sayı.
private struct ChatButton: View {
    let unread: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "bubble.left.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.cream)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.woodPanel.opacity(0.9)))
                .overlay(Circle().strokeBorder(unread > 0 ? Theme.brass : Theme.woodEdge, lineWidth: 1))
                .overlay(alignment: .topTrailing) {
                    if unread > 0 {
                        Text(unread > 9 ? "9+" : "\(unread)")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.wood)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(Theme.brass))
                            .offset(x: 5, y: -5)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
        }
        .animation(.spring(duration: 0.3, bounce: 0.4), value: unread)
        .accessibilityLabel(unread > 0 ? "Masa sohbeti, \(unread) yeni mesaj" : "Masa sohbeti")
    }
}

/// Rakibin profili: reyting, istatistik, kullandığı süsler ve rozetleri.
private struct OpponentProfile: View {
    let profile: PublicProfile
    let account: Account?
    /// Bu rakibe fırlatılabiliyorsa bu elde kalan hak; yoksa düğmeler gizlidir.
    var throwsLeft: Int?
    var onThrow: (Throwable) -> Void = { _ in }
    /// Engelleme başarılı olunca (hesap kimliği): masada da susturulur.
    var onBlocked: (String) -> Void = { _ in }
    let onClose: () -> Void
    @State private var confirmsBlock = false
    @State private var blocked = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(spacing: 10) {
                HStack(spacing: 14) {
                    Avatar(name: profile.name, size: 56, style: profile.avatar, rating: profile.rating)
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
                if let throwsLeft {
                    ThrowButtons(left: throwsLeft, chips: account?.profile?.chips, onThrow: onThrow)
                }
                HStack(spacing: 14) {
                    RackPreview(skin: RackSkin.skin(equipped(.rack)))
                        .environment(\.tileSkin, TileSkin.skin(equipped(.tiles)))
                        .frame(height: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        detail("Istaka", .rack)
                        detail("Masa", .table)
                        detail("Taşlar", .tiles)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.22)))
                if let account, let id = profile.id, id != account.profile?.id {
                    actions(account, id: id)
                }
                if let error = account?.error {
                    Text(error).font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0xF08A7E))
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(width: 440)
            .woodPanel(cornerRadius: 18)
            .disabled(account?.isBusy == true)
        }
        .task { await account?.refreshFriends() }
    }

    /// Arkadaşlık durumuna göre ekle / kabul et, ve engelle.
    @ViewBuilder private func actions(_ account: Account, id: String) -> some View {
        let friends = account.friends
        if confirmsBlock {
            VStack(spacing: 8) {
                Text("\(profile.name) engellensin mi? Sana mesaj gönderemez ve seni ekleyemez.")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button("Vazgeç") { withAnimation(.snappy(duration: 0.2)) { confirmsBlock = false } }
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 38))
                    DangerButton(title: "Engelle") {
                        Task {
                            if await account.block(id) {
                                blocked = true
                                onBlocked(id)
                                confirmsBlock = false
                            }
                        }
                    }
                }
            }
        } else if blocked {
            Label("Engellendi", systemImage: "hand.raised.fill")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.muted)
        } else {
            HStack(spacing: 10) {
                if friends?.friends.contains(where: { $0.id == id }) == true {
                    status("Arkadaşsınız", icon: "person.2.fill")
                } else if friends?.outgoing.contains(where: { $0.id == id }) == true {
                    status("İstek gönderildi", icon: "paperplane.fill")
                } else if friends?.incoming.contains(where: { $0.id == id }) == true {
                    Button { Task { await account.acceptFriend(id) } } label: {
                        Label("İsteği kabul et", systemImage: "checkmark")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                } else {
                    Button { Task { _ = await account.addFriend(id: id) } } label: {
                        Label("Arkadaş ekle", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                }
                Button { withAnimation(.snappy(duration: 0.2)) { confirmsBlock = true } } label: {
                    Label("Engelle", systemImage: "hand.raised.fill")
                }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 38))
                .frame(width: 130)
            }
        }
    }

    private func status(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.brass)
            .frame(maxWidth: .infinity).frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.2)))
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

// MARK: - Skor tablosu

/// Oyun sırasında açılan skor tablosu: her elin puanı ve toplam, en düşük toplam önde.
private struct ScoreBoard: View {
    let model: GameModel
    let onClose: () -> Void

    var body: some View {
        let totals = model.isPaired ? KastetTeams.totals(model.totals) : model.totals
        let history = model.isPaired ? model.handHistory.map(KastetTeams.totals) : model.handHistory
        // Kayıttan devam ya da masaya dönüş: kaydı olmayan eller tek sütunda.
        let missing = zip(totals, history.reduce(Array(repeating: 0, count: totals.count)) { zip($0, $1).map(+) }).map(-)
        let hasMissing = missing.contains { $0 != 0 }
        let order = totals.indices.sorted { (totals[$0], $0) < (totals[$1], $1) }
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
                            Text(model.isPaired ? "Takım" : "Oyuncu").gridColumnAlignment(.leading)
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
                                if model.isPaired {
                                    TeamLabel(model: model, side: player)
                                } else {
                                    HStack(spacing: 8) {
                                        Text("\(order.firstIndex(of: player)! + 1)")
                                            .font(.system(size: 11, weight: .heavy))
                                            .foregroundStyle(leading ? Theme.wood : Theme.muted)
                                            .frame(width: 20, height: 20)
                                            .background(Circle().fill(leading ? Theme.brass : .clear))
                                        Avatar(name: model.names[player], size: 24, style: model.avatars[player], rating: model.profiles[player]?.rating)
                                        Text(player == GameModel.human ? "\(model.names[player]) (sen)" : model.names[player])
                                            .lineLimit(1)
                                    }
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
                Text(model.isPaired ? "Eşlerin puanları toplanır. En düşük toplamı yapan takım kazanır." : history.isEmpty && !hasMissing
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

/// Oyuncu kartlarında küçük reyting etiketi (çevrimiçinde).
private struct RatingTag: View {
    let rating: Int

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 8, weight: .heavy))
            Text("\(rating)").monospacedDigit()
        }
        .font(.system(size: 10, weight: .heavy, design: .rounded))
        .foregroundStyle(Theme.brass)
        .accessibilityLabel("Reyting \(rating)")
    }
}

// MARK: - Puan isteme

/// Mağaza puanını ancak keyifli bir anda ister: en az ikinci mutlu bitişte ve 90 günde bir.
/// (Apple ayrıca yılda en fazla 3 kez gösterir.)
enum ReviewGate {
    private static let countKey = "review.happyEnds"
    private static let lastKey = "review.lastAsked"

    static func shouldAsk() -> Bool {
        let defaults = UserDefaults.standard
        let count = defaults.integer(forKey: countKey) + 1
        defaults.set(count, forKey: countKey)
        guard count >= 2 else { return false }
        let last = defaults.double(forKey: lastKey)
        let now = Date().timeIntervalSince1970
        guard last == 0 || now - last > 90 * 24 * 3600 else { return false }
        defaults.set(now, forKey: lastKey)
        return true
    }
}
