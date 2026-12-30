import Foundation
import Testing
@testable import OkeyEngine

typealias SplitMix64 = SeededGenerator

/// Testlerde gösterge kırmızı 5 → okey kırmızı 6.
private let kctx = OkeyContext(indicator: .number(.red, 5))
private func k(_ color: TileColor, _ value: Int) -> Tile {
    Tile(id: Int.random(in: 10_000...Int.max), face: .number(color, value))
}
private func kOkey() -> Tile { k(.red, 6) }

/// Elleri ve desteyi elle kurulan bir oyun (başlayan oyuncu 0).
private func game(hands: [[Tile]], pile: [Tile] = [k(.blue, 1), k(.blue, 2), k(.blue, 3)]) -> KastetGame {
    var hands = hands
    while hands.count < 4 { hands.append([k(.black, 13)]) }
    return KastetGame(deal: Deal(context: kctx, indicatorTile: Tile(id: 999_999, face: .number(.red, 5)),
                                 hands: hands, pile: pile, dealer: 3))
}

@Suite("Per dizme")
struct ArrangeTests {
    @Test func runIsSortedAndGapFilledWithOkey() {
        let okey = kOkey()
        let result = Meld.arrange([k(.blue, 9), okey, k(.blue, 7)], in: kctx)
        #expect(result?.interpretation.kind == .run)
        #expect(result?.tiles[1] == okey)
        #expect(result?.interpretation.faces[1] == .number(.blue, 8))
    }

    @Test func spareOkeyExtendsUpThenDown() {
        let up = Meld.arrange([k(.blue, 4), k(.blue, 5), kOkey()], in: kctx)
        #expect(up?.interpretation.faces.last == .number(.blue, 6))
        let down = Meld.arrange([k(.blue, 12), k(.blue, 13), kOkey()], in: kctx)
        #expect(down?.interpretation.faces.first == .number(.blue, 11))
    }

    @Test func invalidSetsRejected() {
        #expect(Meld.arrange([k(.blue, 12), k(.blue, 13), k(.blue, 1)], in: kctx) == nil)
        #expect(Meld.arrange([k(.blue, 5), k(.blue, 5), k(.blue, 6)], in: kctx) == nil)
        #expect(Meld.arrange([k(.blue, 5), k(.red, 7)], in: kctx) == nil)
    }

    @Test func groups() {
        let g = Meld.arrange([k(.red, 5), k(.blue, 5), k(.black, 5)], in: kctx)
        #expect(g?.interpretation.kind == .group)
        #expect(Meld.arrange([k(.red, 5), k(.red, 5), k(.black, 5)], in: kctx) == nil)
    }

    @Test func pairsOnlyWhenAllowed() {
        #expect(Meld.arrange([k(.blue, 4), k(.blue, 4)], in: kctx) == nil)
        #expect(Meld.arrange([k(.blue, 4), k(.blue, 4)], in: kctx, allowPair: true)?.interpretation.kind == .pair)
    }
}

@Suite("Kastet hamleleri")
struct KastetMoveTests {
    @Test func dealGivesFourteenEach() {
        var rng = SplitMix64(seed: 7)
        let g = KastetGame(deal: Deal.make(dealer: 0, using: &rng))
        #expect(g.players.allSatisfy { $0.hand.count == 14 })
        #expect(g.current == 1)
    }

