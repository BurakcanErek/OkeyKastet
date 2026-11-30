import Fluent
import Foundation
import OkeyEngine
import Vapor

/// Arkadaşlar arası mesaj. Yalnızca arkadaşlar yazışabilir; engellenen oyuncu yazamaz ve eklenemez.
final class Message: Model, @unchecked Sendable {
    static let schema = "messages"

    @ID(key: .id) var id: UUID?
    @Field(key: "sender") var sender: UUID
    @Field(key: "recipient") var recipient: UUID
    @Field(key: "text") var text: String
    @Field(key: "read") var read: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(sender: UUID, recipient: UUID, text: String) {
        self.sender = sender
        self.recipient = recipient
        self.text = text
        read = false
    }

    var chat: ChatMessage {
        ChatMessage(id: id?.uuidString ?? "", from: sender.uuidString, text: text,
                    sentAt: (createdAt ?? .now).timeIntervalSince1970)
    }
}

/// Engelleme: engellenen oyuncu engelleyene mesaj atamaz, arkadaş isteği gönderemez.
final class Block: Model, @unchecked Sendable {
    static let schema = "blocks"

    @ID(key: .id) var id: UUID?
    @Field(key: "blocker") var blocker: UUID
    @Field(key: "blocked") var blocked: UUID
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(blocker: UUID, blocked: UUID) {
        self.blocker = blocker
        self.blocked = blocked
    }
}

/// Şikayetler: incelenmek üzere saklanır (Apple, kullanıcı içeriği olan uygulamalarda bunu ister).
final class PlayerReport: Model, @unchecked Sendable {
    static let schema = "reports"

    @ID(key: .id) var id: UUID?
    @Field(key: "reporter") var reporter: UUID
    @Field(key: "reported") var reported: UUID
    /// Şikayet edilen mesajın o anki metni (mesaj sonradan silinse de kalsın).
    @OptionalField(key: "message_text") var messageText: String?
    @Field(key: "reason") var reason: String
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(reporter: UUID, reported: UUID, messageText: String?, reason: String) {
        self.reporter = reporter
        self.reported = reported
        self.messageText = messageText
        self.reason = reason
    }
}

struct CreateMessaging: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(Message.schema)
            .id()
            .field("sender", .uuid, .required)
            .field("recipient", .uuid, .required)
            .field("text", .string, .required)
            .field("read", .bool, .required)
            .field("created_at", .datetime)
            .create()
        try await database.schema(Block.schema)
            .id()
            .field("blocker", .uuid, .required)
            .field("blocked", .uuid, .required)
            .field("created_at", .datetime)
            .unique(on: "blocker", "blocked")
            .create()
        try await database.schema(PlayerReport.schema)
            .id()
            .field("reporter", .uuid, .required)
            .field("reported", .uuid, .required)
            .field("message_text", .string)
            .field("reason", .string, .required)
            .field("created_at", .datetime)
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(PlayerReport.schema).delete()
        try await database.schema(Block.schema).delete()
        try await database.schema(Message.schema).delete()
    }
}

/// Basit küfür süzgeci: bilinen kaba sözcükler yıldızlanır. Kökle başlayan sözcükler de yakalanır
/// ("siktir", "sikerim"...); masum sözcüklerle karışabilecek kısa kökler yalnızca tam eşleşir.
enum ProfanityFilter {
    private static let stems = [
        "orospu", "siktir", "sikerim", "sikeyim", "sikim", "sikik", "sikiş", "yarrak", "yarak", "amına", "amina",
        "amcık", "amcik", "pezevenk", "yavşak", "yavsak", "kahpe", "ibne", "gavat", "kaltak", "şerefsiz",
        "serefsiz", "piçlik", "götveren", "gotveren", "dalyarak", "fuck", "shit", "bitch",
    ]
    private static let exact: Set<String> = ["amk", "aq", "mk", "oç", "oc", "piç", "pic", "sik", "göt", "got", "amq", "sg"]

    static func clean(_ text: String) -> String {
        let locale = Locale(identifier: "tr_TR")
        return text.split(separator: " ", omittingEmptySubsequences: false).map { word -> String in
            let bare = word.lowercased(with: locale).filter { $0.isLetter }
            guard !bare.isEmpty, exact.contains(bare) || stems.contains(where: bare.hasPrefix) else { return String(word) }
            return String(repeating: "*", count: word.count)
        }.joined(separator: " ")
    }
}

/// Mesaj hızı sınırı: saniyede bir, dakikada en çok 20.
actor MessageLimiter {
    private var history: [UUID: [Date]] = [:]

    func allow(_ player: UUID) -> Bool {
        let now = Date.now
        var sent = (history[player] ?? []).filter { now.timeIntervalSince($0) < 60 }
        guard sent.count < 20, sent.last.map({ now.timeIntervalSince($0) >= 1 }) ?? true else { return false }
        sent.append(now)
        history[player] = sent
        return true
    }
}

/// - `GET /messages/:id?after=<saniye>` → `[ChatMessage]` (son 50; gelenleri okundu sayar)
/// - `POST /messages` (`SendMessage`) → `ChatMessage`
/// - `POST /friends/block` (`FriendAction`), `POST /reports` (`Report`)
struct MessageRoutes: RouteCollection {
    let limiter: MessageLimiter

    func boot(routes: RoutesBuilder) throws {
        routes.get("messages", ":id", use: history)
        routes.get("conversations", use: conversations)
        routes.post("messages", use: send)
        routes.grouped("friends").post("block", use: block)
        routes.post("reports", use: report)
    }

