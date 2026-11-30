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
    /// Sahip olunan ıstakalar, virgülle: "0,3,5".
    @Field(key: "racks") var ownedRacks: String
    @Field(key: "rack") var rack: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(name: String) {
        self.name = name
        avatar = Int.random(in: 0..<8)
        chips = Chips.starting
        rating = Chips.startingRating
        games = 0
        wins = 0
        sessionTokenHash = ""
        ownedRacks = "0"
        rack = 0
    }

    var profile: PlayerProfile {
        PlayerProfile(name: name, avatar: avatar, chips: chips, rating: rating, games: games, wins: wins,
                      dailyAvailable: Self.dailyAvailable(lastDaily), isGuest: appleSubject == nil,
                      racks: racks, rack: rack)
    }

    var racks: [Int] {
        get { Array(Set([0] + ownedRacks.split(separator: ",").compactMap { Int($0) })).sorted() }
        set { ownedRacks = Set(newValue + [0]).sorted().map(String.init).joined(separator: ",") }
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

/// Mağaza: sahip olunan ve kullanılan ıstaka.
struct AddRacks: AsyncMigration {
    func prepare(on database: Database) async throws {
        // SQLite tek ALTER'da tek sütun ekler.
        try await database.schema(Player.schema).field("racks", .string, .required, .sql(.default("0"))).update()
        try await database.schema(Player.schema).field("rack", .int, .required, .sql(.default(0))).update()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Player.schema).deleteField("racks").update()
        try await database.schema(Player.schema).deleteField("rack").update()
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
    static let bundleID = Environment.get("APPLE_BUNDLE_ID") ?? "com.burakcanerek.okey101"

    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth")
        auth.post("guest", use: guest)
        auth.post("apple", use: apple)
        auth.post("link", use: link)
        let me = routes.grouped("me")
        me.get(use: profile)
        me.patch(use: update)
        me.post("daily", use: daily)
        me.post("delete", use: delete)
        routes.grouped("shop").post("buy", use: buy)
    }

    func guest(req: Request) async throws -> AuthResponse {
        let body = try req.content.decode(AuthRequest.self)
        guard body.credential.count >= 32 else { throw Abort(.badRequest, reason: "Geçersiz anahtar.") }
        let secret = Secrets.hash(body.credential)
        let player = try await Player.query(on: req.db).filter(\.$guestSecretHash == secret).first()
            ?? {
                let created = Player(name: Player.cleanName(body.name) ?? "Misafir")
                created.guestSecretHash = secret
                return created
            }()
        return try await player.signIn(on: req.db)
    }

    func apple(req: Request) async throws -> AuthResponse {
        let body = try req.content.decode(AuthRequest.self)
        let subject = try await verifyApple(body.credential, on: req)
        let player = try await Player.query(on: req.db).filter(\.$appleSubject == subject).first()
            ?? {
                let created = Player(name: Player.cleanName(body.name) ?? "Oyuncu")
                created.appleSubject = subject
                return created
            }()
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
        try await req.player().profile
    }

    func update(req: Request) async throws -> PlayerProfile {
        let player = try await req.player()
        let body = try req.content.decode(ProfileUpdate.self)
        if let name = Player.cleanName(body.name) { player.name = name }
        if let avatar = body.avatar, (0..<8).contains(avatar) { player.avatar = avatar }
        if let rack = body.rack {
            guard player.racks.contains(rack) else { throw Abort(.forbidden, reason: "Bu ıstakaya sahip değilsin.") }
            player.rack = rack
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
    /// Istaka satın alır ve hemen kullanır. Çip düşümü bir işlemde yapılır.
    func buy(req: Request) async throws -> PlayerProfile {
        let id = try await req.player().requireID()
        let body = try req.content.decode(Purchase.self)
        guard let item = Shop.rack(body.rack) else { throw Abort(.notFound, reason: "Böyle bir ürün yok.") }
        return try await req.db.transaction { db in
            guard let player = try await Player.find(id, on: db) else { throw Abort(.unauthorized) }
            guard !player.racks.contains(item.id) else {
                throw Abort(.conflict, reason: "Bu ıstaka zaten sende.")
            }
            guard player.chips >= item.price else {
                throw Abort(.paymentRequired, reason: "Çipin yetmiyor: \(item.price) çip gerekir.")
            }
            player.chips -= item.price
            player.racks.append(item.id)
            player.rack = item.id
            try await player.save(on: db)
            return player.profile
        }
    }
}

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
