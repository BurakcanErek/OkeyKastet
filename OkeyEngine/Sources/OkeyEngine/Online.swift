/// Çevrimiçi masa: sunucu ile uygulama arasındaki mesajlar (WebSocket üzerinden JSON).
/// Sunucu hakemdir: oyunun tamamını o tutar, hamleleri motorla doğrular,
/// her oyuncuya yalnızca görmesi gerekeni (`KastetGame.view(for:)`) gönderir.

/// Uygulamadan sunucuya.
public enum ClientMessage: Codable, Sendable, Equatable {
    /// Bağlantının ilk mesajı: giriş yapınca alınan oturum anahtarı (`AuthResponse.token`).
    case auth(token: String)
    /// Yeni özel masa kur; kuran 0. koltuğa oturur ve masa sahibidir. Ad ve avatar profilden gelir.
    case create
    /// Özel, karşılıklı iki takım. Eski sunucuda sessizce klasik masa kurulmasın.
    case createPaired
    /// Davet koduyla masaya katıl.
    case join(code: String, supportsPairs: Bool? = nil, partnerInviteID: String? = nil)
    /// Masa sahibi oyun başlamadan konuğu karşısına alır.
    case choosePartner(seat: Int)
    /// Hızlı maç sırasına gir: 4 gerçek oyuncu toplanınca (ya da süre dolunca botlarla) masa başlar.
    case quickMatch
    /// Eşli hızlı maç: tek başına ara, bir arkadaşını çağır veya kendine gelen daveti kabul et.
    case quickPaired
    case invitePaired(friendID: String)
    case acceptPaired(inviteID: String)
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
    /// Deneme: masa sahibi boş koltuklara bot oturtur (yalnızca özel masada, oyun başlamadan).
    case addBots
    /// Masa sahibi bekleme odasında boş bir koltuğa bot oturtur (yalnızca özel masada).
    case addBot(seat: Int)
    /// Masa sahibi bekleme odasındaki bir botu kaldırır; koltuk arkadaş için boşalır.
    case removeBot(seat: Int)
    /// Masa sahibi bekleme odasındaki bir oyuncuyu masadan çıkarır; o oyuncu bu masaya yeniden katılamaz.
    case kick(seat: Int)
    /// Sıra bendeyken çiple ek süre al (`TurnTime`).
    case extendTurn
    /// Masa sohbetine yazı gönder (`TableChat`). Sunucu süzer ve engellenenlere iletmez.
    case chat(String)
    /// Çiple rakibe bir şey fırlat. Koltuk gönderene göredir (1 = sağındaki, 2 = karşısındaki, 3 = solundaki).
    case throwItem(Throwable, seat: Int)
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
    /// Hızlı maç sırasında bekleyen oyuncu sayısı (4 olunca masa kurulur). `botsIn`: kaç saniye sonra
    /// eksik koltuklara bot oturup masanın kurulacağı (eski sunucularda yok).
    case matching(players: Int, botsIn: Int? = nil)
    case partnerPending(name: String, expiresIn: Int)
    case pairedMatching(players: Int, partner: String?, botsIn: Int)
    /// Hızlı maç bitti: çip ve reyting değişimi, güncel profil.
    case result(MatchResult)
    /// Bir oyuncu tepki gönderdi; koltuk alıcıya göre döndürülmüştür (0 = kendisi).
    case reaction(seat: Int, index: Int)
    /// Ek süre alındı; güncel çip bakiyesi.
    case turnExtended(chips: Int)
    /// Masa sohbeti: koltuk alıcıya göre döndürülmüştür (0 = kendisi); yazı küfür süzgecinden geçmiştir.
    case chat(seat: Int, text: String)
    /// Biri birine bir şey fırlattı; iki koltuk da alıcıya göre döndürülmüştür (0 = kendisi).
    case thrown(Throwable, from: Int, to: Int)
    /// Fırlatmanın çipi alındı: güncel bakiye ve bu elde kalan hak (yalnızca fırlatana gider).
    case throwPaid(chips: Int, left: Int)
}

/// Reyting seviyeleri (FACEIT tarzı, 1–10). `lowerBounds[n]`: n+1. seviyenin başladığı reyting.
public enum Level {
    public static let lowerBounds = [0, 500, 750, 900, 1050, 1150, 1300, 1500, 1750, 2000]
    public static let max = 10

    /// Reytingin seviyesi (1–10).
    public static func of(_ rating: Int) -> Int {
        (lowerBounds.lastIndex { rating >= $0 } ?? 0) + 1
    }

