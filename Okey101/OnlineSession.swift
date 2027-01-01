import Foundation

/// Çevrimiçi masa bağlantısı (WebSocket). Sunucu mesajlarını ana iş parçacığında yayar.
@MainActor @Observable
final class OnlineSession {
    enum PairSearch: Equatable {
        case connecting
        case invitation(name: String, expires: Date)
        case searching(players: Int, partner: String?, botsAt: Date)
    }

    var pairSearch: PairSearch? {
        if case let .paired(search) = phase { return search }
        return nil
    }

    enum Phase: Equatable {
        case idle
        case connecting
        case lobby(OnlineLobby)
        /// Hızlı maç sırasında; sıradaki oyuncu sayısı ve eksik koltuklara botların oturacağı an.
        case matching(players: Int, botsAt: Date?)
        case paired(PairSearch)
        case playing
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// Son oyun hâli (oyun başlayınca dolar; masa ekranı buradan kurulur).
    private(set) var latestState: OnlineState?
    /// Oyun sırasında gelen her hâl ve ret (masa modeli dinler).
    @ObservationIgnored var onState: ((OnlineState) -> Void)?
    @ObservationIgnored var onRejected: ((KastetError) -> Void)?
    @ObservationIgnored var onFailure: ((String) -> Void)?
    /// Masada biri tepki gönderdi (koltuk, tepki sırası).
    @ObservationIgnored var onReaction: ((Int, Int) -> Void)?
    /// Masa sohbetine mesaj geldi (koltuk, süzülmüş yazı).
    @ObservationIgnored var onChat: ((Int, String) -> Void)?
    /// Ek süre alındı (yeni çip bakiyesi).
    @ObservationIgnored var onTurnExtended: ((Int) -> Void)?
    /// Biri birine bir şey fırlattı (çeşit, fırlatan, hedef).
    @ObservationIgnored var onThrown: ((Throwable, Int, Int) -> Void)?
    /// Fırlatmamın çipi alındı (bu elde kalan hak).
    @ObservationIgnored var onThrowPaid: ((Int) -> Void)?
    /// Masadayken değişen çip bakiyesi (profil ekranı izler).
    private(set) var chips: Int?
    /// Son hızlı maç sonucu (masa ekranı ve profil izler).
    private(set) var lastResult: MatchResult?
    /// Giriş yapınca alınan oturum anahtarı; her bağlantının ilk mesajı olarak gönderilir.
    @ObservationIgnored var authToken: String?

    /// Bağlantı koptu, aynı koltuğa dönülmeye çalışılıyor (ekran eski hâlini korur).
    private(set) var isReconnecting = false

    private var task: URLSessionWebSocketTask?
    private var receiveLoop: Task<Void, Never>?
    /// Yeniden bağlanmak için masa kodu ve koltuk anahtarı (oturunca sunucudan gelir).
    private var seatKey: (code: String, token: String)?
    private var reconnectTask: Task<Void, Never>?
    private static let reconnectDelays: [Duration] = [.seconds(1), .seconds(2), .seconds(3), .seconds(5), .seconds(5),
                                                       .seconds(10), .seconds(10), .seconds(15), .seconds(15), .seconds(20)]

    /// Yayındaki sunucu (Railway). Alan adı alınınca yalnızca burası değişir.
    static let productionAddress = "wss://okeykastet.up.railway.app/ws"

    /// Sunucu adresi. TestFlight ve App Store sürümünde hep yayındaki sunucu. Xcode'dan çalıştırılan
    /// geliştirme sürümünde Ayarlar → Geliştirme sunucusu'na yazılan adres (boşsa yine yayındaki sunucu).
    static var serverURL: URL {
        #if DEBUG
        if let custom = normalized(UserDefaults.standard.string(forKey: SettingsKey.serverAddress) ?? "") {
            return custom
        }
        #endif
        return URL(string: productionAddress)!
    }

    #if DEBUG
    /// "localhost", "192.168.1.20", "192.168.1.20:8080" ya da tam "ws://…/ws" yazılabilir; eksikler tamamlanır.
    /// Şema yazılmazsa yerel adresler `ws` (port 8080), internetteki adresler `wss` olur.
    static func normalized(_ text: String) -> URL? {
        var address = text.trimmingCharacters(in: .whitespaces)
        guard !address.isEmpty else { return nil }
        let schemeGiven = address.contains("://")
        if !schemeGiven { address = "ws://" + address }
        guard var components = URLComponents(string: address), let host = components.host, !host.isEmpty else { return nil }
        if !schemeGiven, !isLocal(host) { components.scheme = "wss" }
        if components.port == nil, components.scheme == "ws" { components.port = 8080 }
        if components.path.isEmpty || components.path == "/" { components.path = "/ws" }
        return components.url
    }

    /// Bu Mac ya da aynı ağdaki bir makine (IP adresi, localhost, .local).
    private static func isLocal(_ host: String) -> Bool {
        host == "localhost" || host.hasSuffix(".local") || host.allSatisfy { $0.isNumber || $0 == "." }
    }
    #endif

    func create(paired: Bool = false) { connect(then: paired ? .createPaired : .create) }
    func join(code: String, partnerInviteID: String? = nil) {
        connect(then: .join(code: code, supportsPairs: true, partnerInviteID: partnerInviteID))
    }
    func quickMatch() { connect(then: .quickMatch) }
    func quickPaired() { connect(then: .quickPaired) }
    func invitePaired(_ friend: FriendInfo) { connect(then: .invitePaired(friendID: friend.id)) }
    func acceptPaired(_ invite: QuickInvite) { connect(then: .acceptPaired(inviteID: invite.id)) }

