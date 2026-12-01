import SwiftUI

/// Oyuncunun ahşap ıstakası: 2 sıra × 15 yuva, her sıranın altında taşların dayandığı bir pervaz.
/// Taşlar tutulup sürüklenerek yer değiştirir, dokununca seçilir.
/// Yan yana duran taşlar bir per adayıdır; boşluk grupları ayırır.
struct RackView: View {
    @Bindable var model: GameModel
    let drag: DragController
    let flights: FlightController
    let tileSize: CGFloat
    /// Taşlar yuva değiştirirken (dizme, sürükleme) yeni yerlerine kayarak gitsin.
    @Namespace private var rackSpace
    /// Mağazadan seçilen ıstaka görünüşü.
    @AppStorage(RackSkin.storageKey) private var style = 0

    var body: some View {
        VStack(spacing: 7) {
            ForEach(0..<GameModel.rowCount, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(0..<GameModel.slotsPerRow, id: \.self) { col in
                        slot(row * GameModel.slotsPerRow + col)
                    }
                }
                .padding(.bottom, 3)
                .overlay(alignment: .bottom) {
                    // Pervaz: taşların oturduğu koyu çıta.
                    Rectangle().fill(skin.ledge).frame(height: 3)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(RackBody(skin: skin))
    }

    private var skin: RackSkin { RackSkin.skin(style) }

    @ViewBuilder private func slot(_ index: Int) -> some View {
        let id = model.slots[index]
        ZStack {
            SlotHighlight(drag: drag, index: index)
                .frame(width: 34 * tileSize, height: 48 * tileSize)
            if let id, let tile = model.tile(id) {
                TileView(tile: tile, context: model.game.context, size: tileSize,
                         selected: model.selected == id)
                    .matchedGeometryEffect(id: id, in: rackSpace)
                    // Sürüklenirken asıl yerinde soluk bir iz kalır; uçarak gelen taş varana kadar gizli.
                    .opacity(flights.hiddenTiles.contains(id) ? 0 : (drag.isDragging(tileID: id) ? 0.25 : 1))
                    .onTapGesture { model.toggleSelection(id) }
                    .tileDrag(.tile(id), tile: tile, drag: drag, model: model)
            }
        }
        .reportFrame { drag.slotFrames[index] = $0 }
    }
}

/// Yuvanın zemini; sürüklenen taş üstündeyken pirinç yanar. Vurgu burada okunur ki
/// parmak yuvadan yuvaya geçerken bütün ıstaka yeniden çizilmesin.
private struct SlotHighlight: View {
    let drag: DragController
    let index: Int

    var body: some View {
        RoundedRectangle(cornerRadius: 5)
            // Boş yuva görünmez; yalnızca sürüklenen taş üstündeyken yanar.
            .fill(drag.hovered == .slot(index) ? Theme.brass.opacity(0.45) : .clear)
    }
}