    /// Bir sonraki seviyeye kalan puan; son seviyede nil.
    public static func pointsToNext(_ rating: Int) -> Int? {
        let level = of(rating)
        return level >= max ? nil : lowerBounds[level] - rating
    }

    /// Seviye içindeki ilerleme (0–1); son seviyede 1.
    public static func progress(_ rating: Int) -> Double {
        let level = of(rating)
        guard level < max else { return 1 }
        let low = lowerBounds[level - 1], high = lowerBounds[level]
        return Double(rating - low) / Double(high - low)
    }
}

/// Arkadaş masasında masa sahibinin seçebileceği el sayısı.
public enum TableHands {
    public static let range = 1...10
    public static let standard = 5
}

/// Çiple ek süre: sıra sendeyken her turda en çok `maxPerTurn` kez.
public enum TurnTime {
    public static let extraSeconds = 30
    public static let cost = 50
    public static let maxPerTurn = 1
}

/// Masada gönderilebilen hazır tepkiler (serbest yazı için `TableChat`).
public enum Reactions {
    /// Ağda yalnızca sıra numarası gönderilir. Yeni tepkileri daima sona ekle, eskileri silme ya da değiştirme:
    /// eski sürümler aynı numaraya kendi yazısını gösterir. Seçicide görünenler `palette` listesindedir.
    public static let all = [
        "👋 Selam", "👏 Bravo", "😄 Güzel oyun", "🔥 Süper",
        "⏳ Seri lütfen", "😅 Eyvah", "🍀 Bol şans", "🙏 Kusura bakma",
        "😂 Bu el yalan", "😎 Kolaydı", "🫖 Çaylar benden", "🥶 Elim buz",
        "🐌 Bayrama biter mi?", "🎓 Ders bedava", "👑 Masa benim",
        "🐣 Acemi şansı", "🥱 Uykum geldi", "🧻 Mendil vereyim",
    ]
    /// Seçicide gösterilen tepkiler (`all` sıraları), gösterim sırasıyla.
    public static let palette = [0, 1, 6, 8, 9, 11, 12, 13, 14, 15, 16, 17]
    /// Bir oyuncu bu aralıktan sık tepki gönderemez (saniye).
    public static let cooldown = 2.0
}

/// Masada çiple rakibe fırlatılabilenler. Yalnızca görseldir, oyuna etkisi yoktur.
/// Ağda adı gönderilir: bilmeyen sürüm mesajı yok sayar.
public enum Throwable: String, Codable, Sendable, CaseIterable {
    case balloon, tomato, slipper

    /// Çip fiyatı (sunucu alır).
    public var cost: Int {
        switch self {
        case .balloon: 50
        case .tomato: 75
        case .slipper: 100
        }
    }

    /// Bir oyuncu bir elde en çok bu kadar fırlatabilir.
    public static let maxPerHand = 3
    /// İki fırlatma arasında en az bu kadar beklenir (saniye).
    public static let cooldown = 3.0
}

/// Masa sohbeti (serbest yazı): sunucu küfürleri yıldızlar, engellenen oyuncuya iletmez;
/// oyuncu masada birini susturabilir ve şikayet edebilir.
public enum TableChat {
    /// Bir mesajın en çok uzunluğu.
    public static let maxLength = 120
    /// İki mesaj arasında en az bu kadar beklenir (saniye).
    public static let cooldown = 1.0
    /// Bir dakikada en çok bu kadar mesaj.
    public static let perMinute = 15
}

/// Masada başka oyuncuların gördüğü profil: reyting, istatistik, kullandığı süsler ve rozetler.
public struct PublicProfile: Codable, Sendable, Equatable {
    /// Hesap kimliği (arkadaş ekleme ve engelleme için).
    public var id: String?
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
                equipped: [String: Int] = [:], badges: [String] = [], id: String? = nil) {
        self.id = id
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
    public static let adReward = 100
    public static let adsPerDay = 3
    /// Hızlı maçın el sayısı.
    public static let quickHands = 1
    /// Hızlı maç ödülü (sıraya göre, 4 gerçek oyuncu): 1. 150, 2. 50. Kimseden çip alınmaz, kimse çip kaybetmez;
    /// özel masada çip verilmez.
    public static let rewards = [150, 50, 0, 0]
    /// Hızlı maçta sıradaki ilk oyuncu bu kadar bekleyince eksik koltuklara bot oturur.
    public static let quickFillSeconds = 10

    /// Kendi hamlesini yapan oyuncular arasındaki sıraya göre ödül.
    /// İki katılımcı yoksa maç alıştırmadır (ödül ve reyting yok).
    public static func rewards(forHumans humans: Int) -> [Int] {
        switch humans {
        case 4...: Chips.rewards
        case 3: [100, 50, 0]
        case 2: [100, 0]
        default: [0]
        }
    }
    public static let startingRating = 800
}

