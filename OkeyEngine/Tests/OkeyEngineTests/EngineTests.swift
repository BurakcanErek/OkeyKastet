import Testing
@testable import OkeyEngine

/// Testlerde gösterge kırmızı 5 → okey kırmızı 6.
private let ctx = OkeyContext(indicator: .number(.red, 5))
private func t(_ color: TileColor, _ value: Int) -> Tile {
    Tile(id: Int.random(in: 1000...Int.max), face: .number(color, value))
}
private var okey: Tile { t(.red, 6) }
private let fake = Tile(id: 999, face: .falseJoker)

@Suite("Taşlar ve dağıtım")
struct DealTests {
    @Test func fullSetHas106Tiles() {
        #expect(Tile.fullSet.count == 106)
        #expect(Set(Tile.fullSet.map(\.id)).count == 106)
        #expect(Tile.fullSet.filter { $0.face == .falseJoker }.count == 2)
    }

    @Test func okeyIsOneAboveIndicator() {
        #expect(OkeyContext(indicator: .number(.blue, 7)).okey == .number(.blue, 8))
        #expect(OkeyContext(indicator: .number(.black, 13)).okey == .number(.black, 1))
    }

    @Test(arguments: 0..<4)
    func dealSizes(dealer: Int) {
        let deal = Deal.make(dealer: dealer)
        #expect(deal.hands[deal.starter].count == 22)
        #expect(deal.hands.enumerated().filter { $0.offset != deal.starter }.allSatisfy { $0.element.count == 21 })
        #expect(deal.pile.count == 20)
        #expect(deal.indicatorTile.face != .falseJoker)
        let all = deal.hands.flatMap { $0 } + deal.pile + [deal.indicatorTile]
        #expect(Set(all.map(\.id)).count == 106)
    }

    @Test func falseJokerStandsForOkey() {
        #expect(ctx.resolve(fake) == .fixed(.red, 6))
        #expect(ctx.resolve(okey) == .wild)
    }
}

@Suite("Perler")
struct MeldTests {
    @Test func simpleRun() {
        let m = Meld.best([t(.blue, 7), t(.blue, 8), t(.blue, 9)], in: ctx)
        #expect(m?.kind == .run)
        #expect(m?.value == 24)
    }

    @Test func descendingRun() {
        #expect(Meld.best([t(.blue, 9), t(.blue, 8), t(.blue, 7)], in: ctx)?.value == 24)
    }

    @Test func noWrapAround() {
        #expect(Meld.best([t(.blue, 12), t(.blue, 13), t(.blue, 1)], in: ctx) == nil)
        #expect(Meld.best([t(.blue, 1), t(.blue, 2), t(.blue, 3)], in: ctx)?.value == 6)
    }

    @Test func runWithOkeyInGap() {
        let m = Meld.best([t(.yellow, 10), okey, t(.yellow, 12)], in: ctx)
        #expect(m?.kind == .run)
        #expect(m?.faces[1] == .number(.yellow, 11))
        #expect(m?.value == 33)
    }

    @Test func runMixedColorsInvalid() {
        #expect(Meld.best([t(.blue, 7), t(.red, 8), t(.blue, 9)], in: ctx) == nil)
    }

    @Test func groupNeedsDistinctColors() {
        #expect(Meld.best([t(.black, 7), t(.red, 7), t(.red, 7)], in: ctx) == nil)
        let g = Meld.best([t(.black, 7), t(.red, 7), t(.blue, 7), t(.yellow, 7)], in: ctx)
        #expect(g?.kind == .group)
        #expect(g?.value == 28)
    }

    @Test func groupWithOkeyFillsMissingColor() {
        let g = Meld.best([t(.black, 11), okey, t(.blue, 11)], in: ctx)
        #expect(g?.kind == .group)
        #expect(g?.value == 33)
    }

    @Test func okeyChoosesHigherValue() {
        // 5-okey-okey: seri 5-6-7 (18) ya da grup 5-5-5 (15) → 18
        let m = Meld.best([t(.blue, 5), okey, okey], in: ctx)
        #expect(m?.value == 18)
    }

    @Test func falseJokerIsNotWild() {
        // Sahte okey = kırmızı 6: kırmızı 5-6-7 olur, mavi 5-6-7 olmaz.
        #expect(Meld.best([t(.red, 5), fake, t(.red, 7)], in: ctx)?.value == 18)
        #expect(Meld.best([t(.blue, 5), fake, t(.blue, 7)], in: ctx) == nil)
    }

