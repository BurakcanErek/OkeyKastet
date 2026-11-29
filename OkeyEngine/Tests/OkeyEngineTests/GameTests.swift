import Testing
@testable import OkeyEngine

/// Tekrarlanabilir testler için tohumlu rastgele sayı üreteci.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private func newGame(seed: UInt64) -> Game {
    var rng = SplitMix64(state: seed)
    return Game(deal: Deal.make(dealer: Int(seed % 4), using: &rng))
}

@Suite("Oyun akışı")
struct GameFlowTests {
    @Test func starterPlaysWithoutDrawing() {
        let game = newGame(seed: 1)
        #expect(game.phase == .play)
        #expect(game.players[game.current].hand.count == 22)
    }

    @Test func cannotDrawTwice() {
        var game = newGame(seed: 2)
        #expect(throws: MoveError.wrongPhase) { try game.drawFromPile() }
    }

    @Test func discardPassesTurn() throws {
        var game = newGame(seed: 3)
        let first = game.current
        let tile = Bot.chooseDiscard(game)
        try game.discard(tile)
        #expect(game.current == (first + 1) % 4)
        #expect(game.phase == .draw)
        #expect(game.availableDiscard == tile)
    }

    @Test func takenDiscardMustBeUsed() throws {
        var game = newGame(seed: 4)
        try game.discard(Bot.chooseDiscard(game))
        try game.takeDiscard()
        let other = game.players[game.current].hand.first { $0 != game.mustUse }!
        #expect(throws: MoveError.mustUseTakenDiscard) { try game.discard(other) }
        try game.returnTakenDiscard()
        #expect(game.phase == .draw)
        #expect(game.players[game.current].hand.count == 21)
    }

    @Test func unopenedCannotAddToTable() throws {
        var game = newGame(seed: 5)
        let tile = game.players[game.current].hand[0]
        #expect(throws: MoveError.notOpened) { try game.add(tile, to: 0) }
    }

    @Test func tilesAreConserved() throws {
        var game = newGame(seed: 6)
        for _ in 0..<40 where !game.isOver {
            try Bot.playTurn(&game)
            let total = game.players.reduce(0) { $0 + $1.hand.count + $1.discards.count }
                + game.table.reduce(0) { $0 + $1.tiles.count } + game.pile.count + 1
            #expect(total == 106)
        }
    }
}

@Suite("Bot")
struct BotTests {
    @Test func meldFinderFindsOpening() {
        let ctx = OkeyContext(indicator: .number(.red, 5))
        var id = 0
        func t(_ c: TileColor, _ v: Int) -> Tile { id += 1; return Tile(id: id, face: .number(c, v)) }
        let hand = [t(.blue, 11), t(.blue, 12), t(.blue, 13),
                    t(.red, 10), t(.blue, 10), t(.black, 10),
                    t(.yellow, 9), t(.yellow, 10), t(.yellow, 11),
                    t(.black, 1), t(.red, 3)]
        let best = MeldFinder.bestSets(in: hand, context: ctx)
        // 11+12+13 + 10×3 + 9+10+11 = 96: tek başına açamaz, ama doğru kombinasyonu bulmalı.
        #expect(best.value == 96)
        #expect(best.melds.count == 3)
    }

    @Test func pairsFinder() {
        let ctx = OkeyContext(indicator: .number(.red, 5))
        var id = 0
        func t(_ c: TileColor, _ v: Int) -> Tile { id += 1; return Tile(id: id, face: .number(c, v)) }
        let hand = [t(.blue, 1), t(.blue, 1), t(.red, 2), t(.red, 2), t(.black, 9), t(.red, 6)]
        let pairs = MeldFinder.pairs(in: hand, context: ctx)
        // 2 gerçek çift + okey (kırmızı 6) ile siyah 9
        #expect(pairs.count == 3)
    }

    /// Botlar birbirine karşı yüzlerce el oynar: hiçbir hamle hata vermemeli, her el bitmeli.
    @Test(arguments: 0..<200)
    func botGamesFinish(seed: Int) throws {
        var game = newGame(seed: UInt64(seed) &+ 1_000)
        var turns = 0
        while !game.isOver {
            try Bot.playTurn(&game)
            turns += 1
            #expect(turns < 400)
            if turns >= 400 { return }
        }
        guard case let .over(outcome) = game.phase else { return }
        if case let .finished(winner, scores) = outcome {
            #expect(scores[winner] < 0 || game.players[winner].penalties > 0)
        }
    }
}