    func history(req: Request) async throws -> [ChatMessage] {
        let me = try await req.player().requireID()
        guard let other = req.parameters.get("id").flatMap(UUID.init(uuidString:)) else { throw Abort(.badRequest) }
        var query = Message.query(on: req.db).group(.or) { group in
            group.group(.and) { $0.filter(\.$sender == me).filter(\.$recipient == other) }
            group.group(.and) { $0.filter(\.$sender == other).filter(\.$recipient == me) }
        }
        if let after = req.query[Double.self, at: "after"] {
            query = query.filter(\.$createdAt > Date(timeIntervalSince1970: after))
        }
        let rows = try await query.sort(\.$createdAt, .descending).limit(50).all().reversed()
        // Okundu say.
        try await Message.query(on: req.db)
            .filter(\.$sender == other).filter(\.$recipient == me).filter(\.$read == false)
            .set(\.$read, to: true).update()
        return rows.map(\.chat)
    }

    /// Arkadaşlarla son yazışmalar: her arkadaş için son mesaj ve okunmamış sayısı.
    func conversations(req: Request) async throws -> [Conversation] {
        let me = try await req.player().requireID()
        let rows = try await Message.query(on: req.db).group(.or) { group in
            group.filter(\.$sender == me).filter(\.$recipient == me)
        }.sort(\.$createdAt, .descending).limit(500).all()
        var latest: [UUID: Message] = [:]
        var unread: [UUID: Int] = [:]
        for row in rows {
            let other = row.sender == me ? row.recipient : row.sender
            if latest[other] == nil { latest[other] = row }
            if row.recipient == me, !row.read { unread[other, default: 0] += 1 }
        }
        let friendships = try await Friendship.query(on: req.db).filter(\.$accepted == true).group(.or) { group in
            group.filter(\.$requester == me).filter(\.$addressee == me)
        }.all()
        let friendIDs = Set(friendships.map { $0.other(than: me) })
        let people = try await Player.query(on: req.db).filter(\.$id ~~ Array(latest.keys.filter(friendIDs.contains))).all()
        return people.compactMap { person -> Conversation? in
            guard let id = person.id, let last = latest[id] else { return nil }
            return Conversation(friend: person.friendInfo(), last: last.chat, unread: unread[id] ?? 0)
        }
        .sorted { $0.last.sentAt > $1.last.sentAt }
    }

    func send(req: Request) async throws -> ChatMessage {
        let me = try await req.player().requireID()
        let body = try req.content.decode(SendMessage.self)
        guard let other = UUID(uuidString: body.to) else { throw Abort(.badRequest) }
        let text = body.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Abort(.badRequest, reason: "Boş mesaj gönderilemez.") }
        guard text.count <= Chat.maxLength else {
            throw Abort(.badRequest, reason: "Mesaj en çok \(Chat.maxLength) karakter olabilir.")
        }
        guard try await areFriends(me, other, on: req.db) else {
            throw Abort(.forbidden, reason: "Yalnızca arkadaşlarına mesaj gönderebilirsin.")
        }
        guard try await !isBlocked(between: me, other, on: req.db) else {
            throw Abort(.forbidden, reason: "Bu oyuncuya mesaj gönderilemiyor.")
        }
        guard await limiter.allow(me) else { throw Abort(.tooManyRequests, reason: "Biraz yavaş; çok hızlı yazıyorsun.") }
        let message = Message(sender: me, recipient: other, text: ProfanityFilter.clean(text))
        try await message.create(on: req.db)
        return message.chat
    }

    /// Engeller: arkadaşlık biter, yazışma ve yeniden ekleme kapanır.
    func block(req: Request) async throws -> HTTPStatus {
        let me = try await req.player().requireID()
        guard let other = UUID(uuidString: try req.content.decode(FriendAction.self).id), other != me else {
            throw Abort(.badRequest)
        }
        try await Friendship.query(on: req.db).group(.or) { group in
            group.group(.and) { $0.filter(\.$requester == me).filter(\.$addressee == other) }
            group.group(.and) { $0.filter(\.$requester == other).filter(\.$addressee == me) }
        }.delete()
        if try await Block.query(on: req.db).filter(\.$blocker == me).filter(\.$blocked == other).first() == nil {
            try await Block(blocker: me, blocked: other).create(on: req.db)
        }
        return .noContent
    }

    func report(req: Request) async throws -> HTTPStatus {
        let me = try await req.player().requireID()
        let body = try req.content.decode(Report.self)
        guard let other = UUID(uuidString: body.id) else { throw Abort(.badRequest) }
        var text: String?
        if let messageID = body.messageID.flatMap(UUID.init(uuidString:)),
           let message = try await Message.find(messageID, on: req.db), message.sender == other {
            text = message.text
        }
        try await PlayerReport(reporter: me, reported: other, messageText: text,
                               reason: String(body.reason.prefix(200))).create(on: req.db)
        req.logger.warning("Şikayet: \(other) — \(body.reason)")
        return .noContent
    }

    private func areFriends(_ a: UUID, _ b: UUID, on db: Database) async throws -> Bool {
        try await Friendship.query(on: db).filter(\.$accepted == true).group(.or) { group in
            group.group(.and) { $0.filter(\.$requester == a).filter(\.$addressee == b) }
            group.group(.and) { $0.filter(\.$requester == b).filter(\.$addressee == a) }
        }.first() != nil
    }
}

/// İki oyuncudan biri ötekini engellemiş mi?
func isBlocked(between a: UUID, _ b: UUID, on db: Database) async throws -> Bool {
    try await Block.query(on: db).group(.or) { group in
        group.group(.and) { $0.filter(\.$blocker == a).filter(\.$blocked == b) }
        group.group(.and) { $0.filter(\.$blocker == b).filter(\.$blocked == a) }
    }.first() != nil
}
extension ChatMessage: Content {}

extension Conversation: Content {}
