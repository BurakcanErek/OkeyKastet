/// Oyuncunun nasıl açtığı.
public enum OpenKind: Hashable, Sendable, Codable {
    case sets
    case pairs
}

/// Masadaki bir per.
public struct TableMeld: Hashable, Sendable, Identifiable {
    public let id: Int
    public internal(set) var tiles: [Tile]
    public internal(set) var faces: [Face]
    public let kind: MeldKind
    public let owner: Int
}

public struct PlayerState: Sendable {
    public internal(set) var hand: [Tile]
    public internal(set) var opened: OpenKind?
    /// Bu oyuncunun attığı taşlar; sonuncusu sağdaki oyuncunun alabileceği taştır.
    public internal(set) var discards: [Tile] = []
    public internal(set) var penalties: Int = 0
}

/// El sonucu.
public enum DealOutcome: Sendable, Equatable {
    /// Biri bitirdi; oyuncu sırasıyla puanlar (cezalar dahil).
    case finished(winner: Int, scores: [Int])
    /// Taşlar bitti ya da herkes çiftle açtı; yalnızca cezalar ve elde kalan okeyler yazılır.
    case abandoned(scores: [Int])

    public var scores: [Int] {
        switch self {
        case let .finished(_, scores), let .abandoned(scores): return scores
        }
    }
}

public enum MoveError: Error, Equatable, Sendable {
    case notYourTurn
    case wrongPhase
    case noDiscardToTake
    case tileNotInHand
    case invalidOpening(Opening.Result)
    case alreadyOpened
    case notOpened
    case invalidMeld
    case kindNotAllowed
    case cannotAddToMeld
    case mustUseTakenDiscard
    case mustKeepOneTile
}

/// Bir elin oyun durumu. Değer tipidir; her hamle durumu doğrular ve günceller.
public struct Game: Sendable {
    public enum Phase: Sendable, Equatable {
        /// Sıradaki oyuncu taş çekmeli.
        case draw
        /// Çekti; perleyebilir/işleyebilir, sonra atmalı.
        case play
        case over(DealOutcome)
    }

    public let context: OkeyContext
    public let indicatorTile: Tile
    public let rules: HouseRules
    public internal(set) var players: [PlayerState]
    public internal(set) var table: [TableMeld] = []
    public internal(set) var pile: [Tile]
    public internal(set) var current: Int
    public internal(set) var phase: Phase
    /// Yerden alınan ve bu turda kullanılması gereken taş.
    public internal(set) var mustUse: Tile?
    /// Bu turda açılışta 21 taşı birden indirme (101 aranmaz).
    var allAtOnceThisTurn = false
    private var nextMeldID = 0

    public init(deal: Deal, rules: HouseRules = HouseRules()) {
        context = deal.context
        indicatorTile = deal.indicatorTile
        self.rules = rules
        players = deal.hands.map { PlayerState(hand: $0, opened: nil) }
        pile = deal.pile
        current = deal.starter
        // Başlayan 22 taşla başlar: çekmeden doğrudan oynar.
        phase = .play
    }

    public var previousPlayer: Int { (current + Deal.playerCount - 1) % Deal.playerCount }

    /// Sıradaki oyuncunun alabileceği taş (soldaki oyuncunun son attığı).
    public var availableDiscard: Tile? { players[previousPlayer].discards.last }

    public var isOver: Bool { if case .over = phase { return true } else { return false } }

    // MARK: - Çekme

    public mutating func drawFromPile() throws(MoveError) {
        guard phase == .draw else { throw .wrongPhase }
        guard let tile = pile.popLast() else {
            endAbandoned()
            return
        }
        players[current].hand.append(tile)
        phase = .play
    }

    public mutating func takeDiscard() throws(MoveError) {
        guard phase == .draw else { throw .wrongPhase }
        guard let tile = players[previousPlayer].discards.popLast() else { throw .noDiscardToTake }
        players[current].hand.append(tile)
        mustUse = tile
        phase = .play
    }

    /// Yerden alınan taş kullanılamadıysa geri bırakılır; oyuncu yeniden çekme aşamasına döner.
    public mutating func returnTakenDiscard() throws(MoveError) {
        guard phase == .play, let tile = mustUse else { throw .wrongPhase }
        players[current].hand.removeAll { $0.id == tile.id }
        players[previousPlayer].discards.append(tile)
        mustUse = nil
        phase = .draw
    }

    // MARK: - Açma ve işleme

    /// Elden perler indirerek açar.
    public mutating func open(_ melds: [[Tile]]) throws(MoveError) {
        guard phase == .play else { throw .wrongPhase }
        guard players[current].opened == nil else { throw .alreadyOpened }
        let all = melds.flatMap { $0 }
        try requireInHand(all)
        if let mustUse, !all.contains(mustUse) { throw .mustUseTakenDiscard }
        guard players[current].hand.count - all.count >= 1 else { throw .mustKeepOneTile }

        var result = Opening.evaluate(melds, in: context)
        // 21 taşın hepsini (bir taş atmak üzere) seri/grupla indirmek 101 şartı aramaz.
        let allAtOnce = players[current].hand.count - all.count == 1
            && nobodyOpened && melds.allSatisfy { $0.count >= 3 }
        if case let .notEnoughPoints(points) = result, allAtOnce {
            result = .sets(points: points)
        }
        guard result.isValid else { throw .invalidOpening(result) }

        let kind: OpenKind
        if case .pairs = result { kind = .pairs } else { kind = .sets }
        for tiles in melds {
            let interpretation = kind == .pairs
                ? Meld.interpretations(of: tiles, in: context).first { $0.kind == .pair }!
                : Meld.interpretations(of: tiles, in: context).first { $0.kind != .pair }!
            place(tiles, interpretation)
        }
        players[current].opened = kind
        allAtOnceThisTurn = allAtOnce
        if mustUse.map(all.contains) == true { mustUse = nil }
        // Herkes çiftle açtıysa kimse bitiremez: el puansız biter.
        if players.allSatisfy({ $0.opened == .pairs }) { endAbandoned() }
    }

