import OkeyEngine
import Testing
@testable import KastetServer

@Suite("Hızlı maç ödül ve reyting dengesi")
struct MatchEconomyTests {
    @Test(arguments: [2, 3, 4])
    func equalRatings(_ count: Int) {
        let places = Array(1...count)
        let rewards = Ledger.rewards(places, table: Chips.rewards(forHumans: count))
        let changes = Ledger.ratingChanges(ratings: Array(repeating: 800, count: count), places: places)
        #expect(rewards == [2: [100, 0], 3: [100, 50, 0], 4: [150, 50, 0, 0]][count])
        #expect(rewards.reduce(0, +) == count * 50)
        #expect(changes == [2: [16, -16], 3: [16, 0, -16], 4: [16, 5, -5, -16]][count])
    }

    @Test func strongerOpponentAndTies() {
        #expect(Ledger.ratingChanges(ratings: [800, 1000], places: [1, 2]) == [24, -24])
        #expect(Ledger.ratingChanges(ratings: [1000, 800], places: [1, 2]) == [8, -8])
        #expect(Ledger.ratingChanges(ratings: [800, 800], places: [1, 1]) == [0, 0])
        #expect(Ledger.rewards([1, 1, 3, 4]) == [100, 100, 0, 0])
    }
}
