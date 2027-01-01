import Foundation
import OkeyEngine

/// Koltuğa oturan oyuncunun hesabından gelenler.
struct SeatProfile: Sendable {
    let id: UUID
    let name: String
    let avatar: Int
    /// Masadaki diğer oyuncuların gördüğü profil.
    let card: PublicProfile
}

/// Bir masa: davet kodlu özel masa ya da hızlı maç (ödüllü, reytingli). Oyunun tek doğru kaynağı burasıdır: hamleler motorla doğrulanır,
/// her oyuncuya yalnızca kendi görmesi gereken hâl gönderilir. Boş ya da ayrılan koltuklarda bot oynar.
///
/// Tur süresi: insan oyuncunun `turnLimit` saniyesi vardır; dolunca yerine bot hamlesi yapılır.
/// Üst üste `awayAfterTimeouts` kez süresini kaçıran oyuncu "uzakta" sayılır ve bir hamle
/// gönderene kadar yerine bot oynar.
///
/// Yeniden bağlanma: her insan koltuğunun gizli bir anahtarı vardır. Bağlantı koparsa koltuk
/// boşaltılmaz; oyun sürüyorsa yerine bot oynar, oyuncu anahtarla (`rejoin`) aynı koltuğa döner.
actor Room {
    struct Seat {
        var name: String
        var avatar = 0
        var client: Client?
        /// Oyuncunun hesabı; baştan bot olan koltuklarda nil.
        var player: UUID?
        /// Yeniden bağlanma anahtarı; bot koltuklarında ve masadan bilerek kalkan oyuncuda nil.
        var token: String?
        /// Üst üste kaçırılan tur sayısı.
        var timeouts = 0
        /// Maç boyunca yalnızca oyuncunun motor tarafından kabul edilen hamlesiyle değişir.
        var didPlay = false
        /// Oyun sürerken masadan bilerek kalktı: hızlı maçta sonuncu sayılır.
        var forfeited = false
        /// Açık profil (insan koltuklarında).
        var card: PublicProfile?
        /// Son tepkinin zamanı (sık göndermeyi sınırlamak için).
        var lastReaction: ContinuousClock.Instant?
        /// Son bir dakikadaki sohbet mesajlarının zamanları (sık yazmayı sınırlamak için).
        var chatTimes: [ContinuousClock.Instant] = []
        /// Bu elde çiple kaç kez fırlattı ve son fırlatmanın zamanı.
        var throwCount = 0
        var lastThrow: ContinuousClock.Instant?

        /// Bu koltukta bir insan oturdu mu (sonradan bot geçmiş olsa da).
        var isHuman: Bool { player != nil }
        /// Oyuncu bu koltuğa dönebilir mi?
        var canReturn: Bool { token != nil }
        /// Bu koltukta şu an bot mu oynuyor (hiç insan yok, bağlantı koptu ya da uzakta).
        var isBot: Bool { client == nil || timeouts >= Room.awayAfterTimeouts }
    }

    let code: String
    let hostSeat = 0
    /// Hızlı maç: ödüllü ve reytingli; bekleme odası yok. Eksik koltuklarda bot oynar (çip ve reyting almaz).
    let isRanked: Bool
    let isPaired: Bool
    private let ledger: Ledger
    /// Oyun sonu çip/reyting hesabı yapıldı mı?
    private var settled = false
    /// Hızlı maçta çip ve reyting işlenir mi (tek gerçek oyuncunun botlarla oynadığı alıştırmada işlenmez).
    private var isRated = true
    private var seats: [Seat?] = Array(repeating: nil, count: Deal.playerCount)
    private var game: KastetGame?
    private var totals = Array(repeating: 0, count: Deal.playerCount)
    private var handNumber = 1
    private var handCount = 5
    private var dealer = Int.random(in: 0..<Deal.playerCount)
    private var botTask: Task<Void, Never>?
    private var turnTask: Task<Void, Never>?
    private var turnDeadline: ContinuousClock.Instant?
    /// Bekleme odasında bağlantısı kopan koltukların süre sonu görevleri.
    private var lobbyGrace: [Int: Task<Void, Never>] = [:]
    /// Masada hiç bağlı insan kalmayınca masayı kapatan görev.
    private var emptyTask: Task<Void, Never>?
    private let onEmpty: @Sendable () async -> Void

    /// Denemede boş koltuklara oturan botların adları.
    private static let botNames = ["Ayşe", "Elif", "Mert", "Can"]
    private static let botDelay: Duration = .milliseconds(Int(ProcessInfo.processInfo.environment["BOT_DELAY_MS"] ?? "") ?? 900)
    /// Hızlı maçın el sayısı; denemede `QUICK_HANDS` ile değiştirilebilir.
    private static let quickHands = Int(ProcessInfo.processInfo.environment["QUICK_HANDS"] ?? "") ?? Chips.quickHands
    /// Tur süresi; denemede `TURN_SECONDS` ortam değişkeniyle kısaltılabilir.
    static let turnLimit: Duration = .seconds(Int(ProcessInfo.processInfo.environment["TURN_SECONDS"] ?? "") ?? 45)
    static let awayAfterTimeouts = 3
    /// Bekleme odasında kopan oyuncunun koltuğu bu kadar tutulur (ör. kodu paylaşırken uygulama arkada).
    private static let lobbyGraceTime: Duration = .seconds(90)
    /// Herkes kopunca masa bu kadar açık kalır.
    private static let emptyGraceTime: Duration = .seconds(180)

    init(code: String, ranked: Bool, paired: Bool, ledger: Ledger, onEmpty: @escaping @Sendable () async -> Void) {
        self.code = code
        isRanked = ranked
        isPaired = paired
        self.ledger = ledger
        self.onEmpty = onEmpty
    }

    // MARK: - Koltuklar

    /// Eş seçilince koltuklar değişebilir. Bağlantının yerini her işlemde
    /// masa üzerinde buluruz. Eski soket yeni koltuk sahibinin adına oynayamaz.
    private func position(of client: Client) -> Int? {
        seats.firstIndex { $0?.client === client }
    }

    func availablePartnerSeat(for player: UUID) -> Int? {
        guard isPaired, !isRanked, game == nil, let inviter = seats.firstIndex(where: { $0?.player == player }) else { return nil }
        let opposite = KastetTeams.partner(of: inviter)
        return seats[opposite]?.isHuman == true ? nil : opposite
    }

    /// Eş davetinde yalnızca çağıranın karşısına oturulur. Diğer katılımlarda
    /// önce boş koltuklar, sonra bot koltukları kullanılır.
    /// Oyun başladıysa ya da masa insanlarla doluysa nil. Dönen anahtar yeniden bağlanmak içindir.
    func sit(_ profile: SeatProfile, client: Client, partnerOf inviter: UUID? = nil) -> (seat: Int, token: String)? {
        guard game == nil, !isRanked, !kicked.contains(profile.id),
              !seats.contains(where: { $0?.player == profile.id }) else { return nil }
        let index: Int
        if let inviter {
            guard let target = availablePartnerSeat(for: inviter) else { return nil }
            index = target
        } else {
            guard let target = seats.firstIndex(where: { $0 == nil }) ?? seats.firstIndex(where: { $0?.isHuman == false })
            else { return nil }
            index = target
        }
        let token = UUID().uuidString
        seats[index] = Seat(name: profile.name, avatar: profile.avatar, client: client, player: profile.id, token: token,
                            card: profile.card)
        emptyTask?.cancel()
        emptyTask = nil
        return (index, token)
    }

    /// Hızlı maç: oyuncuları oturtup oyunu hemen başlatır; eksik koltuklara bot oturur.
    /// `rated`: çip ve reyting işlenir (tek oyuncunun alıştırma maçında işlenmez).
    func startRanked(_ players: [(seat: Int, profile: SeatProfile, client: Client)], rated: Bool) {
        for entry in players {
            seats[entry.seat] = Seat(name: entry.profile.name, avatar: entry.profile.avatar, client: entry.client,
                                     player: entry.profile.id, token: UUID().uuidString, card: entry.profile.card)
        }
        var unused = Self.botNames.filter { name in !players.contains { $0.profile.name == name } }.shuffled()
        for index in seats.indices where seats[index] == nil {
            seats[index] = Seat(name: unused.popLast() ?? "Bot", avatar: index + 4)
        }
        isRated = rated
        handCount = Self.quickHands
        startHand()
    }

    /// Anahtarı tutan koltuğa geri oturtur. Eski bağlantı hâlâ açık görünüyorsa onun yerini alır.
    func rejoin(token: String, player: UUID, client: Client) async -> Int? {
        guard let index = seats.firstIndex(where: { $0?.token == token }), var seat = seats[index],
              seat.player == player else { return nil }
        let old = seat.client
        seat.client = client
        seat.timeouts = 0
        seats[index] = seat
        lobbyGrace.removeValue(forKey: index)?.cancel()
        emptyTask?.cancel()
        emptyTask = nil
        if game == nil {
            sendLobby()
        } else {
            changed()
        }
        // Koltuğu güncellemeden önce beklemek eş seçimiyle yarışabilir.
        if let old, old !== client { await old.roomClosed() }
        return index
    }

    /// Bir bağlantı koltuktan ayrıldı. `deliberate`: oyuncu kendisi çıktı; değilse bağlantı koptu.
    func leave(client: Client, deliberate: Bool) async {
        guard let index = position(of: client), var seat = seats[index] else { return }
        seat.client = nil
        if game == nil {
            if deliberate {
                await vacate(index)
            } else {
                // Koltuk bir süre tutulur; geri dönmezse boşaltılır.
                seats[index] = seat
                lobbyGrace[index]?.cancel()
                lobbyGrace[index] = Task { [weak self] in
                    try? await Task.sleep(for: Self.lobbyGraceTime)
                    guard !Task.isCancelled else { return }
                    await self?.lobbyGraceEnded(index)
                }
                sendLobby()
            }
        } else {
            // Oyun sürüyor: yerine bot geçer; bağlantı koptuysa anahtar korunur, dönebilir.
            if deliberate {
                seat.token = nil
                seat.forfeited = true
            }
            seats[index] = seat
            changed()
        }
        checkEmpty()
    }

    private func lobbyGraceEnded(_ index: Int) async {
        lobbyGrace[index] = nil
        guard game == nil, let seat = seats[index], seat.client == nil else { return }
        await vacate(index)
        checkEmpty()
    }

    /// Bekleme odasında koltuğu boşaltır. Masa sahibiyse masa kapanır.
    private func vacate(_ index: Int) async {
        if index == hostSeat {
            for case let other? in seats {
                guard let client = other.client else { continue }
                await client.roomClosed()
                client.send(.failure("Masa sahibi ayrıldı; masa kapandı."))
            }
            seats = Array(repeating: nil, count: Deal.playerCount)
            lobbyGrace.values.forEach { $0.cancel() }
            lobbyGrace = [:]
        } else {
            seats[index] = nil
            sendLobby()
        }
    }

    /// Bağlı insan kalmadıysa oyunu durdurur ve bir süre sonra masayı kapatır.
    private func checkEmpty() {
        guard seats.allSatisfy({ $0?.client == nil }), emptyTask == nil else { return }
        botTask?.cancel()
        turnTask?.cancel()
        turnDeadline = nil
        let closeAfter: Duration = seats.contains(where: { $0?.canReturn == true }) ? Self.emptyGraceTime : .zero
        emptyTask = Task { [weak self] in
            try? await Task.sleep(for: closeAfter)
            guard !Task.isCancelled else { return }
            await self?.close()
        }
    }

    private func close() async {
        guard seats.allSatisfy({ $0?.client == nil }) else { return }
        lobbyGrace.values.forEach { $0.cancel() }
        await onEmpty()
    }

    func sendLobby() {
        let names = seats.map { $0?.name }
        let bots = seats.map { $0.map { !$0.isHuman } ?? false }
        for (index, seat) in seats.enumerated() {
            guard let seat, let client = seat.client else { continue }
            client.send(.lobby(OnlineLobby(code: code, seat: index, names: names, hostSeat: hostSeat,
                                           avatars: seats.map { $0?.avatar ?? 0 }, token: seat.token ?? "",
                                           bots: bots, paired: isPaired ? true : nil)))
        }
    }

    /// Masa sahibinin bekleme odasından çıkardığı oyuncular; bu masaya yeniden katılamazlar.
    private var kicked: Set<UUID> = []

    func isKicked(_ player: UUID) -> Bool { kicked.contains(player) }

    /// Masa sahibi bekleme odasındaki bir oyuncuyu çıkarır.
    func kick(seat target: Int, by client: Client) async {
        guard position(of: client) == hostSeat, target != hostSeat, game == nil, !isRanked, seats.indices.contains(target),
              let removed = seats[target], let player = removed.player else { return }
        kicked.insert(player)
        seats[target] = nil
        lobbyGrace.removeValue(forKey: target)?.cancel()
        if let client = removed.client {
            await client.roomClosed()
            client.send(.failure("Masa sahibi seni masadan çıkardı."))
        }
        sendLobby()
    }

    /// Bekleme odasında koltuğa, masadaki adlarla çakışmayan bir bot oturtur.
    private func seatBot(at index: Int) {
        let name = Self.botNames.filter { name in !seats.contains { $0?.name == name } }.first ?? "Bot"
        seats[index] = Seat(name: name, avatar: index + 4)
    }

    // MARK: - Hamleler

    func handle(_ message: ClientMessage, from client: Client) {
        guard let seat = position(of: client) else { return }
        if case let .react(index) = message {
            react(index, from: seat)
            return
        }
        // Hamle gönderen oyuncu artık uzakta değildir.
        if seats[seat]?.timeouts ?? 0 > 0 {
            let wasAway = seats[seat]?.isBot == true
            seats[seat]?.timeouts = 0
            if wasAway { changed() }
        }
        switch message {
        case let .choosePartner(target):
            let opposite = KastetTeams.partner(of: hostSeat)
            guard isPaired, !isRanked, game == nil, seat == hostSeat, seats.indices.contains(target),
                  target != hostSeat, target != opposite, seats[target] != nil,
                  lobbyGrace[target] == nil, lobbyGrace[opposite] == nil else { return }
            seats.swapAt(target, opposite)
            sendLobby()

        case let .start(count):
            guard seat == hostSeat, game == nil, !isRanked else { return }
            // Arkadaş masası dört koltuk dolunca başlar; masa sahibi boş koltuklara bot ekleyebilir.
            guard !seats.contains(where: { $0 == nil }) else {
                seats[seat]?.client?.send(.failure("Oyunu başlatmak için boş koltuklara arkadaş bekle ya da bot ekle."))
                return
            }
            handCount = TableHands.range.contains(count) ? count : TableHands.standard
            // Bekleme odasında kopan oyuncular artık oyunda: yerlerinde bot oynar, dönebilirler.
            lobbyGrace.values.forEach { $0.cancel() }
            lobbyGrace = [:]
            startHand()

        case .addBots:
            // Eski uygulamalar: özel masada bütün boş koltuklara bot oturur (çip ve reyting zaten yok).
            guard seat == hostSeat, game == nil, !isRanked else { return }
            for index in seats.indices where seats[index] == nil { seatBot(at: index) }
            sendLobby()

        case let .addBot(index):
            guard seat == hostSeat, game == nil, !isRanked, seats.indices.contains(index), seats[index] == nil else { return }
            seatBot(at: index)
            sendLobby()

        case let .removeBot(index):
            guard seat == hostSeat, game == nil, !isRanked, seats.indices.contains(index),
                  seats[index]?.isHuman == false else { return }
            seats[index] = nil
            sendLobby()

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
            seats[seat]?.didPlay = true
            self.game = game
            changed()

        case .auth, .create, .createPaired, .join, .rejoin, .leave, .quickMatch, .quickPaired, .invitePaired, .acceptPaired, .cancelMatch, .react,
             .kick, .extendTurn, .chat, .throwItem:
            break
        }
    }

    // MARK: - El akışı

    private func startHand() {
        if handNumber == 1 {
            let humans = seats.filter { $0?.isHuman == true }.count
            let kind = isRanked ? "quick" : "private"
            Task { [ledger] in await ledger.logMatch(kind: kind, humans: humans) }
        }
        for index in seats.indices { seats[index]?.throwCount = 0 }
        game = KastetGame(deal: Deal.make(dealer: dealer % Deal.playerCount))
        changed()
    }

    /// Oyun hâli değişti: tur saatini kurar, herkese gönderir, sıra bottaysa oynatır.
    private func changed() {
        scheduleTurnTimer()
        broadcastState()
        runBots()
        settleIfFinished()
    }

    private func broadcastState() {
        guard let game else { return }
        let n = Deal.playerCount
        let timeLeft = turnDeadline.map { max(0, Self.seconds(ContinuousClock.now.duration(to: $0))) }
        for (index, seat) in seats.enumerated() {
            guard let client = seat?.client else { continue }
            func rotated<T>(_ items: [T]) -> [T] { (0..<n).map { items[($0 + index) % n] } }
            let state = OnlineState(
                code: code, game: game.view(for: index),
                names: rotated(seats.map { $0?.name ?? "" }),
                isBot: rotated(seats.map { $0?.isBot ?? true }),
                totals: rotated(totals), handNumber: handNumber, handCount: handCount,
                away: rotated(seats.map { $0.map { $0.isHuman && $0.isBot } ?? false }),
                turnTimeLeft: timeLeft, turnLimit: Self.seconds(turnTotal),
                avatars: rotated(seats.map { $0?.avatar ?? 0 }), isRanked: isRanked,
                seatToken: seat?.token ?? "", profiles: rotated(seats.map { $0?.card }),
                extensionsLeft: TurnTime.maxPerTurn - turnExtensions, paired: isPaired ? true : nil,
                throwsLeft: Throwable.maxPerHand - (seat?.throwCount ?? 0))
            client.send(.state(state))
        }
    }

    // MARK: - Tepkiler

    /// Tepkiyi masadaki herkese iletir; tepki hamle sayılmaz (uzakta olanı geri getirmez).
    private func react(_ index: Int, from seat: Int) {
        guard Reactions.all.indices.contains(index), var sender = seats[seat] else { return }
        let now = ContinuousClock.now
        if let last = sender.lastReaction, last.duration(to: now) < .seconds(Reactions.cooldown) { return }
        sender.lastReaction = now
        seats[seat] = sender
        let n = Deal.playerCount
        for (other, receiver) in seats.enumerated() {
            receiver?.client?.send(.reaction(seat: (seat - other + n) % n, index: index))
        }
    }

    // MARK: - Sohbet

    /// Süzülmüş sohbet mesajını masadaki insanlara iletir; gönderenle arasında engel olanlara gitmez.
    /// Mesaj hamle sayılmaz. Çok sık yazan oyuncunun mesajı sessizce düşer.
    func chat(_ text: String, from client: Client, hiddenFrom blocked: Set<UUID>) {
        guard let seat = position(of: client), var sender = seats[seat], sender.isHuman else { return }
        let now = ContinuousClock.now
        sender.chatTimes.removeAll { $0.duration(to: now) > .seconds(60) }
        if let last = sender.chatTimes.last, last.duration(to: now) < .seconds(TableChat.cooldown) { return }
        guard sender.chatTimes.count < TableChat.perMinute else { return }
        sender.chatTimes.append(now)
        seats[seat] = sender
        let n = Deal.playerCount
        for (other, receiver) in seats.enumerated() {
            guard let receiver, let client = receiver.client else { continue }
            if let id = receiver.player, blocked.contains(id) { continue }
            client.send(.chat(seat: (seat - other + n) % n, text: text))
        }
    }

    // MARK: - Fırlatma (çiple)

    enum ThrowCheck {
        case allowed(payer: UUID, target: UUID)
        case refused(String)
    }

    /// Bu bağlantı, kendisine göre `offset` uzaktaki koltuğa şimdi bir şey fırlatabilir mi?
    /// Hedef masada oturan gerçek bir rakip olmalıdır: bota, ayrılmış oyuncuya ve eşe fırlatılmaz.
    func checkThrow(at offset: Int, from client: Client) -> ThrowCheck {
        let n = Deal.playerCount
        guard let seat = position(of: client), let sender = seats[seat], let payer = sender.player,
              (1..<n).contains(offset), let game, !game.isOver else {
            return .refused("Yalnızca el sürerken fırlatabilirsin.")
        }
        let target = (seat + offset) % n
        guard !isPaired || KastetTeams.partner(of: seat) != target else {
            return .refused("Eşine değil, rakiplerine fırlatabilirsin.")
        }
        guard let receiver = seats[target], let player = receiver.player, !receiver.isBot else {
            return .refused("Bu oyuncu şu an masada değil.")
        }
        guard sender.throwCount < Throwable.maxPerHand else {
            return .refused("Bu elde fırlatma hakkın bitti.")
        }
        if let last = sender.lastThrow, last.duration(to: .now) < .seconds(Throwable.cooldown) {
            return .refused("Yeniden fırlatmak için birkaç saniye bekle.")
        }
        return .allowed(payer: payer, target: player)
    }

    /// Fırlatmayı masaya iletir (çip alınmış olmalı); gönderenle arasında engel olanlara gitmez.
    /// Dönen: bu elde kalan hak. El bu arada bittiyse nil: çip geri verilmeli. Hamle sayılmaz.
    func throwItem(_ item: Throwable, at offset: Int, from client: Client, hiddenFrom blocked: Set<UUID>) -> Int? {
        guard case .allowed = checkThrow(at: offset, from: client), let seat = position(of: client),
              var sender = seats[seat] else { return nil }
        sender.throwCount += 1
        sender.lastThrow = .now
        seats[seat] = sender
        let n = Deal.playerCount
        for (other, receiver) in seats.enumerated() {
            guard let receiver, let client = receiver.client else { continue }
            if let id = receiver.player, blocked.contains(id) { continue }
            let from = (seat - other + n) % n
            client.send(.thrown(item, from: from, to: (from + offset) % n))
        }
        return Throwable.maxPerHand - sender.throwCount
    }

    // MARK: - Tur süresi

    /// Sıra bağlı bir insandaysa süreyi başlatır; aynı tur sürerken (ör. biri koptu) süre sıfırlanmaz.
    private func scheduleTurnTimer() {
        guard let game, !game.isOver, emptyTask == nil, let seat = seats[game.current], !seat.isBot else {
            turnTask?.cancel()
            turnTask = nil
            turnDeadline = nil
            return
        }
        let turn = TurnKey(game)
        if turnTask != nil, turnKey == turn { return }
        turnKey = turn
        turnExtensions = 0
        turnTotal = Self.turnLimit
        startTurnTask(until: ContinuousClock.now.advanced(by: Self.turnLimit), turn: turn)
    }

    private func startTurnTask(until deadline: ContinuousClock.Instant, turn: TurnKey) {
        turnTask?.cancel()
        turnDeadline = deadline
        turnTask = Task { [weak self] in
            try? await Task.sleep(until: deadline)
            guard !Task.isCancelled else { return }
            await self?.turnTimedOut(turn)
        }
    }

    // MARK: - Ek süre (çiple)

    /// Bu turda alınan ek süre ve turun toplam süresi (geri sayım halkası için).
    private var turnExtensions = 0
    private var turnTotal: Duration = Room.turnLimit

    /// Bu koltuk şimdi ek süre alabilir mi? Alabiliyorsa oyuncunun hesabı.
    func extensionPayer(client: Client) -> UUID? {
        guard let seat = position(of: client), let game, !game.isOver, game.current == seat, turnDeadline != nil,
              turnExtensions < TurnTime.maxPerTurn, let player = seats[seat], !player.isBot else { return nil }
        return player.player
    }

    /// Ek süreyi ekler (çip alınmış olmalı). Tur bu arada bittiyse false: çip geri verilmeli.
    func extendTurn(client: Client) -> Bool {
        guard extensionPayer(client: client) != nil, let deadline = turnDeadline, let turn = turnKey else { return false }
        turnExtensions += 1
        turnTotal += .seconds(TurnTime.extraSeconds)
        startTurnTask(until: deadline.advanced(by: .seconds(TurnTime.extraSeconds)), turn: turn)
        broadcastState()
        return true
    }

    /// Bir turu tanımlar: sıra kimde ve şimdiye kadar kaç hamle yapıldı.
    private struct TurnKey: Equatable {
        let player: Int
        let pile: Int
        let table: [TableMeld]
        let passes: Int
        init(_ game: KastetGame) {
            player = game.current
            pile = game.pile.count
            table = game.table
            passes = game.consecutivePasses
        }
    }
    private var turnKey: TurnKey?

    private func turnTimedOut(_ turn: TurnKey) {
        turnTask = nil
        turnDeadline = nil
        guard var game, !game.isOver, TurnKey(game) == turn else { return }
        let seat = game.current
        do {
            try KastetBot.playTurn(&game, level: .easy)
        } catch {
            return
        }
        self.game = game
        seats[seat]?.timeouts += 1
        changed()
        let away = seats[seat]?.isBot == true
        seats[seat]?.client?.send(.failure(away
            ? "Süren yine doldu; bir hamle yapana kadar yerine bot oynayacak."
            : "Süren doldu; senin yerine oynandı."))
    }

    private static func seconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    // MARK: - Botlar

    /// Sıra bottaysa kısa bir arayla oynatır; insan oyuncuya gelince durur.
    private func runBots() {
        botTask?.cancel()
        guard emptyTask == nil else { return }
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
            scheduleTurnTimer()
            broadcastState()
            settleIfFinished()
        }
    }

    // MARK: - Oyun sonu (hızlı maç)

    /// Son el bittiyse sıraları çıkarır; hızlı maçta çip ve reytingi işleyip oyunculara bildirir.
    private func settleIfFinished() {
        guard isRanked, !settled, let outcome = game?.outcome, handNumber >= handCount else { return }
        settled = true
        let finalTotals = zip(totals, outcome.scores).map(+)
        let entries: [Ledger.Entry] = seats.enumerated().compactMap { index, seat in
            guard let seat, let player = seat.player else { return nil }
            return Ledger.Entry(seat: index, player: player, total: finalTotals[index],
                                didPlay: seat.didPlay, forfeited: seat.forfeited)
        }
        let ledger = self.ledger, rated = isRated
        // Bot koltuğunun puanı da takım toplamının parçasıdır.
        let teamScores = isPaired ? KastetTeams.totals(finalTotals) : nil
        Task { [weak self] in
            let results = await ledger.settle(entries, rated: rated, teamScores: teamScores)
            await self?.deliver(results)
        }
    }

    private func deliver(_ results: [Int: MatchResult]) {
        for (index, result) in results {
            var local = result
            // Tek kişilik alıştırmada uygulama botları da sıralar. Diğer maçlarda yalnızca
            // sunucuda derece alan oyuncuları göster, oyuncunun kendi koltuğunu başa al.
            if isRated {
                local.seatPlaces = seats.indices.map { offset in
                    guard let other = results[(offset + index) % seats.count],
                          other.practice != true, other.inactive != true else { return nil }
                    return other.place
                }
            }
            seats[index]?.client?.send(.result(local))
        }
    }
}