    /// Açtıktan sonra yeni per indirir.
    public mutating func lay(_ tiles: [Tile]) throws(MoveError) {
        guard phase == .play else { throw .wrongPhase }
        guard let opened = players[current].opened else { throw .notOpened }
        try requireInHand(tiles)
        guard players[current].hand.count - tiles.count >= 1 else { throw .mustKeepOneTile }
        let wanted: MeldKind? = opened == .pairs ? .pair : nil
        let options = Meld.interpretations(of: tiles, in: context)
        guard let interpretation = options.first(where: { wanted == nil ? $0.kind != .pair : $0.kind == wanted })
        else { throw options.isEmpty ? .invalidMeld : .kindNotAllowed }
        place(tiles, interpretation)
        if let mustUse, tiles.contains(mustUse) { self.mustUse = nil }
    }

    /// Masadaki bir pere taş işler.
    public mutating func add(_ tile: Tile, to meldID: Int) throws(MoveError) {
        guard phase == .play else { throw .wrongPhase }
        guard players[current].opened != nil else { throw .notOpened }
        try requireInHand([tile])
        guard players[current].hand.count >= 2 else { throw .mustKeepOneTile }
        guard let index = table.firstIndex(where: { $0.id == meldID }),
              let grown = extended(table[index], with: tile) else { throw .cannotAddToMeld }
        table[index] = grown
        removeFromHand([tile])
        if mustUse == tile { mustUse = nil }
    }

    /// Taşın masadaki hangi perlere işlenebileceği.
    public func playableMelds(for tile: Tile) -> [Int] {
        table.filter { extended($0, with: tile) != nil }.map(\.id)
    }

    // MARK: - Atma

    public mutating func discard(_ tile: Tile) throws(MoveError) {
        guard phase == .play else { throw .wrongPhase }
        try requireInHand([tile])
        if mustUse != nil { throw .mustUseTakenDiscard }

        let finishing = players[current].hand.count == 1 && players[current].opened != nil
        if !finishing {
            if context.isOkey(tile) {
                players[current].penalties += Penalty.discardedOkey.points
            } else if !playableMelds(for: tile).isEmpty {
                players[current].penalties += Penalty.discardedPlayableTile.points
            }
        }
        removeFromHand([tile])
        players[current].discards.append(tile)

        if finishing {
            endFinished(lastTile: tile)
            return
        }
        allAtOnceThisTurn = false
        current = (current + 1) % Deal.playerCount
        phase = .draw
    }

    // MARK: - Yardımcılar

    private var nobodyOpened: Bool { players.allSatisfy { $0.opened == nil } }

    private func requireInHand(_ tiles: [Tile]) throws(MoveError) {
        let hand = Set(players[current].hand.map(\.id))
        let ids = tiles.map(\.id)
        guard Set(ids).count == ids.count, ids.allSatisfy(hand.contains) else { throw .tileNotInHand }
    }

    private mutating func removeFromHand(_ tiles: [Tile]) {
        let ids = Set(tiles.map(\.id))
        players[current].hand.removeAll { ids.contains($0.id) }
    }

    private mutating func place(_ tiles: [Tile], _ interpretation: MeldInterpretation) {
        table.append(TableMeld(id: nextMeldID, tiles: tiles, faces: interpretation.faces,
                               kind: interpretation.kind, owner: current))
        nextMeldID += 1
        removeFromHand(tiles)
    }

    /// Taş başa ya da sona eklenince per geçerli kalıyorsa yeni hali.
    private func extended(_ meld: TableMeld, with tile: Tile) -> TableMeld? {
        guard meld.kind != .pair else { return nil }
        // Masadaki okeyler yüzlerine sabitlenmiştir: mevcut yüzleri sabit taş gibi kullan.
        let fixedFaces = meld.faces.map { face -> Resolved in
            guard case let .number(c, v) = face else { return .wild }
            return .fixed(c, v)
        }
        let incoming = context.resolve(tile)
        for (candidate, tilesOrder) in [(fixedFaces + [incoming], meld.tiles + [tile]),
                                        ([incoming] + fixedFaces, [tile] + meld.tiles)] {
            if let result = Meld.interpret(candidate, okey: context.okey).first(where: { $0.kind == meld.kind }) {
                var copy = meld
                copy.tiles = tilesOrder
                copy.faces = result.faces
                return copy
            }
        }
        return nil
    }

    private mutating func endFinished(lastTile: Tile) {
        let winner = current
        let finish = Finish(withPairs: players[winner].opened == .pairs,
                            withOkeyDiscard: context.isOkey(lastTile),
                            allAtOnce: allAtOnceThisTurn)
        let scores = players.indices.map { index -> Int in
            let player = players[index]
            let base: Int
            if index == winner {
                base = Scoring.winnerScore(finish)
            } else {
                let state: LoserState
                switch player.opened {
                case nil: state = .notOpened
                case .sets: state = .openedWithSets(remaining: player.hand)
                case .pairs: state = .openedWithPairs(remaining: player.hand)
                }
                base = Scoring.loserScore(state, finish: finish, context: context, rules: rules)
            }
            return base + player.penalties
        }
        phase = .over(.finished(winner: winner, scores: scores))
    }

    private mutating func endAbandoned() {
        let scores = players.map { $0.penalties + Scoring.leftoverOkeyPenalty($0.hand, context: context) }
        phase = .over(.abandoned(scores: scores))
    }
}
