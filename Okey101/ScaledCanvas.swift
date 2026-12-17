import SwiftUI

/// iPad'de arayüzü ekrana göre orantılı büyütür. Bütün ekranlar iPhone'un yatay boyutuna
/// (yaklaşık 860 × 400 nokta) göre tasarlandı; iPad'de aynı düzen daha büyük bir "tuval"e
/// çizilip ölçeklenir, böylece taşlar ve düğmeler ekranı doldurur. iPhone'da hiçbir şey değişmez.
struct ScaledCanvas<Content: View>: View {
    @ViewBuilder var content: Content

    /// Tasarımın temel aldığı en küçük alan (iPhone yatay, güvenli alan çıkınca).
    private static var designSize: CGSize { CGSize(width: 860, height: 400) }

    /// İçerik klavyeyi kendisi karşılıyor mu (masa ekranı): o zaman klavye tuvali küçültmez.
    @State private var ignoresKeyboard = false

    var body: some View {
        GeometryReader { geo in
            let scale = Self.scale(for: geo.size)
            content
                .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(.keyboard, edges: ignoresKeyboard ? .all : [])
        .onPreferenceChange(HandlesKeyboardKey.self) { ignoresKeyboard = $0 }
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

/// Bir ekran klavyeye kendisi yer açıyorsa (ör. masa sohbeti) `true` bildirir; tuval klavyeyle küçülmez.
struct HandlesKeyboardKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Klavyenin ekranın altından ne kadar yükseldiği (tuval noktası cinsinden; iPad ölçeği hesaba katılır).
@MainActor @Observable
final class KeyboardInset {
    private(set) var height: CGFloat = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            MainActor.assumeIsolated { self?.update(frame) }
        })
        observers.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(nil) }
        })
    }

    private func update(_ frame: CGRect?) {
        guard let frame else {
            withAnimation(.snappy(duration: 0.25)) { height = 0 }
            return
        }
        let screen = UIScreen.main.bounds.size
        let overlap = max(0, screen.height - frame.minY)
        withAnimation(.snappy(duration: 0.25)) { height = overlap / ScaledCanvas<EmptyView>.scale(for: screen) }
    }
}
