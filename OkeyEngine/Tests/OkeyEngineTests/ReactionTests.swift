import Foundation
import Testing
@testable import OkeyEngine

@Suite("Masa tepkileri")
struct ReactionTests {
    @Test func existingIndicesStayCompatible() {
        let original = [
            "👋 Selam", "👏 Bravo", "😄 Güzel oyun", "🔥 Süper",
            "⏳ Seri lütfen", "😅 Eyvah", "🍀 Bol şans", "🙏 Kusura bakma",
            "😂 Bu el yalan", "😎 Kolaydı", "🫖 Çaylar benden", "🥶 Elim buz",
        ]
        #expect(Reactions.all.starts(with: original))
        #expect(Set(Reactions.all).count == Reactions.all.count)
    }

    /// Seçicideki on iki ifade; listeden çıkanlar eski sürümlerden gelince yine gösterilir.
    @Test func paletteShowsChosenPhrases() {
        #expect(Reactions.palette.map { Reactions.all[$0] } == [
            "👋 Selam", "👏 Bravo", "🍀 Bol şans", "😂 Bu el yalan", "😎 Kolaydı", "🥶 Elim buz",
            "🐌 Bayrama biter mi?", "🎓 Ders bedava", "👑 Masa benim",
            "🐣 Acemi şansı", "🥱 Uykum geldi", "🧻 Mendil vereyim",
        ])
    }

    @Test(arguments: ["😂 Bu el yalan", "🥶 Elim buz", "🐌 Bayrama biter mi?", "🧻 Mendil vereyim"])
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
