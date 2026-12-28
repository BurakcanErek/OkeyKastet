import Fluent
import Foundation
import OkeyEngine
import SQLKit
import Vapor

/// Her izleme için rastgele bir bilet oluşturulur. AdMob oyuncu kimliğini almaz.
final class AdTicket: Model, @unchecked Sendable {
    static let schema = "ad_tickets"
    @ID(key: .id) var id: UUID?
    @Field(key: "player_id") var player: UUID
    @Field(key: "issued") var issued: Date
    @OptionalField(key: "transaction_id") var transaction: String?
    @OptionalField(key: "reward_day") var day: Int?
    @OptionalField(key: "slot") var slot: Int?

    init() {}
    init(player: UUID, now: Date) {
        self.player = player
        issued = now
    }

    static func day(_ date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return parts.year! * 10_000 + parts.month! * 100 + parts.day!
    }

    static func used(_ player: UUID, on day: Int, db: any Database) async throws -> Int {
        try await query(on: db).filter(\.$player == player).filter(\.$day == day).count()
    }

    /// Bakiye ve bilet tek işlemde güncellenir. İlk yazma aynı oyuncunun eşzamanlı
    /// bildirimlerini sıraya koyar. Her ret, bakiye artışını da geri alır.
    static func credit(_ reward: AdCallback.Reward, db: any Database, now: Date = .now) async throws {
        guard let ticket = try await find(reward.ticket, on: db), ticket.transaction == nil else { return }
        guard reward.time >= ticket.issued.addingTimeInterval(-60),
              reward.time <= ticket.issued.addingTimeInterval(1800),
              reward.time <= now.addingTimeInterval(60) else { throw Abort(.forbidden) }
        let player = ticket.player
        let date = day(reward.time)
        enum Ignore: Error { case duplicateOrFull }
        do {
            try await db.transaction { tx in
                guard let sql = tx as? any SQLDatabase else { throw Abort(.internalServerError) }
                try await sql.raw("UPDATE players SET chips = chips + \(bind: Chips.adReward) WHERE id = \(bind: player)").run()
                guard let row = try await AdTicket.find(reward.ticket, on: tx), row.transaction == nil,
                      try await AdTicket.query(on: tx).filter(\.$transaction == reward.transaction).first() == nil
                else { throw Ignore.duplicateOrFull }
                let used = try await AdTicket.used(player, on: date, db: tx)
                guard used < Chips.adsPerDay else { throw Ignore.duplicateOrFull }
                row.transaction = reward.transaction
                row.day = date
                row.slot = used + 1
                try await row.save(on: tx)
            }
        } catch Ignore.duplicateOrFull {
            return
        }
    }
}

struct CreateAdTickets: AsyncMigration {
    func prepare(on db: any Database) async throws {
        try await db.schema(AdTicket.schema).id()
            .field("player_id", .uuid, .required, .references(Player.schema, "id", onDelete: .cascade))
            .field("issued", .datetime, .required)
            .field("transaction_id", .string)
            .field("reward_day", .int)
            .field("slot", .int)
            .unique(on: "transaction_id")
            .unique(on: "player_id", "reward_day", "slot")
            .create()
    }

    func revert(on db: any Database) async throws {
        try await db.schema(AdTicket.schema).delete()
    }
}

struct AdRewardRoutes: RouteCollection {
    private let keys = GoogleRewardKeys()
    private let unitID: String?
    private var unit: String? { unitID?.split(separator: "/").last.map(String.init) }

    init(unitID: String? = Environment.get("ADMOB_REWARDED_UNIT_ID")) {
        self.unitID = unitID.flatMap { $0.wholeMatch(of: #/ca-app-pub-[0-9]{16}/[0-9]{10}/#) == nil ? nil : $0 }
    }

    func boot(routes: any RoutesBuilder) throws {
        routes.get("me", "rewarded", use: status)
        routes.post("me", "rewarded", use: issue)
        routes.get("admob", "ssv", use: verify)
    }

    func status(req: Request) async throws -> AdRewardStatus {
        let player = try await req.player()
        let id = try player.requireID()
        let used = try await AdTicket.used(id, on: AdTicket.day(.now), db: req.db)
        var credited = false
        if let ticket = req.query[UUID.self, at: "ticket"],
           let row = try await AdTicket.find(ticket, on: req.db), row.player == id {
            credited = row.transaction != nil
        }
        return AdRewardStatus(used: used, balance: player.chips, adUnitID: unitID, credited: credited)
    }

    func issue(req: Request) async throws -> AdRewardStatus {
        guard let unitID else { throw Abort(.serviceUnavailable) }
        let player = try await req.player()
        let id = try player.requireID()
        let now = Date.now
        let used = try await AdTicket.used(id, on: AdTicket.day(now), db: req.db)
        guard used < Chips.adsPerDay else { throw Abort(.conflict, reason: "Bugünkü reklam ödüllerini aldın.") }
        let pending = AdTicket.query(on: req.db).filter(\.$player == id).filter(\.$transaction == nil)
        try await pending.copy().filter(\.$issued < now.addingTimeInterval(-86400)).delete()
        guard try await pending.filter(\.$issued > now.addingTimeInterval(-60)).count() < 5 else {
            throw Abort(.tooManyRequests, reason: "Biraz bekleyip tekrar dene.")
        }
        let ticket = AdTicket(player: id, now: now)
        try await ticket.create(on: req.db)
        return AdRewardStatus(used: used, balance: player.chips, adUnitID: unitID, ticket: try ticket.requireID().uuidString)
    }

    func verify(req: Request) async throws -> HTTPStatus {
        guard let unit, !unit.isEmpty, let query = req.url.query else { throw Abort(.badRequest) }
        let callback = try AdCallback(query: query)
        let key = try await keys.key(callback.keyID, using: req.client)
        if let reward = try callback.verified(key: key, unit: unit) {
            try await AdTicket.credit(reward, db: req.db)
        }
        return .ok
    }
}

extension AdRewardStatus: @retroactive Content {}
