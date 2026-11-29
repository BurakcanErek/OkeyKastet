import SwiftUI

/// Tek oyunculu masa: oyuncu (0) üç bota karşı. Motoru sarar, ıstaka düzenini ve bot zamanlamasını tutar.
@MainActor @Observable
final class GameModel {
    static let human = 0
    static let slotsPerRow = 15
    static let rowCount = 2

    private(set) var game: Game
    /// Istaka yuvaları (2 sıra × 15). Değer taş kimliği; boş yuva nil.
    var slots: [Int?]
    /// Seçili taş (atmak ya da masaya işlemek için).
    var selected: Int?
    /// Kullanıcıya gösterilen son uyarı.
    var message: String?
    /// Önceki ellerin toplam puanları.
    private(set) var totals = [0, 0, 0, 0]
    private(set) var handNumber = 1
    private var botTask: Task<Void, Never>?
    private var dealer: Int
    /// Dağıtım üreteci. Geliştirme sürümünde `-seed 42` başlatma ayarıyla sabitlenebilir.
    private var rng: SeededGenerator

    let names: [String]
    let options: GameOptions

    init(options: GameOptions = .current()) {
        self.options = options
        names = [options.displayName, "Bot 1", "Bot 2", "Bot 3"]
        var rng = SeededGenerator(seed: Self.launchSeed ?? UInt64.random(in: 0...UInt64.max))
        let firstDealer = Int.random(in: 0..<4, using: &rng)
        dealer = firstDealer
        game = Game(deal: Deal.make(dealer: firstDealer, using: &rng), rules: options.rules)
        self.rng = rng
        slots = Array(repeating: nil, count: Self.slotsPerRow * Self.rowCount)
        startHand()
    }

    private func startHand() {
        syncSlots()
        if options.autoArrange {
            arrangeBySets()
        } else {
            // Otomatik dizme kapalıysa taşlar ıstakaya geldiği sırayla soldan dizilir.
            layout(groups: [], rest: me.hand)
        }
        runBots()
    }

    /// Masadan çıkarken bot turlarını durdurur.
    func stop() {
        botTask?.cancel()
    }

    // MARK: - Oyun sonu

    /// Bu el oyunun son eli mi?
    var isLastHand: Bool { handNumber >= options.handCount }

    /// Oyun bitti mi (son el oynandı)?
    var isGameOver: Bool { isLastHand && outcome != nil }

    /// Bu el dahil toplam puanlar.
    var runningTotals: [Int] {
        guard let outcome else { return totals }
        return zip(totals, outcome.scores).map(+)
    }

    /// Toplamı en düşük olan(lar).
    var leaders: [Int] {
        let totals = runningTotals
        let best = totals.min() ?? 0
        return totals.indices.filter { totals[$0] == best }
    }

    // MARK: - Durum

    var me: PlayerState { game.players[Self.human] }
    var isMyTurn: Bool { game.current == Self.human && !game.isOver }
    var canDraw: Bool { isMyTurn && game.phase == .draw }
    var canPlay: Bool { isMyTurn && game.phase == .play }
    var outcome: DealOutcome? { if case let .over(o) = game.phase { o } else { nil } }

    func tile(_ id: Int) -> Tile? { me.hand.first { $0.id == id } }

