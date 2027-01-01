import SwiftUI

/// Kastet masası: oyuncu (0) üç bota karşı.
/// Oyuncu kendi turunda masayı bir **taslak** üzerinde düzenler (elden taş koyar, perleri böler,
/// birleştirir); "Tamam" ile taslak motora gönderilir ve doğrulanır. "Geri al" taslağı sıfırlar.
@MainActor @Observable
final class GameModel {
    static let human = 0
    static let slotsPerRow = 15
    static let rowCount = 2

    /// Taslaktaki bir per. Kimliği taslak boyunca sabittir (sürükleme hedefi olarak kullanılır).
    struct DraftMeld: Identifiable, Equatable {
        let id: Int
        var tiles: [Tile]
    }

    private(set) var game: KastetGame
    /// Istaka yuvaları (2 sıra × 15). Değer taş kimliği; boş yuva nil.
    var slots: [Int?]
    /// Kullanıcıya gösterilen son uyarı.
    var message: String?
    /// Önceki ellerin toplam puanları.
    private(set) var totals = [0, 0, 0, 0]
    /// Biten ellerin puanları (skor tablosu için). Kayıttan ya da masaya sonradan dönülünce eksik olabilir.
    private(set) var handHistory: [[Int]] = []
    private(set) var handNumber = 1

    /// Masanın taslağı (sıra sendeyken düzenlenir; değilse masanın kendisi).
    private(set) var draft: [DraftMeld] = []
    /// Bu turda çift alanına eklenecek çiftler.
    private(set) var draftPairs: [DraftMeld] = []
    /// Bu turda elden masaya konan taşlar ve ıstakadaki eski yerleri.
    private(set) var placedFromHand: [Int: Int?] = [:]
    private var movedTableTiles = false
    private var nextDraftID = 0

    private var botTask: Task<Void, Never>?
    private var dealer: Int
    /// Dağıtım üreteci. Geliştirme sürümünde `-seed 42` başlatma ayarıyla sabitlenebilir.
    private var rng: SeededGenerator

    /// Ayarlar; menü paneli kapanınca yeniden okunur, böylece değişiklikler oyunda hemen geçerli olur.
    private(set) var options: GameOptions
    var names: [String] {
        guard let onlineState else { return [options.displayName, "Ayşe", "Elif", "Mert"] }
        // Ayrılan ya da süresini kaçıran oyuncunun yerinde bot oynuyor.
        return zip(onlineState.names, onlineState.away).map { $1 ? "\($0) (bot)" : $0 }
    }

    // MARK: - Çevrimiçi

    /// Çevrimiçi masada sunucu bağlantısı; nil ise yerel oyun (botlara karşı).
    let online: OnlineSession?
    /// Sunucudan gelen son hâl (adlar, puanlar, el sayısı).
    private var onlineState: OnlineState?
    /// Sürükleyerek çekilen taşın konacağı yuva (sunucu yanıtı gelince).
    private var pendingDrawSlot: Int?
    var isOnline: Bool { online != nil }
    /// Çevrimiçinde oyuncuların avatarları (yerelde nil: baş harf krem zeminde).
    var avatars: [Int?] { onlineState?.avatars.map(Optional.some) ?? [nil, nil, nil, nil] }
    /// Hızlı maç (ödüllü, reytingli) mı?
    var isRanked: Bool { onlineState?.isRanked ?? false }
    var isPaired: Bool { onlineState?.paired == true }
    /// Bu turda daha kaç kez ek süre alınabilir.
    var extensionsLeft: Int { onlineState?.extensionsLeft ?? 0 }
    /// Şimdi çiple ek süre alınabilir mi (çevrimiçi, sıra bende, süre işliyor)?
    var canExtendTurn: Bool { isOnline && isMyTurn && !game.isOver && turnDeadline != nil && extensionsLeft > 0 }

    func extendTurn() {
        guard canExtendTurn else { return }
        online?.send(.extendTurn)
    }

    /// Çevrimiçinde oyuncuların açık profilleri (bot koltuklarında nil).
    var profiles: [PublicProfile?] { onlineState?.profiles ?? [nil, nil, nil, nil] }
    /// Koltuklarda şu an gösterilen balonlar (tepki ya da sohbet): koltuk → (yazı, kimlik).
    private(set) var reactions: [Int: (text: String, id: UUID)] = [:]
    /// Tepki gönderilebilecek en erken an (sunucu da sınırlar).
    private var nextReaction = Date.distantPast

    /// Masaya tepki gönderir; çok sık basılırsa yok sayılır.
    func sendReaction(_ index: Int) {
        guard let online, Date.now >= nextReaction else { return }
        nextReaction = Date.now.addingTimeInterval(Reactions.cooldown)
        online.send(.react(index))
    }

    private func showReaction(seat: Int, index: Int) {
        guard Reactions.all.indices.contains(index), !isMuted(seat) else { return }
        let text = Reactions.all[index]
        appendChat(TableChatLine(seat: seat, name: names[seat], profileID: profiles[seat]?.id, text: text, isReaction: true))
        showBubble(seat: seat, text: text)
    }

