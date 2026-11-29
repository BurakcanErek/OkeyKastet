import SwiftUI

/// Oyuncunun ıstakası: 2 sıra × 15 yuva. Taşlar sürüklenerek yer değiştirir,
/// dokununca seçilir. Yan yana duran taşlar bir per adayıdır; boşluk grupları ayırır.
struct RackView: View {
    @Bindable var model: GameModel
    let tileSize: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<GameModel.rowCount, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(0..<GameModel.slotsPerRow, id: \.self) { col in
                        slot(row * GameModel.slotsPerRow + col)
                    }
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Color(red: 0.6, green: 0.4, blue: 0.22), Color(red: 0.45, green: 0.28, blue: 0.14)],
                                     startPoint: .top, endPoint: .bottom))
        )
    }

    @ViewBuilder private func slot(_ index: Int) -> some View {
        let id = model.slots[index]
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(.black.opacity(0.12))
                .frame(width: 34 * tileSize, height: 48 * tileSize)
            if let id, let tile = model.tile(id) {
                TileView(tile: tile, context: model.game.context, size: tileSize,
                         selected: model.selected == id)
                    .onTapGesture { model.toggleSelection(id) }
                    .draggable(DragItem.tile(id).text) {
                        TileView(tile: tile, context: model.game.context, size: tileSize)
                    }
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let item = items.first.flatMap(DragItem.init) else { return false }
            withAnimation(.snappy(duration: 0.2)) {
                switch item {
                case let .tile(id): model.move(tileID: id, to: index)
                case .pile: model.drawFromPile(into: index)
                case .discard: model.takeDiscard(into: index)
                }
            }
            return true
        }
    }
}

/// Sürüklenen şey: ıstakadaki bir taş, ortadaki deste ya da soldakinin attığı taş.
enum DragItem {
    case tile(Int)
    case pile
    case discard

    init?(_ text: String) {
        switch text {
        case "pile": self = .pile
        case "discard": self = .discard
        default:
            guard text.hasPrefix("tile:"), let id = Int(text.dropFirst(5)) else { return nil }
            self = .tile(id)
        }
    }

    var text: String {
        switch self {
        case let .tile(id): "tile:\(id)"
        case .pile: "pile"
        case .discard: "discard"
        }
    }
}
