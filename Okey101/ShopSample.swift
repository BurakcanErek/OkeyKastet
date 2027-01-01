/// Görünüşleri aynı elde karşılaştırmak için sabit taşlar kullanılır.
/// Bu örnek hiçbir masaya katılmaz, kayıtlı oyunu ve oyuncu profilini okumaz.
enum ShopSample {
    static func game(meldCount: Int) -> KastetGame {
        var deck = Tile.fullSet
        func take(_ color: TileColor, _ number: Int) -> Tile {
            let face = Face.number(color, number)
            return deck.remove(at: deck.firstIndex { $0.face == face }!)
        }
        func run(_ color: TileColor, _ values: ClosedRange<Int>) -> [Tile] {
            values.map { take(color, $0) }
        }
        func group(_ value: Int, _ colors: TileColor...) -> [Tile] {
            colors.map { take($0, value) }
        }

        let indicator = take(.yellow, 12)
        let context = OkeyContext(indicator: indicator.face)
        let hand = [
            run(.red, 5...7), run(.yellow, 11...12), run(.blue, 10...12),
            group(9, .red, .black, .blue), group(2, .red, .black, .yellow)
        ].flatMap { $0 }
        let groups = [
            run(.yellow, 3...6), run(.red, 8...11), run(.black, 5...7),
            run(.blue, 2...5), group(13, .red, .blue, .black), run(.yellow, 7...10),
            group(1, .red, .black, .blue), run(.red, 2...4), run(.black, 9...12),
            run(.blue, 6...9), group(4, .black, .yellow, .blue)
        ]
        let count = min(max(0, meldCount), groups.count)
        deck.append(contentsOf: groups.dropFirst(count).joined())
        var hands = [hand]
        for _ in 1..<Deal.playerCount {
            hands.append(Array(deck.prefix(Deal.handSize)))
            deck.removeFirst(Deal.handSize)
        }
        let deal = Deal(context: context, indicatorTile: indicator, hands: hands, pile: deck, dealer: 3)
        var game = KastetGame(deal: deal)
        game.table = groups.prefix(count).enumerated().compactMap { id, tiles in
            guard let meld = Meld.arrange(tiles, in: context) else { return nil }
            return TableMeld(id: id, tiles: meld.tiles, faces: meld.interpretation.faces, kind: meld.interpretation.kind)
        }
        return game
    }

    @MainActor
    static func model(meldCount: Int) -> GameModel {
        let names = ["Sen", "Deniz", "Ece", "Mert"]
        let avatars = [1, 4, 3, 2]
        let profiles = names.indices.map { i in
            PublicProfile(name: names[i], avatar: avatars[i], rating: [1090, 1360, 1190, 1450][i], games: 142, wins: 55)
        }
        let state = OnlineState(code: "", game: game(meldCount: meldCount), names: names,
                                isBot: [false, false, false, false], totals: [0, 0, 0, 0],
                                handNumber: 1, handCount: 3, avatars: avatars, isRanked: true, profiles: profiles)
        // Ayrı ve bağlantısız oturum sayesinde gerçek oyuncu kartlarıyla aynı düzen görünür.
        return GameModel(online: OnlineSession(), state: state, options: GameOptions())
    }
}
