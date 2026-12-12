import Foundation
import OkeyEngine

/// Hızlı maç sırası. Dört kişi toplanınca masa başlar. Sıranın başındaki oyuncu
/// `Chips.quickFillSeconds` bekleyince masa sıradakilerle kurulur, eksik koltuklara bot oturur.
actor Matchmaker {
    private struct Waiting {
        let profile: SeatProfile
        let client: Client
        let joined: ContinuousClock.Instant
    }

    private var queue: [Waiting] = []
    private let rooms: Rooms
    private let ledger: Ledger
    private var fillTask: Task<Void, Never>?
    /// Denemede `QUICK_FILL_SECONDS` ile değiştirilebilir.
    private static let fillAfter: Duration = .seconds(Int(ProcessInfo.processInfo.environment["QUICK_FILL_SECONDS"] ?? "")
                                                      ?? Chips.quickFillSeconds)

    init(rooms: Rooms, ledger: Ledger) {
        self.rooms = rooms
        self.ledger = ledger
    }

    /// Sırada bekleyen oyuncu sayısı (yönetici sayfası).
    var waitingCount: Int { queue.count }

    func join(_ profile: SeatProfile, client: Client) async {
        // Aynı hesap başka bir bağlantıdan sıradaysa yerini bu bağlantı alır.
        queue.removeAll { $0.profile.id == profile.id || $0.client === client }
        queue.append(Waiting(profile: profile, client: client, joined: .now))
        await startTables()
        scheduleFill()
        announce()
    }

    func leave(_ client: Client) {
        let before = queue.count
        queue.removeAll { $0.client === client }
        guard queue.count != before else { return }
        scheduleFill()
        announce()
    }

    /// Sıranın başındaki oyuncunun bekleme süresi dolunca masayı botlarla kurar.
    private var fillDeadline: ContinuousClock.Instant? { queue.first.map { $0.joined + Self.fillAfter } }

    private func announce() {
        let botsIn = fillDeadline.map { deadline in
            let left = ContinuousClock.now.duration(to: deadline).components
            return Int(max(0, left.seconds + (left.attoseconds > 0 ? 1 : 0)))
        }
        for waiting in queue {
            waiting.client.send(.matching(players: queue.count, botsIn: botsIn))
        }
    }

    private func scheduleFill() {
        fillTask?.cancel()
        fillTask = nil
        guard let deadline = fillDeadline else { return }
        fillTask = Task { [weak self] in
            try? await Task.sleep(until: deadline)
            guard !Task.isCancelled else { return }
            await self?.fill()
        }
    }

    private func fill() async {
        fillTask = nil
        guard let deadline = fillDeadline, deadline <= .now else { return scheduleFill() }
        let group = Array(queue.prefix(Deal.playerCount))
        queue.removeFirst(group.count)
        await start(group)
        scheduleFill()
        announce()
    }

    private func startTables() async {
        while queue.count >= Deal.playerCount {
            let group = Array(queue.prefix(Deal.playerCount))
            queue.removeFirst(Deal.playerCount)
            await start(group)
        }
    }

    /// Masayı kurar (dörtten azsa eksik koltuklara bot oturur). Tek oyuncu alıştırma oynar.
    private func start(_ group: [Waiting]) async {
        let rated = group.count > 1
        let room = await rooms.create(ranked: true)
        for (seat, waiting) in group.enumerated() {
            await waiting.client.entered(room, seat: seat)
        }
        _ = await room.startRanked(group.map { ($0.profile, $0.client) }, rated: rated)
    }
}
