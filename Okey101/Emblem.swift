import SwiftUI

/// Oyunun amblemi (kasket, taşlar, "Okey Kastet" yazısı). Kenarları keçeye yumuşakça karışır.
struct Emblem: View {
    var height: CGFloat

    var body: some View {
        Image("Emblem")
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .mask(
                EllipticalGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)])
            )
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
