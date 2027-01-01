import Fluent
import Foundation
import OkeyEngine
import SQLKit

/// Hızlı maçın çip ve reyting hesabı (veritabanında).
///
/// - Giriş ücretsizdir; kimseden çip alınmaz.
/// - Tekli: kendi hamlesini yapan oyuncular arasında en düşük toplam birinci olur. Sıraya göre `Chips.rewards(forHumans:)` ödülü verilir;
///   berabere kalanlar ödülleri eşit bölüşür. Masadan bilerek kalkan oyuncu sonuncu sayılır.
/// - Eşli: masadaki dört puan takım toplamlarına katılır. Ödül yalnızca oynayan hesaplar içindir.
/// - Elo (K = 32) tekli maçta oyuncuları, eşli maçta takım ortalamalarını karşılaştırır.
struct Ledger: Sendable {
    let database: @Sendable () -> Database

    struct Entry: Sendable {
        let seat: Int
        let player: UUID
        let total: Int
        let didPlay: Bool
        let forfeited: Bool
    }

    /// Başlayan maçı istatistik için kaydeder (hata olursa oyunu etkilemez).
    func logMatch(kind: String, humans: Int) async {
        try? await MatchLog(kind: kind, humans: humans).save(on: database())
    }

    /// Oyuncudan çip alır; yetmezse nil. Dönen: yeni bakiye. Eksi tutar çipi geri verir.
    /// Tek adımda yazılır: fırlatma sırası beklemez, aynı anda işlenen maç ödülünü silmemelidir.
    func charge(_ player: UUID, _ amount: Int) async throws -> Int? {
        guard let sql = database() as? any SQLDatabase else { return nil }
        let row = try await sql.raw("""
            UPDATE players SET chips = chips - \(bind: amount)
            WHERE id = \(bind: player) AND chips >= \(bind: amount) RETURNING chips
            """).first()
        return try row?.decode(column: "chips", as: Int.self)
    }

    /// Sıraları hesaplar, çip ve reytingi işler. Koltuk sırasına göre sonuçlar döner.
    /// Hiç hamle yapmayan hesaplar sıralamayı, ödül tablosunu ve Elo hesabını etkilemez.
    /// İki katılımcı yoksa maç alıştırma olarak kalır. Her koltuğa yine de sonuç gönderilir.
    func settle(_ entries: [Entry], rated: Bool = true, teamScores: [Int]? = nil) async -> [Int: MatchResult] {
        let participants = entries.filter(\.didPlay)
        let sides = participants.map { $0.seat % 2 }
        let scoreMatch = rated && participants.count >= 2 && participants.contains { !$0.forfeited }
            && (teamScores == nil || Set(sides).count == 2)
        let places: [Int]
        let rewards: [Int]
        if let teamScores {
            // İki takımın da en az bir gerçek oyuncusu hamle yapmış olmalı.
            // Eksik koltukların payı kalan oyunculara aktarılmaz.
            let win = participants.filter { !$0.forfeited }.count * 25
            places = sides.map { teamScores[$0] <= teamScores[1 - $0] ? 1 : 2 }
            rewards = places.map { teamScores[0] == teamScores[1] ? win / 2 : ($0 == 1 ? win : 0) }
        } else {
            places = Self.places(participants)
            rewards = Self.rewards(places, table: Chips.rewards(forHumans: participants.count))
        }
        do {
            return try await database().transaction { db in
                let rows = try await Player.query(on: db).filter(\.$id ~~ entries.map(\.player)).all()
                let ratings = participants.map { entry in rows.first { $0.id == entry.player }?.rating ?? Chips.startingRating }
                let changes: [Int]
                if let teamScores, scoreMatch {
                    let averages = [0, 1].map { side in
                        let members = ratings.indices.filter { sides[$0] == side }
                        return members.reduce(0) { $0 + ratings[$1] } / members.count
                    }
                    let ranks = [0, 1].map { teamScores[$0] <= teamScores[1 - $0] ? 1 : 2 }
                    let teamChanges = Self.ratingChanges(ratings: averages, places: ranks)
                    changes = sides.map { teamChanges[$0] }
                } else {
                    changes = Self.ratingChanges(ratings: ratings, places: places)
                }
                var results: [Int: MatchResult] = [:]
                for entry in entries {
                    guard let row = rows.first(where: { $0.id == entry.player }) else { continue }
                    guard scoreMatch, let index = participants.firstIndex(where: { $0.seat == entry.seat }) else {
                        // place eski istemcilerde zorunlu. Kesin sıra seatPlaces ile bildirilir.
                        var result = MatchResult(chips: 0, rating: 0, place: scoreMatch ? participants.count + 1 : 1,
                                                 profile: row.profile, practice: scoreMatch ? nil : true)
                        if rated && !entry.didPlay { result.inactive = true }
                        results[entry.seat] = result
                        continue
                    }
                    let reward = entry.forfeited ? 0 : rewards[index]
                    let ratingChange = entry.forfeited ? min(0, changes[index]) : changes[index]
                    let oldRating = row.rating
                    row.chips += reward
                    row.rating = max(100, oldRating + ratingChange)
                    row.games += 1
                    if places[index] == 1, !entry.forfeited, teamScores == nil || places.contains(2) {
                        row.wins += 1
                    }
                    row.grantUnlocks()
                    try await row.save(on: db)
                    results[entry.seat] = MatchResult(chips: reward, rating: row.rating - oldRating,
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
