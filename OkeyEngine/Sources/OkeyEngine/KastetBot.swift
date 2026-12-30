/// Kastet botu. Turunda sırayla:
/// 1. elindeki en değerli seri/grupları yere açar,
/// 2. kalan taşları masadaki perlerin uçlarına/gruplarına işler,
/// 3. masadaki perlerin "fazla" taşlarını (uzun serilerin uçları, dörtlü grupların bir taşı)
///    kendi taşlarıyla birleştirip yeni perler kurar, sonra yine işler,
/// 4. seri alanları doluysa çiftlerini açar.
/// Hiç taş indiremezse çeker; çekemiyorsa pas geçer.
///
/// Kolay kendi perini açamazsa işler. Orta açar ve işler, son 24 taşta
/// hamlesiz kaldığında masayı da kullanır. Zor bunu her tur deneyebilir.
public enum KastetBotLevel: String, CaseIterable, Sendable, Codable {
    case easy, medium, hard
}

public enum KastetBot {
    public static func playTurn(_ game: inout KastetGame, level: KastetBotLevel = .hard) throws(KastetError) {
        let context = game.context
        let player = game.current
        var hand = game.players[player].hand
        var table = game.table.map(\.tiles)
        let startCount = hand.count

        layOwnMelds(&hand, &table, context)
        // Kolay bot yalnızca kendi perini açamadığında masaya işler.
        if level != .easy || hand.count == startCount { extend(&hand, &table, context) }
        let borrowLimit: Int
        switch level {
        case .hard: borrowLimit = 6
        case .medium where game.pile.count <= 24 && hand.count == startCount: borrowLimit = 2
        default: borrowLimit = 0
        }
        if borrowLimit > 0, borrow(&hand, &table, context, limit: borrowLimit) {
            extend(&hand, &table, context)
        }

        var newPairs: [[Tile]] = []
        if table.count >= KastetGame.seriesAreas {
            for pair in MeldFinder.pairs(in: hand, context: context) where !pair.allSatisfy(context.isOkey) {
                newPairs.append(pair)
                remove(pair, from: &hand)
            }
        }

        if hand.count < startCount {
            try game.play(table: table, newPairs: newPairs)
        } else if game.canDraw {
            try game.draw()
        } else {
            try game.pass()
        }
    }

    /// Elden en değerli per kombinasyonunu açar (26 alan sınırına kadar).
    static func layOwnMelds(_ hand: inout [Tile], _ table: inout [[Tile]], _ context: OkeyContext) {
        let room = KastetGame.seriesAreas - table.count
        guard room > 0 else { return }
        let best = MeldFinder.bestSets(in: hand, context: context, keep: 0, nodeLimit: 20_000)
        for meld in best.melds.prefix(room) {
            table.append(meld)
            remove(meld, from: &hand)
        }
    }

    /// Elde kalan taşları masadaki perlere ekler; eklenecek taş kalmayana dek sürer.
    static func extend(_ hand: inout [Tile], _ table: inout [[Tile]], _ context: OkeyContext) {
        var changed = true
        while changed {
            changed = false
            // Okeyleri en sona sakla: önce gerçek taşlar işlensin.
            for tile in hand.sorted(by: { !context.isOkey($0) && context.isOkey($1) }) {
                guard let index = table.indices.first(where: { Meld.arrange(table[$0] + [tile], in: context) != nil })
                else { continue }
                table[index] = Meld.arrange(table[index] + [tile], in: context)!.tiles
                remove([tile], from: &hand)
                changed = true
            }
        }
    }

