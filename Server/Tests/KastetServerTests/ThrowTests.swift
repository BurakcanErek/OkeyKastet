import FluentSQLiteDriver
import Foundation
import OkeyEngine
import Testing
import Vapor
@testable import KastetServer

/// Gerçek bağlantılarla: iki oyuncu bir masaya oturur, biri diğerine çiple bir şey fırlatır.
@Suite("Çiple fırlatma")
struct ThrowTests {
    @Test func chipsAreTakenOnceAndEveryoneSees() async throws {
        try await withServer { server in
            let (ali, veli, _) = try await server.table()
            ali.send(.throwItem(.balloon, seat: 1))
            #expect(try await veli.thrown() == Hit(item: .balloon, from: 3, to: 0))
            #expect(try await ali.thrown() == Hit(item: .balloon, from: 0, to: 1))
            let paid = try await ali.paid()
            #expect(paid.chips == Chips.starting - 50 && paid.left == 2)
            #expect(try await server.chips(ali) == Chips.starting - 50)
            #expect(try await server.chips(veli) == Chips.starting)
        }
    }

    @Test func waitsBetweenThrowsAndStopsAfterThree() async throws {
        try await withServer { server in
            let (ali, _, _) = try await server.table()
            for (item, left) in [(Throwable.slipper, 2), (.tomato, 1), (.balloon, 0)] {
                ali.send(.throwItem(item, seat: 1))
                #expect(try await ali.paid().left == left)
                // Hemen arkasından gelen ikinci istek çip almaz.
                ali.send(.throwItem(item, seat: 1))
                #expect(try await ali.failure().contains(left == 0 ? "hakkın bitti" : "bekle"))
                try await Task.sleep(for: .seconds(Throwable.cooldown + 0.05))
            }
            ali.send(.throwItem(.balloon, seat: 1))
            #expect(try await ali.failure().contains("hakkın bitti"))
            #expect(try await server.chips(ali) == Chips.starting - 225)
        }
    }

    @Test func refusedThrowsAreFree() async throws {
        try await withServer { server in
            let (ali, veli, _) = try await server.table()
            // Bota, kendine ve olmayan koltuğa fırlatılmaz.
            for seat in [2, 3, 0, 4, -1, Int.max] {
                ali.send(.throwItem(.balloon, seat: seat))
                _ = try await ali.failure()
            }
            #expect(try await server.chips(ali) == Chips.starting)
            // Çipi yetmeyen fırlatamaz.
            try await server.setChips(99, of: ali)
            ali.send(.throwItem(.slipper, seat: 1))
            #expect(try await ali.failure().contains("100 çip"))
            #expect(try await server.chips(ali) == 99)
            // Kendisini engelleyene fırlatamaz.
            try await Block(blocker: veli.id, blocked: ali.id).create(on: server.app.db)
            ali.send(.throwItem(.balloon, seat: 1))
            #expect(try await ali.failure().contains("fırlatamazsın"))
            #expect(try await server.chips(ali) == 99)
            // Masadan kalkana fırlatılmaz.
            try await Block.query(on: server.app.db).delete()
            veli.send(.leave)
            _ = try await ali.state { $0.away[1] }
            ali.send(.throwItem(.balloon, seat: 1))
            #expect(try await ali.failure().contains("masada değil"))
            #expect(try await server.chips(ali) == 99)
        }
    }

    @Test func partnerIsNotATarget() async throws {
        try await withServer { server in
            let (ali, _, state) = try await server.table(paired: true)
            #expect(state.paired == true)
            ali.send(.throwItem(.balloon, seat: 2))
            #expect(try await ali.failure().contains("Eşine"))
            #expect(try await server.chips(ali) == Chips.starting)
        }
    }

    /// Çip düşümü tek adımdır: aynı anda gelen istekler bakiyeyi eksiye düşürmez.
    @Test func concurrentChargesNeverOverdraw() async throws {
        try await withServer { server in
            let player = try await server.player("Ali")
            try await server.setChips(120, of: player)
            let ledger = Ledger(database: { server.app.db })
            let id = player.id
            let accepted = try await withThrowingTaskGroup(of: Int?.self) { group in
                for _ in 0..<6 { group.addTask { try await ledger.charge(id, 50) } }
                return try await group.reduce(0) { $0 + ($1 == nil ? 0 : 1) }
            }
            #expect(accepted == 2)
            #expect(try await server.chips(player) == 20)
            #expect(try await ledger.charge(id, -50) == 70)
        }
    }
}

// MARK: - Deneme sunucusu

private struct Hit: Equatable {
    let item: Throwable
    let from: Int
    let to: Int
}

private struct TimedOut: Error {}

