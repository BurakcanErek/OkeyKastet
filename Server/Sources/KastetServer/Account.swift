import Fluent
import JWT
import Foundation
import OkeyEngine
import Vapor

/// Oyuncu hesabı. Apple ile giren oyuncu Apple kimliğiyle (`sub`), misafir telefonda saklanan
/// gizli anahtarla tanınır. Gizli anahtar ve oturum anahtarı veritabanında yalnızca özet (SHA-256) olarak durur.
final class Player: Model, @unchecked Sendable {
    static let schema = "players"

    @ID(key: .id) var id: UUID?
    @OptionalField(key: "apple_subject") var appleSubject: String?
    @OptionalField(key: "guest_secret") var guestSecretHash: String?
    @Field(key: "session_token") var sessionTokenHash: String
    @Field(key: "name") var name: String
    @Field(key: "avatar") var avatar: Int
    @Field(key: "chips") var chips: Int
    @Field(key: "rating") var rating: Int
    @Field(key: "games") var games: Int
    @Field(key: "wins") var wins: Int
    @OptionalField(key: "last_daily") var lastDaily: Date?
    /// Şans çarkının en son çevrildiği an (günde bir).
    @OptionalField(key: "last_spin") var lastSpin: Date?
    /// Arkadaşların bu oyuncuyu eklediği kod (ilk istekte üretilir).
    @OptionalField(key: "friend_code") var friendCode: String?
    /// Uygulamada en son görüldüğü an (arkadaş listesinde "çevrimiçi").
    @OptionalField(key: "last_seen") var lastSeen: Date?
    /// Sahip olunan ürünler, virgülle: "rack.3,table.1".
    @Field(key: "items") var itemsRaw: String
    /// Kullanılan ürünler: "rack:3,table:1".
    @Field(key: "equipped") var equippedRaw: String
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(name: String) {
        self.name = name
        avatar = Int.random(in: 0..<8)
        chips = Self.startingChips
        rating = Chips.startingRating
        games = 0
        wins = 0
        sessionTokenHash = ""
        itemsRaw = ""
        equippedRaw = ""
    }

    /// Yeni hesabın çipi. Denemek için `STARTING_CHIPS` ile artırılabilir.
    static let startingChips = Environment.get("STARTING_CHIPS").flatMap(Int.init) ?? Chips.starting

    var profile: PlayerProfile {
        PlayerProfile(name: name, avatar: avatar, chips: chips, rating: rating, games: games, wins: wins,
                      dailyAvailable: Self.dailyAvailable(lastDaily), isGuest: appleSubject == nil,
                      owned: owned, equipped: equipped, id: id?.uuidString,
                      spinAvailable: Self.dailyAvailable(lastSpin))
    }

    /// Masadaki diğer oyuncuların gördüğü profil.
    var card: PublicProfile {
        PublicProfile(name: name, avatar: avatar, rating: rating, games: games, wins: wins, equipped: equipped,
                      badges: Shop.items.filter { $0.unlock != nil && owned.contains($0.id) }.map(\.id),
                      id: id?.uuidString)
    }

    var owned: [String] {
        get { itemsRaw.split(separator: ",").map(String.init) }
        set { itemsRaw = Array(Set(newValue)).sorted().joined(separator: ",") }
    }

