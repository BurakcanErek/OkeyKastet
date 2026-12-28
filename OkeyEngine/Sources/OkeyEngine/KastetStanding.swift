/// Bireysel oyunda koltuk, eşli oyunda takım. En düşük toplam önde.
struct KastetStanding: Identifiable {
    let id: Int
    let place: Int?
    let total: Int

    /// Eşit puanlar aynı sırayı paylaşır (1, 1, 3, 4). Derecesiz botlar en altta.
    static func ordered(_ totals: [Int], bots: Set<Int> = [], official: [Int?]? = nil) -> [Self] {
        let players = totals.indices.filter { !bots.contains($0) }
        let rows = totals.indices.map { seat -> Self in
            let place: Int?
            if let official, official.count == totals.count {
                place = official[seat]
            } else if bots.contains(seat) {
                place = nil
            } else {
                place = 1 + players.filter { totals[$0] < totals[seat] }.count
            }
            return Self(id: seat, place: place, total: totals[seat])
        }
        return rows.sorted {
            ($0.place ?? Int.max, $0.total, $0.id) < ($1.place ?? Int.max, $1.total, $1.id)
        }
    }
}