/// Masaya bağlı deneme oyuncusu: gelen mesajları sırayla saklar.
private actor Guest {
    nonisolated let id: UUID
    private nonisolated let socket: WebSocket
    private var inbox: [ServerMessage] = []

    init(id: UUID, socket: WebSocket) {
        self.id = id
        self.socket = socket
        let (stream, continuation) = AsyncStream<String>.makeStream()
        socket.onText { _, text in continuation.yield(text) }
        Task { [weak self] in
            for await text in stream {
                guard let message = try? JSONDecoder().decode(ServerMessage.self, from: Data(text.utf8)) else { continue }
                await self?.received(message)
            }
        }
    }

    /// Açık kalan bağlantı sunucunun kapanmasını bekletir.
    func close() async { try? await socket.close() }

    private func received(_ message: ServerMessage) { inbox.append(message) }

    nonisolated func send(_ message: ClientMessage) {
        socket.send(String(decoding: try! JSONEncoder().encode(message), as: UTF8.self))
    }

    /// Koşula uyan ilk mesajı bekler ve kutudan çıkarır.
    private func next<T>(_ match: (ServerMessage) -> T?) async throws -> T {
        for _ in 0..<500 {
            for (index, message) in inbox.enumerated() {
                if let value = match(message) {
                    inbox.remove(at: index)
                    return value
                }
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw TimedOut()
    }

    func lobby(_ match: @Sendable (OnlineLobby) -> Bool = { _ in true }) async throws -> OnlineLobby {
        try await next { if case let .lobby(lobby) = $0, match(lobby) { lobby } else { nil } }
    }
    func state(_ match: @Sendable (OnlineState) -> Bool = { _ in true }) async throws -> OnlineState {
        try await next { if case let .state(state) = $0, match(state) { state } else { nil } }
    }
    func thrown() async throws -> Hit {
        try await next { if case let .thrown(item, from, to) = $0 { Hit(item: item, from: from, to: to) } else { nil } }
    }
    func paid() async throws -> (chips: Int, left: Int) {
        try await next { if case let .throwPaid(chips, left) = $0 { (chips, left) } else { nil } }
    }
    func failure() async throws -> String {
        try await next { if case let .failure(text) = $0 { text } else { nil } }
    }
}

private actor TestServer {
    nonisolated let app: Application
    private let port: Int
    private var guests: [Guest] = []

    init(app: Application, port: Int) {
        self.app = app
        self.port = port
    }

    func closeGuests() async {
        for guest in guests { await guest.close() }
    }

    /// Yeni hesap açar ve bağlanır.
    func player(_ name: String) async throws -> Guest {
        let player = Player(name: name)
        player.chips = Chips.starting
        let token = try await player.signIn(on: app.db).token
        let id = try player.requireID()
        let (sockets, continuation) = AsyncStream<Guest>.makeStream()
        try await WebSocket.connect(to: "ws://127.0.0.1:\(port)/ws", on: app.eventLoopGroup) { socket in
            continuation.yield(Guest(id: id, socket: socket))
        }
        for await guest in sockets {
            guests.append(guest)
            guest.send(.auth(token: token))
            return guest
        }
        throw TimedOut()
    }

    /// Ali masayı kurar, Veli sağına (eşli masada karşısına) oturur, kalan koltuklara bot oturur ve oyun başlar.
    func table(paired: Bool = false) async throws -> (Guest, Guest, OnlineState) {
        let ali = try await player("Ali"), veli = try await player("Veli")
        ali.send(paired ? .createPaired : .create)
        let code = try await ali.lobby().code
        veli.send(.join(code: code, supportsPairs: true))
        _ = try await ali.lobby { $0.names[1] != nil }
        if paired {
            ali.send(.choosePartner(seat: 1))
            _ = try await ali.lobby { $0.names[2] == "Veli" }
        }
        ali.send(.addBots)
        ali.send(.start(handCount: 1))
        let state = try await ali.state()
        #expect(state.throwsLeft == Throwable.maxPerHand)
        return (ali, veli, state)
    }

    func chips(_ guest: Guest) async throws -> Int? {
        try await Player.find(guest.id, on: app.db)?.chips
    }

    func setChips(_ chips: Int, of guest: Guest) async throws {
        try await Player.query(on: app.db).filter(\.$id == guest.id).set(\.$chips, to: chips).update()
    }
}

/// Boş bir portta, bellekteki veritabanıyla gerçek sunucuyu çalıştırır.
private func withServer(_ body: (TestServer) async throws -> Void) async throws {
    let app = try await Application.make(.testing)
    app.logger.logLevel = .error
    do {
        app.databases.use(.sqlite(.memory), as: .sqlite)
        app.migrations.add([CreatePlayers(), AddShopItems(), AddFriends(), CreateMessaging(), AddLastSpin(), CreateMatchLog()])
        try await app.autoMigrate()
        let rooms = Rooms(ledger: Ledger(database: { app.db }))
        let services = Services(rooms: rooms, invites: InviteBox(), matchmaker: Matchmaker(rooms: rooms), database: { app.db })
        app.webSocket("ws") { _, socket in Client(socket: socket, services: services).attach() }
        try await app.server.start(address: .hostname("127.0.0.1", port: 0))
        let port = try #require(app.http.server.shared.localAddress?.port)
        let server = TestServer(app: app, port: port)
        do {
            try await body(server)
        } catch {
            await server.closeGuests()
            throw error
        }
        await server.closeGuests()
        await app.server.shutdown()
    } catch {
        await app.server.shutdown()
        try await app.asyncShutdown()
        throw error
    }
    try await app.asyncShutdown()
}
