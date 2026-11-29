extension Meld {
    /// Sırası önemsiz bir taş kümesini geçerli bir pere dizer (seri ise küçükten büyüğe, okeyler boşluklara).
    /// Kastet'te masa ortak olduğu için oyuncu yalnızca hangi taşların bir arada olduğunu belirler;
    /// diziliş motorun işidir. Geçerli bir per olmuyorsa nil.
    public static func arrange(_ tiles: [Tile], in context: OkeyContext, allowPair: Bool = false)
        -> (tiles: [Tile], interpretation: MeldInterpretation)? {
        if tiles.count == 2 {
            guard allowPair, let pair = interpretations(of: tiles, in: context).first(where: { $0.kind == .pair })
            else { return nil }
            return (tiles, pair)
        }
        guard tiles.count >= 3 else { return nil }
        if let run = arrangeRun(tiles, context) { return run }
        return arrangeGroup(tiles, context)
    }

    private static func arrangeRun(_ tiles: [Tile], _ context: OkeyContext)
        -> (tiles: [Tile], interpretation: MeldInterpretation)? {
        guard tiles.count <= 13 else { return nil }
        var fixed: [(tile: Tile, value: Int)] = []
        var wilds: [Tile] = []
        var color: TileColor?
        for tile in tiles {
            switch context.resolve(tile) {
            case .wild: wilds.append(tile)
            case let .fixed(c, v):
                if let color, color != c { return nil }
                color = c
                fixed.append((tile, v))
            }
        }
        guard !fixed.isEmpty else { return nil }
        fixed.sort { $0.value < $1.value }
        // Aynı sayı iki kez olamaz.
        for i in fixed.indices.dropFirst() where fixed[i].value == fixed[i - 1].value { return nil }
        let low = fixed.first!.value
        let high = fixed.last!.value
        let gaps = (high - low + 1) - fixed.count
        guard gaps <= wilds.count else { return nil }
        // Artan okeyler önce yukarı, yer kalmazsa aşağı uzatır.
        var extra = wilds.count - gaps
        let up = min(extra, 13 - high)
        extra -= up
        guard extra <= low - 1 else { return nil }
        let start = low - extra
        let end = high + up
        var ordered: [Tile] = []
        var spare = wilds
        var index = 0
        for value in start...end {
            if index < fixed.count && fixed[index].value == value {
                ordered.append(fixed[index].tile)
                index += 1
            } else {
                ordered.append(spare.removeFirst())
            }
        }
        guard let interpretation = interpretations(of: ordered, in: context).first(where: { $0.kind == .run })
        else { return nil }
        return (ordered, interpretation)
    }

    private static func arrangeGroup(_ tiles: [Tile], _ context: OkeyContext)
        -> (tiles: [Tile], interpretation: MeldInterpretation)? {
        guard let interpretation = interpretations(of: tiles, in: context).first(where: { $0.kind == .group })
        else { return nil }
        return (tiles, interpretation)
    }
}
