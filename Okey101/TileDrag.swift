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

    struct Active {
        let item: DragItem
        /// Ekranda parmağın altında çizilecek taş (deste için nil: kapalı taş çizilir).
        let tile: Tile?
        var location: CGPoint
    }

    enum Target: Equatable {
        case slot(Int)
        case discard
        case meld(Int)
    }

    private(set) var active: Active?
    private(set) var hovered: Target?

    // Hedeflerin ekrandaki yerleri (masa koordinatlarında).
    var slotFrames: [Int: CGRect] = [:]
    var discardFrame: CGRect = .zero
    var meldFrames: [Int: CGRect] = [:]
    // Uçan taş animasyonları için: deste ve rakiplerin yerleri.
    var deckFrame: CGRect = .zero
    var playerFrames: [Int: CGRect] = [:]
    var playerDiscardFrames: [Int: CGRect] = [:]

    func isDragging(tileID: Int) -> Bool {
        if case let .tile(id)? = active?.item { return id == tileID }
        return false
    }

    func isDragging(_ item: DragItem) -> Bool {
        switch (active?.item, item) {
        case (.pile?, .pile), (.discard?, .discard): true
        default: false
        }
    }

    func update(_ item: DragItem, tile: Tile?, at location: CGPoint) {
        active = Active(item: item, tile: tile, location: location)
        hovered = target(at: Self.tileCenter(location), for: item)
    }

    static func tileCenter(_ finger: CGPoint) -> CGPoint {
        CGPoint(x: finger.x, y: finger.y - lift)
    }

    func end(at location: CGPoint, model: GameModel) {
        guard let active else { return }
        let target = target(at: Self.tileCenter(location), for: active.item)
        // Taş zaten parmakla hedefe götürüldü: hamle animasyonsuz uygulanır (kayma animasyonu
        // taşı önce eski yerine götürüp yeniden kaydırırdı).
        self.active = nil
        hovered = nil
        do {
            switch (active.item, target) {
            case let (.tile(id), .slot(slot)?): model.move(tileID: id, to: slot)
            case let (.tile(id), .discard?): model.discard(tileID: id, dragged: true)
            case let (.tile(id), .meld(meldID)?): model.add(tileID: id, to: meldID)
            case let (.pile, .slot(slot)?): model.drawFromPile(into: slot)
            case let (.discard, .slot(slot)?): model.takeDiscard(into: slot)
            default: break // geçersiz yere bırakıldı: taş yerine döner
            }
        }
    }

    /// Bırakılan noktanın altındaki hedef. Yuvalar için en yakın yuva (taşın tam üstüne
    /// denk getirmek gerekmesin diye biraz pay bırakılır).
    private func target(at point: CGPoint, for item: DragItem) -> Target? {
        if case .tile = item {
            if discardFrame.insetBy(dx: -10, dy: -10).contains(point) { return .discard }
            if let meld = meldFrames.first(where: { $0.value.insetBy(dx: -4, dy: -6).contains(point) }) {
                return .meld(meld.key)
            }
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

/// Sürüklenen şey: ıstakadaki bir taş, ortadaki deste ya da soldakinin attığı taş.
enum DragItem: Equatable {
    case tile(Int)
    case pile
    case discard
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
        if let active = drag.active {
            Group {
                if let tile = active.tile {
                    TileView(tile: tile, context: context, size: tileSize)
                } else {
                    TileBack(size: tileSize)
                }
            }
            .scaleEffect(1.15)
            .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
            // Parmak taşı kapatmasın: taş parmağın biraz üstünde durur.
            .position(DragController.tileCenter(active.location))
            .allowsHitTesting(false)
        }
    }
}
