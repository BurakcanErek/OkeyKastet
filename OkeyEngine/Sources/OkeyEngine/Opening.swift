/// El açma denetimi.
public enum Opening {
    public static let requiredPoints = 101
    public static let requiredPairs = 5

    public enum Result: Equatable, Sendable {
        /// Seri/grupla açılış; toplam puan.
        case sets(points: Int)
        /// Çiftle açılış; çift sayısı.
        case pairs(count: Int)
        case invalidMeld(index: Int)
        case mixedKinds
        case notEnoughPoints(Int)
        case notEnoughPairs(Int)

        public var isValid: Bool {
            switch self {
            case .sets, .pairs: return true
            default: return false
            }
        }
    }

    /// Elden indirilmek istenen perleri değerlendirir.
    public static func evaluate(_ melds: [[Tile]], in context: OkeyContext) -> Result {
        var points = 0
        var pairCount = 0
        var setCount = 0
        for (index, tiles) in melds.enumerated() {
            let options = Meld.interpretations(of: tiles, in: context)
            // Yalnızca 2 taşlık per çift olabilir; 3+ taş seri/gruptur.
            if tiles.count == 2 {
                guard options.contains(where: { $0.kind == .pair }) else { return .invalidMeld(index: index) }
                pairCount += 1
            } else {
                guard let best = options.first(where: { $0.kind != .pair }) else { return .invalidMeld(index: index) }
                points += best.value
                setCount += 1
            }
        }
        if pairCount > 0 && setCount > 0 { return .mixedKinds }
        if pairCount > 0 {
            return pairCount >= requiredPairs ? .pairs(count: pairCount) : .notEnoughPairs(pairCount)
        }
        return points >= requiredPoints ? .sets(points: points) : .notEnoughPoints(points)
    }
}
