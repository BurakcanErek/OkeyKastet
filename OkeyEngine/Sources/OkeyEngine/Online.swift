/// Çevrimiçi masa: sunucu ile uygulama arasındaki mesajlar (WebSocket üzerinden JSON).
/// Sunucu hakemdir: oyunun tamamını o tutar, hamleleri motorla doğrular,
/// her oyuncuya yalnızca görmesi gerekeni (`KastetGame.view(for:)`) gönderir.

/// Uygulamadan sunucuya.
public enum ClientMessage: Codable, Sendable, Equatable {
    /// Yeni özel masa kur; kuran 0. koltuğa oturur ve masa sahibidir.
    case create(name: String)
    /// Davet koduyla masaya katıl.
    case join(code: String, name: String)
    /// Masa sahibi oyunu başlatır; boş koltuklara bot oturur.
    case start(handCount: Int)
    /// Tur: masanın yeni hâli ve yeni çiftler (taş kimlikleri).
    case play(table: [[Int]], pairs: [[Int]])
    case draw
    case pass
    /// El bitince sonraki ele geç.
    case nextHand
}

/// Sunucudan uygulamaya.
public enum ServerMessage: Codable, Sendable {
    /// Bekleme odası: oyun başlamadan önce koltuklar.
    case lobby(OnlineLobby)
    /// Oyunun bu oyuncuya göre hâli (oyuncu hep 0. koltuktadır).
    case state(OnlineState)
    /// Hamle kurallara uymadı.
    case rejected(KastetError)
    /// Başka bir sorun (masa bulunamadı, dolu, oyun başlamış...).
    case failure(String)
}

public struct OnlineLobby: Codable, Sendable, Equatable {
    public var code: String
    /// Bu oyuncunun koltuğu (sunucudaki gerçek sıra).
    public var seat: Int
    /// Koltuklardaki adlar (boş koltuk nil).
    public var names: [String?]
    public var hostSeat: Int

    public init(code: String, seat: Int, names: [String?], hostSeat: Int) {
        self.code = code
        self.seat = seat
        self.names = names
        self.hostSeat = hostSeat
    }
}

public struct OnlineState: Codable, Sendable {
    public var code: String
    /// Oyuncuya göre döndürülmüş oyun: oyuncu 0, sağındaki 1...
    public var game: KastetGame
    /// Döndürülmüş sırayla adlar, bot olup olmadıkları ve toplam puanlar.
    public var names: [String]
    public var isBot: [Bool]
    public var totals: [Int]
    public var handNumber: Int
    public var handCount: Int

    public init(code: String, game: KastetGame, names: [String], isBot: [Bool], totals: [Int],
                handNumber: Int, handCount: Int) {
        self.code = code
        self.game = game
        self.names = names
        self.isBot = isBot
        self.totals = totals
        self.handNumber = handNumber
        self.handCount = handCount
    }
}

extension KastetGame {
    /// Bir oyuncunun göreceği hâl: oyuncu 0. koltuğa döndürülür, rakiplerin elleri ve
    /// ortadaki taşlar gizlenir (yerlerinde sayısı korunan sahte taşlar durur).
    public func view(for seat: Int) -> KastetGame {
        let n = Deal.playerCount
        func rotated<T>(_ items: [T]) -> [T] { (0..<n).map { items[($0 + seat) % n] } }
        func local(_ absolute: Int) -> Int { (absolute - seat + n) % n }
        var hidden = -1
        func placeholders(_ count: Int) -> [Tile] {
            (0..<count).map { _ in
                defer { hidden -= 1 }
                return Tile(id: hidden, face: .falseJoker)
            }
        }
        var copy = self
        copy.players = rotated(players).enumerated().map { index, player in
            index == 0 ? player : KastetPlayer(hand: placeholders(player.hand.count))
        }
        copy.pile = placeholders(pile.count)
        copy.current = local(current)
        copy.dealer = local(dealer)
        switch outcome {
        case let .finished(winner, scores)?: copy.outcome = .finished(winner: local(winner), scores: rotated(scores))
        case let .abandoned(scores)?: copy.outcome = .abandoned(scores: rotated(scores))
        case nil: break
        }
        return copy
    }

    /// Taş kimliklerini taşlara çevirir (geçersiz kimlik varsa nil).
    public static func tiles(_ ids: [Int]) -> [Tile]? {
        var result: [Tile] = []
        for id in ids {
            guard Tile.fullSet.indices.contains(id) else { return nil }
            result.append(Tile.fullSet[id])
        }
        return result
    }
}