    @Test func layMeldFromHand() throws {
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9)]
        var g = game(hands: [run + [k(.red, 1)]])
        try g.play(table: [run])
        #expect(g.table.count == 1)
        #expect(g.players[0].hand.count == 1)
        #expect(g.current == 1)
    }

    @Test func canDrawEvenWhenPlayExists() throws {
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9)]
        var g = game(hands: [run + [k(.red, 1)]])
        #expect(g.canDraw)
        try g.draw()
        #expect(g.players[0].hand.count == 5)
        #expect(g.current == 1)
    }

    @Test func drawPassesTurn() throws {
        var g = game(hands: [[k(.red, 1), k(.blue, 5)]])
        #expect(g.canDraw)
        try g.draw()
        #expect(g.players[0].hand.count == 3)
        #expect(g.current == 1)
    }

    @Test func mustPlaceAHandTile() throws {
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9)]
        var g = game(hands: [run + [k(.red, 1)], [k(.yellow, 1), k(.black, 3)]])
        try g.play(table: [run])
        #expect(throws: KastetError.nothingPlayed) { try g.play(table: [run]) }
    }

    @Test func tableTilesCannotBeTakenToHand() throws {
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9), k(.blue, 10)]
        var g = game(hands: [run + [k(.red, 1)], [k(.blue, 11), k(.black, 3)]])
        try g.play(table: [run])
        // Oyuncu 1, masadaki 10'u bırakıp kendi 11'ini koyamaz.
        let cut = Array(run.prefix(3))
        let eleven = g.players[1].hand[0]
        #expect(throws: KastetError.tableTileRemoved) { try g.play(table: [cut + [eleven]]) }
    }

    /// Kaynaktaki örnek: yerde siyah 5-6-7-8, elde kırmızı 5 ve mavi 5 → siyah 5'i alıp grup kur.
    @Test func sourceExampleBorrowFive() throws {
        let b5 = k(.black, 5), b6 = k(.black, 6), b7 = k(.black, 7), b8 = k(.black, 8)
        let r5 = k(.red, 5), u5 = k(.blue, 5)
        var g = game(hands: [[b5, b6, b7, b8, k(.yellow, 1)], [r5, u5, k(.yellow, 13)]])
        try g.play(table: [[b5, b6, b7, b8]])
        try g.play(table: [[b6, b7, b8], [r5, u5, b5]])
        #expect(g.table.count == 2)
        #expect(g.players[1].hand.count == 1)
    }

    /// Kaynaktaki örnek: yerde siyah 5-9, elde siyah 7 → 8 ve 9'u alıp 7-8-9 kur.
    @Test func sourceExampleBorrowEightNine() throws {
        let t = (5...9).map { k(.black, $0) }
        let mine = k(.black, 7)
        var g = game(hands: [t + [k(.yellow, 1)], [mine, k(.yellow, 13)]])
        try g.play(table: [t])
        try g.play(table: [Array(t.prefix(3)), [mine, t[3], t[4]]])
        #expect(g.table.map(\.tiles.count).sorted() == [3, 3])
    }

    @Test func invalidTableRejectedAndStateKept() throws {
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9)]
        var g = game(hands: [run + [k(.red, 1)], [k(.red, 2), k(.black, 3)]])
        try g.play(table: [run])
        let before = g.players[1].hand.count
        let tile = g.players[1].hand[0]
        #expect(throws: KastetError.invalidMeld(index: 0)) { try g.play(table: [run + [tile]]) }
        #expect(g.players[1].hand.count == before)
        #expect(g.table.count == 1)
    }

    @Test func pairsNeedAllSeriesAreas() throws {
        let p = [k(.blue, 4), k(.blue, 4)]
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9)]
        var g = game(hands: [run + p + [k(.red, 1)]])
        #expect(throws: KastetError.pairsNotAllowed) { try g.play(table: [run], newPairs: [p]) }
    }

    @Test func finishingScores() throws {
        let run = [k(.blue, 7), k(.blue, 8), k(.blue, 9)]
        var g = game(hands: [run, [k(.red, 10), kOkey()], [k(.yellow, 3)], [k(.black, 2)]])
        try g.play(table: [run])
        #expect(g.outcome == .finished(winner: 0, scores: [-50, 35, 3, 2]))
    }

    @Test func fullHandMustPassNotDraw() throws {
        // 22 birbiriyle per olmayan taş: çekemez, pas geçer.
        var tiles: [Tile] = []
        for _ in 0..<2 {
            for color in [TileColor.blue, .black] { for v in [1, 4, 7, 10, 13] { tiles.append(k(color, v)) } }
        }
        tiles += [k(.yellow, 2), k(.red, 8)]
        var g = game(hands: [tiles])
        #expect(g.players[0].hand.count == 22)
        #expect(throws: KastetError.handFull) { try g.draw() }
        try g.pass()
        #expect(g.current == 1)
    }

    @Test func everyonePassingEndsHand() throws {
        var g = game(hands: [[k(.red, 1)], [k(.red, 3)], [k(.red, 5)], [k(.red, 9)]], pile: [])
        for _ in 0..<4 { try g.draw() } // ortada taş yok: çekmek pas sayılır
        #expect(g.outcome == .abandoned(scores: [1, 3, 5, 9]))
    }
}