    /// Istakada boşlukla ayrılmış taş grupları (yan yana dizilmiş taşlar bir per adayı).
    var rackGroups: [[Tile]] {
        var groups: [[Tile]] = []
        for row in 0..<Self.rowCount {
            var current: [Tile] = []
            for col in 0..<Self.slotsPerRow {
                if let id = slots[row * Self.slotsPerRow + col], let tile = tile(id) {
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

    /// Açılış için ıstakadaki geçerli seri/grupların toplamı (ekranda gösterilir).
    var rackSetPoints: Int {
        rackGroups.filter { $0.count >= 3 }
            .compactMap { Meld.interpretations(of: $0, in: game.context).first { $0.kind != .pair }?.value }
            .reduce(0, +)
    }

    var rackPairCount: Int {
        rackGroups.filter { $0.count == 2 && Meld.interpretations(of: $0, in: game.context).contains { $0.kind == .pair } }.count
    }

    private static var launchSeed: UInt64? {
        #if DEBUG
        let value = UserDefaults.standard.integer(forKey: "seed")
        return value > 0 ? UInt64(value) : nil
        #else
        return nil
        #endif
    }

    // MARK: - Oyuncu hamleleri

    /// Ortadan çeker; `slot` verilirse çekilen taş o yuvaya konur (sürükleyerek çekme).
    func drawFromPile(into slot: Int? = nil) {
        let before = Set(me.hand.map(\.id))
        perform { try $0.drawFromPile() }
        placeNewTile(notIn: before, at: slot)
    }

    /// Soldakinin attığı taşı alır; `slot` verilirse o yuvaya konur.
    func takeDiscard(into slot: Int? = nil) {
        let before = Set(me.hand.map(\.id))
        perform { try $0.takeDiscard() }
        placeNewTile(notIn: before, at: slot)
        if let id = game.mustUse?.id { selected = id }
    }

    private func placeNewTile(notIn before: Set<Int>, at slot: Int?) {
        guard let slot, let new = me.hand.first(where: { !before.contains($0.id) }) else { return }
        move(tileID: new.id, to: slot)
    }

    func returnTakenDiscard() { perform { try $0.returnTakenDiscard() } }

    /// Istakadaki geçerli perlerle el açar ya da (açtıysa) yeni per indirir.
    func layMelds() {
        let context = game.context
        let groups = rackGroups
        let sets = groups.filter { $0.count >= 3 && Meld.interpretations(of: $0, in: context).contains { $0.kind != .pair } }
        let pairs = groups.filter { $0.count == 2 && Meld.interpretations(of: $0, in: context).contains { $0.kind == .pair } }

        switch me.opened {
        case nil:
            let setResult = Opening.evaluate(sets, in: context)
            if !sets.isEmpty, setResult.isValid || pairs.count < Opening.requiredPairs {
                perform { try $0.open(sets) }
            } else if pairs.count >= Opening.requiredPairs {
                perform { try $0.open(pairs) }
            } else {
                message = "Açmak için yan yana dizilmiş perler en az 101 puan ya da 5 çift olmalı (şu an \(rackSetPoints) puan, \(rackPairCount) çift)."
            }
        case .sets:
            guard !sets.isEmpty else { message = "Indirilecek geçerli seri/grup yok."; return }
            for meld in sets { perform { try $0.lay(meld) } }
        case .pairs:
            guard !pairs.isEmpty else { message = "Indirilecek çift yok."; return }
            for meld in pairs { perform { try $0.lay(meld) } }
        }
    }

    /// Taşı masadaki pere işler (sürükleyip perin üstüne bırakınca ya da seçip pere dokununca).
    func add(tileID: Int?, to meldID: Int) {
        guard let id = tileID ?? selected, let tile = tile(id) else {
            message = "İşlemek için bir taşı perin üstüne sürükle ya da seçip pere dokun."
            return
        }
        perform { try $0.add(tile, to: meldID) }
        selected = nil
    }

    /// Taşı atar (sürükleyip atma alanına bırakınca ya da seçip atma alanına dokununca).
    func discard(tileID: Int?) {
        guard let id = tileID ?? selected, let tile = tile(id) else {
            message = "Atmak için bir taşı buraya sürükle."
            return
        }
        perform { try $0.discard(tile) }
        selected = nil
        runBots()
    }

    func toggleSelection(_ id: Int) {
        selected = selected == id ? nil : id
    }

    // MARK: - Istaka düzeni

    /// Taşı başka bir yuvaya taşır; yuva doluysa yer değiştirirler.
    func move(tileID: Int, to slot: Int) {
        guard let from = slots.firstIndex(of: tileID), from != slot else { return }
        slots.swapAt(from, slot)
    }

    /// Eldeki en iyi seri/grupları boşluklarla ayırarak dizer, kalanları renge göre sıralar.
    func arrangeBySets() {
        let best = MeldFinder.bestSets(in: me.hand, context: game.context, keep: 0)
        let used = Set(best.melds.flatMap { $0 }.map(\.id))
        let rest = me.hand.filter { !used.contains($0.id) }.sorted(by: tileOrder)
        layout(groups: best.melds, rest: rest)
    }

    /// Çiftleri yan yana dizer.
    func arrangeByPairs() {
        let pairs = MeldFinder.pairs(in: me.hand, context: game.context)
        let used = Set(pairs.flatMap { $0 }.map(\.id))
        let rest = me.hand.filter { !used.contains($0.id) }.sorted(by: tileOrder)
        layout(groups: pairs, rest: rest)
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

    /// Eldeki değişikliği yuvalara yansıtır: gidenleri boşaltır, yenileri ilk boş yuvaya koyar.
    private func syncSlots() {
        let ids = Set(me.hand.map(\.id))
        for index in slots.indices where slots[index].map({ !ids.contains($0) }) == true {
            slots[index] = nil
        }
        // Yeni gelen taş ıstakanın en sağındaki boş yuvaya konur; perlerin arasındaki
        // boşluklara girip grupları birleştirmesin.
        let placed = Set(slots.compactMap { $0 })
        for tile in me.hand where !placed.contains(tile.id) {
            if let free = slots.lastIndex(where: { $0 == nil }) { slots[free] = tile.id }
        }
        if let selected, !ids.contains(selected) { self.selected = nil }
    }

    // MARK: - El akışı

    func newHand() {
        botTask?.cancel()
        let outcome = self.outcome
        if let outcome { totals = zip(totals, outcome.scores).map(+) }
        handNumber += 1
        // Taşlar bitip el puansız kapandıysa aynı kişi yeniden dağıtır.
        if case .finished = outcome { dealer = (dealer + 1) % 4 }
        game = Game(deal: Deal.make(dealer: dealer, using: &rng), rules: options.rules)
        slots = Array(repeating: nil, count: slots.count)
        selected = nil
        message = nil
        startHand()
    }

    private func perform(_ move: (inout Game) throws -> Void) {
        do {
            try move(&game)
            message = nil
        } catch {
            message = (error as? MoveError)?.turkish ?? "\(error)"
        }
        syncSlots()
    }

    /// Sıra botlardaysa her bot turunu kısa bir arayla oynatır.
    private func runBots() {
        botTask?.cancel()
        botTask = Task { [weak self] in
            while let self, !self.game.isOver, self.game.current != Self.human {
                try? await Task.sleep(for: self.options.botSpeed.delay)
                if Task.isCancelled { return }
                do {
                    try Bot.playTurn(&self.game)
                } catch {
                    self.message = "Bot hatası: \((error as? MoveError)?.turkish ?? "\(error)")"
                    return
                }
                self.syncSlots()
            }
        }
    }
}

extension MoveError {
    var turkish: String {
        switch self {
        case .notYourTurn: "Sıra sende değil."
        case .wrongPhase: "Önce taş çekmelisin ya da şu an bunu yapamazsın."
        case .noDiscardToTake: "Alınacak taş yok."
        case .tileNotInHand: "Bu taş elinde değil."
        case let .invalidOpening(result):
            switch result {
            case let .notEnoughPoints(p): "Açmak için 101 puan gerekli; perlerin \(p) puan."
            case let .notEnoughPairs(n): "Çiftle açmak için 5 çift gerekli; \(n) çiftin var."
            case .mixedKinds: "Seri/grup ile çift aynı anda açılamaz."
            default: "Geçersiz per."
            }
        case .alreadyOpened: "Zaten açtın."
        case .notOpened: "Masaya taş işlemek için önce açmalısın."
        case .invalidMeld: "Bu taşlar geçerli bir per değil."
        case .kindNotAllowed: "Çiftle açan seri/grup, seri/grupla açan çift indiremez."
        case .cannotAddToMeld: "Bu taş o pere işlenemez."
        case .mustUseTakenDiscard: "Yerden aldığın taşı bu turda kullanmalısın (ya da geri bırak)."
        case .mustKeepOneTile: "Elinde atmak için en az bir taş kalmalı."
        }
    }
}
