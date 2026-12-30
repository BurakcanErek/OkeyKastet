import Foundation
import OkeyEngine

/// Karşılıklı koltuklar aynı takımda. İki arkadaş varsa bölünmezler.
/// Tek başına gelenler arasında toplam reyting farkı en düşük yerleşim seçilir.
enum PairSeating {
    static func seats(ratings: [Int], friends: [(Int, Int)]) -> [Int] {
        if let (first, second) = friends.first {
            var result = [Int](repeating: 0, count: ratings.count)
            result[second] = 2
            let others = ratings.indices.filter { $0 != first && $0 != second }
            for (index, player) in others.enumerated() { result[player] = 1 + 2 * index }
            return result
        }
        guard ratings.count > 2 else { return Array(ratings.indices) }
        // Tek botlu masada eksik koltuğu oyuncuların ortalama gücünde kabul et.
        var strength = ratings
        if ratings.count == 3 { strength.append(ratings.reduce(0, +) / 3) }
        let total = strength.reduce(0, +)
        func difference(_ other: Int) -> Int { abs(2 * (strength[0] + strength[other]) - total) }
        let partner = (1...3).shuffled().min { difference($0) < difference($1) } ?? 2
        var result = [0, 1, 2, 3]
        result.swapAt(2, partner)
        return Array(result.prefix(ratings.count))
    }
}

