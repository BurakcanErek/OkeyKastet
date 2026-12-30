import FluentSQLiteDriver
import Foundation
import OkeyEngine
import Testing
import Vapor
@testable import KastetServer

@Suite("Hızlı maç katılımı")
struct MatchRewardTests {
    /// Her örnek kendi veritabanını kullanır. İstemciye giden değerleri de kayıtla karşılaştır.
    private func settle(played: [Bool], totals: [Int], forfeits: Set<Int> = [], rated: Bool = true,
                        teams: [Int]? = nil)
        async throws -> [MatchResult]
    {
        let app = try await Application.make(.testing)
        var ordered: [MatchResult] = []
        do {
            app.databases.use(.sqlite(.memory), as: .sqlite)
            let db = app.db
            try await CreatePlayers().prepare(on: db)
            try await AddShopItems().prepare(on: db)
            try await AddFriends().prepare(on: db)
            try await AddLastSpin().prepare(on: db)
            var entries: [Ledger.Entry] = []
            var before: [PlayerProfile] = []
            for seat in played.indices {
                let player = Player(name: "Test \(seat)")
                player.sessionTokenHash = UUID().uuidString
                try await player.create(on: db)
                before.append(player.profile)
                entries.append(Ledger.Entry(seat: seat, player: try player.requireID(), total: totals[seat],
                                            didPlay: played[seat], forfeited: forfeits.contains(seat)))
            }
            let results = await Ledger(database: { db }).settle(entries, rated: rated, teamScores: teams)
            #expect(results.count == entries.count)
            for (seat, entry) in entries.enumerated() {
                let result = try #require(results[seat])
                let stored = try await Player.find(entry.player, on: db)
                #expect(stored?.profile == result.profile)
                #expect(result.profile.chips == before[seat].chips + result.chips)
                #expect(result.profile.rating == before[seat].rating + result.rating)
                if !entry.didPlay || result.practice == true {
                    #expect(result.profile == before[seat])
                    #expect(result.chips == 0 && result.rating == 0)
                }
                ordered.append(result)
            }
        } catch {
            try await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
        return ordered
    }

    @Test(arguments: [[false, false], [false, false, false, false], [false, true, false, false]])
    func fewerThanTwoPlayers(played: [Bool]) async throws {
        let results = try await settle(played: played, totals: Array([-50, 30, 40, 20].prefix(played.count)))
        for (i, result) in results.enumerated() {
            #expect(result.practice == true)
            #expect((result.inactive == true) == !played[i])
        }
    }

    @Test func idleSeatsDoNotTakePlacesOrIncreasePrizes() async throws {
        let results = try await settle(played: [false, true, false, true], totals: [-50, 12, 4, 24])
        #expect(results.map(\.chips) == [0, 100, 0, 0])
        #expect(results.map(\.rating) == [0, 16, 0, -16])
        #expect(results.map(\.profile.wins) == [0, 1, 0, 0])
        #expect(results.map(\.profile.games) == [0, 1, 0, 1])
        #expect(results.map { $0.inactive == true } == [true, false, true, false])
        #expect(results[1].place == 1 && results[3].place == 2)
        #expect(results.allSatisfy { $0.practice != true })
    }

    @Test func twoActiveTiedPlayersShareOnlyTheirPrize() async throws {
        let results = try await settle(played: [true, false, true], totals: [7, 7, 7])
        #expect(results.map(\.chips) == [50, 0, 50])
        #expect(results.map(\.rating) == [0, 0, 0])
        #expect(results.map(\.profile.wins) == [1, 0, 1])
    }

    @Test func normalTableUnchanged() async throws {
        let results = try await settle(played: [true, true, true, true], totals: [20, 30, 10, 40])
        #expect(results.map(\.chips) == [50, 0, 150, 0])
        #expect(results.map(\.place) == [2, 3, 1, 4])
        #expect(results.map(\.profile.games) == [1, 1, 1, 1])
    }

    @Test func forfeitsCannotSplitSecondPrize() async throws {
        let results = try await settle(played: [true, true, true], totals: [31, 8, 4], forfeits: [1, 2])
        #expect(results.map(\.chips) == [100, 0, 0])
        #expect(results.map(\.place) == [1, 2, 2])
        #expect(results[1].rating <= 0 && results[2].rating <= 0)
    }

    @Test func soloPractice() async throws {
        let results = try await settle(played: [true], totals: [-50], rated: false)
        #expect(results[0].practice == true)
        #expect(results[0].inactive == nil)
    }

    @Test func pairedTeamResultBeatsIndividualOrder() async throws {
        let scores = [70, -50, 10, 140]
        let result = try await settle(played: [true, true, true, true], totals: scores,
                                      teams: KastetTeams.totals(scores))
        #expect(result.map(\.place) == [1, 2, 1, 2])
        #expect(result.map(\.chips) == [100, 0, 100, 0])
        #expect(result.map(\.rating) == [16, -16, 16, -16])
        #expect(result.map(\.profile.wins) == [1, 0, 1, 0])
    }

    @Test func pairedDrawDoesNotGrantWin() async throws {
        let result = try await settle(played: [true, true, true, true], totals: [2, 1, 5, 6], teams: [7, 7])
        #expect(result.allSatisfy { $0.chips == 50 && $0.rating == 0 && $0.profile.wins == 0 })
    }

    @Test func friendsCannotFarmBotsOrIdleOpponents() async throws {
        let result = try await settle(played: [true, false, true, false], totals: [0, 1, 0, 1], teams: [0, 2])
        #expect(result.allSatisfy { $0.practice == true && $0.profile.games == 0 })
    }

    @Test func pairedBotCountsInScoreButNotPayout() async throws {
        let result = try await settle(played: [true, true, true], totals: [40, -50, 0], teams: [40, 50])
        #expect(result.map(\.chips) == [75, 0, 75])
        let two = try await settle(played: [true, true], totals: [40, -50], teams: [40, 50])
        #expect(two.map(\.chips) == [50, 0])
    }

    @Test func pairedForfeitCannotGetWin() async throws {
        let result = try await settle(played: [true, true, true, true], totals: [2, 3, 4, 5],
                                      forfeits: [0], teams: [6, 8])
        #expect(result[0].chips == 0 && result[0].rating <= 0 && result[0].profile.wins == 0)
        #expect(result[2].chips == 75 && result[2].profile.wins == 1)
    }

    @Test func seatingKeepsPremadesAndBalancesSolos() {
        #expect(PairSeating.seats(ratings: [800, 820], friends: [(0, 1)]) == [0, 2])
        #expect(PairSeating.seats(ratings: [800, 820], friends: []) == [0, 1])
        #expect(PairSeating.seats(ratings: [900, 800, 700, 600], friends: []) == [0, 1, 3, 2])
        for duo in [(0, 1), (1, 2), (2, 3)] {
            let seats = PairSeating.seats(ratings: [900, 800, 700, 600], friends: [duo])
            #expect(Set(seats) == Set(0...3))
            #expect(seats[duo.0] == KastetTeams.partner(of: seats[duo.1]))
        }
    }
}
