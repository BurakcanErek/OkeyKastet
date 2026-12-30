import Fluent
import Foundation
import OkeyEngine
import SQLKit
import Vapor

/// Arkadaşlık: istek gönderilir (`accepted = false`), karşı taraf kabul edince arkadaş olunur.
/// Her çift için tek kayıt vardır; kim gönderdiyse `requester` odur.
final class Friendship: Model, @unchecked Sendable {
    static let schema = "friendships"

    @ID(key: .id) var id: UUID?
    @Field(key: "requester") var requester: UUID
    @Field(key: "addressee") var addressee: UUID
    @Field(key: "accepted") var accepted: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(requester: UUID, addressee: UUID) {
        self.requester = requester
        self.addressee = addressee
        accepted = false
    }

    func other(than me: UUID) -> UUID { requester == me ? addressee : requester }
}

struct AddFriends: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(Player.schema).field("friend_code", .string).update()
        try await database.schema(Player.schema).field("last_seen", .datetime).update()
        try await (database as? SQLDatabase)?
            .raw("CREATE UNIQUE INDEX IF NOT EXISTS players_friend_code ON players (friend_code)").run()
        try await database.schema(Friendship.schema)
            .id()
            .field("requester", .uuid, .required)
            .field("addressee", .uuid, .required)
            .field("accepted", .bool, .required)
            .field("created_at", .datetime)
            .unique(on: "requester", "addressee")
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Friendship.schema).delete()
        try await database.schema(Player.schema).deleteField("friend_code").update()
        try await database.schema(Player.schema).deleteField("last_seen").update()
    }
}

/// Masaya çağrılar bellekte durur (kısa ömürlü; sunucu yeniden başlarsa kaybolması sorun değil).
actor InviteBox {
    private struct Entry {
        let invite: TableInvite
        let sender: UUID
        let expires: Date
    }

    private var inbox: [UUID: [Entry]] = [:]
    static let lifetime: TimeInterval = 120

    func add(_ invite: TableInvite, from sender: UUID, to player: UUID) {
        var entries = live(player).filter { $0.sender != sender }
        entries.append(Entry(invite: invite, sender: sender, expires: .now.addingTimeInterval(Self.lifetime)))
        inbox[player] = entries
    }

    func partner(for player: UUID, inviteID: String, code: String) -> UUID? {
        live(player).first {
            $0.invite.id == inviteID && $0.invite.code == code && $0.invite.asPartner == true
        }?.sender
    }

    func invites(for player: UUID) -> [TableInvite] {
        let entries = live(player)
        inbox[player] = entries.isEmpty ? nil : entries
        return entries.map(\.invite)
    }

    private func live(_ player: UUID) -> [Entry] {
        (inbox[player] ?? []).filter { $0.expires > .now }
    }
}

extension Player {
    /// Karışmayan harf ve rakamlar (0/O, 1/I yok).
    private static let codeAlphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// Arkadaş kodu yoksa üretir (benzersiz).
    func ensureFriendCode(on db: Database) async throws -> String {
        if let friendCode { return friendCode }
        while true {
            let code = String((0..<6).map { _ in Self.codeAlphabet.randomElement()! })
            if try await Player.query(on: db).filter(\.$friendCode == code).first() == nil {
                friendCode = code
                try await save(on: db)
                return code
            }
        }
    }

    var isOnline: Bool {
        guard let lastSeen else { return false }
        return Date.now.timeIntervalSince(lastSeen) < 60
    }

    func friendInfo() -> FriendInfo {
        FriendInfo(id: id?.uuidString ?? "", name: name, avatar: avatar, rating: rating, games: games, wins: wins,
                   online: isOnline)
    }
}

/// - `GET /friends` → `FriendsResponse` (aynı zamanda "çevrimiçi" işaretini tazeler)
/// - `POST /friends/add`, `/friends/accept`, `/friends/remove`, `/friends/invite`
/// - `GET /leaderboard` → `Leaderboard`
struct FriendRoutes: RouteCollection {
    let invites: InviteBox
    let rooms: Rooms
    let matchmaker: Matchmaker
    static let maxFriends = 100

    func boot(routes: RoutesBuilder) throws {
        let friends = routes.grouped("friends")
        friends.get(use: list)
        friends.post("add", use: add)
        friends.post("accept", use: accept)
        friends.post("remove", use: remove)
        friends.post("invite", use: invite)
        friends.post("decline-paired", use: declinePaired)
        routes.get("leaderboard", use: leaderboard)
    }

    func list(req: Request) async throws -> FriendsResponse {
        let player = try await req.player()
        let me = try player.requireID()
        // Çevrimiçi işareti: sık yazmamak için en çok 20 saniyede bir.
        if player.lastSeen.map({ Date.now.timeIntervalSince($0) > 20 }) ?? true {
            player.lastSeen = .now
            try await player.save(on: req.db)
        }
        let code = try await player.ensureFriendCode(on: req.db)
        let rows = try await relations(of: me, on: req.db)
        let others = try await Player.query(on: req.db).filter(\.$id ~~ rows.map { $0.other(than: me) }).all()
        func info(_ rows: [Friendship]) -> [FriendInfo] {
            rows.compactMap { row in others.first { $0.id == row.other(than: me) }?.friendInfo() }
        }
        let friends = info(rows.filter(\.accepted)).sorted { ($0.online ? 0 : 1, -$0.rating) < ($1.online ? 0 : 1, -$1.rating) }
        let unreadRows = try await Message.query(on: req.db)
            .filter(\.$recipient == me).filter(\.$read == false).all()
        let unread = Dictionary(grouping: unreadRows, by: { $0.sender.uuidString }).mapValues(\.count)
        var response = FriendsResponse(
            code: code, friends: friends,
            incoming: info(rows.filter { !$0.accepted && $0.addressee == me }),
            outgoing: info(rows.filter { !$0.accepted && $0.requester == me }),
            invites: await invites.invites(for: me),
            unread: unread.filter { id, _ in friends.contains { $0.id == id } })
        let accepted = Set(rows.filter(\.accepted).map { $0.other(than: me) })
        response.quickInvites = await matchmaker.invitations(for: me, friends: accepted)
        return response
    }

