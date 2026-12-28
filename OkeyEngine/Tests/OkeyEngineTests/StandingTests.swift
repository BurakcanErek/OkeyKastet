import Testing
@testable import OkeyEngine

@Suite("Kastet sonuç sıralaması")
struct StandingTests {
    @Test func lastSeatWins() {
        let rows = KastetStanding.ordered([42, 19, 33, -50])
        #expect(rows.map(\.id) == [3, 1, 2, 0])
        #expect(rows.map(\.place) == [1, 2, 3, 4])
    }

    @Test func sharedFirst() {
        let rows = KastetStanding.ordered([10, -5, 24, -5])
        #expect(rows.map(\.id) == [1, 3, 0, 2])
        #expect(rows.map(\.place) == [1, 1, 3, 4])
    }

    @Test func teamTotalsDecideTheWinner() {
        let rows = KastetStanding.ordered(KastetTeams.totals([-50, 4, 82, 8]))
        #expect(rows.map(\.id) == [1, 0])
        #expect(rows.map(\.total) == [12, 32])
        let tied = KastetStanding.ordered(KastetTeams.totals([3, 5, 8, 6]))
        #expect(tied.map(\.place) == [1, 1])
    }

    @Test func botCannotTakeARewardPlace() {
        let rows = KastetStanding.ordered([42, -50, 10, 9], bots: [1, 3])
        #expect(rows.map(\.id) == [2, 0, 1, 3])
        #expect(rows.map(\.place) == [1, 2, nil, nil])
    }

    @Test func serverPlacesIncludeForfeits() {
        let rows = KastetStanding.ordered([20, 5, 8, -50], official: [2, 3, 1, nil])
        #expect(rows.map(\.id) == [2, 0, 1, 3])
        #expect(rows.map(\.place) == [1, 2, 3, nil])
    }
}
