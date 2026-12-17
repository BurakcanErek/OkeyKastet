import SwiftUI

/// Taşı parmağa yapışık sürükleme. iOS'un sistem sürükle-bırakı basılı tutmayı ve
/// kopya önizlemeyi gerektirdiği için kendi sürüklememizi kullanıyoruz:
/// dokunup çekince taş hemen parmağı izler; bırakınca altındaki hedefe göre işlem yapılır.
@MainActor @Observable
final class DragController {
    nonisolated static let space = "masa"
    /// Parmak taşı kapatmasın diye taş parmağın bu kadar üstünde çizilir;
    /// hedef de taşın göründüğü yere göre bulunur.
    nonisolated static let lift: CGFloat = 18

    /// Sürüklenen şey ve parmağın altında çizilecek taş (deste için nil: kapalı taş çizilir).
    /// Yalnızca sürükleme başlarken ve biterken değişir: taşlar "sürüklenen ben miyim?" diye
    /// buna bakar, parmak her kıpırdadığında bütün taşlar yeniden çizilmesin.
    private(set) var item: DragItem?
    private(set) var tile: Tile?
    /// Parmağın konumu; her karede değişir, yalnızca süzülen taş okur.
    private(set) var location: CGPoint = .zero

    enum Target: Equatable {
        case slot(Int)
        /// Masadaki (taslak) bir per.
        case meld(Int)
        /// Masada yeni per açma alanı.
        case newMeld
        /// Çift alanı (seri alanları doluyken).
        case pairs
    }

    /// Parmağın altındaki hedef; yalnızca değişince yazılır.
    private(set) var hovered: Target?

    // Hedeflerin ekrandaki yerleri (masa koordinatlarında). Görünümler okumaz; gözlem dışı.
    @ObservationIgnored var slotFrames: [Int: CGRect] = [:]
    @ObservationIgnored var meldFrames: [Int: CGRect] = [:]
    @ObservationIgnored var newMeldFrame: CGRect = .zero
    @ObservationIgnored var pairsFrame: CGRect = .zero
    // Uçan taş animasyonları için: deste ve rakiplerin yerleri.
    @ObservationIgnored var deckFrame: CGRect = .zero
    @ObservationIgnored var playerFrames: [Int: CGRect] = [:]
    /// Sol alttaki tepki ve sohbet düğmeleri (benim tepki balonum bunların sağında açılır).
    @ObservationIgnored var socialButtonsFrame: CGRect = .zero

    func isDragging(tileID: Int) -> Bool {
        switch item {
        case let .tile(id)?, let .tableTile(id)?: id == tileID
        default: false
        }
    }

    func isDragging(_ item: DragItem) -> Bool {
        if case .pile? = self.item, case .pile = item { return true }
        return false
    }

    func update(_ item: DragItem, tile: Tile?, at location: CGPoint) {
        if self.item != item {
            self.item = item
            self.tile = tile
        }
        self.location = location
        let target = target(at: Self.tileCenter(location), for: item)
        if target != hovered { hovered = target }
    }

    static func tileCenter(_ finger: CGPoint) -> CGPoint {
        CGPoint(x: finger.x, y: finger.y - lift)
    }

    func end(at location: CGPoint, model: GameModel) {
        guard let item else { return }
        let target = target(at: Self.tileCenter(location), for: item)
        // Taş zaten parmakla hedefe götürüldü: hamle animasyonsuz uygulanır.
        self.item = nil
        tile = nil
        hovered = nil
        switch (item, target) {
        case let (.tile(id), .slot(slot)?): model.move(tileID: id, to: slot)
        case let (.tile(id), .meld(meldID)?): model.placeHandTile(id, inMeld: meldID)
        case let (.tile(id), .newMeld?): model.placeHandTile(id, inMeld: nil)
        case let (.tile(id), .pairs?): model.placeHandTileInPairs(id, pairID: nil)
        case let (.tableTile(id), .meld(meldID)?): model.moveTableTile(id, toMeld: meldID)
        case let (.tableTile(id), .newMeld?): model.moveTableTile(id, toMeld: nil)
        case let (.tableTile(id), .slot(slot)?): model.returnToRack(id, slot: slot)
        case let (.pile, .slot(slot)?): model.drawFromPile(into: slot)
        default: break // geçersiz yere bırakıldı: taş yerine döner
        }
    }

    /// Bırakılan noktanın altındaki hedef. Yuvalar için en yakın yuva (taşın tam üstüne
    /// denk getirmek gerekmesin diye biraz pay bırakılır).
    private func target(at point: CGPoint, for item: DragItem) -> Target? {
        if item != .pile {
            if let meld = meldFrames.first(where: { $0.value.insetBy(dx: -4, dy: -6).contains(point) }) {
                return .meld(meld.key)
            }
            if newMeldFrame.insetBy(dx: -6, dy: -6).contains(point) { return .newMeld }
            if case .tile = item, pairsFrame.insetBy(dx: -6, dy: -6).contains(point) { return .pairs }
        }
        let nearest = slotFrames.min { distance($0.value, point) < distance($1.value, point) }
        if let nearest, nearest.value.insetBy(dx: -8, dy: -12).contains(point) {
            return .slot(nearest.key)
        }
        return nil
    }

    private func distance(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        hypot(rect.midX - point.x, rect.midY - point.y)
    }
}

/// Sürüklenen şey: ıstakadaki bir taş, masadaki bir taş ya da ortadaki deste.
enum DragItem: Equatable {
    case tile(Int)
    case tableTile(Int)
    case pile
}

extension View {
    /// Görünümü parmağa yapışık sürüklenebilir yapar.
    func tileDrag(_ item: DragItem, tile: Tile?, enabled: Bool = true,
                  drag: DragController, model: GameModel) -> some View {
        gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(DragController.space))
                .onChanged { value in drag.update(item, tile: tile, at: value.location) }
                .onEnded { value in drag.end(at: value.location, model: model) },
            including: enabled ? .all : .subviews
        )
    }

    /// Görünümün masa koordinatlarındaki yerini bildirir.
    func reportFrame(_ action: @escaping (CGRect) -> Void) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DragController.space)) } action: { action($0) }
    }
}

/// Parmağın altında süzülen taş (masanın en üst katmanında çizilir).
struct DragOverlay: View {
    let drag: DragController
    let context: OkeyContext
    let tileSize: CGFloat

    var body: some View {
        if drag.item != nil {
            Group {
                if let tile = drag.tile {
                    TileView(tile: tile, context: context, size: tileSize)
                } else {
                    TileBack(size: tileSize)
                }
            }
            .scaleEffect(1.15)
            .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
            // Parmak taşı kapatmasın: taş parmağın biraz üstünde durur.
            .position(DragController.tileCenter(drag.location))
            .allowsHitTesting(false)
        }
    }
}