/// Ödüllü reklam hakkı. Sunucu sadece kendi doğruladığı işlemleri sayar.
public struct AdRewardStatus: Codable, Sendable {
    public let used: Int
    public let balance: Int
    public let adUnitID: String?
    public let ticket: String?
    public let credited: Bool

    public init(used: Int, balance: Int, adUnitID: String?, ticket: String? = nil, credited: Bool = false) {
        self.used = used
        self.balance = balance
        self.adUnitID = adUnitID
        self.ticket = ticket
        self.credited = credited
    }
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
        ChipPack(productID: "com.burakcanerek.okeykastet.pack.5000", chips: 5_000, tag: nil),
        ChipPack(productID: "com.burakcanerek.okeykastet.pack.15000", chips: 15_000, tag: "En sevilen"),
        ChipPack(productID: "com.burakcanerek.okeykastet.pack.50000", chips: 50_000, tag: nil),
        ChipPack(productID: "com.burakcanerek.okeykastet.pack.150000", chips: 150_000, tag: "En avantajlı"),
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

/// Her takımın iki parçası ayrı satılır. Ürün numaraları kayıtlı hesaplarda da kullanılır.
public enum Atelier: CaseIterable, Sendable {
    case iznik, atlas, court, noir

    public var rack: ShopItem {
        switch self {
        case .iznik: ShopItem(.rack, 12, "İznik", price: 50_000, atelier: self)
        case .atlas: ShopItem(.rack, 13, "Gök Atlası", price: 65_000, atelier: self)
        case .court: ShopItem(.rack, 14, "Saltanat", price: 80_000, atelier: self)
        case .noir: ShopItem(.rack, 15, "Kara Elmas", price: 100_000, atelier: self)
        }
    }

