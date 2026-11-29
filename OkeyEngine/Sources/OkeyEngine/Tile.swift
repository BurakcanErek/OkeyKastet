/// Taş rengi.
public enum TileColor: Int, CaseIterable, Hashable, Sendable, Codable {
    case red, yellow, blue, black
}

/// Bir taşın yüzü: sayılı taş ya da sahte okey.
public enum Face: Hashable, Sendable, Codable {
    case number(TileColor, Int)
    case falseJoker

    /// Göstergeye göre okey olan yüz (aynı renk, bir üst sayı; 13'ün üstü 1).
    public var next: Face? {
        guard case let .number(color, value) = self else { return nil }
        return .number(color, value == 13 ? 1 : value + 1)
    }
}

/// Fiziksel taş. Her yüzden iki adet olduğu için kimliği `id` taşır (0..<106).
public struct Tile: Hashable, Identifiable, Sendable, Codable {
    public let id: Int
    public let face: Face

    public init(id: Int, face: Face) {
        self.id = id
        self.face = face
    }

    /// 4 renk × 1–13 × 2 adet + 2 sahte okey = 106 taş.
    public static let fullSet: [Tile] = {
        var tiles: [Tile] = []
        for _ in 0..<2 {
            for color in TileColor.allCases {
                for value in 1...13 {
                    tiles.append(Tile(id: tiles.count, face: .number(color, value)))
                }
            }
        }
        tiles.append(Tile(id: tiles.count, face: .falseJoker))
        tiles.append(Tile(id: tiles.count, face: .falseJoker))
        return tiles
    }()
}

/// Bir elin okey bilgisi: hangi yüz joker, sahte okey neyin yerine geçer.
public struct OkeyContext: Hashable, Sendable, Codable {
    public let indicator: Face
    public let okey: Face

    public init(indicator: Face) {
        precondition(indicator != .falseJoker, "Sahte okey gösterge olamaz")
        self.indicator = indicator
        self.okey = indicator.next!
    }

    /// Taşın oyundaki anlamı.
    public func resolve(_ tile: Tile) -> Resolved {
        switch tile.face {
        case .falseJoker:
            guard case let .number(color, value) = okey else { fatalError() }
            return .fixed(color, value)
        case let .number(color, value):
            return tile.face == okey ? .wild : .fixed(color, value)
        }
    }

    public func isOkey(_ tile: Tile) -> Bool { tile.face == okey }

    /// Elde kalan taşın ceza değeri: okey 101, diğerleri üstündeki sayı.
    public func penaltyValue(_ tile: Tile) -> Int {
        switch resolve(tile) {
        case .wild: return 101
        case let .fixed(_, value): return value
        }
    }
}

public enum Resolved: Hashable, Sendable {
    case wild
    case fixed(TileColor, Int)
}
