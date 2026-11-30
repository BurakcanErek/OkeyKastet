import Foundation

/// Çevrimiçi masa bağlantısı (WebSocket). Sunucu mesajlarını ana iş parçacığında yayar.
@MainActor @Observable
final class OnlineSession {
    enum Phase: Equatable {
        case idle
        case connecting
        case lobby(OnlineLobby)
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

    private var task: URLSessionWebSocketTask?
    private var receiveLoop: Task<Void, Never>?

    /// Sunucu adresi. Geliştirmede bu Mac'teki sunucu; ayarlardan (`sunucuAdresi`) değiştirilebilir.
    static var serverURL: URL {
        normalized(UserDefaults.standard.string(forKey: SettingsKey.serverAddress) ?? "")
            ?? URL(string: "ws://localhost:8080/ws")!
    }

    /// "192.168.1.20", "192.168.1.20:8080" ya da tam "ws://…/ws" yazılabilir; eksikler tamamlanır.
    static func normalized(_ text: String) -> URL? {
        var address = text.trimmingCharacters(in: .whitespaces)
        guard !address.isEmpty else { return nil }
        if !address.contains("://") { address = "ws://" + address }
        guard var components = URLComponents(string: address), components.host?.isEmpty == false else { return nil }
        if components.port == nil, components.scheme == "ws" { components.port = 8080 }
        if components.path.isEmpty || components.path == "/" { components.path = "/ws" }
        return components.url
    }

    func create(name: String) { connect(then: .create(name: name)) }
    func join(code: String, name: String) { connect(then: .join(code: code, name: name)) }

    func send(_ message: ClientMessage) {
        guard let task, let data = try? JSONEncoder().encode(message),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    func disconnect() {
        receiveLoop?.cancel()
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        phase = .idle
        latestState = nil
    }

    private func connect(then first: ClientMessage) {
        disconnect()
        phase = .connecting
        let task = URLSession.shared.webSocketTask(with: Self.serverURL)
        self.task = task
        task.resume()
        send(first)
        receiveLoop = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard case let .string(text) = message,
                          let decoded = try? JSONDecoder().decode(ServerMessage.self, from: Data(text.utf8)) else { continue }
                    self?.handle(decoded)
                } catch {
                    if !Task.isCancelled { self?.connectionLost() }
                    return
                }
            }
        }
    }

    private func handle(_ message: ServerMessage) {
        switch message {
        case let .lobby(lobby):
            phase = .lobby(lobby)
        case let .state(state):
            latestState = state
            phase = .playing
            onState?(state)
        case let .rejected(error):
            onRejected?(error)
        case let .failure(text):
            if phase == .playing {
                onFailure?(text)
            } else {
                phase = .failed(text)
            }
        }
    }

    private func connectionLost() {
        let text = "Sunucuyla bağlantı koptu."
        if phase == .playing { onFailure?(text) }
        phase = .failed(text)
    }
}
