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
    /// Masa sahibi oyunu başlatır (dört oyuncu oturmuş olmalı).
    case start(handCount: Int)
    /// Tur: masanın yeni hâli ve yeni çiftler (taş kimlikleri).
    case play(table: [[Int]], pairs: [[Int]])
    case draw
    case pass
    /// El bitince sonraki ele geç.
    case nextHand
    /// Masaya hazır tepki gönder (`Reactions.all` sırası).
    case react(Int)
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
    /// Bir oyuncu tepki gönderdi; koltuk alıcıya göre döndürülmüştür (0 = kendisi).
    case reaction(seat: Int, index: Int)
}

/// Masada gönderilebilen hazır tepkiler. Serbest yazı yok: denetim gerekmez.
public enum Reactions {
    public static let all = [
        "👋 Selam", "👏 Bravo", "😄 Güzel oyun", "🔥 Süper",
        "⏳ Hadi ama", "😅 Eyvah", "🍀 Bol şans", "🙏 Kusura bakma",
    ]
    /// Bir oyuncu bu aralıktan sık tepki gönderemez (saniye).
    public static let cooldown = 2.0
}

/// Masada başka oyuncuların gördüğü profil: reyting, istatistik, kullandığı süsler ve rozetler.
public struct PublicProfile: Codable, Sendable, Equatable {
    public var name: String
    public var avatar: Int
    public var rating: Int
    public var games: Int
    public var wins: Int
    /// `ShopKind.rawValue` → sıra.
    public var equipped: [String: Int]
    /// Kazanılan (satılmayan) ürünler: rozet olarak gösterilir.
    public var badges: [String]

    public init(name: String, avatar: Int, rating: Int, games: Int, wins: Int,
                equipped: [String: Int] = [:], badges: [String] = []) {
        self.name = name
        self.avatar = avatar
        self.rating = rating
        self.games = games
        self.wins = wins
        self.equipped = equipped
        self.badges = badges
    }
}

// MARK: - Profil

/// Oyuncunun hesabı: çip, reyting ve görünüm. Sunucuda saklanır.
public struct PlayerProfile: Codable, Sendable, Equatable {
    /// Hesap kimliği (UUID metni); App Store satın alımlarında hesabı göstermek için (`appAccountToken`).
    public var id: String?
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
    /// Satın alınan ya da kazanılan ürünler (`ShopItem.id`, ör. "rack.4"). Ücretsiz ürünler listede olmasa da sahiplidir.
    public var owned: [String]
    /// Her türde kullanılan ürün: `ShopKind.rawValue` → sıra. Yoksa 0 (varsayılan).
    public var equipped: [String: Int]