@Suite("Kastet botu")
struct KastetBotTests {
    @Test(arguments: KastetBotLevel.allCases)
    func fullHandWithEmptyPilePasses(level: KastetBotLevel) throws {
        let values = [1, 2, 4, 5, 7, 8]
        let hand = (0..<2).flatMap { _ in
            values.map { k(.blue, $0) } + values.dropLast().map { k(.black, $0) }
        }
        var g = game(hands: [hand], pile: [])
        #expect(g.players[0].hand.count == KastetGame.maxHand)
        #expect(!g.hasSimplePlay(0))
        #expect(g.canPass && !g.canDraw)
        try KastetBot.playTurn(&g, level: level)
        #expect(g.current == 1)
        #expect(g.consecutivePasses == 1)
        #expect(g.players[0].hand == hand)
    }

    @Test(arguments: [24, 25])
    func mediumStartsBorrowingAt24(pileCount: Int) throws {
        let run = (5...9).map { k(.black, $0) }
        let hand = [k(.yellow, 5), k(.blue, 5)]
        var g = game(hands: [run + [k(.red, 1)], hand], pile: (0..<pileCount).map { _ in k(.blue, 3) })
        try g.play(table: [run])
        try KastetBot.playTurn(&g, level: .medium)
        if pileCount == 24 {
            #expect(g.outcome?.winner == 1)
            #expect(g.table.count == 2)
            #expect(g.pile.count == 24)
        } else {
            #expect(g.players[1].hand.count == 3)
            #expect(g.table.count == 1)
            #expect(g.pile.count == 24)
        }
    }

    @Test func mediumStopsAfterAnOrdinaryPlay() throws {
        let run = (5...9).map { k(.black, $0) }
        let pair = [k(.yellow, 5), k(.blue, 5)]
        var g = game(hands: [run + [k(.red, 1)], pair + [k(.black, 10)]])
        try g.play(table: [run])
        try KastetBot.playTurn(&g, level: .medium)
        #expect(g.players[1].hand == pair)
        #expect(g.table.count == 1)
    }

    @Test(arguments: KastetBotLevel.allCases)
    func borrowingLimitPerLevel(level: KastetBotLevel) throws {
        let starts = [1, 5, 9]
        let runs = starts.map { start in (start..<(start + 4)).map { k(.black, $0) } }
        let hand = starts.flatMap { [k(.yellow, $0), k(.blue, $0)] }
        var g = game(hands: [runs.flatMap { $0 } + [k(.red, 1)], hand], pile: [])
        try g.play(table: runs)
        try KastetBot.playTurn(&g, level: level)
        let added = level == .easy ? 0 : level == .medium ? 2 : 3
        #expect(g.table.count == 3 + added)
        #expect(g.players[1].hand.count == 6 - 2 * added)
    }

    @Test func botUsesTableSpares() throws {
        let t = (5...9).map { k(.black, $0) }
        var g = game(hands: [t + [k(.yellow, 1)], [k(.black, 7), k(.yellow, 13)]])
        try g.play(table: [t])
        try KastetBot.playTurn(&g)
        #expect(g.players[1].hand.count == 1) // siyah 7 masaya indi
    }

