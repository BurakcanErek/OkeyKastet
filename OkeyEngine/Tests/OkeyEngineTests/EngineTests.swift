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
        #expect(deal.hands.allSatisfy { $0.count == 14 })
        #expect(deal.pile.count == 106 - 1 - 56)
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

