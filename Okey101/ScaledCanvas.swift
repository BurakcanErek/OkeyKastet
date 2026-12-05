import SwiftUI

/// iPad'de arayüzü ekrana göre orantılı büyütür. Bütün ekranlar iPhone'un yatay boyutuna
/// (yaklaşık 860 × 400 nokta) göre tasarlandı; iPad'de aynı düzen daha büyük bir "tuval"e
/// çizilip ölçeklenir, böylece taşlar ve düğmeler ekranı doldurur. iPhone'da hiçbir şey değişmez.
struct ScaledCanvas<Content: View>: View {
    @ViewBuilder var content: Content

    /// Tasarımın temel aldığı en küçük alan (iPhone yatay, güvenli alan çıkınca).
    private static var designSize: CGSize { CGSize(width: 860, height: 400) }

    var body: some View {
        GeometryReader { geo in
            let scale = Self.scale(for: geo.size)
            content
                .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// iPad'de tuval iPhone'dakinden daha uzun kalır; ekranlar boş alanı buna göre dağıtabilir.
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    static func scale(for size: CGSize) -> CGFloat {
        guard isPad, size.width > 0, size.height > 0 else { return 1 }
        // Genişlik ölçüyü belirler; yükseklik iPad'de zaten fazla. Küçültme yok.
        let scale = min(size.width / designSize.width, size.height / designSize.height)
        return max(1, (scale * 100).rounded(.down) / 100)
    }
}
