import SwiftUI

/// Oyunun amblemi (kasket, taşlar, "Okey Kastet" yazısı). Görselde altın halkanın dışı şeffaftır.
struct Emblem: View {
    var height: CGFloat

    var body: some View {
        // Gece mavisi temada amblemin yeşil zemini laciverte çevrilmiş sürümü.
        Image(Theme.palette == .midnight ? "EmblemMidnight" : "Emblem")
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .accessibilityLabel("Okey Kastet")
            .accessibilityAddTraits(.isHeader)
    }

}

/// Amblemin üstünden geçen pirinç parıltı (açılışta bir kez).
struct ShineSweep: View {
    var progress: CGFloat

    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.35)
                .rotationEffect(.degrees(20))
                .offset(x: -geo.size.width * 0.5 + progress * geo.size.width * 1.5)
                .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
    }
}
