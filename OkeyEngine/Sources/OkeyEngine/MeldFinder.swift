/// Eldeki taşlardan per bulur (botlar ve "ipucu" için).
public enum MeldFinder {
    /// Birbirine değmeyen seri/gruplardan en yüksek toplamlı seçim.
    /// `keep`: elde en az kaç taş kalmalı (atılacak taş için 1).
    public static func bestSets(in hand: [Tile], context: OkeyContext, keep: Int = 1,
                                nodeLimit: Int = 60_000) -> (melds: [[Tile]], value: Int) {
        let pools = Pools(hand, context)
        let candidates = setCandidates(pools)
        var search = Search(candidates: candidates, counts: pools.counts, wilds: pools.wilds.count,
                            maxTiles: hand.count - keep, nodeLimit: nodeLimit)
        search.run(from: 0, value: 0, tiles: 0)
        var assign = pools
        let melds = search.best.map { assign.take(candidates[$0]) }
        return (melds, search.bestValue)
    }

    /// Eldeki çiftler (okeyler tek kalan taşlarla eşleşir).
    public static func pairs(in hand: [Tile], context: OkeyContext) -> [[Tile]] {
        var pools = Pools(hand, context)
        var result: [[Tile]] = []
        var singles: [Tile] = []
        for face in pools.byFace.keys.sorted(by: faceOrder) {
            var tiles = pools.byFace[face]!
            while tiles.count >= 2 { result.append([tiles.removeFirst(), tiles.removeFirst()]) }
            singles.append(contentsOf: tiles)
        }
        // Okeyleri en yüksek tek taşlarla eşle (elde kalırsa ceza büyük olanlar).
        singles.sort { context.penaltyValue($0) > context.penaltyValue($1) }
        while !pools.wilds.isEmpty, !singles.isEmpty {
            result.append([singles.removeFirst(), pools.wilds.removeFirst()])
        }
        if pools.wilds.count >= 2 { result.append([pools.wilds.removeFirst(), pools.wilds.removeFirst()]) }
        return result
    }

    // MARK: - İç yapı

    /// Per adayı: sıralı yüzler; `nil` okeyle doldurulacak yer.
    struct Candidate {
        let faces: [Face?]
        let value: Int
        var wildCount: Int { faces.filter { $0 == nil }.count }
    }

    struct Pools {
        var byFace: [Face: [Tile]] = [:]
        var wilds: [Tile] = []

        init(_ hand: [Tile], _ context: OkeyContext) {
            for tile in hand {
                switch context.resolve(tile) {
                case .wild: wilds.append(tile)
                case let .fixed(c, v): byFace[.number(c, v), default: []].append(tile)
                }
            }
        }

        var counts: [Face: Int] { byFace.mapValues(\.count) }

        mutating func take(_ candidate: Candidate) -> [Tile] {
            candidate.faces.map { face in
                if let face { return byFace[face]!.removeFirst() }
                return wilds.removeFirst()
            }
        }
    }

    static func setCandidates(_ pools: Pools) -> [Candidate] {
        let counts = pools.counts
        let wilds = min(pools.wilds.count, 2)
        var result: [Candidate] = []
        func add(_ faces: [Face], value: Int) {
            let slots: [Face?] = faces.map { counts[$0, default: 0] > 0 ? $0 : nil }
            let missing = slots.filter { $0 == nil }.count
            // En az bir gerçek taş olmalı; okeyler yetmeli.
            if missing <= wilds && missing < faces.count { result.append(Candidate(faces: slots, value: value)) }
        }
        for color in TileColor.allCases {
            for start in 1...11 {
                for length in 3...(14 - start) {
                    let values = Array(start..<(start + length))
                    add(values.map { .number(color, $0) }, value: values.reduce(0, +))
                }
            }
        }
        let colors = TileColor.allCases
        let colorSets: [[TileColor]] = [colors] + colors.indices.map { skip in colors.enumerated().filter { $0.offset != skip }.map(\.element) }
        for value in 1...13 {
            for set in colorSets { add(set.map { .number($0, value) }, value: value * set.count) }
        }
        // Okeyi az kullanan ve değerli adaylar önce: arama iyi çözümü erken bulur.
        return result.sorted { ($0.wildCount, -$0.value) < ($1.wildCount, -$1.value) }
    }

    struct Search {
        let candidates: [Candidate]
        var counts: [Face: Int]
        var wilds: Int
        let maxTiles: Int
        var nodesLeft: Int
        var chosen: [Int] = []
        var best: [Int] = []
        var bestValue = 0

        init(candidates: [Candidate], counts: [Face: Int], wilds: Int, maxTiles: Int, nodeLimit: Int) {
            self.candidates = candidates
            self.counts = counts
            self.wilds = wilds
            self.maxTiles = maxTiles
            self.nodesLeft = nodeLimit
        }

        mutating func run(from start: Int, value: Int, tiles: Int) {
            if value > bestValue { bestValue = value; best = chosen }
            guard start < candidates.count else { return }
            for index in start..<candidates.count {
                guard nodesLeft > 0 else { return }
                let candidate = candidates[index]
                guard tiles + candidate.faces.count <= maxTiles, fits(candidate) else { continue }
                nodesLeft -= 1
                apply(candidate, -1)
                chosen.append(index)
                run(from: index + 1, value: value + candidate.value, tiles: tiles + candidate.faces.count)
                chosen.removeLast()
                apply(candidate, 1)
            }
        }

        func fits(_ candidate: Candidate) -> Bool {
            var needWild = 0
            for face in candidate.faces {
                if let face { if counts[face, default: 0] < 1 { return false } } else { needWild += 1 }
            }
            return needWild <= wilds
        }

        mutating func apply(_ candidate: Candidate, _ delta: Int) {
            for face in candidate.faces {
                if let face { counts[face, default: 0] += delta } else { wilds += delta }
            }
        }
    }

    static func faceOrder(_ a: Face, _ b: Face) -> Bool {
        guard case let .number(c1, v1) = a, case let .number(c2, v2) = b else { return false }
        return (c1.rawValue, v1) < (c2.rawValue, v2)
    }
}