    var equipped: [String: Int] {
        get {
            Dictionary(itemsRawPairs(equippedRaw), uniquingKeysWith: { _, last in last })
        }
        set { equippedRaw = newValue.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ",") }
    }

    private func itemsRawPairs(_ raw: String) -> [(String, Int)] {
        raw.split(separator: ",").compactMap { pair in
            let parts = pair.split(separator: ":")
            guard parts.count == 2, let index = Int(parts[1]) else { return nil }
            return (String(parts[0]), index)
        }
    }

    /// Koşulu sağlanan, kazanılan ürünleri hesaba ekler (bir kez açılan kalıcıdır). Değişiklik olduysa true.
    @discardableResult
    func grantUnlocks() -> Bool {
        let earned = Shop.items.filter { item in
            guard let unlock = item.unlock else { return false }
            return !owned.contains(item.id) && unlock.isMet(rating: rating, wins: wins)
        }
        guard !earned.isEmpty else { return false }
        owned += earned.map(\.id)
        return true
    }

    /// Günlük hediye Türkiye saatine göre her takvim gününde bir kez alınır.
    static func dailyAvailable(_ last: Date?, now: Date = .now) -> Bool {
        guard let last else { return true }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return !calendar.isDate(last, inSameDayAs: now)
    }

    /// Adı temizler: boşluklar kırpılır, en çok 12 karakter.
    static func cleanName(_ name: String?) -> String? {
        let trimmed = String((name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(12))
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Eski istemcilerin ve eski hesapların yer tutucu adları; bunların yerine numara verilir.
    static let placeholderNames: Set<String> = ["sen", "misafir", "oyuncu"]

    /// Önerilen ad kullanılabilir mi? Boş, yer tutucu ya da otomatik numara biçimindeyse hayır.
    static func chosenName(_ name: String?) -> String? {
        guard let cleaned = cleanName(name), !placeholderNames.contains(cleaned.lowercased()),
              !isNumberName(cleaned) else { return nil }
        return cleaned
    }

    /// "K12345" biçimi otomatik adlara ayrılmıştır.
    static func isNumberName(_ name: String) -> Bool {
        let rest = name.dropFirst()
        return name.first.map { $0 == "K" || $0 == "k" } == true && (5...6).contains(rest.count)
            && rest.allSatisfy(\.isASCII) && rest.allSatisfy(\.isNumber)
    }

    /// Yeni hesabın adı: oyuncunun seçtiği ad, yoksa benzersiz numara.
    static func newName(_ suggested: String?, on db: Database) async throws -> String {
        if let chosen = chosenName(suggested) { return chosen }
        return try await uniqueNumberName(on: db)
    }

    /// Kimsenin kullanmadığı bir numara: K + 5 hane; nadiren dolarsa 6 hane.
    static func uniqueNumberName(on db: Database) async throws -> String {
        for attempt in 0..<50 {
            let number = attempt < 30 ? Int.random(in: 10_000...99_999) : Int.random(in: 100_000...999_999)
            let candidate = "K\(number)"
            if try await Player.query(on: db).filter(\.$name == candidate).first() == nil { return candidate }
        }
        throw Abort(.serviceUnavailable, reason: "Ad üretilemedi, tekrar dene.")
    }
}

/// Adı "Sen", "Misafir" ya da "Oyuncu" olan eski hesaplara benzersiz numara verir.
struct AssignNumberNames: AsyncMigration {
    func prepare(on database: Database) async throws {
        for player in try await Player.query(on: database).all()
        where Player.placeholderNames.contains(player.name.lowercased()) {
            player.name = try await Player.uniqueNumberName(on: database)
            try await player.save(on: database)
        }
    }

    func revert(on database: Database) async throws {}
}

struct CreatePlayers: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(Player.schema)
            .id()
            .field("apple_subject", .string)
            .field("guest_secret", .string)
            .field("session_token", .string, .required)
            .field("name", .string, .required)
            .field("avatar", .int, .required)
            .field("chips", .int, .required)
            .field("rating", .int, .required)
            .field("games", .int, .required)
            .field("wins", .int, .required)
            .field("last_daily", .datetime)
            .field("created_at", .datetime)
            .unique(on: "apple_subject")
            .unique(on: "guest_secret")
            .unique(on: "session_token")
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Player.schema).delete()
    }
}

/// Şans çarkı: son çevirme zamanı.
struct AddLastSpin: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(Player.schema).field("last_spin", .datetime).update()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Player.schema).deleteField("last_spin").update()
    }
}

/// Mağaza: sahip olunan ve kullanılan ürünler (ıstaka, masa, taş).
struct AddShopItems: AsyncMigration {
    func prepare(on database: Database) async throws {
        // SQLite tek ALTER'da tek sütun ekler.
        try await database.schema(Player.schema).field("items", .string, .required, .sql(.default(""))).update()
        try await database.schema(Player.schema).field("equipped", .string, .required, .sql(.default(""))).update()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Player.schema).deleteField("items").update()
        try await database.schema(Player.schema).deleteField("equipped").update()
    }
}

// MARK: - Anahtarlar

