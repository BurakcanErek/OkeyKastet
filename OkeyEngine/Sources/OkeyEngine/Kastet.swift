/// Masadaki bir per. Kastet'te masa ortaktır: her per her oyuncunun kullanımındadır.
public struct TableMeld: Hashable, Sendable, Identifiable, Codable {
    public let id: Int
    /// Dizilmiş hali (seri küçükten büyüğe, okeyler boşluklarda).
    public let tiles: [Tile]
    /// Taşlarla aynı sırada her taşın temsil ettiği yüz.
    public let faces: [Face]
    public let kind: MeldKind
}

public struct KastetPlayer: Sendable, Codable {
    public internal(set) var hand: [Tile]
}

/// El sonucu.
public enum KastetOutcome: Sendable, Equatable, Codable {
    /// Biri bütün taşlarını yere açtı; oyuncu sırasıyla cezalar (bitiren −50).
    case finished(winner: Int, scores: [Int])
    /// Taşlar bitti ya da herkes art arda pas geçti; herkes elinde kalanı yazar.
    case abandoned(scores: [Int])

    public var scores: [Int] {
        switch self {
        case let .finished(_, scores), let .abandoned(scores): scores
        }
    }

    public var winner: Int? {
        if case let .finished(winner, _) = self { winner } else { nil }
    }
}

public enum KastetError: Error, Equatable, Sendable, Codable {
    case gameOver
    /// Yere açılabilecek taş varken çekilemez.
    case mustPlay
    /// Elde 22 taş var: çekilemez, açmak ya da pas geçmek gerekir.
    case handFull
    /// Pas yalnızca elde 22 taş varken ya da ortada taş kalmadığında geçilebilir.
    case cannotPass
    /// Turda elden hiç taş yere inmedi.
    case nothingPlayed
    /// Masadaki bir taş ele alınmaya ya da kaybolmaya çalışıldı.
    case tableTileRemoved
    /// Oyuncunun elinde olmayan bir taş kullanıldı (ya da aynı taş iki kez).
    case unknownTile
    /// Masadaki bir per geçersiz (sıra numarası).
    case invalidMeld(index: Int)
    /// 26 seri alanından fazlası kullanılamaz.
    case tooManyMelds
    /// Seri alanları dolmadan çift açılamaz.
    case pairsNotAllowed
    case invalidPair(index: Int)
}

/// Kastet'in bir eli (Docs/KASTET.md).
/// Kaydedilebilir (Codable): uygulama oyunu kapanışta saklayıp kaldığı yerden sürdürür.
public struct KastetGame: Sendable, Codable {
    public static let maxHand = 22
    public static let seriesAreas = 26
    public static let finishScore = -50
    public static let okeyPenalty = 25

    public let context: OkeyContext
    public let indicatorTile: Tile
    public internal(set) var dealer: Int
    public internal(set) var players: [KastetPlayer]
    public internal(set) var pile: [Tile]
    public internal(set) var table: [TableMeld] = []
    /// Çift alanı: taşları yer değiştiremez.
    public internal(set) var pairs: [TableMeld] = []
    public internal(set) var current: Int
    public internal(set) var outcome: KastetOutcome?
    /// Art arda geçilen pas sayısı; herkes pas geçerse el biter.
    public internal(set) var consecutivePasses = 0
    private var nextMeldID = 0

    public init(deal: Deal) {
        context = deal.context
        indicatorTile = deal.indicatorTile
        dealer = deal.dealer
        players = deal.hands.map { KastetPlayer(hand: $0) }
        pile = deal.pile
        current = deal.starter
    }

    public var isOver: Bool { outcome != nil }

    /// Seri alanlarının hepsi dolu mu (çift açılabilir mi)?
    public var seriesAreasFull: Bool { table.count >= Self.seriesAreas }

    // MARK: - Durum soruları

    /// Oyuncunun yalnızca elindeki taşlarla (masayı düzenlemeden) yapabileceği bir hamle var mı:
    /// elinden yeni bir per, masadaki bir pere eklenebilecek bir taş ya da (alanlar doluysa) bir çift.
    public func hasSimplePlay(_ player: Int) -> Bool {
        let hand = players[player].hand
        if !seriesAreasFull, !MeldFinder.bestSets(in: hand, context: context, keep: 0, nodeLimit: 1).melds.isEmpty { return true }
        for tile in hand {
            for meld in table where Meld.arrange(meld.tiles + [tile], in: context) != nil { return true }
        }
        if seriesAreasFull, MeldFinder.pairs(in: hand, context: context).contains(where: { !$0.allSatisfy(context.isOkey) }) {
            return true
        }
        return false
    }

    /// Sıradaki oyuncu taş çekebilir mi?
    public var canDraw: Bool {
        !isOver && !pile.isEmpty && players[current].hand.count < Self.maxHand && !hasSimplePlay(current)
    }

