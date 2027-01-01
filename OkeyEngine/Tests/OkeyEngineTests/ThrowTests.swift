import Foundation
import Testing
@testable import OkeyEngine

@Suite("Fırlatma mesajları")
struct ThrowTests {
    @Test func prices() {
        #expect(Throwable.balloon.cost == 50)
        #expect(Throwable.tomato.cost == 75)
        #expect(Throwable.slipper.cost == 100)
    }

    @Test(arguments: Throwable.allCases)
    func roundTrip(_ item: Throwable) throws {
        let sent = ClientMessage.throwItem(item, seat: 3)
        #expect(try JSONDecoder().decode(ClientMessage.self, from: JSONEncoder().encode(sent)) == sent)
        let reply = try JSONEncoder().encode(ServerMessage.thrown(item, from: 0, to: 3))
        guard case let .thrown(received, from, to) = try JSONDecoder().decode(ServerMessage.self, from: reply) else {
            Issue.record("Fırlatma çözülemedi")
            return
        }
        #expect(received == item && from == 0 && to == 3)
    }

    /// İleride eklenen bir çeşidi bu sürüm çözemez; uygulama çözemediği mesajı atlar.
    @Test func unknownItemIsNotDecoded() {
        let text = #"{"thrown":{"_0":"pasta","from":1,"to":2}}"#
        #expect(throws: (any Error).self) { try JSONDecoder().decode(ServerMessage.self, from: Data(text.utf8)) }
    }

    /// Eski sunucunun gönderdiği hâlde alan yoktur: uygulama fırlatmayı göstermez.
    @Test func stateFromOldServerHasNoThrows() throws {
        let game = KastetGame(deal: Deal.make(dealer: 0))
        let state = OnlineState(code: "", game: game, names: [], isBot: [], totals: [],
                                handNumber: 1, handCount: 1, throwsEnabled: true)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(OnlineState.self, from: data).throwsEnabled == true)
        var fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        fields["throwsEnabled"] = nil
        let old = try JSONDecoder().decode(OnlineState.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(old.throwsEnabled == nil)
    }
}