enum Secrets {
    static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).hex
    }

    /// Tahmin edilemez yeni oturum anahtarı.
    static func newToken() -> String {
        [UInt8].random(count: 32).base64String()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

extension Player {
    /// Oturum anahtarıyla oyuncuyu bulur.
    static func find(token: String, on db: Database) async throws -> Player? {
        guard !token.isEmpty else { return nil }
        return try await Player.query(on: db).filter(\.$sessionTokenHash == Secrets.hash(token)).first()
    }

    /// Yeni oturum açar (eski oturum geçersizleşir) ve yanıtı hazırlar.
    func signIn(on db: Database) async throws -> AuthResponse {
        let token = Secrets.newToken()
        sessionTokenHash = Secrets.hash(token)
        try await save(on: db)
        return AuthResponse(token: token, profile: profile)
    }
}

// MARK: - HTTP uçları

/// Giriş ve profil:
/// - `POST /auth/guest`, `POST /auth/apple` → `AuthResponse`
/// - `GET /me`, `PATCH /me`, `POST /me/daily` → `PlayerProfile` (Authorization: Bearer <token>)
struct AccountRoutes: RouteCollection {
    /// Apple kimlik jetonunun hedef kitlesi: uygulamanın paket kimliği.
    static let bundleID = Environment.get("APPLE_BUNDLE_ID") ?? "com.burakcanerek.okeykastet"

    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth")
        auth.post("guest", use: guest)
        auth.post("apple", use: apple)
        auth.post("link", use: link)
        let me = routes.grouped("me")
        me.get(use: profile)
        me.patch(use: update)
        me.post("daily", use: daily)
        me.post("spin", use: spin)
        me.post("delete", use: delete)
        routes.grouped("shop").post("buy", use: buy)
    }

    func guest(req: Request) async throws -> AuthResponse {
        let body = try req.content.decode(AuthRequest.self)
        guard body.credential.count >= 32 else { throw Abort(.badRequest, reason: "Geçersiz anahtar.") }
        let secret = Secrets.hash(body.credential)
        if let player = try await Player.query(on: req.db).filter(\.$guestSecretHash == secret).first() {
            return try await player.signIn(on: req.db)
        }
        let player = try await Player(name: Player.newName(body.name, on: req.db))
        player.guestSecretHash = secret
        return try await player.signIn(on: req.db)
    }

    func apple(req: Request) async throws -> AuthResponse {
        let body = try req.content.decode(AuthRequest.self)
        let subject = try await verifyApple(body.credential, on: req)
        if let player = try await Player.query(on: req.db).filter(\.$appleSubject == subject).first() {
            return try await player.signIn(on: req.db)
        }
        let player = try await Player(name: Player.newName(body.name, on: req.db))
        player.appleSubject = subject
        return try await player.signIn(on: req.db)
    }

    /// Misafir hesabını Apple kimliğine bağlar: çipler, reyting ve ıstakalar korunur,
    /// hesap artık Apple ile her cihazdan açılır.
    func link(req: Request) async throws -> AuthResponse {
        let player = try await req.player()
        guard player.appleSubject == nil else { throw Abort(.conflict, reason: "Hesabın zaten Apple'a bağlı.") }
        let body = try req.content.decode(AuthRequest.self)
        let subject = try await verifyApple(body.credential, on: req)
        if try await Player.query(on: req.db).filter(\.$appleSubject == subject).first() != nil {
            throw Abort(.conflict, reason: "Bu Apple kimliği başka bir hesapta kullanılıyor. O hesaba Apple ile giriş yapabilirsin.")
        }
        player.appleSubject = subject
        player.guestSecretHash = nil
        return try await player.signIn(on: req.db)
    }

    /// Hesabı ve tüm verisini siler; Apple hesabıysa Apple'daki bağı da kaldırır.
    func delete(req: Request) async throws -> HTTPStatus {
        let player = try await req.player()
        let body = try? req.content.decode(AccountDeletion.self)
        if let subject = player.appleSubject, let code = body?.appleCode {
            await AppleAccount.revoke(code: code, subject: subject, on: req)
        }
        let id = try player.requireID()
        try await Friendship.query(on: req.db).group(.or) { group in
            group.filter(\.$requester == id).filter(\.$addressee == id)
        }.delete()
        try await Message.query(on: req.db).group(.or) { group in
            group.filter(\.$sender == id).filter(\.$recipient == id)
        }.delete()
        try await Block.query(on: req.db).group(.or) { group in
            group.filter(\.$blocker == id).filter(\.$blocked == id)
        }.delete()
        try await player.delete(on: req.db)
        return .noContent
    }

    private func verifyApple(_ credential: String, on req: Request) async throws -> String {
        do {
            return try await req.jwt.apple.verify(credential, applicationIdentifier: Self.bundleID).subject.value
        } catch {
            req.logger.warning("Apple girişi doğrulanamadı: \(error)")
            throw Abort(.unauthorized, reason: "Apple girişi doğrulanamadı.")
        }
    }

    func profile(req: Request) async throws -> PlayerProfile {
        let player = try await req.player()
        if player.grantUnlocks() { try await player.save(on: req.db) }
        return player.profile
    }

    func update(req: Request) async throws -> PlayerProfile {
        let player = try await req.player()
        let body = try req.content.decode(ProfileUpdate.self)
        if let name = Player.cleanName(body.name), name != player.name {
            guard !Player.isNumberName(name) else {
                throw Abort(.badRequest, reason: "K ve rakamlardan oluşan adlar otomatik verilir; başka bir ad seç.")
            }
            player.name = name
        }
        if let avatar = body.avatar, (0..<8).contains(avatar) { player.avatar = avatar }
        if let ref = body.equip {
            guard let item = Shop.item(ref), player.profile.owns(item) else {
                throw Abort(.forbidden, reason: "Bu ürüne sahip değilsin.")
            }
            player.equipped[ref.kind.rawValue] = ref.index
        }
        try await player.save(on: req.db)
        return player.profile
    }

    func daily(req: Request) async throws -> PlayerProfile {
        let player = try await req.player()
        guard Player.dailyAvailable(player.lastDaily) else {
            throw Abort(.conflict, reason: "Bugünün hediyesini aldın; yarın yine gel.")
        }
        player.chips += Chips.daily
        player.lastDaily = .now
        try await player.save(on: req.db)
        return player.profile
    }
}

