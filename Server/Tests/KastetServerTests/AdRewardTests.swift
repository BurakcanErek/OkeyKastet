import Crypto
import Foundation
import FluentSQLiteDriver
import Testing
import Vapor
@testable import KastetServer

@Suite("Ödüllü reklamlar")
struct AdRewardTests {
    @Test func signedConsoleCheckNeverGrantsChips() throws {
        let key = P256.Signing.PrivateKey()
        let raw = "ad_unit=12345&custom_data=verify&reward_amount=100&reward_item=chip"
        let signature = try key.signature(for: Data(raw.utf8)).derRepresentation.base64EncodedString()
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
        let callback = try AdCallback(query: raw + "&signature=\(signature)&key_id=888")
        let reward = try callback.verified(key: key.publicKey, unit: "12345")
        #expect(reward == nil)
        let other = P256.Signing.PrivateKey()
        #expect(throws: (any Error).self) { try callback.verified(key: other.publicKey, unit: "12345") }
    }

    @Test func signedCallback() throws {
        let key = P256.Signing.PrivateKey()
        let ticket = UUID()
        let raw = "ad_network=321&ad_unit=12345&custom_data=\(ticket.uuidString)&reward_amount=100&reward_item=chip&timestamp=1780012345000&transaction_id=f1ee"
        let signature = try key.signature(for: Data(raw.utf8)).derRepresentation.base64EncodedString()
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        let query = raw + "&signature=\(signature)&key_id=888"
        let callback = try AdCallback(query: query)
        let verified = try callback.verified(key: key.publicKey, unit: "12345")
        let reward = try #require(verified)
        #expect(reward.ticket == ticket)
        #expect(reward.transaction == "f1ee")
        #expect(reward.time.timeIntervalSince1970 == 1780012345)
        #expect(throws: (any Error).self) { try callback.verified(key: key.publicKey, unit: "888") }
        let changed = try AdCallback(query: query.replacingOccurrences(of: "amount=100", with: "amount=200"))
        #expect(throws: (any Error).self) { try changed.verified(key: key.publicKey, unit: "12345") }
        #expect(throws: (any Error).self) { try AdCallback(query: raw) }
    }

    @Test func limitAndMidnight() async throws {
        let app = try await Application.make(.testing)
        do {
            app.databases.use(.sqlite(.memory), as: .sqlite)
            let db = app.db
            try await CreatePlayers().prepare(on: db)
            try await AddShopItems().prepare(on: db)
            try await AddFriends().prepare(on: db)
            try await AddLastSpin().prepare(on: db)
            try await CreateAdTickets().prepare(on: db)
            let player = Player(name: "Test")
            try await player.create(on: db)
            let user = try player.requireID()
            let initial = player.chips
            let t = ISO8601DateFormatter().date(from: "2026-12-28T20:59:55Z")!
            for (n, tx) in ["tx1","tx1","tx2","tx3","tx4","tx5"].enumerated() {
                let when = t.addingTimeInterval(Double(n))
                let ticket = AdTicket(player: user, now: when)
                try await ticket.create(on: db)
                let event = AdCallback.Reward(ticket: try ticket.requireID(), transaction: tx, time: when)
                try await AdTicket.credit(event, db: db, now: when)
                try await AdTicket.credit(event, db: db, now: when)
                let balance = try await Player.find(user, on: db)?.chips
                #expect(balance == initial + [100,100,200,300,300,400][n])
            }
            #expect(try await AdTicket.used(user, on: 20261228, db: db) == 3)
            #expect(try await AdTicket.used(user, on: 20261229, db: db) == 1)
            #expect(try await Player.find(user, on: db)?.lastDaily == nil)
        } catch {
            try await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }
}