    func declinePaired(req: Request) async throws -> HTTPStatus {
        let player = try await req.player()
        let action = try req.content.decode(FriendAction.self)
        await matchmaker.decline(action.id, by: try player.requireID())
        return .noContent
    }

    func add(req: Request) async throws -> FriendsResponse {
        let player = try await req.player()
        let me = try player.requireID()
        let body = try req.content.decode(FriendAdd.self)
        let code = (body.code ?? "").uppercased().trimmingCharacters(in: .whitespaces)
        let found: Player?
        if let id = body.id.flatMap(UUID.init(uuidString:)) {
            found = try await Player.find(id, on: req.db)
        } else {
            found = try await Player.query(on: req.db).filter(\.$friendCode == code).first()
        }
        guard let target = found, let other = target.id else {
            throw Abort(.notFound, reason: "Bu kodla bir oyuncu bulunamadı.")
        }
        guard other != me else { throw Abort(.badRequest, reason: "Kendi kodunu girdin.") }
        guard try await !isBlocked(between: me, other, on: req.db) else {
            throw Abort(.forbidden, reason: "Bu oyuncu eklenemiyor.")
        }
        if let existing = try await relation(me, other, on: req.db) {
            if existing.accepted { throw Abort(.conflict, reason: "\(target.name) zaten arkadaşın.") }
            if existing.requester == me { throw Abort(.conflict, reason: "İsteğin gönderildi; kabul etmesini bekle.") }
            // Karşı taraf da istek göndermiş: arkadaş olunur.
            existing.accepted = true
            try await existing.save(on: req.db)
        } else {
            guard try await relations(of: me, on: req.db).count < Self.maxFriends else {
                throw Abort(.forbidden, reason: "En çok \(Self.maxFriends) arkadaş eklenebilir.")
            }
            try await Friendship(requester: me, addressee: other).create(on: req.db)
        }
        return try await list(req: req)
    }

    func accept(req: Request) async throws -> FriendsResponse {
        let me = try await req.player().requireID()
        guard let other = UUID(uuidString: try req.content.decode(FriendAction.self).id),
              let row = try await relation(me, other, on: req.db), row.addressee == me else {
            throw Abort(.notFound, reason: "İstek bulunamadı.")
        }
        row.accepted = true
        try await row.save(on: req.db)
        return try await list(req: req)
    }

    func remove(req: Request) async throws -> FriendsResponse {
        let me = try await req.player().requireID()
        if let other = UUID(uuidString: try req.content.decode(FriendAction.self).id),
           let row = try await relation(me, other, on: req.db) {
            try await row.delete(on: req.db)
        }
        return try await list(req: req)
    }

    func invite(req: Request) async throws -> HTTPStatus {
        let player = try await req.player()
        let me = try player.requireID()
        let body = try req.content.decode(FriendInvite.self)
        guard let other = UUID(uuidString: body.id), let row = try await relation(me, other, on: req.db), row.accepted else {
            throw Abort(.forbidden, reason: "Yalnızca arkadaşlarını çağırabilirsin.")
        }
        if body.asPartner == true {
            guard let room = await rooms.find(body.code), await room.availablePartnerSeat(for: me) != nil else {
                throw Abort(.conflict, reason: "Eş koltuğu artık uygun değil.")
            }
        }
        await invites.add(TableInvite(id: UUID().uuidString, from: player.name, avatar: player.avatar,
                                      code: body.code.uppercased(), asPartner: body.asPartner), from: me, to: other)
        return .noContent
    }

    func leaderboard(req: Request) async throws -> Leaderboard {
        let player = try await req.player()
        let rows = try await Player.query(on: req.db)
            .filter(\.$games > 0)
            .sort(\.$rating, .descending).sort(\.$wins, .descending)
            .limit(50).all()
        // Eşit reytingler aynı sırayı paylaşır.
        var top: [LeaderRow] = []
        for (index, row) in rows.enumerated() {
            let rank = index > 0 && row.rating == rows[index - 1].rating ? top[index - 1].rank : index + 1
            top.append(row.leaderRow(rank: rank))
        }
        var me: LeaderRow?
        if player.games > 0 {
            let better = try await Player.query(on: req.db).filter(\.$games > 0).filter(\.$rating > player.rating).count()
            me = player.leaderRow(rank: better + 1)
        }
        return Leaderboard(top: top, me: me)
    }

    // MARK: - Yardımcılar

    private func relations(of me: UUID, on db: Database) async throws -> [Friendship] {
        try await Friendship.query(on: db).group(.or) { group in
            group.filter(\.$requester == me).filter(\.$addressee == me)
        }.all()
    }

    private func relation(_ a: UUID, _ b: UUID, on db: Database) async throws -> Friendship? {
        try await Friendship.query(on: db).group(.or) { group in
            group.group(.and) { $0.filter(\.$requester == a).filter(\.$addressee == b) }
            group.group(.and) { $0.filter(\.$requester == b).filter(\.$addressee == a) }
        }.first()
    }
}

extension Player {
    func leaderRow(rank: Int) -> LeaderRow {
        LeaderRow(rank: rank, id: id?.uuidString ?? "", name: name, avatar: avatar, rating: rating, games: games, wins: wins)
    }
}

extension FriendsResponse: Content {}
extension Leaderboard: Content {}