extension AccountRoutes {
    /// Ürünü satın alır ve hemen kullanır. Çip düşümü bir işlemde yapılır.
    func buy(req: Request) async throws -> PlayerProfile {
        let id = try await req.player().requireID()
        let body = try req.content.decode(ShopRef.self)
        guard let item = Shop.item(body) else { throw Abort(.notFound, reason: "Böyle bir ürün yok.") }
        guard item.unlock == nil else { throw Abort(.forbidden, reason: "Bu ürün satılmaz; koşulunu sağlayınca açılır.") }
        return try await req.db.transaction { db in
            guard let player = try await Player.find(id, on: db) else { throw Abort(.unauthorized) }
            guard !player.profile.owns(item) else { throw Abort(.conflict, reason: "Bu ürün zaten sende.") }
            guard player.chips >= item.price else {
                throw Abort(.paymentRequired, reason: "Çipin yetmiyor: \(item.price) çip gerekir.")
            }
            player.chips -= item.price
            player.owned.append(item.id)
            player.equipped[item.kind.rawValue] = item.index
            try await player.save(on: db)
            return player.profile
        }
    }
}

extension AccountRoutes {
    /// Günlük şans çarkı: dilimi sunucu seçer, çip eklenir. Türkiye saatine göre günde bir.
    func spin(req: Request) async throws -> SpinResult {
        let id = try await req.player().requireID()
        return try await req.db.transaction { db in
            guard let player = try await Player.find(id, on: db) else { throw Abort(.unauthorized) }
            guard Player.dailyAvailable(player.lastSpin) else {
                throw Abort(.conflict, reason: "Bugün çarkı çevirdin; yarın yine gel.")
            }
            var rng = SystemRandomNumberGenerator()
            let slice = LuckyWheel.pick(using: &rng)
            let chips = LuckyWheel.slices[slice].chips
            player.chips += chips
            player.lastSpin = .now
            try await player.save(on: db)
            return SpinResult(slice: slice, chips: chips, profile: player.profile)
        }
    }
}

extension SpinResult: Content {}

extension Request {
    /// Bearer anahtarının sahibi; yoksa 401.
    func player() async throws -> Player {
        guard let token = headers.bearerAuthorization?.token,
              let player = try await Player.find(token: token, on: db) else {
            throw Abort(.unauthorized, reason: "Oturum geçersiz; yeniden giriş yap.")
        }
        return player
    }
}

extension AuthResponse: Content {}
extension PlayerProfile: Content {}
