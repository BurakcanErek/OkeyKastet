/// Açık masalar, davet koduna göre.
actor Rooms {
    private let ledger: Ledger
    private var rooms: [String: Room] = [:]
    /// Karışmayan harf ve rakamlar (0/O, 1/I yok).
    private static let alphabet = Array("ABCDEFGHJKLMNPRSTUVYZ23456789")

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    func create(ranked: Bool, paired: Bool = false) -> Room {
        var code: String
        repeat {
            code = String((0..<4).map { _ in Self.alphabet.randomElement()! })
        } while rooms[code] != nil
        let key = code
        let room = Room(code: key, ranked: ranked, paired: paired, ledger: ledger) { [weak self] in await self?.remove(key) }
        rooms[code] = room
        return room
    }

    /// Açık masa sayısı (yönetici sayfası).
    var count: Int { rooms.count }

    func find(_ code: String) -> Room? {
        rooms[code.trimmingCharacters(in: .whitespaces).uppercased()]
    }

    func remove(_ code: String) {
        rooms[code] = nil
    }
}
