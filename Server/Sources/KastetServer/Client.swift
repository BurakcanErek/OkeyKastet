import Foundation
import OkeyEngine
import Vapor

/// Bir WebSocket bağlantısı: hangi masada, hangi koltukta oturduğunu bilir.
actor Client {
    nonisolated let socket: WebSocket
    let rooms: Rooms
    private var room: Room?
    private var seat: Int?

    init(socket: WebSocket, rooms: Rooms) {
        self.socket = socket
        self.rooms = rooms
    }

    func receive(_ text: String) async {
        guard let message = try? JSONDecoder().decode(ClientMessage.self, from: Data(text.utf8)) else {
            send(.failure("Mesaj anlaşılamadı."))
            return
        }
        switch message {
        case let .create(name):
            guard room == nil else { return }
            await sit(at: rooms.create(), name: name)
        case let .join(code, name):
            guard room == nil else { return }
            guard let found = await rooms.find(code) else {
                send(.failure("Bu kodla bir masa bulunamadı."))
                return
            }
            await sit(at: found, name: name)
        case let .rejoin(code, token):
            guard room == nil else { return }
            guard let found = await rooms.find(code), let seat = await found.rejoin(token: token, client: self) else {
                send(.failure("Masaya geri dönülemedi; masa kapanmış olabilir."))
                return
            }
            self.room = found
            self.seat = seat
        case .leave:
            guard let room, let seat else { return }
            self.room = nil
            self.seat = nil
            await room.leave(seat: seat, client: self, deliberate: true)
        default:
            guard let room, let seat else {
                send(.failure("Önce bir masaya otur."))
                return
            }
            await room.handle(message, from: seat)
        }
    }

    func disconnected() async {
        guard let room, let seat else { return }
        self.room = nil
        self.seat = nil
        await room.leave(seat: seat, client: self, deliberate: false)
    }

    /// Masa kapandı (ör. masa sahibi oyun başlamadan ayrıldı) ya da bu koltuğa yeni bir bağlantı geçti.
    func roomClosed() {
        room = nil
        seat = nil
    }

    nonisolated func send(_ message: ServerMessage) {
        guard let data = try? JSONEncoder().encode(message), let text = String(data: data, encoding: .utf8) else { return }
        socket.send(text)
    }

    private func sit(at room: Room, name: String) async {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(12))
        guard let (seat, _) = await room.sit(name: trimmed.isEmpty ? "Oyuncu" : trimmed, client: self) else {
            send(.failure("Masa dolu ya da oyun başlamış."))
            return
        }
        self.room = room
        self.seat = seat
        await room.sendLobby()
    }
}
