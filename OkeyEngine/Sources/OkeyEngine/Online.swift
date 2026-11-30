/// Çevrimiçi masa: sunucu ile uygulama arasındaki mesajlar (WebSocket üzerinden JSON).
/// Sunucu hakemdir: oyunun tamamını o tutar, hamleleri motorla doğrular,
/// her oyuncuya yalnızca görmesi gerekeni (`KastetGame.view(for:)`) gönderir.

/// Uygulamadan sunucuya.
public enum ClientMessage: Codable, Sendable, Equatable {
    /// Bağlantının ilk mesajı: giriş yapınca alınan oturum anahtarı (`AuthResponse.token`).
    case auth(token: String)
    /// Yeni özel masa kur; kuran 0. koltuğa oturur ve masa sahibidir. Ad ve avatar profilden gelir.
    case create
    /// Davet koduyla masaya katıl.
    case join(code: String)
    /// Hızlı maç sırasına gir: 4 gerçek oyuncu toplanınca masa bahisle başlar.
    case quickMatch
    /// Hızlı maç sırasından çık.
    case cancelMatch
    /// Bağlantı koptuktan sonra aynı koltuğa dön (anahtar oturunca `OnlineLobby.token` ile gelir).
    case rejoin(code: String, token: String)
    /// Masadan bilerek kalk (bağlantı kopmasından farklı: koltuk beklenmez).
    case leave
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
    /// Hızlı maç sırasında bekleyen oyuncu sayısı (4 olunca masa kurulur).
    case matching(players: Int)
    /// Hızlı maç bitti: çip ve reyting değişimi, güncel profil.
    case result(MatchResult)
}

// MARK: - Profil

/// Oyuncunun hesabı: çip, reyting ve görünüm. Sunucuda saklanır.
public struct PlayerProfile: Codable, Sendable, Equatable {
    public var name: String
    /// `AvatarStyle` sırası (renk).
    public var avatar: Int
    public var chips: Int
    public var rating: Int
    public var games: Int
    public var wins: Int
    /// Bugünün hediye çipi alınabilir mi?
    public var dailyAvailable: Bool
    /// Misafir hesabı (telefona bağlı; uygulama silinirse kaybolur).
    public var isGuest: Bool

    public init(name: String, avatar: Int, chips: Int, rating: Int, games: Int, wins: Int,
                dailyAvailable: Bool, isGuest: Bool) {
        self.name = name
        self.avatar = avatar
        self.chips = chips
        self.rating = rating
        self.games = games
        self.wins = wins
        self.dailyAvailable = dailyAvailable
        self.isGuest = isGuest
    }
}

/// Çip kuralları (sunucu uygular, uygulama gösterir).
public enum Chips {
    /// Yeni hesabın başlangıç çipi.
    public static let starting = 1000
    /// Günlük hediye.
    public static let daily = 500
    /// Hızlı maça giriş bahsi; özel masada çip oynanmaz.
    public static let stake = 100
    /// Hızlı maçın el sayısı.
    public static let quickHands = 3
    /// Ortadaki bahsin (4 × bahis) sıraya göre dağılımı: 1. 250, 2. 150, 3. ve 4. 0.
    public static let payouts = [250, 150, 0, 0]
    public static let startingRating = 1000
}

/// Giriş isteği (HTTP `POST /auth/guest` ya da `/auth/apple`).
public struct AuthRequest: Codable, Sendable {
    /// Misafir: telefonda saklanan gizli anahtar. Apple: kimlik jetonu (identity token).
    public var credential: String
    /// İlk girişte önerilen ad (Apple'dan gelen ya da ayarlardaki).
    public var name: String?

    public init(credential: String, name: String?) {
        self.credential = credential
        self.name = name
    }
}

public struct AuthResponse: Codable, Sendable {
    /// Oturum anahtarı: HTTP'de `Authorization: Bearer`, WebSocket'te `auth` mesajıyla gönderilir.
    public var token: String
    public var profile: PlayerProfile

    public init(token: String, profile: PlayerProfile) {
        self.token = token
        self.profile = profile
    }
}

/// Profil düzenleme (HTTP `PATCH /me`).
public struct ProfileUpdate: Codable, Sendable {
    public var name: String?
    public var avatar: Int?

    public init(name: String?, avatar: Int?) {
        self.name = name
        self.avatar = avatar
    }
}

public struct MatchResult: Codable, Sendable, Equatable {
    /// Bahis düşüldükten sonraki net çip değişimi.
    public var chips: Int
    public var rating: Int
    /// Sıra (1-4).
    public var place: Int
    public var profile: PlayerProfile

    public init(chips: Int, rating: Int, place: Int, profile: PlayerProfile) {
        self.chips = chips
        self.rating = rating
        self.place = place
        self.profile = profile
    }
}

public struct OnlineLobby: Codable, Sendable, Equatable {
    public var code: String
    /// Bu oyuncunun koltuğu (sunucudaki gerçek sıra).
    public var seat: Int
    /// Koltuklardaki adlar (boş koltuk nil).
    public var names: [String?]
    public var hostSeat: Int
    /// Koltuklardaki avatarlar.
    public var avatars: [Int]
    /// Bu oyuncunun gizli anahtarı: bağlantı koparsa `rejoin` ile aynı koltuğa dönmek için.
    public var token: String

    public init(code: String, seat: Int, names: [String?], hostSeat: Int, avatars: [Int] = [0, 0, 0, 0],
                token: String = "") {
        self.avatars = avatars
        self.code = code
        self.seat = seat
        self.names = names
        self.hostSeat = hostSeat
        self.token = token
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
    /// Döndürülmüş sırayla avatarlar.
    public var avatars: [Int]
    /// Hızlı maç (bahisli, reytingli) mı?
    public var isRanked: Bool
    /// Bu oyuncunun koltuk anahtarı (yeniden bağlanmak için; hızlı maçta bekleme odası olmadığından burada da gelir).
    public var seatToken: String
    /// Masadan ayrılan (ya da süresini üst üste kaçıran) oyuncular: yerlerinde bot oynuyor.
    public var away: [Bool]
    /// Sıradaki insan oyuncunun kalan süresi (saniye); sıra bottaysa ya da el bittiyse nil.
    public var turnTimeLeft: Double?
    /// Turun toplam süresi (saniye), geri sayım halkası için.
    public var turnLimit: Double

    public init(code: String, game: KastetGame, names: [String], isBot: [Bool], totals: [Int],
                handNumber: Int, handCount: Int, away: [Bool] = [false, false, false, false],
                turnTimeLeft: Double? = nil, turnLimit: Double = 45, avatars: [Int] = [0, 0, 0, 0],
                isRanked: Bool = false, seatToken: String = "") {
        self.seatToken = seatToken
        self.avatars = avatars
        self.isRanked = isRanked
        self.away = away
        self.turnTimeLeft = turnTimeLeft
        self.turnLimit = turnLimit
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
