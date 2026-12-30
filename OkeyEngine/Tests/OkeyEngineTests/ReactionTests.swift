import Foundation
import Testing
@testable import OkeyEngine

@Suite("Masa tepkileri")
struct ReactionTests {
    @Test func existingIndicesStayCompatible() {
        let original = [
            "👋 Selam", "👏 Bravo", "😄 Güzel oyun", "🔥 Süper",
            "⏳ Seri lütfen", "😅 Eyvah", "🍀 Bol şans", "🙏 Kusura bakma",
        ]
        #expect(Reactions.all.starts(with: original))
        #expect(Set(Reactions.all).count == Reactions.all.count)
    }

    @Test(arguments: ["😂 Bu el yalan", "😎 Kolaydı", "🫖 Çaylar benden", "🥶 Elim buz"])
    func roundTrip(_ message: String) throws {
        let index = try #require(Reactions.all.firstIndex(of: message))
        let encoded = try JSONEncoder().encode(ClientMessage.react(index))
        guard case let .react(sent) = try JSONDecoder().decode(ClientMessage.self, from: encoded) else {
            Issue.record("Tepki çözülemedi")
            return
        }
        let reply = try JSONEncoder().encode(ServerMessage.reaction(seat: 1, index: sent))
        guard case let .reaction(_, received) = try JSONDecoder().decode(ServerMessage.self, from: reply) else {
            Issue.record("Sunucu tepkisi çözülemedi")
            return
        }
        #expect(Reactions.all[received] == message)
    }
}
