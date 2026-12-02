import Fluent
import Foundation
import OkeyEngine

/// Hızlı maçın çip ve reyting hesabı (veritabanında).
///
/// - Giriş: her gerçek oyuncudan `Chips.stake` alınır; ortada oyuncu sayısı × bahis birikir (botlar katılmaz).
/// - Sonuç: gerçek oyuncular arasında en düşük toplam birinci olur. Ortadaki çip `Chips.payouts(forHumans:)` ile dağıtılır;
///   berabere kalanlar paylarını eşit bölüşür. Masadan bilerek kalkan oyuncu sonuncu sayılır.
/// - Reyting: oyuncular ikişer ikişer karşılaştırılır (Elo, K = 32).
struct Ledger: Sendable {
    let database: @Sendable () -> Database

    struct Entry: Sendable {
        let seat: Int
        let player: UUID
        let total: Int
        let forfeited: Bool
    }

    /// Bahisleri alır. Çipi yetmeyen oyuncular döner (o durumda kimseden çip alınmaz).
    func chargeStakes(_ players: [UUID]) async throws -> [UUID] {
        try await database().transaction { db in
            let rows = try await Player.query(on: db).filter(\.$id ~~ players).all()
            let short = rows.filter { $0.chips < Chips.stake }.compactMap(\.id)
            let missing = players.filter { id in !rows.contains { $0.id == id } }
            guard short.isEmpty, missing.isEmpty else { return short + missing }
            for row in rows {
                row.chips -= Chips.stake
                try await row.save(on: db)
            }
            return []
        }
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
    /// `staked` false ise (tek oyunculu alıştırma) hiçbir şey işlenmez, yalnızca sıra döner.
    func settle(_ entries: [Entry], staked: Bool = true) async -> [Int: MatchResult] {
        let places = Self.places(entries)
        let payouts = Self.payouts(places, table: Chips.payouts(forHumans: entries.count))
        do {
            return try await database().transaction { db in
                let rows = try await Player.query(on: db).filter(\.$id ~~ entries.map(\.player)).all()
                let ratings = entries.map { entry in rows.first { $0.id == entry.player }?.rating ?? Chips.startingRating }
                let changes = Self.ratingChanges(ratings: ratings, places: places)
                var results: [Int: MatchResult] = [:]
                for (index, entry) in entries.enumerated() {
                    guard let row = rows.first(where: { $0.id == entry.player }) else { continue }
                    guard staked else {
                        results[entry.seat] = MatchResult(chips: 0, rating: 0, place: places[index], profile: row.profile,
                                                          practice: true)
                        continue
                    }
                    row.chips += payouts[index]
                    row.rating = max(100, row.rating + changes[index])
                    row.games += 1
                    if places[index] == 1 { row.wins += 1 }
                    row.grantUnlocks()
                    try await row.save(on: db)
                    results[entry.seat] = MatchResult(chips: payouts[index] - Chips.stake, rating: changes[index],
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

    /// Sıraya göre ortadaki çipten alınan pay; berabere kalanlar kapladıkları sıraların payını bölüşür.
    static func payouts(_ places: [Int], table: [Int] = Chips.payouts) -> [Int] {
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
