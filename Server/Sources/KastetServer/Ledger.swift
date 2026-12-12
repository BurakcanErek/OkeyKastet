import Fluent
import Foundation
import OkeyEngine

/// Hızlı maçın çip ve reyting hesabı (veritabanında).
///
/// - Giriş ücretsizdir; kimseden çip alınmaz.
/// - Sonuç: gerçek oyuncular arasında en düşük toplam birinci olur. Sıraya göre `Chips.rewards(forHumans:)` ödülü verilir;
///   berabere kalanlar ödülleri eşit bölüşür. Masadan bilerek kalkan oyuncu sonuncu sayılır.
/// - Reyting: oyuncular ikişer ikişer karşılaştırılır (Elo, K = 32).
struct Ledger: Sendable {
    let database: @Sendable () -> Database

    struct Entry: Sendable {
        let seat: Int
        let player: UUID
        let total: Int
        let forfeited: Bool
    }

    /// Başlayan maçı istatistik için kaydeder (hata olursa oyunu etkilemez).
    func logMatch(kind: String, humans: Int) async {
        try? await MatchLog(kind: kind, humans: humans).save(on: database())
    }

    /// Oyuncudan çip alır; yetmezse nil. Dönen: yeni bakiye.
    func charge(_ player: UUID, _ amount: Int) async throws -> Int? {
        try await database().transaction { db in
            guard let row = try await Player.find(player, on: db), row.chips >= amount else { return nil }
            row.chips -= amount
            try await row.save(on: db)
            return row.chips
        }
    }

    /// Sıraları hesaplar, çip ve reytingi işler. Koltuk sırasına göre sonuçlar döner.
    /// Yalnızca gerçek oyuncular gelir (botlar çip ve reyting almaz); pay tablosu oyuncu sayısına göredir.
    /// `rated` false ise (tek oyunculu alıştırma) hiçbir şey işlenmez, yalnızca sıra döner.
    func settle(_ entries: [Entry], rated: Bool = true) async -> [Int: MatchResult] {
        let places = Self.places(entries)
        let rewards = Self.rewards(places, table: Chips.rewards(forHumans: entries.count))
        do {
            return try await database().transaction { db in
                let rows = try await Player.query(on: db).filter(\.$id ~~ entries.map(\.player)).all()
                let ratings = entries.map { entry in rows.first { $0.id == entry.player }?.rating ?? Chips.startingRating }
                let changes = Self.ratingChanges(ratings: ratings, places: places)
                var results: [Int: MatchResult] = [:]
                for (index, entry) in entries.enumerated() {
                    guard let row = rows.first(where: { $0.id == entry.player }) else { continue }
                    guard rated else {
                        results[entry.seat] = MatchResult(chips: 0, rating: 0, place: places[index], profile: row.profile,
                                                          practice: true)
                        continue
                    }
                    row.chips += rewards[index]
                    row.rating = max(100, row.rating + changes[index])
                    row.games += 1
                    if places[index] == 1 { row.wins += 1 }
                    row.grantUnlocks()
                    try await row.save(on: db)
                    results[entry.seat] = MatchResult(chips: rewards[index], rating: changes[index],
                                                      place: places[index], profile: row.profile)
                }
                return results
            }
        } catch {
            return [:]
        }
    }

    /// Sıra: 1 + kendisinden açıkça iyi olan sayısı. Bilerek kalkan, kalmayan herkesin gerisindedir.
    static func places(_ entries: [Entry]) -> [Int] {
        func better(_ a: Entry, than b: Entry) -> Bool {
            if a.forfeited != b.forfeited { return !a.forfeited }
            return !a.forfeited && a.total < b.total
        }
        return entries.map { entry in 1 + entries.filter { better($0, than: entry) }.count }
    }

    /// Sıraya göre ödül; berabere kalanlar kapladıkları sıraların ödülünü bölüşür.
    static func rewards(_ places: [Int], table: [Int] = Chips.rewards) -> [Int] {
        places.map { place in
            let tied = places.filter { $0 == place }.count
            let shares = table.dropFirst(place - 1).prefix(tied)
            return shares.reduce(0, +) / tied
        }
    }

    static func ratingChanges(ratings: [Int], places: [Int], k: Double = 32) -> [Int] {
        let n = ratings.count
        guard n > 1 else { return Array(repeating: 0, count: n) }
        return (0..<n).map { i in
            var sum = 0.0
            for j in 0..<n where j != i {
                let expected = 1 / (1 + pow(10, Double(ratings[j] - ratings[i]) / 400))
                let actual: Double = places[i] < places[j] ? 1 : places[i] == places[j] ? 0.5 : 0
                sum += actual - expected
            }
            return Int((k / Double(n - 1) * sum).rounded())
        }
    }
}