    public var tiles: ShopItem {
        switch self {
        case .iznik: ShopItem(.tiles, 6, "Mavi Lale", price: 30_000, atelier: self)
        case .atlas: ShopItem(.tiles, 7, "Ay Tozu", price: 35_000, atelier: self)
        case .court: ShopItem(.tiles, 8, "Yakut", price: 45_000, atelier: self)
        case .noir: ShopItem(.tiles, 9, "Oniks", price: 50_000, atelier: self)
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
    public let atelier: Atelier?

    init(_ kind: ShopKind, _ index: Int, _ name: String, price: Int = 0, unlock: Unlock? = nil,
         atelier: Atelier? = nil) {
        self.kind = kind
        self.index = index
        self.name = name
        self.price = price
        self.unlock = unlock
        self.atelier = atelier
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

        ShopItem(.table, 0, "Çay Bahçesi"),
        ShopItem(.table, 1, "Boğaz Gecesi", price: 2_000),
        ShopItem(.table, 2, "Nar Çiçeği", price: 3_000),
        ShopItem(.table, 3, "İznik Avlusu", price: 4_000),
        ShopItem(.table, 4, "Kara Elmas", price: 6_000),
        ShopItem(.table, 5, "Taç", price: 20_000),
        ShopItem(.table, 6, "Zafer", unlock: .wins(50)),

        ShopItem(.tiles, 0, "Klasik"),
        ShopItem(.tiles, 1, "Porselen", price: 2_500),
        ShopItem(.tiles, 2, "Yeşim", price: 4_000),
        ShopItem(.tiles, 3, "Mermer", price: 6_000),
        ShopItem(.tiles, 4, "Kehribar", price: 10_000),
        ShopItem(.tiles, 5, "Altın kenar", price: 30_000),
    ] + Atelier.allCases.flatMap { [$0.rack, $0.tiles] }

    public static func items(_ kind: ShopKind) -> [ShopItem] {
        items.filter { $0.kind == kind }
    }

    public static func item(_ ref: ShopRef) -> ShopItem? {
        items.first { $0.kind == ref.kind && $0.index == ref.index }
    }
}

public struct MatchResult: Codable, Sendable, Equatable {
    /// Maçta kazanılan çip (ödül; hiç eksi olmaz).
    public var chips: Int
    public var rating: Int
    /// Sıra (gerçek oyuncular arasında, 1-4).
    public var place: Int
    /// Oyuncunun bakışından kesin dereceler. Botlar ve hamlesiz koltuklar sırasızdır.
    public var seatPlaces: [Int?]?
    public var profile: PlayerProfile
    /// İki gerçek oyuncu katılmadıysa çip ve reyting işlenmez.
    public var practice: Bool?
    /// Bu oyuncu hiç geçerli hamle göndermedi. Eski sunucularda alan yoktur.
    public var inactive: Bool?

    public init(chips: Int, rating: Int, place: Int, profile: PlayerProfile, practice: Bool? = nil) {
        self.chips = chips
        self.rating = rating
        self.place = place
        self.profile = profile
        self.practice = practice
    }
}

public struct OnlineLobby: Codable, Sendable, Equatable {
    public var code: String
    /// Alanı göndermeyen önceki sürümlerde masa bireyseldir.
    public var paired: Bool?
    /// Bu oyuncunun koltuğu (sunucudaki gerçek sıra).
    public var seat: Int
    /// Koltuklardaki adlar (boş koltuk nil).
    public var names: [String?]
    public var hostSeat: Int
    /// Koltuklardaki avatarlar.
    public var avatars: [Int]
    /// Bu oyuncunun gizli anahtarı: bağlantı koparsa `rejoin` ile aynı koltuğa dönmek için.
    public var token: String
    /// Koltukta bot mu oturuyor (eski sunucularda yok).
    public var bots: [Bool]?

    public init(code: String, seat: Int, names: [String?], hostSeat: Int, avatars: [Int] = [0, 0, 0, 0],
                token: String = "", bots: [Bool]? = nil, paired: Bool? = nil) {
        self.paired = paired
        self.avatars = avatars
        self.bots = bots
        self.code = code
        self.seat = seat
        self.names = names
        self.hostSeat = hostSeat
        self.token = token
    }
}

public struct OnlineState: Codable, Sendable {
    public var code: String
    public var paired: Bool?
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
    /// Hızlı maç (ödüllü, reytingli) mı?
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
    /// Bu turda daha kaç kez ek süre alınabilir (sıradaki oyuncu için).
    public var extensionsLeft: Int
    /// Bu oyuncunun bu elde kalan fırlatma hakkı. Eski sunucularda alan yoktur: fırlatma gösterilmez.
    public var throwsLeft: Int?

    public init(code: String, game: KastetGame, names: [String], isBot: [Bool], totals: [Int],
                handNumber: Int, handCount: Int, away: [Bool] = [false, false, false, false],
                turnTimeLeft: Double? = nil, turnLimit: Double = 45, avatars: [Int] = [0, 0, 0, 0],
                isRanked: Bool = false, seatToken: String = "", profiles: [PublicProfile?] = [nil, nil, nil, nil],
                extensionsLeft: Int = 0, paired: Bool? = nil, throwsLeft: Int? = nil) {
        self.throwsLeft = throwsLeft
        self.paired = paired
        self.extensionsLeft = extensionsLeft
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

// MARK: - Arkadaşlar

/// Arkadaş listesindeki bir oyuncu.
public struct FriendInfo: Codable, Sendable, Equatable, Identifiable {
    /// Oyuncunun hesap kimliği (UUID metni).
    public var id: String
    public var name: String
    public var avatar: Int
    public var rating: Int
    public var games: Int
    public var wins: Int
    /// Son bir dakika içinde uygulamada görüldü mü?
    public var online: Bool

    public init(id: String, name: String, avatar: Int, rating: Int, games: Int, wins: Int, online: Bool) {
        self.id = id
        self.name = name
        self.avatar = avatar
        self.rating = rating
        self.games = games
        self.wins = wins
        self.online = online
    }
}

/// Bir arkadaşın masaya çağrısı (2 dakika geçerli).
public struct TableInvite: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var from: String
    public var avatar: Int
    /// Masa kodu.
    public var code: String

    public var asPartner: Bool?

    public init(id: String, from: String, avatar: Int, code: String, asPartner: Bool? = nil) {
        self.asPartner = asPartner
        self.id = id
        self.from = from
        self.avatar = avatar
        self.code = code
    }
}

/// Sadece davet edilen hesaba iletilir. Bir özel masa kodu içermez.
public struct QuickInvite: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let from: String
    public let avatar: Int

    public init(id: String, from: String, avatar: Int) {
        self.id = id
        self.from = from
        self.avatar = avatar
    }
}

/// `GET /friends`: oyuncu kodu, arkadaşlar, bekleyen istekler ve masaya çağrılar.
public struct FriendsResponse: Codable, Sendable, Equatable {
    /// Bu oyuncunun arkadaş kodu (başkaları bununla ekler).
    public var code: String
    public var friends: [FriendInfo]
    /// Bu oyuncuya gelen istekler.
    public var incoming: [FriendInfo]
    /// Bu oyuncunun gönderdiği, kabul bekleyen istekler.
    public var outgoing: [FriendInfo]
    public var invites: [TableInvite]
    /// Eski sunucular bu alanı göndermez. Eski uygulamalar özel masa sanıp katılamaz.
    public var quickInvites: [QuickInvite]?
    /// Okunmamış mesaj sayıları: arkadaş kimliği → sayı.
    public var unread: [String: Int]

    public init(code: String, friends: [FriendInfo], incoming: [FriendInfo], outgoing: [FriendInfo], invites: [TableInvite],
                unread: [String: Int] = [:]) {
        self.unread = unread
        self.code = code
        self.friends = friends
        self.incoming = incoming
        self.outgoing = outgoing
        self.invites = invites
    }
}

/// `POST /friends/add`: arkadaş koduyla istek gönder (karşı taraf zaten istek gönderdiyse arkadaş olunur).
public struct FriendAdd: Codable, Sendable {
    /// Arkadaş kodu; ya da masada tanışılan oyuncu için hesap kimliği (`id`).
    public var code: String?
    public var id: String?

    public init(code: String? = nil, id: String? = nil) {
        self.code = code
        self.id = id
    }
}

/// `POST /friends/accept` ve `/friends/remove`: isteği kabul et; isteği reddet, geri çek ya da arkadaşlıktan çıkar.
public struct FriendAction: Codable, Sendable {
    /// Karşı oyuncunun kimliği.
    public var id: String

    public init(id: String) {
        self.id = id
    }
}

/// `POST /friends/invite`: bir arkadaşı özel masaya çağır.
public struct FriendInvite: Codable, Sendable {
    public var id: String
    public var code: String

    public var asPartner: Bool?

    public init(id: String, code: String, asPartner: Bool? = nil) {
        self.asPartner = asPartner
        self.id = id
        self.code = code
    }
}

// MARK: - Sıralama

public struct LeaderRow: Codable, Sendable, Equatable, Identifiable {
    public var rank: Int
    public var id: String
    public var name: String
    public var avatar: Int
    public var rating: Int
    public var games: Int
    public var wins: Int

    public init(rank: Int, id: String, name: String, avatar: Int, rating: Int, games: Int, wins: Int) {
        self.rank = rank
        self.id = id
        self.name = name
        self.avatar = avatar
        self.rating = rating
        self.games = games
        self.wins = wins
    }
}

/// `GET /leaderboard`: en az bir hızlı maç oynamış oyuncular arasında reytinge göre ilk 50 ve bu oyuncunun sırası.
public struct Leaderboard: Codable, Sendable, Equatable {
    public var top: [LeaderRow]
    /// Bu oyuncu (henüz maç oynamadıysa nil).
    public var me: LeaderRow?

    public init(top: [LeaderRow], me: LeaderRow?) {
        self.top = top
        self.me = me
    }
}

// MARK: - Mesajlar

/// Arkadaşlar arası mesaj.
public struct ChatMessage: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    /// Gönderenin hesap kimliği.
    public var from: String
    public var text: String
    /// Gönderilme zamanı (1970'ten beri saniye).
    public var sentAt: Double

    public init(id: String, from: String, text: String, sentAt: Double) {
        self.id = id
        self.from = from
        self.text = text
        self.sentAt = sentAt
    }
}

/// `POST /messages`: arkadaşa mesaj.
public struct SendMessage: Codable, Sendable {
    /// Alıcının hesap kimliği.
    public var to: String
    public var text: String

    public init(to: String, text: String) {
        self.to = to
        self.text = text
    }
}

public enum Chat {
    /// Bir mesajın en çok uzunluğu.
    public static let maxLength = 300
}

/// `POST /reports`: oyuncuyu (isteğe bağlı olarak bir mesajını) şikayet et.
public struct Report: Codable, Sendable {
    public var id: String
    public var messageID: String?
    public var reason: String

    public init(id: String, messageID: String?, reason: String) {
        self.id = id
        self.messageID = messageID
        self.reason = reason
    }
}

/// `GET /conversations`: arkadaşlarla yazışmalar, en yenisi önce.
public struct Conversation: Codable, Sendable, Equatable, Identifiable {
    public var friend: FriendInfo
    public var last: ChatMessage
    public var unread: Int

    public var id: String { friend.id }

    public init(friend: FriendInfo, last: ChatMessage, unread: Int) {
        self.friend = friend
        self.last = last
        self.unread = unread
    }
}