    public init(name: String, avatar: Int, chips: Int, rating: Int, games: Int, wins: Int,
                dailyAvailable: Bool, isGuest: Bool, owned: [String] = [], equipped: [String: Int] = [:], id: String? = nil) {
        self.id = id
        self.owned = owned
        self.equipped = equipped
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

extension PlayerProfile {
    public func owns(_ item: ShopItem) -> Bool {
        item.isDefault || owned.contains(item.id)
    }

    public func equipped(_ kind: ShopKind) -> Int {
        equipped[kind.rawValue] ?? 0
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

/// Hesap silme isteği (HTTP `POST /me/delete`). Apple hesabında, Apple'daki bağın da
/// kaldırılması için yeni bir Apple girişinden gelen yetki kodu (authorization code) gönderilir.
public struct AccountDeletion: Codable, Sendable {
    public var appleCode: String?

    public init(appleCode: String?) {
        self.appleCode = appleCode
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
    /// Kullanılacak ürün (sahip olunmalı).
    public var equip: ShopRef?

    public init(name: String? = nil, avatar: Int? = nil, equip: ShopRef? = nil) {
        self.name = name
        self.avatar = avatar
        self.equip = equip
    }
}

/// Gerçek parayla satılan çip paketi (App Store'da tüketilebilir ürün). Fiyatı App Store Connect'te belirlenir.
public struct ChipPack: Sendable, Identifiable, Equatable {
    public let productID: String
    public let chips: Int
    /// Kartta görünen küçük etiket.
    public let tag: String?

    public var id: String { productID }
}

public enum ChipStore {
    public static let packs: [ChipPack] = [
        ChipPack(productID: "com.burakcanerek.okey101.chips.5000", chips: 5_000, tag: nil),
        ChipPack(productID: "com.burakcanerek.okey101.chips.15000", chips: 15_000, tag: "En sevilen"),
        ChipPack(productID: "com.burakcanerek.okey101.chips.50000", chips: 50_000, tag: nil),
        ChipPack(productID: "com.burakcanerek.okey101.chips.150000", chips: 150_000, tag: "En avantajlı"),
    ]

    public static func pack(_ productID: String) -> ChipPack? {
        packs.first { $0.productID == productID }
    }
}

/// Satın alınan çipi hesaba işletme isteği (HTTP `POST /shop/chips`): App Store'un imzalı işlemi.
public struct ChipRedemption: Codable, Sendable {
    public var signedTransaction: String

    public init(signedTransaction: String) {
        self.signedTransaction = signedTransaction
    }
}

/// Mağaza ürün türleri.
public enum ShopKind: String, Codable, Sendable, CaseIterable {
    case rack
    case table
    case tiles
}

/// Bir ürünü gösterir: satın alma (`POST /shop/buy`) ve kullanma (`PATCH /me`) isteklerinde.
public struct ShopRef: Codable, Sendable, Equatable {
    public var kind: ShopKind
    public var index: Int

    public init(kind: ShopKind, index: Int) {
        self.kind = kind
        self.index = index
    }
}

/// Satılmayan, başarıyla açılan ürünlerin koşulu. Bir kez açılan ürün kalıcıdır.
public enum Unlock: Sendable, Equatable {
    /// Reyting bu değere ulaşınca.
    case rating(Int)
    /// Bu kadar hızlı maç kazanınca.
    case wins(Int)

    public func isMet(rating: Int, wins: Int) -> Bool {
        switch self {
        case let .rating(target): rating >= target
        case let .wins(target): wins >= target
        }
    }
}

/// Mağazada bir ürün. Görünüşü uygulamada, tür ve sıraya göre çizilir.
public struct ShopItem: Sendable, Identifiable, Equatable {
    public let kind: ShopKind
    public let index: Int
    public let name: String
    /// Çip fiyatı; kazanılan ürünlerde 0.
    public let price: Int
    public let unlock: Unlock?

    init(_ kind: ShopKind, _ index: Int, _ name: String, price: Int = 0, unlock: Unlock? = nil) {
        self.kind = kind
        self.index = index
        self.name = name
        self.price = price
        self.unlock = unlock
    }

    public var id: String { "\(kind.rawValue).\(index)" }
    public var ref: ShopRef { ShopRef(kind: kind, index: index) }
    /// Herkeste olan varsayılan ürün.
    public var isDefault: Bool { index == 0 }
}

/// Mağaza kataloğu (fiyatları ve koşulları sunucu uygular).
public enum Shop {
    public static let items: [ShopItem] = [
        ShopItem(.rack, 0, "Ceviz"),
        ShopItem(.rack, 1, "Akçaağaç", price: 1_500),
        ShopItem(.rack, 2, "Maun", price: 2_000),
        ShopItem(.rack, 3, "Abanoz", price: 3_000),
        ShopItem(.rack, 4, "Zümrüt", price: 5_000),
        ShopItem(.rack, 5, "Sedef kakma", price: 7_500),
        ShopItem(.rack, 6, "Altın varak", price: 12_000),
        ShopItem(.rack, 7, "Fildişi", price: 25_000),
        ShopItem(.rack, 8, "Kristal", price: 40_000),
        ShopItem(.rack, 9, "Elmas işlemeli", price: 75_000),
        ShopItem(.rack, 10, "Usta", unlock: .rating(1_400)),
        ShopItem(.rack, 11, "Yüzbaşı", unlock: .wins(100)),

        ShopItem(.table, 0, "Klasik yeşil"),
        ShopItem(.table, 1, "Lacivert", price: 2_000),
        ShopItem(.table, 2, "Bordo", price: 3_000),
        ShopItem(.table, 3, "Turkuaz", price: 4_000),
        ShopItem(.table, 4, "Gece", price: 6_000),
        ShopItem(.table, 5, "Kraliyet moru", price: 20_000),
        ShopItem(.table, 6, "Şampiyon", unlock: .wins(50)),

        ShopItem(.tiles, 0, "Klasik"),
        ShopItem(.tiles, 1, "Porselen", price: 2_500),
        ShopItem(.tiles, 2, "Yeşim", price: 4_000),
        ShopItem(.tiles, 3, "Mermer", price: 6_000),
        ShopItem(.tiles, 4, "Kehribar", price: 10_000),
        ShopItem(.tiles, 5, "Altın kenar", price: 30_000),
    ]

    public static func items(_ kind: ShopKind) -> [ShopItem] {
        items.filter { $0.kind == kind }
    }

    public static func item(_ ref: ShopRef) -> ShopItem? {
        items.first { $0.kind == ref.kind && $0.index == ref.index }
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
    /// Döndürülmüş sırayla oyuncuların açık profilleri (bot koltuklarında nil).
    public var profiles: [PublicProfile?]

    public init(code: String, game: KastetGame, names: [String], isBot: [Bool], totals: [Int],
                handNumber: Int, handCount: Int, away: [Bool] = [false, false, false, false],
                turnTimeLeft: Double? = nil, turnLimit: Double = 45, avatars: [Int] = [0, 0, 0, 0],
                isRanked: Bool = false, seatToken: String = "", profiles: [PublicProfile?] = [nil, nil, nil, nil]) {
        self.profiles = profiles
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