    @Test func pairs() {
        #expect(Meld.best([t(.blue, 4), t(.blue, 4)], in: ctx)?.kind == .pair)
        #expect(Meld.best([t(.blue, 4), t(.black, 4)], in: ctx) == nil)
        #expect(Meld.best([t(.blue, 4), okey], in: ctx)?.kind == .pair)
        #expect(Meld.best([okey, okey], in: ctx)?.kind == .pair)
    }
}

@Suite("El açma")
struct OpeningTests {
    @Test func pagatExample108() {
        let melds = [
            [t(.blue, 7), t(.blue, 8), t(.blue, 9)],
            [t(.red, 11), t(.blue, 11), t(.black, 11)],
            [t(.yellow, 4), t(.yellow, 5), t(.yellow, 6)],
            [t(.black, 11), t(.black, 12), t(.black, 13)],
        ]
        #expect(Opening.evaluate(melds, in: ctx) == .sets(points: 108))
    }

    @Test func pagatExample93And101() {
        let base = [
            [t(.red, 13), t(.blue, 13), t(.black, 13)],
            [t(.yellow, 9), t(.yellow, 10), t(.yellow, 11)],
            [t(.red, 2), t(.blue, 2), t(.black, 2)],
        ]
        let short = [[t(.blue, 5), t(.blue, 6), t(.blue, 7)]] + base
        let long = [[t(.blue, 5), t(.blue, 6), t(.blue, 7), t(.blue, 8)]] + base
        #expect(Opening.evaluate(short, in: ctx) == .notEnoughPoints(93))
        #expect(Opening.evaluate(long, in: ctx) == .sets(points: 101))
    }

    @Test func fivePairsOpen() {
        let pairs = (1...5).map { [t(.blue, $0), t(.blue, $0)] }
        #expect(Opening.evaluate(pairs, in: ctx) == .pairs(count: 5))
        #expect(Opening.evaluate(Array(pairs.prefix(4)), in: ctx) == .notEnoughPairs(4))
    }

    @Test func cannotMixPairsAndSets() {
        let melds = [[t(.blue, 1), t(.blue, 1)], [t(.blue, 7), t(.blue, 8), t(.blue, 9)]]
        #expect(Opening.evaluate(melds, in: ctx) == .mixedKinds)
    }

    @Test func invalidMeldReported() {
        #expect(Opening.evaluate([[t(.blue, 1), t(.red, 2), t(.blue, 3)]], in: ctx) == .invalidMeld(index: 0))
    }
}

@Suite("Puanlama")
struct ScoringTests {
    @Test func pagatTable() {
        let hand = [t(.blue, 3), t(.black, 10)] // 13
        let a = Finish()
        let b = Finish(withOkeyDiscard: true)
        let c = Finish(withPairs: true)
        let d = Finish(withPairs: true, withOkeyDiscard: true)

        #expect([a, b, c, d].map(Scoring.winnerScore) == [-101, -202, -202, -404])
        #expect([a, b, c, d].map { Scoring.loserScore(.openedWithSets(remaining: hand), finish: $0, context: ctx) } == [13, 26, 26, 52])
        #expect([a, b, c, d].map { Scoring.loserScore(.openedWithPairs(remaining: hand), finish: $0, context: ctx) } == [26, 52, 52, 104])
        #expect([a, b, c, d].map { Scoring.loserScore(.notOpened, finish: $0, context: ctx) } == [202, 404, 404, 808])

        var pagat = HouseRules()
        pagat.unopenedCappedOnPairsOkeyFinish = true
        #expect(Scoring.loserScore(.notOpened, finish: d, context: ctx, rules: pagat) == 404)
    }

    @Test func allAtOnce() {
        #expect(Scoring.winnerScore(Finish(allAtOnce: true)) == -202)
        #expect(Scoring.winnerScore(Finish(withOkeyDiscard: true, allAtOnce: true)) == -404)
        #expect(Scoring.loserScore(.notOpened, finish: Finish(allAtOnce: true), context: ctx) == 404)
        #expect(Scoring.loserScore(.notOpened, finish: Finish(withOkeyDiscard: true, allAtOnce: true), context: ctx) == 808)
    }

    @Test func okeyInHandCounts101() {
        #expect(Scoring.loserScore(.openedWithSets(remaining: [okey, t(.blue, 2)]), finish: Finish(), context: ctx) == 103)
        #expect(Scoring.leftoverOkeyPenalty([okey, okey, t(.blue, 1)], context: ctx) == 202)
    }
}
