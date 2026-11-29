/// Per türü.
public enum MeldKind: Hashable, Sendable, Codable {
    /// Aynı renkte art arda taşlar (1 yalnızca en altta; 12-13-1 olmaz).
    case run
    /// Aynı sayıda, farklı renklerde 3–4 taş.
    case group
    /// Aynı renk ve sayıda 2 taş.
    case pair
}

/// Bir taş dizisinin geçerli bir yorumu: her taşın yerine geçtiği yüz ve toplam değer.
public struct MeldInterpretation: Hashable, Sendable {
    public let kind: MeldKind
    /// Taşlarla aynı sırada, her taşın temsil ettiği yüz (okeyler için doldurulmuş hali).
    public let faces: [Face]
    /// El açmada sayılan değer (çiftlerde 0).
    public let value: Int
}

public enum Meld {
    /// Taşların oyuncunun dizdiği sırayla oluşturabileceği tüm geçerli perler.
    public static func interpretations(of tiles: [Tile], in context: OkeyContext) -> [MeldInterpretation] {
        interpret(tiles.map(context.resolve), okey: context.okey)
    }

    /// Çözümlenmiş taşlardan (okeyler `.wild`) geçerli per yorumları, en değerlisi önce.
    static func interpret(_ resolved: [Resolved], okey: Face) -> [MeldInterpretation] {
        var result: [MeldInterpretation] = []
        if let run = run(resolved) { result.append(run) }
        if let descending = run(resolved.reversed()) {
            result.append(MeldInterpretation(kind: .run, faces: descending.faces.reversed(), value: descending.value))
        }
        result.append(contentsOf: groups(resolved))
        if let pair = pair(resolved, okey: okey) { result.append(pair) }
        return Array(Set(result)).sorted { $0.value > $1.value }
    }

    /// En yüksek değerli yorum (el açarken oyuncunun lehine olan).
    public static func best(_ tiles: [Tile], in context: OkeyContext) -> MeldInterpretation? {
        interpretations(of: tiles, in: context).first
    }

    // MARK: - Seri

    private static func run(_ tiles: [Resolved]) -> MeldInterpretation? {
        guard tiles.count >= 3, tiles.count <= 13 else { return nil }
        var color: TileColor?
        var start: Int?
        for (index, tile) in tiles.enumerated() {
            guard case let .fixed(c, v) = tile else { continue }
            if let color, color != c { return nil }
            color = c
            let s = v - index
            if let start, start != s { return nil }
            start = s
        }
        guard let color, let start, start >= 1, start + tiles.count - 1 <= 13 else { return nil }
        let values = (start..<(start + tiles.count))
        return MeldInterpretation(kind: .run, faces: values.map { .number(color, $0) }, value: values.reduce(0, +))
    }

    // MARK: - Grup

    private static func groups(_ tiles: [Resolved]) -> [MeldInterpretation] {
        guard tiles.count == 3 || tiles.count == 4 else { return [] }
        var value: Int?
        var used = Set<TileColor>()
        for tile in tiles {
            guard case let .fixed(c, v) = tile else { continue }
            if let value, value != v { return [] }
            value = v
            guard used.insert(c).inserted else { return [] }
        }
        guard let value else { return [] }
        // Okeylere eksik renkleri ver.
        var free = TileColor.allCases.filter { !used.contains($0) }
        let faces: [Face] = tiles.map { tile in
            if case let .fixed(c, _) = tile { return .number(c, value) }
            return .number(free.removeFirst(), value)
        }
        return [MeldInterpretation(kind: .group, faces: faces, value: value * tiles.count)]
    }

    // MARK: - Çift

    private static func pair(_ tiles: [Resolved], okey: Face) -> MeldInterpretation? {
        guard tiles.count == 2 else { return nil }
        switch (tiles[0], tiles[1]) {
        case let (.fixed(c1, v1), .fixed(c2, v2)):
            guard c1 == c2, v1 == v2 else { return nil }
            return MeldInterpretation(kind: .pair, faces: [.number(c1, v1), .number(c2, v2)], value: 0)
        case let (.fixed(c, v), .wild), let (.wild, .fixed(c, v)):
            return MeldInterpretation(kind: .pair, faces: [.number(c, v), .number(c, v)], value: 0)
        case (.wild, .wild):
            // İki okey birbirinin aynısıdır; kendi yüzleriyle bir çift olur.
            return MeldInterpretation(kind: .pair, faces: [okey, okey], value: 0)
        }
    }
}