    /// Masadaki perlerden, per bozulmadan alınabilecek taşları elle birleştirip yeni perler kurar.
    /// Kurulan her yeni perde en az bir el taşı bulunur. Bir şey kurduysa true.
    static func borrow(_ hand: inout [Tile], _ table: inout [[Tile]], _ context: OkeyContext, limit: Int) -> Bool {
        var built = false
        for _ in 0..<limit {
            guard table.count < KastetGame.seriesAreas, !hand.isEmpty else { break }
            var seen = Set<Int>()
            let spares = spareTiles(table, context).map(\.tile).filter { seen.insert($0.id).inserted }.prefix(14)
            guard !spares.isEmpty else { break }
            guard let meld = findBorrowMeld(hand: hand, spares: Array(spares), table: table, context) else { break }
            let handIDs = Set(hand.map(\.id))
            table = removing(meld.filter { !handIDs.contains($0.id) }, from: table, context)!
            table.append(Meld.arrange(meld, in: context)!.tiles)
            remove(meld, from: &hand)
            built = true // masa değişti: fazla taşlar bir sonraki turda yeniden hesaplanır
        }
        return built
    }

    /// Elden 1–2 taş ile masadan 1–3 fazla taşı birleştiren, masayı bozmayan ilk peri bulur.
    /// Önce elden daha çok taş kullanan kombinasyonlar denenir.
    static func findBorrowMeld(hand: [Tile], spares: [Tile], table: [[Tile]], _ context: OkeyContext) -> [Tile]? {
        func valid(_ tiles: [Tile], borrowed: [Tile]) -> Bool {
            Meld.arrange(tiles, in: context) != nil && removing(borrowed, from: table, context) != nil
        }
        let handPairs = hand.indices.flatMap { i in hand.indices.filter { $0 > i }.map { [hand[i], hand[$0]] } }
        let spareSets = { (size: Int) -> [[Tile]] in combinations(spares, size) }
        for (fromHand, fromTable) in [(2, 1), (1, 2), (2, 2), (1, 3)] {
            let handSets = fromHand == 1 ? hand.map { [$0] } : handPairs
            for borrowed in spareSets(fromTable) {
                for own in handSets where valid(own + borrowed, borrowed: borrowed) {
                    return own + borrowed
                }
            }
        }
        return nil
    }

    static func combinations(_ items: [Tile], _ size: Int) -> [[Tile]] {
        guard size > 0 else { return [[]] }
        guard items.count >= size else { return [] }
        var result: [[Tile]] = []
        for (index, item) in items.enumerated() {
            for rest in combinations(Array(items[(index + 1)...]), size - 1) { result.append([item] + rest) }
        }
        return result
    }

    /// Masadan alınabilecek taşlar: 4+ taşlı serilerin uçları, dörtlü grupların her taşı.
    static func spareTiles(_ table: [[Tile]], _ context: OkeyContext) -> [(tile: Tile, meld: Int)] {
        var spares: [(Tile, Int)] = []
        for (index, meld) in table.enumerated() where meld.count >= 4 {
            if Meld.arrange(meld, in: context)?.interpretation.kind == .group {
                for tile in meld { spares.append((tile, index)) }
                continue
            }
            // Seri: her iki uçtan, geride en az 3 taş kalacak kadar.
            for k in 1...(meld.count - 3) {
                if Meld.arrange(Array(meld.dropFirst(k)), in: context) != nil { spares.append((meld[k - 1], index)) }
                if Meld.arrange(Array(meld.dropLast(k)), in: context) != nil { spares.append((meld[meld.count - k], index)) }
            }
        }
        return spares
    }

    /// Taşları masadan çıkarır; etkilenen her per geçerli kalıyorsa yeni masa, kalmıyorsa nil.
    static func removing(_ tiles: [Tile], from table: [[Tile]], _ context: OkeyContext) -> [[Tile]]? {
        let ids = Set(tiles.map(\.id))
        var result: [[Tile]] = []
        for meld in table {
            let kept = meld.filter { !ids.contains($0.id) }
            if kept.count == meld.count {
                result.append(meld)
            } else {
                guard let arranged = Meld.arrange(kept, in: context) else { return nil }
                result.append(arranged.tiles)
            }
        }
        return result
    }

    static func remove(_ tiles: [Tile], from hand: inout [Tile]) {
        let ids = Set(tiles.map(\.id))
        hand.removeAll { ids.contains($0.id) }
    }
}
