/// Basit bot: açabiliyorsa açar, işleyebildiğini işler, en işe yaramaz taşı atar.
/// Seviyeler sonraki aşamada bu temel üzerine gelecek.
public enum Bot {
    /// Sıradaki oyuncu için bir turu baştan sona oynar.
    public static func playTurn(_ game: inout Game) throws(MoveError) {
        if game.phase == .draw { try draw(&game) }
        guard game.phase == .play else { return }

        try meld(&game)
        if game.mustUse != nil {
            // Alınan taş beklendiği gibi kullanılamadı: geri bırak, ortadan çek.
            try game.returnTakenDiscard()
            try draw(&game, allowDiscard: false)
            guard game.phase == .play else { return }
            try meld(&game)
        }
        guard game.phase == .play else { return }
        try game.discard(chooseDiscard(game))
    }

    // MARK: - Çekme

    static func draw(_ game: inout Game, allowDiscard: Bool = true) throws(MoveError) {
        if allowDiscard, let tile = game.availableDiscard, wouldUse(tile, game) {
            try game.takeDiscard()
        } else {
            try game.drawFromPile()
        }
    }

    static func wouldUse(_ tile: Tile, _ game: Game) -> Bool {
        let me = game.players[game.current]
        let hand = me.hand + [tile]
        switch me.opened {
        case nil:
            let without = MeldFinder.bestSets(in: me.hand, context: game.context, keep: 0).value
            let with = MeldFinder.bestSets(in: hand, context: game.context)
            return without < Opening.requiredPoints && with.value >= Opening.requiredPoints
                && with.melds.contains { $0.contains(tile) }
        case .sets:
            if !game.playableMelds(for: tile).isEmpty { return true }
            return MeldFinder.bestSets(in: hand, context: game.context).melds.contains { $0.contains(tile) }
        case .pairs:
            if !game.playableMelds(for: tile).isEmpty { return true }
            return MeldFinder.pairs(in: hand, context: game.context).contains { $0.contains(tile) && !$0.allSatisfy(game.context.isOkey) }
        }
    }

    // MARK: - Per

    static func meld(_ game: inout Game) throws(MoveError) {
        let context = game.context
        var me: PlayerState { game.players[game.current] }

        if me.opened == nil {
            let sets = MeldFinder.bestSets(in: me.hand, context: context)
            if sets.value >= Opening.requiredPoints, mustUseOK(sets.melds, game) {
                try game.open(sets.melds)
            } else {
                var pairs = MeldFinder.pairs(in: me.hand, context: context)
                while pairs.count * 2 > me.hand.count - 1 { pairs.removeLast() }
                if pairs.count >= Opening.requiredPairs, mustUseOK(pairs, game) {
                    try game.open(pairs)
                }
            }
        } else if me.opened == .sets {
            let sets = MeldFinder.bestSets(in: me.hand, context: context)
            for tiles in sets.melds { try game.lay(tiles) }
        } else {
            var pairs = MeldFinder.pairs(in: me.hand, context: context)
            while pairs.count * 2 > me.hand.count - 1 { pairs.removeLast() }
            for tiles in pairs { try game.lay(tiles) }
        }
        guard game.isOver == false, me.opened != nil else { return }

        // Masaya işlenebilen taşları işle (okey en son tercih: elde dursun, ama ceza riskini azaltır).
        var changed = true
        while changed && me.hand.count >= 2 {
            changed = false
            for tile in me.hand.sorted(by: { context.isOkey($0) == false && context.isOkey($1) }) {
                guard me.hand.count >= 2, let target = game.playableMelds(for: tile).first else { continue }
                try game.add(tile, to: target)
                changed = true
            }
        }
    }

    static func mustUseOK(_ melds: [[Tile]], _ game: Game) -> Bool {
        guard let tile = game.mustUse else { return true }
        return melds.contains { $0.contains(tile) }
    }

    // MARK: - Atma

    static func chooseDiscard(_ game: Game) -> Tile {
        let me = game.players[game.current]
        let context = game.context
        if me.hand.count == 1 { return me.hand[0] }

        // Açmadıysa per adaylarını korumak için elin en iyi kombinasyonundaki taşları sakla.
        let protected = Set(MeldFinder.bestSets(in: me.hand, context: context, keep: 0, nodeLimit: 5_000)
            .melds.flatMap { $0 }.map(\.id))

        func cost(_ tile: Tile) -> Double {
            if context.isOkey(tile) { return 10_000 }
            var cost = 0.0
            if !game.playableMelds(for: tile).isEmpty { cost += 1_000 }
            if protected.contains(tile.id) { cost += 100 }
            if case let .fixed(color, value) = context.resolve(tile) {
                for other in me.hand where other.id != tile.id {
                    switch context.resolve(other) {
                    case .wild: break
                    case let .fixed(c, v):
                        if c == color && abs(v - value) <= 2 && v != value { cost += 3 }
                        if v == value && c != color { cost += 3 }
                        if v == value && c == color { cost += me.opened == .pairs ? 6 : 1 }
                    }
                }
                // Elde kalırsa ceza yazan yüksek taşları atmayı tercih et.
                cost -= Double(value) * 0.1
            }
            return cost
        }
        return me.hand.min { cost($0) < cost($1) }!
    }
}