/// Oyuncu aynı anda yalnızca bir sırada ya da bir davet beklerken bulunabilir.
actor Matchmaker {
    private struct Player {
        let profile: SeatProfile
        let client: Client
    }

    private struct Party {
        let players: [Player]
        let joined = ContinuousClock.now
    }

    private struct Invitation {
        let sender: Player
        let target: UUID
        let expires: ContinuousClock.Instant
        let expiry: Task<Void, Never>
    }

    private enum Mode: CaseIterable { case solo, paired }
    private var queues: [Mode: [Party]] = [:]
    private var timers: [Mode: Task<Void, Never>] = [:]
    private var pending: [String: Invitation] = [:]
    private var starting: [UUID: Client] = [:]
    private let rooms: Rooms
    private static let fillAfter = Duration.seconds(Int(ProcessInfo.processInfo.environment["QUICK_FILL_SECONDS"] ?? "")
                                                   ?? Chips.quickFillSeconds)
    private static let inviteSeconds = 120

    init(rooms: Rooms) { self.rooms = rooms }

    var waitingCount: Int { Mode.allCases.reduce(0) { $0 + count($1) } }

    private func count(_ mode: Mode) -> Int {
        queues[mode, default: []].reduce(0) { $0 + $1.players.count }
    }

    private func waiting(where matches: (Player) -> Bool) -> Bool {
        pending.values.contains { matches($0.sender) } ||
        queues.values.contains { queue in queue.contains { $0.players.contains(where: matches) } }
    }

    func isWaiting(_ client: Client) -> Bool {
        starting.values.contains { $0 === client } || waiting { $0.client === client }
    }

    private func available(_ player: Player) -> Bool {
        guard !player.client.socket.isClosed, starting[player.profile.id] == nil,
              !waiting(where: { $0.profile.id == player.profile.id || $0.client === player.client }) else {
            player.client.send(.failure("Bu hesap zaten maç arıyor."))
            return false
        }
        return true
    }

    func join(_ profile: SeatProfile, client: Client, paired: Bool) async {
        let player = Player(profile: profile, client: client)
        guard available(player) else { return }
        await enqueue([player], in: paired ? .paired : .solo)
    }

    // MARK: - Arkadaş daveti

    func invite(_ profile: SeatProfile, client: Client, to target: UUID, name: String) {
        let player = Player(profile: profile, client: client)
        guard available(player) else { return }
        guard target != profile.id, starting[target] == nil, !waiting(where: { $0.profile.id == target }) else {
            client.send(.failure("Arkadaşın şu anda başka bir maç arıyor."))
            return
        }
        let id = UUID().uuidString
        let deadline = ContinuousClock.now + .seconds(Self.inviteSeconds)
        let expiry = Task { [weak self] in
            do { try await Task.sleep(until: deadline) } catch { return }
            await self?.endInvite(id, reason: "Arkadaşın süre içinde yanıt vermedi.")
        }
        pending[id] = Invitation(sender: player, target: target, expires: deadline, expiry: expiry)
        client.send(.partnerPending(name: name, expiresIn: Self.inviteSeconds))
    }

    func invitations(for target: UUID, friends: Set<UUID>) -> [QuickInvite] {
        pending.compactMap { id, invite in
            guard invite.target == target, invite.expires > .now, friends.contains(invite.sender.profile.id) else { return nil }
            let profile = invite.sender.profile
            return QuickInvite(id: id, from: profile.name, avatar: profile.avatar)
        }.sorted { $0.id < $1.id }
    }

    func inviter(_ id: String, for target: UUID) -> UUID? {
        guard let invite = pending[id], invite.target == target, invite.expires > .now,
              !invite.sender.client.socket.isClosed else { return nil }
        return invite.sender.profile.id
    }

    func decline(_ id: String, by target: UUID) {
        guard pending[id]?.target == target else { return }
        endInvite(id, reason: "Arkadaşın daveti reddetti.")
    }

    private func endInvite(_ id: String, reason: String? = nil) {
        guard let invite = pending.removeValue(forKey: id) else { return }
        invite.expiry.cancel()
        if let reason { invite.sender.client.send(.failure(reason)) }
    }

    func accept(_ id: String, by profile: SeatProfile, client: Client) async {
        // Arkadaşlık kontrolü sırasında iptal veya süre aşımı olmuş olabilir.
        guard let invite = pending[id], inviter(id, for: profile.id) != nil else {
            client.send(.failure("Bu eşli maç daveti artık geçerli değil."))
            return
        }
        let player = Player(profile: profile, client: client)
        guard available(player) else { return }
        endInvite(id)
        await enqueue([invite.sender, player], in: .paired)
    }

    func leave(_ client: Client) {
        if let id = pending.first(where: { $0.value.sender.client === client })?.key { endInvite(id) }
        for mode in Mode.allCases {
            guard let index = queues[mode]?.firstIndex(where: { $0.players.contains { $0.client === client } }),
                  let removed = queues[mode]?.remove(at: index) else { continue }
            for other in removed.players where other.client !== client {
                other.client.send(.failure("Eşin ayrıldı. Maç araması durduruldu."))
            }
            announce(mode)
        }
    }

    // MARK: - Sıralar

    private func enqueue(_ players: [Player], in mode: Mode) async {
        // Sıraya giren oyuncunun diğer bekleyen davetleri artık kabul edilemez.
        let targets = Set(players.map { $0.profile.id })
        let obsolete = pending.compactMap { targets.contains($0.value.target) ? $0.key : nil }
        for id in obsolete { endInvite(id, reason: "Arkadaşın başka bir maça katıldı.") }
        queues[mode, default: []].append(Party(players: players))
        if count(mode) >= Deal.playerCount { await start(mode) }
        else { announce(mode) }
    }

    private func announce(_ mode: Mode) {
        timers.removeValue(forKey: mode)?.cancel()
        guard let queue = queues[mode], let first = queue.first else { return }
        let deadline = first.joined + Self.fillAfter
        let left = ContinuousClock.now.duration(to: deadline).components
        let seconds = Int(max(0, left.seconds + (left.attoseconds > 0 ? 1 : 0)))
        let players = count(mode)
        for party in queue {
            for player in party.players {
                if mode == .paired {
                    let partner = party.players.first { $0.client !== player.client }?.profile.name
                    player.client.send(.pairedMatching(players: players, partner: partner, botsIn: seconds))
                } else {
                    player.client.send(.matching(players: players, botsIn: seconds))
                }
            }
        }
        timers[mode] = Task { [weak self] in
            do { try await Task.sleep(until: deadline) } catch { return }
            guard !Task.isCancelled else { return }
            await self?.fill(mode)
        }
    }

    private func fill(_ mode: Mode) async {
        guard let first = queues[mode]?.first, first.joined + Self.fillAfter <= .now else { return }
        await start(mode)
    }

    private func start(_ mode: Mode) async {
        // Önce grubu atomik biçimde ayır. 3 kişi beklerken 2 arkadaş gelirse en son
        // gelen tek oyuncu, ilk katıldığı andan kalan süresiyle sırada kalır.
        var parties = queues.removeValue(forKey: mode) ?? []
        if parties.reduce(0, { $0 + $1.players.count }) > Deal.playerCount,
           let index = parties.lastIndex(where: { $0.players.count == 1 }) {
            queues[mode] = [parties.remove(at: index)]
        }
        announce(mode)
        var players: [Player] = []
        var friends: [(Int, Int)] = []
        for party in parties {
            if party.players.count == 2 { friends.append((players.count, players.count + 1)) }
            players += party.players
        }
        let paired = mode == .paired
        let seats = paired ? PairSeating.seats(ratings: players.map { $0.profile.card.rating }, friends: friends)
                           : Array(players.indices)
        for player in players { starting[player.profile.id] = player.client }
        defer { for player in players { starting[player.profile.id] = nil } }
        let room = await rooms.create(ranked: true, paired: paired)
        let entries = zip(seats, players).map { (seat: $0, profile: $1.profile, client: $1.client) }
        for player in players { await player.client.entered(room) }
        await room.startRanked(entries, rated: players.count > 1)
        for player in players where player.client.socket.isClosed {
            await room.leave(client: player.client, deliberate: false)
        }
    }
}