    private func showBubble(seat: Int, text: String) {
        let id = UUID()
        reactions[seat] = (text, id)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            if self?.reactions[seat]?.id == id { self?.reactions[seat] = nil }
        }
    }

    // MARK: - Fırlatma

    /// Havadaki ve az önce çarpan fırlatmalar (`ThrowLayer` çizer).
    private(set) var tosses: [Toss] = []
    /// Bu elde kalan fırlatma hakkım; sunucu desteklemiyorsa nil.
    var throwsLeft: Int? { onlineState?.throwsLeft }

    /// Bu koltuğa bir şey fırlatılabilir mi: masada oturan gerçek bir rakip olmalı (bot, ayrılan ve eşim değil).
    func canThrow(at seat: Int) -> Bool {
        guard let onlineState, options.showsThrows, throwsLeft != nil, !game.isOver, seat != Self.human,
              profiles.indices.contains(seat), profiles[seat] != nil, !onlineState.isBot[seat] else { return false }
        return !isPaired || KastetTeams.partner(of: Self.human) != seat
    }

    /// Çipi ve hakkı sunucu denetler; olmazsa nedenini yazar.
    func throwItem(_ item: Throwable, at seat: Int) {
        guard canThrow(at: seat) else { return }
        online?.send(.throwItem(item, seat: seat))
    }

    private func showThrow(_ item: Throwable, from: Int, to: Int) {
        guard options.showsThrows, names.indices.contains(from), names.indices.contains(to), !isMuted(from) else { return }
        let target = to == Self.human ? "Sen" : names[to]
        appendChat(TableChatLine(seat: from, name: names[from], profileID: profiles[from]?.id,
                                 text: "\(item.emoji) \(item.title) → \(target)", isReaction: true))
        let toss = Toss(item: item, from: from, to: to, thrower: names[from])
        tosses.append(toss)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Toss.flight + Toss.splash))
            self?.tosses.removeAll { $0.id == toss.id }
        }
    }

    // MARK: - Masa sohbeti

    /// Masa sohbetinin geçmişi (bu maç boyunca; en çok 100 satır).
    private(set) var chatLines: [TableChatLine] = []
    /// Panel kapalıyken gelen okunmamış mesaj sayısı.
    private(set) var unreadChat = 0
    /// Sohbet paneli açık mı? Açılınca okunmamışlar sıfırlanır.
    var isChatOpen = false {
        didSet { if isChatOpen { unreadChat = 0 } }
    }
    /// Susturulan oyuncular (hesap kimliği; kimliksizse "koltuk.N"). Mesajları ve tepkileri gösterilmez.
    private(set) var muted: Set<String> = []
    private var nextChat = Date.distantPast

    private func muteKey(_ seat: Int) -> String { profiles[seat]?.id ?? "koltuk.\(seat)" }

    func isMuted(_ seat: Int) -> Bool { seat != Self.human && muted.contains(muteKey(seat)) }

    /// Oyuncuyu bu maç için susturur ya da susturmayı kaldırır; susturulunca eski mesajları da gizlenir.
    func toggleMute(_ seat: Int) {
        guard seat != Self.human else { return }
        let key = muteKey(seat)
        if muted.remove(key) == nil {
            muted.insert(key)
            chatLines.removeAll { ($0.profileID ?? "koltuk.\($0.seat)") == key }
            reactions[seat] = nil
        }
    }

    /// Engellenen oyuncu: masada da susturulur.
    func muteBlocked(id: String) {
        muted.insert(id)
        chatLines.removeAll { $0.profileID == id }
        for (seat, profile) in profiles.enumerated() where profile?.id == id { reactions[seat] = nil }
    }

    /// Masa sohbetine yazı gönderir; sunucu süzüp herkese (bize de) geri yollar.
    /// Çok sık yazılırsa false döner, yazı silinmesin.
    @discardableResult
    func sendChat(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let online, !trimmed.isEmpty, Date.now >= nextChat else { return false }
        nextChat = Date.now.addingTimeInterval(TableChat.cooldown)
        online.send(.chat(String(trimmed.prefix(TableChat.maxLength))))
        return true
    }

    private func receiveChat(seat: Int, text: String) {
        guard !isMuted(seat) else { return }
        appendChat(TableChatLine(seat: seat, name: names[seat], profileID: profiles[seat]?.id, text: text, isReaction: false))
        // Panel kapalıyken başkalarının mesajı koltuğun yanında balon olarak da görünür.
        if !isChatOpen && seat != Self.human { showBubble(seat: seat, text: text) }
    }

    private func appendChat(_ line: TableChatLine) {
        chatLines.append(line)
        if chatLines.count > 100 { chatLines.removeFirst(chatLines.count - 100) }
        if !isChatOpen && line.seat != Self.human && !line.isReaction { unreadChat += 1 }
    }

    /// Hızlı maç bitince çip ve reyting değişimi.
    var matchResult: MatchResult? { online?.lastResult }
    /// Çevrimiçinde sıradaki insan oyuncunun süresinin dolacağı an (sunucunun bildirdiği kalan süreden).
    private(set) var turnDeadline: Date?
    /// Turun toplam süresi (saniye).
    var turnLimit: Double { onlineState?.turnLimit ?? 45 }
    /// Masa kodu (çevrimiçi).
    var tableCode: String? { onlineState?.code }
    /// Oyun uzunluğu: çevrimiçinde masa sahibinin seçtiği, yerelde ayarlardaki.
    var handCount: Int { onlineState?.handCount ?? options.handCount }

    /// Çevrimiçi masa: sunucudan gelen ilk hâlle kurulur.
    init(online: OnlineSession, state: OnlineState, options: GameOptions = .current()) {
        self.options = options
        self.online = online
        game = state.game
        onlineState = state
        turnDeadline = state.turnTimeLeft.map { Date.now.addingTimeInterval($0) }
        totals = state.totals
        handNumber = state.handNumber
        dealer = 0
        rng = SeededGenerator(seed: 0)
        slots = Array(repeating: nil, count: Self.slotsPerRow * Self.rowCount)
        prepareHand()
        online.onState = { [weak self] in self?.apply($0) }
        online.onRejected = { [weak self] in self?.fail($0) }
        online.onReaction = { [weak self] seat, index in self?.showReaction(seat: seat, index: index) }
        online.onChat = { [weak self] seat, text in self?.receiveChat(seat: seat, text: text) }
        online.onTurnExtended = { [weak self] chips in
            self?.message = "+\(TurnTime.extraSeconds) sn eklendi · \(chips.formatted()) çipin kaldı."
            self?.emit([.myTurn])
        }
        online.onThrown = { [weak self] item, from, to in self?.showThrow(item, from: from, to: to) }
        online.onThrowPaid = { [weak self] left in self?.onlineState?.throwsLeft = left }
        online.onFailure = { [weak self] text in
            self?.message = text
            self?.emit([.error])
        }
    }

    /// Sunucudan gelen yeni hâli uygular ve olayları (animasyon, ses) üretir.
    private func apply(_ state: OnlineState) {
        let before = game
        let newHand = state.handNumber != handNumber
        // Sıra hâlâ bendeyken ve elim/masa değişmeden gelen hâl (ör. biri ayrıldı) taslağımı bozmasın.
        let sameTurn = !newHand && before.current == Self.human && state.game.current == Self.human
            && before.table == state.game.table && before.players[Self.human].hand == state.game.players[Self.human].hand
        game = state.game
        onlineState = state
        turnDeadline = state.turnTimeLeft.map { Date.now.addingTimeInterval($0) }
        if newHand, state.handNumber == handNumber + 1 {
            handHistory.append(zip(state.totals, totals).map(-))
        }
        totals = state.totals
        handNumber = state.handNumber
        if newHand {
            slots = Array(repeating: nil, count: slots.count)
            message = nil
            prepareHand()
            if isMyTurn { emit([.myTurn]) }
            return
        }
        guard !sameTurn else { return }
        resetDraft()
        syncSlots()
        var events = Self.botEvents(before: before, after: game)
        if before.current == Self.human {
            message = nil
            let had = Set(before.players[Self.human].hand.map(\.id))
            if let drawn = me.hand.first(where: { !had.contains($0.id) }) {
                if let slot = pendingDrawSlot { swapIntoSlot(drawn.id, slot) }
                events[0] = .drew(player: Self.human, tile: drawn, dragged: pendingDrawSlot != nil)
            }
            pendingDrawSlot = nil
        }
        if !game.isOver && game.current == Self.human && before.current != Self.human { events.append(.myTurn) }
        emit(events)
    }

    /// Son hamlelerin olayları (animasyon, ses, titreşim için). `eventSerial` her yayında artar.
    private(set) var events: [TableEvent] = []
    private(set) var eventSerial = 0

    init(options: GameOptions = .current()) {
        self.options = options
        online = nil
        var rng = SeededGenerator(seed: Self.launchSeed ?? UInt64.random(in: 0...UInt64.max))
        let firstDealer = Int.random(in: 0..<4, using: &rng)
        dealer = firstDealer
        game = KastetGame(deal: Deal.make(dealer: firstDealer, using: &rng))
        self.rng = rng
        slots = Array(repeating: nil, count: Self.slotsPerRow * Self.rowCount)
        prepareHand()
    }

    /// Kayıtlı oyundan devam eder.
    init(saved: SavedGame, options: GameOptions = .current()) {
        self.options = options
        online = nil
        game = saved.game
        slots = saved.slots
        totals = saved.totals
        handNumber = saved.handNumber
        dealer = saved.dealer
        rng = saved.rng
        resetDraft()
        syncSlots()
    }

    private var hasBegun = false

    /// Masa ekranı açılınca oyunu başlatır (botlar oynar, kayıt başlar). Modeli kurmak yan etkisizdir:
    /// SwiftUI görünümü yeniden kurarken geçici bir model kayıtlı oyunun üstüne yazmasın diye.
    func begin() {
        guard !hasBegun else { return }
        hasBegun = true
        guard online == nil else {
            if isMyTurn { emit([.myTurn]) }
            return
        }
        runBots()
        if isMyTurn { emit([.myTurn]) } else { save() }
    }

    /// Ayarları yeniden okur (bot hızı ve zorluğu, oyun uzunluğu, ad).
    func reloadOptions() {
        options = .current()
    }

    private static var launchSeed: UInt64? {
        #if DEBUG
        let value = UserDefaults.standard.integer(forKey: "seed")
        return value > 0 ? UInt64(value) : nil
        #else
        return nil
        #endif
    }

    // MARK: - Durum

    var me: KastetPlayer { game.players[Self.human] }
    var isMyTurn: Bool { game.current == Self.human && !game.isOver }
    var outcome: KastetOutcome? { game.outcome }

    /// Istakadaki taşlar (masaya konanlar hariç).
    var rackTiles: [Tile] { me.hand.filter { placedFromHand[$0.id] == nil } }
    func tile(_ id: Int) -> Tile? { me.hand.first { $0.id == id } }

    /// Taslak başlangıca göre değişti mi?
    var draftChanged: Bool { !placedFromHand.isEmpty || movedTableTiles }

    /// Taslaktaki per geçerli mi (dizilmiş hali ve yorumu)?
    func arranged(_ meld: DraftMeld) -> (tiles: [Tile], interpretation: MeldInterpretation)? {
        Meld.arrange(meld.tiles, in: game.context)
    }

    var draftIsValid: Bool {
        draft.count <= KastetGame.seriesAreas && draft.allSatisfy { arranged($0) != nil }
            && draftPairs.allSatisfy { Meld.arrange($0.tiles, in: game.context, allowPair: true) != nil }
    }

    /// Bu turda yeni çift açılabilir mi (seri alanlarının hepsi dolu mu)?
    var pairsAllowed: Bool { draft.count >= KastetGame.seriesAreas }

    var canDraw: Bool { isMyTurn && !draftChanged && game.canDraw }
    var canPass: Bool { isMyTurn && !draftChanged && game.canPass }
    var canCommit: Bool { isMyTurn && !placedFromHand.isEmpty }

    /// Istakada boşlukla ayrılmış taş grupları (yan yana dizilmiş taşlar bir per adayı).
    var rackGroups: [[Tile]] {
        var groups: [[Tile]] = []
        for row in 0..<Self.rowCount {
            var current: [Tile] = []
            for col in 0..<Self.slotsPerRow {
                if let id = slots[row * Self.slotsPerRow + col], let tile = tile(id), placedFromHand[id] == nil {
                    current.append(tile)
                } else {
                    if !current.isEmpty { groups.append(current) }
                    current = []
                }
            }
            if !current.isEmpty { groups.append(current) }
        }
        return groups
    }

    // MARK: - Tur hamleleri

    /// Ortadan çeker; `slot` verilirse çekilen taş o yuvaya konur (sürükleyerek çekme).
    func drawFromPile(into slot: Int? = nil) {
        guard isMyTurn else { return }
        guard !draftChanged else {
            message = "Masada değişiklik yaptın: önce \"Tamam\" de ya da \"Geri al\"."
            emit([.error])
            return
        }
        if let online {
            guard game.canDraw || game.canPass else { return fail(KastetError.mustPlay) }
            pendingDrawSlot = slot
            online.send(.draw)
            return
        }
        let before = Set(me.hand.map(\.id))
        do {
            try game.draw()
        } catch {
            fail(error)
            return
        }
        message = nil
        syncSlots()
        let new = me.hand.first { !before.contains($0.id) }
        if let slot, let new { swapIntoSlot(new.id, slot) }
        var events: [TableEvent] = new.map { [.drew(player: Self.human, tile: $0, dragged: slot != nil)] }
            ?? [.passed(player: Self.human)]
        if let outcome { events.append(.handEnded(winner: outcome.winner)) }
        emit(events)
        resetDraft()
        runBots()
    }

    func pass() {
        guard isMyTurn else { return }
        if let online {
            online.send(.pass)
            return
        }
        do {
            try game.pass()
        } catch {
            fail(error)
            return
        }
        message = nil
        var events: [TableEvent] = [.passed(player: Self.human)]
        if let outcome { events.append(.handEnded(winner: outcome.winner)) }
        emit(events)
        resetDraft()
        runBots()
    }

    /// Taslağı masaya işler ve turu bitirir.
    func commit() {
        guard canCommit else { return }
        if let online {
            online.send(.play(table: draft.map { $0.tiles.map(\.id) }, pairs: draftPairs.map { $0.tiles.map(\.id) }))
            return
        }
        do {
            try game.play(table: draft.map(\.tiles), newPairs: draftPairs.map(\.tiles))
        } catch {
            fail(error)
            return
        }
        message = nil
        placedFromHand = [:]
        syncSlots()
        var events: [TableEvent] = [.laid(player: Self.human)]
        if let outcome { events.append(.handEnded(winner: outcome.winner)) }
        emit(events)
        resetDraft()
        runBots()
    }

    /// Turdaki masa değişikliklerini geri alır; elden konan taşlar ıstakadaki yerlerine döner.
    func undoDraft() {
        guard draftChanged else { return }
        let returning = placedFromHand
        resetDraft()
        for (id, slot) in returning {
            if let slot, slots[slot] == nil { slots[slot] = id }
        }
        syncSlots()
        message = nil
        emit([.placed])
    }

    /// Istakadaki yan yana dizilmiş geçerli perleri taslağa yeni per olarak koyar.
    func layRackGroups() {
        guard isMyTurn else { return }
        let groups = rackGroups.filter { Meld.arrange($0, in: game.context) != nil }
        guard !groups.isEmpty else {
            message = "Istakada yan yana dizilmiş geçerli bir per yok. Taşları sürükleyerek de masaya koyabilirsin."
            emit([.error])
            return
        }
        let room = KastetGame.seriesAreas - draft.count
        for group in groups.prefix(room) {
            for tile in group { takeFromRack(tile.id) }
            let tiles = Meld.arrange(group, in: game.context)?.tiles ?? group
            draft.append(DraftMeld(id: newDraftID(), tiles: tiles))
        }
        emit([.placed])
    }

    /// İpucu: botun bu durumda yapacağı hamleyi taslağa yerleştirir (elden konan taşlar pirinç çerçeveli görünür).
    /// Oyuncu "Tamam" ile onaylar ya da "Geri al" ile vazgeçer. Hamle yoksa çek/pas önerir.
    /// Çevrimiçi oyunda bir maçtaki ipucu hakkı (botlara karşı sınırsız).
    static let onlineHintLimit = 3
    /// Bu maçta kullanılan ipucu (yalnızca masaya taş koyan ipuçları sayılır).
    private(set) var hintsUsed = 0
    /// Kalan ipucu; botlara karşı nil (sınırsız).
    var hintsLeft: Int? { isOnline ? max(0, Self.onlineHintLimit - hintsUsed) : nil }

    func showHint() {
        guard isMyTurn else { return }
        if hintsLeft == 0 {
            message = "Bu oyunda ipucu hakkın bitti."
            emit([.error])
            return
        }
        if draftChanged { undoDraft() }
        var trial = game
        do {
            try KastetBot.playTurn(&trial)
        } catch {
            message = "Şu an bir ipucu bulunamadı."
            emit([.error])
            return
        }
        let remaining = Set(trial.players[Self.human].hand.map(\.id))
        let played = me.hand.filter { !remaining.contains($0.id) }
        guard !played.isEmpty else {
            message = game.canPass ? "Açabileceğin bir hamle yok — pas geç." : "Açabileceğin bir hamle yok — ortadan çek."
            emit([.myTurn])
            return
        }
        if isOnline { hintsUsed += 1 }
        for tile in played { takeFromRack(tile.id) }
        draft = trial.table.map { DraftMeld(id: newDraftID(), tiles: $0.tiles) }
        draftPairs = trial.pairs.dropFirst(game.pairs.count).map { DraftMeld(id: newDraftID(), tiles: $0.tiles) }
        movedTableTiles = true
        let left = hintsLeft.map { " Kalan ipucu: \($0)." } ?? ""
        message = "İpucu masada: \(played.count) taş. \"Tamam\" ile onayla ya da \"Geri al\".\(left)"
        emit([.placed])
    }

    // MARK: - Taslak düzenleme (sürükle-bırak)

    /// Istakadaki taşı masadaki bir pere ya da yeni bir pere koyar (`meldID` nil: yeni per).
    func placeHandTile(_ id: Int, inMeld meldID: Int?) {
        guard isMyTurn, let tile = tile(id), placedFromHand[id] == nil else { return }
        if meldID == nil, draft.count >= KastetGame.seriesAreas {
            message = "26 seri alanının hepsi dolu; yeni seri açılamaz."
            emit([.error])
            return
        }
        takeFromRack(id)
        insert(tile, into: meldID)
        emit([.placed])
    }

    /// Masadaki bir taşı başka bir pere ya da yeni bir pere taşır.
    func moveTableTile(_ id: Int, toMeld meldID: Int?) {
        guard isMyTurn, let source = draft.firstIndex(where: { $0.tiles.contains { $0.id == id } }) else { return }
        let sourceID = draft[source].id
        if meldID == sourceID { return }
        if meldID == nil, draft.count >= KastetGame.seriesAreas, draft[source].tiles.count > 1 {
            message = "26 seri alanının hepsi dolu; yeni seri açılamaz."
            emit([.error])
            return
        }
        let tile = draft[source].tiles.first { $0.id == id }!
        detach(id, fromMeldAt: source)
        insert(tile, into: meldID)
        movedTableTiles = true
        emit([.placed])
    }

    /// Bu turda masaya konmuş bir el taşını ıstakaya geri alır.
    func returnToRack(_ id: Int, slot: Int?) {
        guard isMyTurn else { return }
        guard placedFromHand[id] != nil else {
            message = "Masadaki taşlar herkesin; ele geri alınamaz."
            emit([.error])
            return
        }
        if let index = draft.firstIndex(where: { $0.tiles.contains { $0.id == id } }) {
            detach(id, fromMeldAt: index)
        }
        draftPairs = draftPairs.compactMap { pair in
            var pair = pair
            pair.tiles.removeAll { $0.id == id }
            return pair.tiles.isEmpty ? nil : pair
        }
        let original = placedFromHand.removeValue(forKey: id) ?? nil
        if let target = slot ?? original {
            let other = slots[target]
            slots[target] = id
            if let other, let free = slots.lastIndex(where: { $0 == nil }) { slots[free] = other }
        }
        syncSlots()
        emit([.placed])
    }

    /// Istakadaki iki taşı (ya da bir taşı ve boş bir yuvayı) yer değiştirir.
    func move(tileID: Int, to slot: Int) {
        guard let from = slots.firstIndex(of: tileID), from != slot else { return }
        slots.swapAt(from, slot)
        emit([.placed])
    }

    /// Elden çift alanına yeni çift koyar (yalnızca seri alanlarının hepsi doluyken).
    func placeHandTileInPairs(_ id: Int, pairID: Int?) {
        guard isMyTurn, let tile = tile(id), placedFromHand[id] == nil else { return }
        guard pairsAllowed else {
            message = "Çift açmak için 26 seri alanının hepsi dolu olmalı."
            emit([.error])
            return
        }
        takeFromRack(id)
        if let pairID, let index = draftPairs.firstIndex(where: { $0.id == pairID }), draftPairs[index].tiles.count < 2 {
            draftPairs[index].tiles.append(tile)
        } else {
            draftPairs.append(DraftMeld(id: newDraftID(), tiles: [tile]))
        }
        emit([.placed])
    }

    /// Bu turda elden konmuş taş mı (ıstakaya geri alınabilir)?
    func isPlacedThisTurn(_ id: Int) -> Bool { placedFromHand[id] != nil }

    /// Taşı perden çıkarır. Serinin ortasından çıkan taş seriyi ikiye böler
    /// (1-2-3-4-5-6-7'den 5 → 1-2-3-4 ve 6-7); aynı sayılı kümeler ve uçtan alınan taşlar bölmez.
    private func detach(_ id: Int, fromMeldAt index: Int) {
        let tiles = draft[index].tiles
        guard let position = tiles.firstIndex(where: { $0.id == id }) else { return }
        let left = Array(tiles[..<position])
        let right = Array(tiles[(position + 1)...])
        let isRun = Meld.best(tiles, in: game.context)?.kind == .run
        if isRun, !left.isEmpty, !right.isEmpty, draft.count < KastetGame.seriesAreas {
            draft[index].tiles = left
            draft.insert(DraftMeld(id: newDraftID(), tiles: right), at: index + 1)
            return
        }
        var rest = left + right
        if let arranged = Meld.arrange(rest, in: game.context) { rest = arranged.tiles }
        if rest.isEmpty {
            draft.remove(at: index)
        } else {
            draft[index].tiles = rest
        }
    }

    private func insert(_ tile: Tile, into meldID: Int?) {
        if let meldID, let index = draft.firstIndex(where: { $0.id == meldID }) {
            var tiles = draft[index].tiles + [tile]
            if let arranged = Meld.arrange(tiles, in: game.context) { tiles = arranged.tiles }
            draft[index].tiles = tiles
        } else {
            draft.append(DraftMeld(id: newDraftID(), tiles: [tile]))
        }
    }

    private func takeFromRack(_ id: Int) {
        let slot = slots.firstIndex(of: id)
        placedFromHand[id] = slot
        if let slot { slots[slot] = nil }
    }

    private func newDraftID() -> Int {
        defer { nextDraftID += 1 }
        return nextDraftID
    }

    private func resetDraft() {
        draft = game.table.map { DraftMeld(id: newDraftID(), tiles: $0.tiles) }
        draftPairs = []
        placedFromHand = [:]
        movedTableTiles = false
    }

    // MARK: - Istaka düzeni

    /// Eldeki en iyi seri/grupları boşluklarla ayırarak dizer, kalanları renge göre sıralar.
    func arrangeBySets() {
        let tiles = rackTiles
        let best = MeldFinder.bestSets(in: tiles, context: game.context, keep: 0)
        let used = Set(best.melds.flatMap { $0 }.map(\.id))
        layout(groups: best.melds, rest: tiles.filter { !used.contains($0.id) }.sorted(by: tileOrder))
    }

    /// Çiftleri yan yana dizer.
    func arrangeByPairs() {
        let tiles = rackTiles
        let pairs = MeldFinder.pairs(in: tiles, context: game.context)
        let used = Set(pairs.flatMap { $0 }.map(\.id))
        layout(groups: pairs, rest: tiles.filter { !used.contains($0.id) }.sorted(by: tileOrder))
    }

    private func layout(groups: [[Tile]], rest: [Tile]) {
        var result: [Int?] = Array(repeating: nil, count: slots.count)
        var index = 0
        func place(_ group: [Tile]) {
            let row = index / Self.slotsPerRow
            let col = index % Self.slotsPerRow
            // Grup satıra sığmıyorsa alt satıra geç.
            if col + group.count > Self.slotsPerRow, row + 1 < Self.rowCount {
                index = (row + 1) * Self.slotsPerRow
            }
            for tile in group where index < result.count {
                result[index] = tile.id
                index += 1
            }
            index += 1 // gruplar arasında boşluk
        }
        for group in groups { place(group) }
        for tile in rest {
            if let free = (index..<result.count).first(where: { result[$0] == nil }) ?? result.firstIndex(where: { $0 == nil }) {
                result[free] = tile.id
                index = free + 1
            }
        }
        slots = result
    }

    private func tileOrder(_ a: Tile, _ b: Tile) -> Bool {
        func key(_ t: Tile) -> (Int, Int) {
            switch game.context.resolve(t) {
            case .wild: return (9, 0)
            case let .fixed(c, v): return (c.rawValue, v)
            }
        }
        return key(a) < key(b)
    }

    private func swapIntoSlot(_ id: Int, _ slot: Int) {
        guard let from = slots.firstIndex(of: id), from != slot else { return }
        slots.swapAt(from, slot)
    }

    /// Eldeki değişikliği yuvalara yansıtır: gidenleri boşaltır, yenileri en sağdaki boş yuvaya koyar.
    private func syncSlots() {
        let ids = Set(rackTiles.map(\.id))
        for index in slots.indices where slots[index].map({ !ids.contains($0) }) == true {
            slots[index] = nil
        }
        let placed = Set(slots.compactMap { $0 })
        for tile in rackTiles where !placed.contains(tile.id) {
            if let free = slots.lastIndex(where: { $0 == nil }) { slots[free] = tile.id }
        }
    }

    // MARK: - El akışı

    private func prepareHand() {
        resetDraft()
        syncSlots()
        if options.autoArrange {
            arrangeBySets()
        } else {
            layout(groups: [], rest: me.hand)
        }
    }

    private func startHand() {
        prepareHand()
        runBots()
        if isMyTurn { emit([.myTurn]) } else { save() }
    }

    /// Masadan çıkarken bot turlarını durdurur.
    func stop() {
        botTask?.cancel()
        online?.disconnect()
    }

    /// Bu el oyunun son eli mi?
    var isLastHand: Bool { handNumber >= handCount }

    /// Oyun bitti mi (son el oynandı)?
    var isGameOver: Bool { isLastHand && outcome != nil }

    /// Bu el dahil toplam puanlar.
    var runningTotals: [Int] {
        guard let outcome else { return totals }
        return zip(totals, outcome.scores).map(+)
    }

    var standings: [KastetStanding] {
        let scores = runningTotals
        if isPaired { return KastetStanding.ordered(KastetTeams.totals(scores)) }
        guard isRanked, let state = onlineState else { return KastetStanding.ordered(scores) }
        if let official = matchResult?.seatPlaces {
            return KastetStanding.ordered(scores, official: official)
        }
        // Geçici olarak botun devraldığı oyuncu sıralamada kalır.
        let bots = Set(state.isBot.indices.filter { state.isBot[$0] && !state.away[$0] })
        // Tek insanlı alıştırmada, yerel oyundaki gibi tüm masa yarışır.
        if scores.count - bots.count <= 1 { return KastetStanding.ordered(scores) }
        return KastetStanding.ordered(scores, bots: bots)
    }

    /// Başlık ve sonuç listesi aynı birincileri gösterir.
    var leaders: [Int] {
        if isPaired { return KastetTeams.leaders(runningTotals) }
        return standings.filter { $0.place == 1 }.map(\.id)
    }

    func newHand() {
        if let online {
            online.send(.nextHand)
            return
        }
        botTask?.cancel()
        if let outcome {
            handHistory.append(outcome.scores)
            totals = zip(totals, outcome.scores).map(+)
        }
        handNumber += 1
        dealer = (dealer + 1) % 4
        game = KastetGame(deal: Deal.make(dealer: dealer, using: &rng))
        slots = Array(repeating: nil, count: slots.count)
        message = nil
        startHand()
    }

    private func fail(_ error: Error) {
        message = (error as? KastetError)?.turkish ?? "\(error)"
        emit([.error])
    }

    private func emit(_ newEvents: [TableEvent]) {
        guard !newEvents.isEmpty else { return }
        events = newEvents
        eventSerial += 1
        save()
    }

    // MARK: - Kayıt

    /// Oyunu kaydeder (her olaydan sonra). Turdaki yarım taslak kaydedilmez: masa son onaylı hâliyle,
    /// masaya konmuş el taşları ıstakadaki yerleriyle saklanır. Oyun bitince kayıt silinir.
    private func save() {
        guard online == nil else { return }
        guard !isGameOver else {
            SavedGame.clear()
            return
        }
        var rackSlots = slots
        for (id, slot) in placedFromHand {
            if let slot, rackSlots[slot] == nil { rackSlots[slot] = id }
        }
        SavedGame(game: game, slots: rackSlots, totals: totals, handNumber: handNumber, dealer: dealer, rng: rng).store()
    }

    /// Sıra botlardaysa her bot turunu kısa bir arayla oynatır.
    private func runBots() {
        guard online == nil else { return }
        botTask?.cancel()
        botTask = Task { [weak self] in
            while let self, !self.game.isOver, self.game.current != Self.human {
                try? await Task.sleep(for: self.options.botSpeed.delay)
                if Task.isCancelled { return }
                let before = self.game
                do {
                    try withAnimation(.snappy) {
                        try KastetBot.playTurn(&self.game, level: self.options.botLevel)
                        self.resetDraft()
                    }
                } catch {
                    self.message = "Bot hatası: \((error as? KastetError)?.turkish ?? "\(error)")"
                    return
                }
                var events = Self.botEvents(before: before, after: self.game)
                if !self.game.isOver && self.game.current == Self.human { events.append(.myTurn) }
                self.emit(events)
            }
        }
    }

    /// Bir botun turunu önceki ve sonraki durumu karşılaştırarak olaylara çevirir.
    private static func botEvents(before: KastetGame, after: KastetGame) -> [TableEvent] {
        let bot = before.current
        var events: [TableEvent] = []
        if after.pile.count < before.pile.count {
            events.append(.drew(player: bot, tile: nil, dragged: false))
        } else if after.consecutivePasses > before.consecutivePasses {
            events.append(.passed(player: bot))
        } else {
            events.append(.laid(player: bot))
        }
        if let outcome = after.outcome {
            events.append(.handEnded(winner: outcome.winner))
        }
        return events
    }
}

