import SwiftUI

/// Masa olaylarını hareket, ses ve titreşime çevirir.
/// Taş hareketleri "uçuş" olarak çizilir: taş bir yerden diğerine süzülür, varana kadar hedefte gizli kalır.
@MainActor @Observable
final class FlightController {
    struct Flight: Identifiable {
        let id = UUID()
        /// nil: kapalı taş (botun desteden çektiği).
        let tile: Tile?
        let from: CGPoint
        let to: CGPoint
        let size: CGFloat
        var arrived = false
    }

    private(set) var flights: [Flight] = []
    /// Uçuşu süren, hedefinde henüz görünmemesi gereken taşlar.
    private(set) var hiddenTiles: Set<Int> = []

    private let duration = 0.32

    func handle(_ events: [TableEvent], model: GameModel, frames: DragController) {
        var delay = 0.0
        for event in events {
            switch event {
            case let .drew(player, tile, dragged):
                SoundEngine.shared.play(.draw)
                if player == GameModel.human {
                    Haptics.tap()
                    guard !dragged, let tile, let slot = model.slots.firstIndex(of: tile.id),
                          let to = frames.slotFrames[slot]?.center else { break }
                    fly(tile, from: frames.deckFrame.center, to: to, size: 0.7, after: delay, hide: .tile(tile.id))
                } else {
                    fly(nil, from: frames.deckFrame.center, to: cardPoint(of: player, frames), size: 0.6, after: delay, hide: nil)
                }
                delay += duration * 0.9
            case .laid:
                SoundEngine.shared.play(.lay)
                Haptics.thud()
            case .passed:
                Haptics.tap()
            case .placed:
                SoundEngine.shared.play(.place)
                Haptics.tap()
            case .myTurn:
                playLater(.turn, after: delay + duration)
            case let .handEnded(winner):
                let won = model.isPaired
                    ? (model.isGameOver ? model.leaders == [0, 2] : winner == 0 || winner == 2)
                    : winner == GameModel.human
                playLater(won ? .win : .lay, after: delay + duration + 0.1)
                if won { Haptics.success() }
            case .error:
                SoundEngine.shared.play(.error)
                Haptics.warning()
            }
        }
    }

    // MARK: - Uçuşlar

    private enum Hide { case tile(Int) }

    private func fly(_ tile: Tile?, from: CGPoint, to: CGPoint, size: CGFloat, after delay: Double, hide: Hide?) {
        guard from != .zero, to != .zero else { return }
        switch hide {
        case let .tile(id)?: hiddenTiles.insert(id)
        case nil: break
        }
        let flight = Flight(tile: tile, from: from, to: to, size: size)
        Task { @MainActor in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            flights.append(flight)
            // Taş önce başlangıçta çizilsin, sonra hedefe süzülsün.
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(.easeInOut(duration: duration)) {
                if let index = flights.firstIndex(where: { $0.id == flight.id }) { flights[index].arrived = true }
            }
            try? await Task.sleep(for: .seconds(duration))
            flights.removeAll { $0.id == flight.id }
            switch hide {
            case let .tile(id)?: hiddenTiles.remove(id)
            case nil: break
            }
        }
    }

    private func playLater(_ effect: SoundEngine.Effect, after delay: Double) {
        guard delay > 0 else { SoundEngine.shared.play(effect); return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            SoundEngine.shared.play(effect)
        }
    }

    private func cardPoint(of player: Int, _ frames: DragController) -> CGPoint {
        frames.playerFrames[player]?.center ?? .zero
    }

}

/// Uçan taşların çizildiği en üst katman.
struct FlightLayer: View {
    let flights: FlightController
    let context: OkeyContext

    var body: some View {
        ForEach(flights.flights) { flight in
            Group {
                if let tile = flight.tile {
                    TileView(tile: tile, context: context, size: flight.size)
                } else {
                    TileBack(size: flight.size)
                }
            }
            .scaleEffect(flight.arrived ? 1 : 1.15)
            .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
            .position(flight.arrived ? flight.to : flight.from)
            .allowsHitTesting(false)
        }
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