    /// Hızlı maç sırasından çıkar.
    func cancelMatch() {
        send(.cancelMatch)
        closeSocket()
        phase = .idle
    }

    func send(_ message: ClientMessage) {
        guard let task, let data = try? JSONEncoder().encode(message),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    /// Masadan bilerek kalkar: sunucu koltuğu beklemez.
    func disconnect() {
        // Sunucuya kalktığımızı bildir; soket mesaj gidince kapanır. Ulaşmazsa sunucu kopma sayar.
        if seatKey != nil, let task, let data = try? JSONEncoder().encode(ClientMessage.leave),
           let text = String(data: data, encoding: .utf8) {
            self.task = nil
            task.send(.string(text)) { _ in task.cancel(with: .normalClosure, reason: nil) }
        }
        seatKey = nil
        closeSocket()
        phase = .idle
        latestState = nil
        lastResult = nil
    }

    private func closeSocket() {
        reconnectTask?.cancel()
        reconnectTask = nil
        isReconnecting = false
        receiveLoop?.cancel()
        receiveLoop = nil
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
    }

    private func connect(then first: ClientMessage) {
        disconnect()
        switch first {
        case .quickMatch: phase = .matching(players: 1, botsAt: nil)
        case .quickPaired, .invitePaired, .acceptPaired: phase = .paired(.connecting)
        default: phase = .connecting
        }
        open(then: first)
    }

    /// Soketi açar, ilk mesajı gönderir ve gelenleri dinler.
    private func open(then first: ClientMessage) {
        let task = URLSession.shared.webSocketTask(with: Self.serverURL)
        self.task = task
        task.resume()
        if let authToken { send(.auth(token: authToken)) }
        send(first)
        receiveLoop = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard case let .string(text) = message,
                          let decoded = try? JSONDecoder().decode(ServerMessage.self, from: Data(text.utf8)) else { continue }
                    guard !Task.isCancelled, self?.task === task else { return }
                    self?.handle(decoded)
                } catch {
                    if !Task.isCancelled { self?.connectionLost(task) }
                    return
                }
            }
        }
    }

    private func handle(_ message: ServerMessage) {
        switch message {
        case let .matching(players, botsIn):
            if case .matching = phase {
                phase = .matching(players: players, botsAt: botsIn.map { Date.now.addingTimeInterval(TimeInterval($0)) })
            }
        case let .partnerPending(name, seconds):
            guard pairSearch != nil else { return }
            phase = .paired(.invitation(name: name, expires: .now.addingTimeInterval(Double(seconds))))
        case let .pairedMatching(players, partner, seconds):
            guard pairSearch != nil else { return }
            phase = .paired(.searching(players: players, partner: partner,
                                       botsAt: .now.addingTimeInterval(Double(seconds))))
        case let .result(result):
            lastResult = result
        case let .lobby(lobby):
            if !lobby.token.isEmpty { seatKey = (lobby.code, lobby.token) }
            reconnected()
            phase = .lobby(lobby)
        case let .state(state):
            reconnected()
            if !state.seatToken.isEmpty { seatKey = (state.code, state.seatToken) }
            latestState = state
            phase = .playing
            onState?(state)
        case let .rejected(error):
            onRejected?(error)
        case let .reaction(seat, index):
            onReaction?(seat, index)
        case let .chat(seat, text):
            onChat?(seat, text)
        case let .turnExtended(balance):
            chips = balance
            onTurnExtended?(balance)
        case let .thrown(item, from, to):
            onThrown?(item, from, to)
        case let .throwPaid(balance, left):
            chips = balance
            onThrowPaid?(left)
        case let .failure(text):
            if pairSearch != nil {
                closeSocket()
                phase = .failed(text == "Mesaj anlaşılamadı." ? "Eşli hızlı maç bu sunucuda henüz açık değil." : text)
            } else if isReconnecting {
                // Koltuk artık yok (masa kapanmış): yeniden denemenin anlamı yok.
                seatKey = nil
                closeSocket()
                if phase == .playing { onFailure?(text) }
                phase = .failed(text)
            } else if phase == .playing {
                onFailure?(text)
            } else {
                phase = .failed(text)
            }
        }
    }

    /// Bağlantı koptu: oturduysak aynı koltuğa dönmeyi dener, olmazsa vazgeçer.
    private func connectionLost(_ lost: URLSessionWebSocketTask) {
        guard lost === task else { return }
        task = nil
        guard let seatKey, reconnectTask == nil else {
            if reconnectTask == nil { fail("Sunucuyla bağlantı koptu.") }
            return
        }
        isReconnecting = true
        reconnectTask = Task { [weak self] in
            for delay in Self.reconnectDelays {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.isReconnecting else { return }
                self.receiveLoop?.cancel()
                self.task?.cancel()
                self.open(then: .rejoin(code: seatKey.code, token: seatKey.token))
            }
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, self.isReconnecting else { return }
            self.seatKey = nil
            self.closeSocket()
            self.fail("Sunucuya yeniden bağlanılamadı.")
        }
    }

    /// Yeniden bağlanırken sunucudan hâl geldi: koltuğa dönüldü.
    private func reconnected() {
        guard isReconnecting else { return }
        isReconnecting = false
        reconnectTask?.cancel()
        reconnectTask = nil
    }

    private func fail(_ text: String) {
        if phase == .playing { onFailure?(text) }
        phase = .failed(text)
    }
}