/// Kaydedilmiş oyun (UserDefaults'ta JSON).
struct SavedGame: Codable {
    var game: KastetGame
    var slots: [Int?]
    var totals: [Int]
    var handNumber: Int
    var dealer: Int
    var rng: SeededGenerator

    static func load() -> SavedGame? {
        guard let data = UserDefaults.standard.data(forKey: SettingsKey.savedGame) else { return nil }
        return try? JSONDecoder().decode(SavedGame.self, from: data)
    }

    static var exists: Bool { load() != nil }

    func store() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: SettingsKey.savedGame)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: SettingsKey.savedGame)
    }
}

/// Masada olan bir şey: animasyon, ses ve titreşim bunlara göre çalışır.
enum TableEvent: Equatable {
    /// `tile` biliniyorsa (oyuncunun kendi çektiği) yüzü görünür uçar.
    case drew(player: Int, tile: Tile?, dragged: Bool)
    case laid(player: Int)
    case passed(player: Int)
    case placed
    case myTurn
    case handEnded(winner: Int?)
    case error
}

extension KastetError {
    var turkish: String {
        switch self {
        case .gameOver: "El bitti."
        case .mustPlay: "Bu hamle şu an yapılamaz."
        case .handFull: "Elinde 22 taş var: artık çekemezsin. Per açabilir ya da pas geçebilirsin."
        case .cannotPass: "Pas yalnızca elinde 22 taş varken ya da ortada taş kalmadığında geçilir."
        case .nothingPlayed: "Masaya elinden en az bir taş koymalısın."
        case .tableTileRemoved: "Masadaki taşlar herkesin; ele geri alınamaz."
        case .unknownTile: "Bu taş elinde değil."
        case .invalidMeld: "Masada geçersiz bir per var: kırmızı çerçeveli perleri düzelt ya da \"Geri al\"."
        case .tooManyMelds: "Masada en fazla 26 seri olabilir."
        case .pairsNotAllowed: "Çift açmak için 26 seri alanının hepsi dolu olmalı."
        case .invalidPair: "Çift alanında geçersiz bir çift var."
        }
    }
}

/// Masa sohbetinde bir satır: yazılan mesaj ya da hazır tepki.
struct TableChatLine: Identifiable {
    let id = UUID()
    /// Koltuk (0 = ben).
    let seat: Int
    let name: String
    /// Gönderenin hesabı (şikayet ve susturma için); bot koltuğunda nil.
    let profileID: String?
    let text: String
    let isReaction: Bool
    let date = Date.now
}
