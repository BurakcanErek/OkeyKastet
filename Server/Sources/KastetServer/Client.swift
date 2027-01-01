import Fluent
import Foundation
import OkeyEngine
import Vapor

/// Sunucunun ortak parçaları.
struct Services: Sendable {
    let rooms: Rooms
    let invites: InviteBox
    let matchmaker: Matchmaker
    let database: @Sendable () -> Database
}

/// Bir WebSocket bağlantısı. Koltuk sırasını masa yönetir.
/// İlk mesaj `auth` olmalıdır.
actor Client {
    nonisolated let socket: WebSocket
    let services: Services
    private var account: UUID?
    private var room: Room?

    /// Gelen mesajlar ve kopma, geldiği sırayla tek tek işlenir (WebSocket her mesaj için ayrı görev açar;
    /// sıra korunmazsa ör. `auth`'tan önce `quickMatch` işlenebilir).
    private enum Event: Sendable {
        case text(String)
        case closed
    }

    private nonisolated let events: AsyncStream<Event>.Continuation

    init(socket: WebSocket, services: Services) {
        self.socket = socket
        self.services = services
        let (stream, continuation) = AsyncStream<Event>.makeStream()
        events = continuation
        Task { [self] in
            for await event in stream {
                switch event {
                case let .text(text): await receive(text)
                case .closed: await disconnected()
                }
            }
        }
    }

    /// Bağlantıyı dinlemeye başlar.
    nonisolated func attach() {
        socket.onText { [events] _, text in events.yield(.text(text)) }
        Task { await LiveStats.shared.opened() }
        socket.onClose.whenComplete { [events] _ in
            Task { await LiveStats.shared.closed() }
            events.yield(.closed)
            events.finish()
        }
    }

    private func receive(_ text: String) async {
        guard let message = try? JSONDecoder().decode(ClientMessage.self, from: Data(text.utf8)) else {
            send(.failure("Mesaj anlaşılamadı."))
            return
        }
        if case let .auth(token) = message {
            guard account == nil else { return }
            guard let player = try? await Player.find(token: token, on: services.database()), let id = player.id else {
                send(.failure("Oturum geçersiz; yeniden giriş yap."))
                return
            }
            account = id
            // "Bugün oynayan" sayımı için: uygulamayı açtığı an görüldü say (sık yazmamak için 20 sn'de bir).
            if player.lastSeen.map({ Date.now.timeIntervalSince($0) > 20 }) ?? true {
                player.lastSeen = .now
                try? await player.save(on: services.database())
            }
            return
        }
        guard let account else {
            send(.failure("Önce giriş yap."))
            return
        }
        if room == nil, await services.matchmaker.isWaiting(self) {
            switch message {
            case .leave, .cancelMatch: break
            default: return
            }
        }
        switch message {
        case .create, .createPaired:
            guard room == nil, let profile = await profile(account) else { return }
            await sit(at: services.rooms.create(ranked: false, paired: message == .createPaired), as: profile)
        case let .join(code, supportsPairs, inviteID):
            guard room == nil, let profile = await profile(account) else { return }
            guard let found = await services.rooms.find(code), !found.isRanked else {
                send(.failure("Bu kodla bir masa bulunamadı."))
                return
            }
            guard await !found.isKicked(account) else {
                send(.failure("Masa sahibi seni bu masadan çıkardı."))
                return
            }
            guard !found.isPaired || supportsPairs == true else {
                send(.failure("Eşli masaya katılmak için Okey Kastet’i güncelle."))
                return
            }
            var inviter: UUID?
            if let inviteID {
                inviter = await services.invites.partner(for: account, inviteID: inviteID, code: found.code)
                guard inviter != nil else {
                    send(.failure("Eş davetinin süresi doldu. Arkadaşından yeni davet iste."))
                    return
                }
            }
            await sit(at: found, as: profile, partnerOf: inviter)
        case .quickMatch, .quickPaired:
            guard room == nil, let profile = await profile(account) else { return }
            await services.matchmaker.join(profile, client: self, paired: message == .quickPaired)
        case let .invitePaired(friendID):
            guard room == nil, let target = UUID(uuidString: friendID),
                  await canPair(account, with: target), let friend = await player(target),
                  let profile = await profile(account) else {
                send(.failure("Eşli maça yalnızca arkadaşını davet edebilirsin."))
                return
            }
            await services.matchmaker.invite(profile, client: self, to: target, name: friend.name)
        case let .acceptPaired(inviteID):
            guard room == nil, let sender = await services.matchmaker.inviter(inviteID, for: account),
                  await canPair(account, with: sender), let profile = await profile(account) else {
                send(.failure("Bu eşli maç daveti artık geçerli değil."))
                return
            }
            await services.matchmaker.accept(inviteID, by: profile, client: self)
        case .cancelMatch:
            await services.matchmaker.leave(self)
        case let .rejoin(code, token):
            guard room == nil else { return }
            guard let found = await services.rooms.find(code),
                  await found.rejoin(token: token, player: account, client: self) != nil else {
                send(.failure("Masaya geri dönülemedi; masa kapanmış olabilir."))
                return
            }
            self.room = found
        case .extendTurn:
            guard let room, let payer = await room.extensionPayer(client: self) else { return }
            let ledger = Ledger(database: services.database)
            guard let balance = try? await ledger.charge(payer, TurnTime.cost) else {
                send(.failure("Ek süre için \(TurnTime.cost) çip gerekir."))
                return
            }
            if await room.extendTurn(client: self) {
                send(.turnExtended(chips: balance))
            } else {
                // Tur bu arada bitti: çip geri.
                _ = try? await ledger.charge(payer, -TurnTime.cost)
            }
        case let .throwItem(item, target):
            guard let room else { return }
            await throwItem(item, at: target, in: room, account: account)
        case let .chat(text):
            guard let room else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            guard !trimmed.isEmpty, trimmed.count <= TableChat.maxLength else { return }
            await room.chat(ProfanityFilter.clean(trimmed), from: self, hiddenFrom: await blockedPlayers(of: account))
        case let .kick(target):
            guard let room else { return }
            await room.kick(seat: target, by: self)
        case .leave:
            await services.matchmaker.leave(self)
            guard let room else { return }
            self.room = nil
            await room.leave(client: self, deliberate: true)
        default:
            guard let room else {
                send(.failure("Önce bir masaya otur."))
                return
            }
            await room.handle(message, from: self)
        }
    }

    /// Önce hak ve hedef denetlenir, sonra çip alınır, sonra fırlatılır. Arada el biterse çip geri verilir.
    private func throwItem(_ item: Throwable, at target: Int, in room: Room, account: UUID) async {
        switch await room.checkThrow(at: target, from: self) {
        case let .refused(reason):
            send(.failure(reason))
        case let .allowed(payer, receiver):
            let blocked = await blockedPlayers(of: account)
            guard !blocked.contains(receiver) else {
                send(.failure("Bu oyuncuya bir şey fırlatamazsın."))
                return
            }
            let ledger = Ledger(database: services.database)
            guard let balance = try? await ledger.charge(payer, item.cost) else {
                send(.failure("Bunu fırlatmak için \(item.cost) çip gerekir."))
                return
            }
            if let left = await room.throwItem(item, at: target, from: self, hiddenFrom: blocked) {
                send(.throwPaid(chips: balance, left: left))
            } else {
                _ = try? await ledger.charge(payer, -item.cost)
                send(.failure("Fırlatılamadı; çipin geri verildi."))
            }
        }
    }

    private func disconnected() async {
        await services.matchmaker.leave(self)
        guard let room else { return }
        self.room = nil
        await room.leave(client: self, deliberate: false)
    }

    /// Hızlı maçta masa kuruldu.
    func entered(_ room: Room) {
        self.room = room
    }

    /// Masa kapandı (ör. masa sahibi oyun başlamadan ayrıldı) ya da bu koltuğa yeni bir bağlantı geçti.
    func roomClosed() {
        room = nil
    }

    nonisolated func send(_ message: ServerMessage) {
        guard let data = try? JSONEncoder().encode(message), let text = String(data: data, encoding: .utf8) else { return }
        socket.send(text)
    }

    private func player(_ id: UUID) async -> Player? {
        guard let player = try? await Player.find(id, on: services.database()) else {
            send(.failure("Hesabın bulunamadı; yeniden giriş yap."))
            return nil
        }
        return player
    }

    /// Oyuncunun engellediği ya da onu engelleyen hesaplar (masa sohbeti bunlara gitmez).
    private func blockedPlayers(of id: UUID) async -> Set<UUID> {
        let blocks = (try? await Block.query(on: services.database()).group(.or) { group in
            group.filter(\.$blocker == id).filter(\.$blocked == id)
        }.all()) ?? []
        return Set(blocks.map { $0.blocker == id ? $0.blocked : $0.blocker })
    }

    private func canPair(_ player: UUID, with friend: UUID) async -> Bool {
        guard player != friend else { return false }
        let db = services.database()
        do {
            guard try await areFriends(player, friend, on: db) else { return false }
            return try await !isBlocked(between: player, friend, on: db)
        } catch { return false }
    }

    private func profile(_ id: UUID) async -> SeatProfile? {
        guard let player = await player(id), let id = player.id else { return nil }
        return SeatProfile(id: id, name: player.name, avatar: player.avatar, card: player.card)
    }

    private func sit(at room: Room, as profile: SeatProfile, partnerOf inviter: UUID? = nil) async {
        guard await room.sit(profile, client: self, partnerOf: inviter) != nil else {
            send(.failure(inviter == nil ? "Masada yer yok veya zaten bu masadasın." : "Eş koltuğu artık uygun değil."))
            return
        }
        self.room = room
        await room.sendLobby()
    }
}
