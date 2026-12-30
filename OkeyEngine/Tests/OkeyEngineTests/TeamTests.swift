import Foundation
import Testing
@testable import OkeyEngine

@Suite("Eşli Kastet")
struct TeamTests {
    @Test(arguments: [0, 1, 2, 3])
    func perspective(for seat: Int) throws {
        var rng = SeededGenerator(seed: 8)
        var game = KastetGame(deal: Deal.make(dealer: 3, using: &rng))
        let scores = [-50, 2, 30, 8]
        game.outcome = .finished(winner: 0, scores: scores)
        let local = game.view(for: seat)
        let result = try #require(local.outcome)
        let partner = KastetTeams.partner(of: seat)
        #expect(KastetTeams.partner(of: partner) == seat)
        #expect(local.players[0].hand == game.players[seat].hand)
        #expect(local.players[2].hand.count == game.players[partner].hand.count)
        #expect(local.players.dropFirst().flatMap(\.hand).allSatisfy { $0.id < 0 })
        #expect(result.scores[2] == scores[partner])
        let home = seat == 0 || seat == 2
        #expect(KastetTeams.totals(result.scores) == (home ? [-20, 10] : [10, -20]))
        #expect(KastetTeams.leaders(result.scores) == (home ? [0, 2] : [1, 3]))
    }

    @Test func partnerPenaltyCanOutweighFinishing() {
        let hand = [-50, 4, 82, 8]
        #expect(KastetTeams.totals(hand) == [32, 12])
        #expect(KastetTeams.leaders(hand) == [1, 3])
        let previous = [15, 50, 14, 23]
        let total = zip(hand, previous).map(+)
        #expect(KastetTeams.totals(total) == [61, 85])
        #expect(KastetTeams.leaders(total) == [0, 2])
    }

    @Test func abandonedHandAndTie() {
        let result = KastetOutcome.abandoned(scores: [10, 7, 2, 5])
        #expect(KastetTeams.totals(result.scores) == [12, 12])
        #expect(KastetTeams.leaders(result.scores) == [0, 1, 2, 3])
    }

    @Test func previousClientCanStillJoinClassicTables() throws {
        let json = Data(#"{"join":{"code":"ABCD"}}"#.utf8)
        #expect(try JSONDecoder().decode(ClientMessage.self, from: json) == .join(code: "ABCD"))
        let classic = OnlineLobby(code: "ABCD", seat: 0, names: ["A", nil, nil, nil], hostSeat: 0)
        let data = try JSONEncoder().encode(classic)
        #expect(try JSONDecoder().decode(OnlineLobby.self, from: data).paired == nil)
    }

    @Test func pairMessagesRoundTrip() throws {
        let commands: [ClientMessage] = [.createPaired, .join(code: "AKEL", supportsPairs: true, partnerInviteID: "abc"),
                                         .choosePartner(seat: 3), .quickMatch, .quickPaired,
                                         .invitePaired(friendID: "f"), .acceptPaired(inviteID: "a")]
        for command in commands {
            #expect(try JSONDecoder().decode(ClientMessage.self, from: JSONEncoder().encode(command)) == command)
        }
        let invite = TableInvite(id: "abc", from: "Ayşe", avatar: 3, code: "AKEL", asPartner: true)
        #expect(try JSONDecoder().decode(TableInvite.self, from: JSONEncoder().encode(invite)) == invite)
    }

    @Test func pairedInvitesAreSeparateFromPrivateTables() throws {
        let json = Data(#"{"code":"ABCD","friends":[],"incoming":[],"outgoing":[],"invites":[],"unread":{}}"#.utf8)
        var friends = try JSONDecoder().decode(FriendsResponse.self, from: json)
        #expect(friends.quickInvites == nil)
        friends.quickInvites = [QuickInvite(id: "key", from: "Deniz", avatar: 2)]
        let decoded = try JSONDecoder().decode(FriendsResponse.self, from: JSONEncoder().encode(friends))
        #expect(decoded.quickInvites?.first?.id == "key")
        #expect(decoded.invites.isEmpty)
        let old = try JSONDecoder().decode(ClientMessage.self, from: Data(#"{"quickMatch":{}}"#.utf8))
        #expect(old == .quickMatch)
    }
}
