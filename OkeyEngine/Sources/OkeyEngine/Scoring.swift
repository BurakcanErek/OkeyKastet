/// Kaynakların ayrıştığı yerlerde seçilen ev kuralları (Docs/KURALLAR.md).
public struct HouseRules: Hashable, Sendable, Codable {
    /// true: çiftten okeyle bitişte açmamış oyuncu 404 yazar (pagat). false: 808 (katlama tutarlı).
    public var unopenedCappedOnPairsOkeyFinish = false
    public init() {}
}

/// Bir el bittiğinde kaybeden oyuncunun durumu.
public enum LoserState: Sendable {
    case notOpened
    case openedWithSets(remaining: [Tile])
    case openedWithPairs(remaining: [Tile])
}

/// El sonunda bitirenin nasıl bitirdiği.
public struct Finish: Sendable {
    public var withPairs: Bool
    public var withOkeyDiscard: Bool
    /// Kimse açmadan 21 taşı birden indirerek bitirme.
    public var allAtOnce: Bool

    public init(withPairs: Bool = false, withOkeyDiscard: Bool = false, allAtOnce: Bool = false) {
        self.withPairs = withPairs
        self.withOkeyDiscard = withOkeyDiscard
        self.allAtOnce = allAtOnce
    }
}

public enum Scoring {
    public static let base = 101

    /// Bitirenin puanı (negatif = iyi).
    public static func winnerScore(_ finish: Finish) -> Int {
        let okey = finish.withOkeyDiscard ? 2 : 1
        if finish.allAtOnce { return -2 * base * okey }
        return -base * multiplier(finish)
    }

    /// Kaybedenin puanı.
    public static func loserScore(_ state: LoserState, finish: Finish, context: OkeyContext,
                                  rules: HouseRules = HouseRules()) -> Int {
        let okey = finish.withOkeyDiscard ? 2 : 1
        if finish.allAtOnce { return 4 * base * okey }
        let k = multiplier(finish)
        switch state {
        case .notOpened:
            if rules.unopenedCappedOnPairsOkeyFinish && finish.withPairs && finish.withOkeyDiscard {
                return 4 * base
            }
            return 2 * base * k
        case let .openedWithSets(remaining):
            return handValue(remaining, context) * k
        case let .openedWithPairs(remaining):
            return handValue(remaining, context) * 2 * k
        }
    }

    /// Taşlar bitince ya da herkes çiftle açınca: elinde okey olana her okey için 101.
    public static func leftoverOkeyPenalty(_ hand: [Tile], context: OkeyContext) -> Int {
        hand.filter(context.isOkey).count * base
    }

    public static func multiplier(_ finish: Finish) -> Int {
        (finish.withPairs ? 2 : 1) * (finish.withOkeyDiscard ? 2 : 1)
    }

    static func handValue(_ tiles: [Tile], _ context: OkeyContext) -> Int {
        tiles.reduce(0) { $0 + context.penaltyValue($1) }
    }
}

/// Oyun sırasında yazılan cezalar (+101).
public enum Penalty: Sendable {
    /// Okey atmak (bitiş taşı hariç).
    case discardedOkey
    /// Masadaki bir pere işlenebilecek taşı atmak (bitiş taşı hariç).
    case discardedPlayableTile

    public var points: Int { Scoring.base }
}
