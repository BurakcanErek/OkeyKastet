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
                    Rectangle().fill(Theme.woodPanel).frame(height: 3)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(RackWood())
    }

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
            .fill(drag.hovered == .slot(index) ? Theme.brass.opacity(0.45) : .black.opacity(0.08))
    }
}

/// Ceviz damarlı ıstaka gövdesi.
private struct RackWood: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Theme.rackMid)
            .overlay {
                // Damarlar: ince, düzensiz aralıklı dikey çizgiler.
                Canvas { context, size in
                    var x: CGFloat = 0
                    var step = 0
                    while x < size.width {
                        let width: CGFloat = [1.5, 3, 2, 4, 1][step % 5]
                        let color = step % 3 == 0 ? Theme.rackLight : Theme.rackDark
                        context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)),
                                     with: .color(color.opacity(0.55)))
                        x += width + [4, 6, 3, 7, 5][step % 5]
                        step += 1
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            // Üstte ışık, altta gölge: kalın bir tahta hissi.
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.12)).frame(height: 2).padding(.horizontal, 6)
            }
            .overlay(alignment: .bottom) {
                UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12)
                    .fill(.black.opacity(0.3)).frame(height: 5)
            }
            .shadow(color: .black.opacity(0.45), radius: 10, y: 8)
    }
}
