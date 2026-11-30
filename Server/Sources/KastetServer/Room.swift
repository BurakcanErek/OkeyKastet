import OkeyEngine

/// Bir özel masa. Oyunun tek doğru kaynağı burasıdır: hamleler motorla doğrulanır,
/// her oyuncuya yalnızca kendi görmesi gereken hâl gönderilir. Boş ya da ayrılan koltuklarda bot oynar.
actor Room {
    struct Seat {
        var name: String
        var client: Client?
        var isBot: Bool { client == nil }
    }

    let code: String
    let hostSeat = 0
    private var seats: [Seat?] = Array(repeating: nil, count: Deal.playerCount)
    private var game: KastetGame?
    private var totals = Array(repeating: 0, count: Deal.playerCount)
    private var handNumber = 1
    private var handCount = 5
    private var dealer = Int.random(in: 0..<Deal.playerCount)
    private var botTask: Task<Void, Never>?
    private let onEmpty: @Sendable () async -> Void

    private static let botNames = ["Ayşe", "Elif", "Mert", "Can"]
    private static let botDelay: Duration = .milliseconds(900)

    init(code: String, onEmpty: @escaping @Sendable () async -> Void) {
        self.code = code
        self.onEmpty = onEmpty
    }

    // MARK: - Koltuklar

    /// Boş bir koltuğa oturtur; oyun başladıysa ya da masa doluysa nil.
    func sit(name: String, client: Client) -> Int? {
        guard game == nil, let index = seats.firstIndex(where: { $0 == nil }) else { return nil }
        seats[index] = Seat(name: name, client: client)
        return index
    }

    func leave(seat: Int) async {
        guard let left = seats[seat] else { return }
        if game == nil {
            if seat == hostSeat {
                // Masa sahibi başlamadan ayrıldı: masa kapanır.
                for case let other? in seats where other.client != nil {
                    await other.client?.roomClosed()
                    other.client?.send(.failure("Masa sahibi ayrıldı; masa kapandı."))
                }
                seats = Array(repeating: nil, count: Deal.playerCount)
            } else {
                seats[seat] = nil
                sendLobby()
            }
        } else {
            // Oyun sürüyor: yerine bot geçer.
            seats[seat] = Seat(name: left.name, client: nil)
            broadcastState()
            runBots()
        }
        if seats.allSatisfy({ $0?.client == nil }) {
            botTask?.cancel()
            await onEmpty()
        }
    }

    func sendLobby() {
        let names = seats.map { $0?.name }
        for (index, seat) in seats.enumerated() {
            seat?.client?.send(.lobby(OnlineLobby(code: code, seat: index, names: names, hostSeat: hostSeat)))
        }
    }

    // MARK: - Hamleler

    func handle(_ message: ClientMessage, from seat: Int) {
        switch message {
        case let .start(count):
            guard seat == hostSeat, game == nil else { return }
            handCount = [1, 3, 5, 7].contains(count) ? count : 5
            var unused = Self.botNames.filter { name in !seats.contains { $0?.name == name } }
            for index in seats.indices where seats[index] == nil {
                seats[index] = Seat(name: unused.isEmpty ? "Bot" : unused.removeFirst(), client: nil)
            }
            startHand()

        case .nextHand:
            guard let game, let outcome = game.outcome, handNumber < handCount else { return }
            totals = zip(totals, outcome.scores).map(+)
            handNumber += 1
            dealer += 1
            startHand()

        case .draw, .pass, .play:
            guard var game, !game.isOver else { return }
            guard game.current == seat else {
                seats[seat]?.client?.send(.failure("Sıra sende değil."))
                return
            }
            do {
                switch message {
                case .draw: try game.draw()
                case .pass: try game.pass()
                case let .play(tableIDs, pairIDs):
                    let table = tableIDs.compactMap(KastetGame.tiles)
                    let pairs = pairIDs.compactMap(KastetGame.tiles)
                    guard table.count == tableIDs.count, pairs.count == pairIDs.count else { throw KastetError.unknownTile }
                    try game.play(table: table, newPairs: pairs)
                default: return
                }
            } catch {
                seats[seat]?.client?.send(.rejected(error as? KastetError ?? .unknownTile))
                return
            }
            self.game = game
            broadcastState()
            runBots()

        case .create, .join:
            break
        }
    }

    // MARK: - El akışı

    private func startHand() {
        game = KastetGame(deal: Deal.make(dealer: dealer % Deal.playerCount))
        broadcastState()
        runBots()
    }

    private func broadcastState() {
        guard let game else { return }
        let n = Deal.playerCount
        for (index, seat) in seats.enumerated() {
            guard let client = seat?.client else { continue }
            func rotated<T>(_ items: [T]) -> [T] { (0..<n).map { items[($0 + index) % n] } }
            let state = OnlineState(
                code: code, game: game.view(for: index),
                names: rotated(seats.map { $0?.name ?? "" }),
                isBot: rotated(seats.map { $0?.isBot ?? true }),
                totals: rotated(totals), handNumber: handNumber, handCount: handCount)
            client.send(.state(state))
        }
    }

    /// Sıra bottaysa kısa bir arayla oynatır; insan oyuncuya gelince durur.
    private func runBots() {
        botTask?.cancel()
        botTask = Task { [weak self] in await self?.playBots() }
    }

    private func playBots() async {
        while let game, !game.isOver, seats[game.current]?.isBot == true {
            try? await Task.sleep(for: Self.botDelay)
            guard !Task.isCancelled, var current = self.game, !current.isOver,
                  seats[current.current]?.isBot == true else { return }
            do {
                try KastetBot.playTurn(&current, level: .medium)
            } catch {
                return
            }
            self.game = current
            broadcastState()
        }
    }
}