    /// Sıradaki oyuncu pas geçebilir mi?
    public var canPass: Bool {
        !isOver && (players[current].hand.count >= Self.maxHand || pile.isEmpty) && !hasSimplePlay(current)
    }

    // MARK: - Hamleler

    /// Ortadan taş çeker; sıra kendiliğinden geçer. Ortada taş yoksa el biter.
    public mutating func draw() throws(KastetError) {
        guard !isOver else { throw .gameOver }
        guard players[current].hand.count < Self.maxHand else { throw .handFull }
        guard !hasSimplePlay(current) else { throw .mustPlay }
        // Ortada taş kalmadıysa çekmek pas sayılır; herkes art arda pas geçince el biter.
        guard let tile = pile.popLast() else {
            try pass()
            return
        }
        players[current].hand.append(tile)
        consecutivePasses = 0
        advance()
    }

    /// 22 taşı olan (ya da ortada taş kalmadığında) açamayan oyuncu pas geçer.
    public mutating func pass() throws(KastetError) {
        guard !isOver else { throw .gameOver }
        guard players[current].hand.count >= Self.maxHand || pile.isEmpty else { throw .cannotPass }
        guard !hasSimplePlay(current) else { throw .mustPlay }
        consecutivePasses += 1
        if consecutivePasses >= Deal.playerCount {
            endAbandoned()
            return
        }
        advance()
    }

    /// Turu bitirir: masanın yeni hali (her per sırası önemsiz bir taş kümesi) ve çift alanına yeni çiftler.
    /// Masadaki bütün taşlar masada kalmalı, elden en az bir taş inmeli, her per geçerli olmalı.
    public mutating func play(table newTable: [[Tile]], newPairs: [[Tile]] = []) throws(KastetError) {
        guard !isOver else { throw .gameOver }
        let hand = players[current].hand
        let handIDs = Set(hand.map(\.id))
        let oldTableIDs = Set(table.flatMap(\.tiles).map(\.id))
        let placed = newTable.flatMap { $0 } + newPairs.flatMap { $0 }
        let placedIDs = placed.map(\.id)
        guard Set(placedIDs).count == placedIDs.count else { throw .unknownTile }
        let placedSet = Set(placedIDs)
        guard oldTableIDs.isSubset(of: Set(newTable.flatMap { $0 }.map(\.id))) else { throw .tableTileRemoved }
        let fromHand = placedSet.subtracting(oldTableIDs)
        guard fromHand.isSubset(of: handIDs) else { throw .unknownTile }
        guard !fromHand.isEmpty else { throw .nothingPlayed }
        guard newTable.count <= Self.seriesAreas else { throw .tooManyMelds }

        var arranged: [TableMeld] = []
        for (index, tiles) in newTable.enumerated() {
            guard let result = Meld.arrange(tiles, in: context) else { throw .invalidMeld(index: index) }
            arranged.append(makeMeld(result))
        }
        var addedPairs: [TableMeld] = []
        if !newPairs.isEmpty {
            guard newTable.count >= Self.seriesAreas else { throw .pairsNotAllowed }
            for (index, tiles) in newPairs.enumerated() {
                guard let result = Meld.arrange(tiles, in: context, allowPair: true), result.interpretation.kind == .pair
                else { throw .invalidPair(index: index) }
                addedPairs.append(makeMeld(result))
            }
        }

        table = arranged
        pairs += addedPairs
        players[current].hand.removeAll { fromHand.contains($0.id) }
        consecutivePasses = 0
        if players[current].hand.isEmpty {
            endFinished(winner: current)
        } else {
            advance()
        }
    }

    // MARK: - Puan

    /// Elde kalan taşın cezası: sayısı; okey ve sahte okey 25.
    public func penalty(of tile: Tile) -> Int {
        if context.isOkey(tile) || tile.face == .falseJoker { return Self.okeyPenalty }
        if case let .number(_, value) = tile.face { return value }
        return 0
    }

    public func handPenalty(_ player: Int) -> Int {
        players[player].hand.reduce(0) { $0 + penalty(of: $1) }
    }

    // MARK: - İç işler

    private mutating func makeMeld(_ result: (tiles: [Tile], interpretation: MeldInterpretation)) -> TableMeld {
        defer { nextMeldID += 1 }
        return TableMeld(id: nextMeldID, tiles: result.tiles, faces: result.interpretation.faces,
                         kind: result.interpretation.kind)
    }

    private mutating func advance() {
        current = (current + 1) % Deal.playerCount
    }

    private mutating func endFinished(winner: Int) {
        let scores = players.indices.map { $0 == winner ? Self.finishScore : handPenalty($0) }
        outcome = .finished(winner: winner, scores: scores)
    }

    private mutating func endAbandoned() {
        outcome = .abandoned(scores: players.indices.map(handPenalty))
    }
}
