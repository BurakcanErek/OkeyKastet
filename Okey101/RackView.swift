import SwiftUI

/// Oyuncunun ıstakası: 2 sıra × 15 yuva. Taşlar tutulup sürüklenerek yer değiştirir,
/// dokununca seçilir. Yan yana duran taşlar bir per adayıdır; boşluk grupları ayırır.
struct RackView: View {
    @Bindable var model: GameModel
    let drag: DragController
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
        let hovered = drag.hovered == .slot(index)
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(hovered ? Color.yellow.opacity(0.35) : .black.opacity(0.12))
                .frame(width: 34 * tileSize, height: 48 * tileSize)
            if let id, let tile = model.tile(id) {
                TileView(tile: tile, context: model.game.context, size: tileSize,
                         selected: model.selected == id)
                    // Sürüklenirken asıl yerinde soluk bir iz kalır.
                    .opacity(drag.isDragging(tileID: id) ? 0.25 : 1)
                    .onTapGesture { model.toggleSelection(id) }
                    .tileDrag(.tile(id), tile: tile, drag: drag, model: model)
            }
        }
        .reportFrame { drag.slotFrames[index] = $0 }
    }
}