    /// Botlar birbirine karşı 80 el oynar: hata yok, taş kaybolmuyor, her el bitiyor.
    @Test(arguments: 0..<80)
    func botGamesFinish(seed: Int) throws {
        var rng = SplitMix64(seed: UInt64(seed) &+ 3_000)
        var g = KastetGame(deal: Deal.make(dealer: seed % 4, using: &rng))
        var turns = 0
        while !g.isOver {
            try KastetBot.playTurn(&g)
            turns += 1
            let total = g.players.reduce(0) { $0 + $1.hand.count } + g.pile.count
                + g.table.reduce(0) { $0 + $1.tiles.count } + g.pairs.reduce(0) { $0 + $1.tiles.count } + 1
            #expect(total == 106)
            #expect(g.table.count <= KastetGame.seriesAreas)
            if turns > 600 { Issue.record("El bitmedi"); return }
        }
    }

    /// Her zorlukta botlar (biri her seviyeden) karışık masada eli kurallara uygun bitirir.
    @Test(arguments: 0..<20)
    func mixedLevelGamesFinish(seed: Int) throws {
        let levels: [KastetBotLevel] = [.easy, .medium, .hard, .medium]
        var rng = SplitMix64(seed: UInt64(seed) &+ 7_000)
        var g = KastetGame(deal: Deal.make(dealer: seed % 4, using: &rng))
        var turns = 0
        while !g.isOver {
            try KastetBot.playTurn(&g, level: levels[g.current])
            turns += 1
            let total = g.players.reduce(0) { $0 + $1.hand.count } + g.pile.count
                + g.table.reduce(0) { $0 + $1.tiles.count } + g.pairs.reduce(0) { $0 + $1.tiles.count } + 1
            #expect(total == 106)
            if turns > 600 { Issue.record("El bitmedi"); return }
        }
    }

    /// Kaydedilen oyun aynen geri yüklenir ve kaldığı yerden oynanabilir.
    @Test func gameRoundTripsThroughCodable() throws {
        var rng = SplitMix64(seed: 42)
        var g = KastetGame(deal: Deal.make(dealer: 1, using: &rng))
        for _ in 0..<12 where !g.isOver { try KastetBot.playTurn(&g) }
        let data = try JSONEncoder().encode(g)
        var restored = try JSONDecoder().decode(KastetGame.self, from: data)
        #expect(restored.players.map(\.hand) == g.players.map(\.hand))
        #expect(restored.table == g.table)
        #expect(restored.pile == g.pile)
        #expect(restored.current == g.current)
        try KastetBot.playTurn(&restored)
        try KastetBot.playTurn(&g)
        #expect(restored.table == g.table)
    }

    /// Oyuncu görünümü: kendi eli açık, rakiplerinki ve deste gizli; sıra döndürülür.
    @Test func onlineViewHidesOthersAndRotates() throws {
        var rng = SplitMix64(seed: 9)
        var g = KastetGame(deal: Deal.make(dealer: 0, using: &rng))
        for _ in 0..<5 where !g.isOver { try KastetBot.playTurn(&g) }
        let v = g.view(for: 2)
        #expect(v.players[0].hand == g.players[2].hand)
        #expect(v.players[1].hand.count == g.players[3].hand.count)
        #expect(v.players[1].hand.allSatisfy { $0.id < 0 })
        #expect(v.pile.count == g.pile.count && v.pile.allSatisfy { $0.id < 0 })
        #expect(v.current == (g.current - 2 + 4) % 4)
        #expect(v.table == g.table)
        let message = ServerMessage.state(OnlineState(code: "ABCD", game: v, names: ["a", "b", "c", "d"],
                                                      isBot: [false, true, true, true], totals: [0, 0, 0, 0],
                                                      handNumber: 1, handCount: 5))
        let data = try JSONEncoder().encode(message)
        guard case let .state(decoded) = try JSONDecoder().decode(ServerMessage.self, from: data) else {
            Issue.record("state çözülemedi"); return
        }
        #expect(decoded.game.players[0].hand == v.players[0].hand)
        let play = ClientMessage.play(table: [[1, 2, 3]], pairs: [])
        #expect(try JSONDecoder().decode(ClientMessage.self, from: JSONEncoder().encode(play)) == play)
    }
}
