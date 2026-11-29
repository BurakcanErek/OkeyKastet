/// Bir elin başlangıç dağıtımı.
public struct Deal: Sendable, Codable {
    public let context: OkeyContext
    public let indicatorTile: Tile
    /// Oyuncu sırasına göre eller (0...3). Kastet'te herkes 14 taş alır.
    public let hands: [[Tile]]
    /// Ortadaki kapalı taşlar; sondaki eleman ilk çekilecek taştır.
    public let pile: [Tile]
    public let dealer: Int
    public var starter: Int { (dealer + 1) % 4 }

    public static let playerCount = 4
    public static let handSize = 14

    public static func make<G: RandomNumberGenerator>(dealer: Int, using rng: inout G) -> Deal {
        var tiles = Tile.fullSet.shuffled(using: &rng)
        // Gösterge: rastgele bir sayılı taş (sahte okey gösterge olamaz).
        let indicatorIndex = tiles.indices.filter { tiles[$0].face != .falseJoker }.randomElement(using: &rng)!
        let indicator = tiles.remove(at: indicatorIndex)

        let starter = (dealer + 1) % playerCount
        var hands: [[Tile]] = Array(repeating: [], count: playerCount)
        for offset in 0..<playerCount {
            let player = (starter + offset) % playerCount
            let count = handSize
            hands[player] = Array(tiles.prefix(count))
            tiles.removeFirst(count)
        }
        return Deal(context: OkeyContext(indicator: indicator.face), indicatorTile: indicator,
                    hands: hands, pile: tiles, dealer: dealer)
    }

    public static func make(dealer: Int) -> Deal {
        var rng = SystemRandomNumberGenerator()
        return make(dealer: dealer, using: &rng)
    }
}
