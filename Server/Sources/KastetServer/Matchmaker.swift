import OkeyEngine

/// Hızlı maç sırası: yalnızca gerçek oyuncular. Dört kişi toplanınca bahisler alınır ve masa başlar.
actor Matchmaker {
    private struct Waiting {
        let profile: SeatProfile
        let client: Client
    }

    private var queue: [Waiting] = []
    private let rooms: Rooms
    private let ledger: Ledger

    init(rooms: Rooms, ledger: Ledger) {
        self.rooms = rooms
        self.ledger = ledger
    }

    func join(_ profile: SeatProfile, client: Client) async {
        // Aynı hesap başka bir bağlantıdan sıradaysa yerini bu bağlantı alır.
        queue.removeAll { $0.profile.id == profile.id || $0.client === client }
        queue.append(Waiting(profile: profile, client: client))
        await startTables()
        announce()
    }

    func leave(_ client: Client) {
        let before = queue.count
        queue.removeAll { $0.client === client }
        if queue.count != before { announce() }
    }

    private func announce() {
        for waiting in queue {
            waiting.client.send(.matching(players: queue.count))
        }
    }

    private func startTables() async {
        while queue.count >= Deal.playerCount {
            let group = Array(queue.prefix(Deal.playerCount))
            queue.removeFirst(Deal.playerCount)
            let short = (try? await ledger.chargeStakes(group.map(\.profile.id))) ?? group.map(\.profile.id)
            guard short.isEmpty else {
                // Çipi yetmeyenler sıradan çıkar, ötekiler sıranın başına döner.
                for waiting in group where short.contains(waiting.profile.id) {
                    waiting.client.send(.failure("Hızlı maç için en az \(Chips.stake) çip gerekir."))
                }
                queue.insert(contentsOf: group.filter { !short.contains($0.profile.id) }, at: 0)
                continue
            }
            let room = await rooms.create(ranked: true)
            for (seat, waiting) in group.enumerated() {
                await waiting.client.entered(room, seat: seat)
            }
            _ = await room.startRanked(group.map { ($0.profile, $0.client) })
        }
    }
}
