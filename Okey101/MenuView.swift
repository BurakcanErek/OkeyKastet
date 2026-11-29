import SwiftUI

/// Uygulamanın kökü: giriş ekranı ile oyun arasında geçiş.
struct RootView: View {
    /// Her yeni oyun yeni bir kimlik alır; masa sıfırdan kurulur.
    @State private var gameID: UUID?
    @State private var showsIntro = true

    var body: some View {
        ZStack {
            if showsIntro {
                IntroView { withAnimation(.easeInOut(duration: 0.45)) { showsIntro = false } }
                    .transition(.opacity)
                    .zIndex(1)
            } else if let gameID {
                TableView(onExit: { withAnimation { self.gameID = nil } },
                          onRestart: { self.gameID = UUID() })
                    .id(gameID)
                    .transition(.opacity)
            } else {
                MenuView(onPlay: { withAnimation { gameID = UUID() } })
                    .transition(.opacity)
            }
        }
    }
}

/// Giriş ekranı: solda ıstakada logo ve başlık, sağda düğmeler.
struct MenuView: View {
    let onPlay: () -> Void
    @State private var showsSettings = false

    var body: some View {
        FeltTable {
            HStack(spacing: 44) {
                VStack(alignment: .leading, spacing: 12) {
                    LogoCrossword()
                    Text("Taş atmak yok; masa herkesin.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 10) {
                    Button(action: onPlay) {
                        Label("Masaya otur", systemImage: "play.fill")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 58))
                    .font(Theme.display(19))

                    Button {} label: {
                        HStack {
                            Text("Çevrimiçi masa")
                            Spacer()
                            Text("Yakında")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(Theme.brass)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.brass.opacity(0.18)))
                        }
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 48))
                    .disabled(true)

                    Button("Ayarlar ve kurallar") { withAnimation(.snappy(duration: 0.25)) { showsSettings = true } }
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 46))
                }
                .frame(width: 320)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 24)
        }
        .overlay {
            if showsSettings {
                GamePanel(tabs: [.settings, .rules]) { withAnimation(.snappy(duration: 0.25)) { showsSettings = false } }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }
}

/// Logo: taşlarla bir bulmaca. KASTET yatay, OKEY dikey; ikisi K harfinde kesişir
/// (Kastet, okeyin K'sinden türer). KASTET harfleri okeyin dört renginde.
struct LogoCrossword: View {
    var size: CGFloat = 1.05
    /// Görünen taş sayısı (açılış animasyonu için); sıra: K, A, S, T, E, T, O, E, Y.
    var revealed = LogoCrossword.tileCount
    static let tileCount = 9

    private var gap: CGFloat { 4 * size / 1.05 }
    private let kastetColors: [Color] = [
        TileColor.red.swiftUIColor, TileColor.yellow.swiftUIColor, TileColor.blue.swiftUIColor,
        TileColor.black.swiftUIColor, TileColor.red.swiftUIColor, TileColor.yellow.swiftUIColor,
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            tile("O", color: Theme.wood, order: 6, from: CGSize(width: 0, height: -40))
            HStack(spacing: gap) {
                ForEach(Array("KASTET".enumerated()), id: \.offset) { index, letter in
                    tile(letter, color: kastetColors[index], order: index, isShared: index == 0,
                         from: index == 0 ? .zero : CGSize(width: 40, height: 0))
                }
            }
            tile("E", color: Theme.wood, order: 7, from: CGSize(width: 0, height: 40))
            tile("Y", color: Theme.wood, order: 8, from: CGSize(width: 0, height: 40))
        }
        .accessibilityElement()
        .accessibilityLabel("Okey Kastet")
        .accessibilityAddTraits(.isHeader)
    }

    private func tile(_ letter: Character, color: Color, order: Int, isShared: Bool = false, from offset: CGSize) -> some View {
        let shown = order < revealed
        return LetterTile(letter: letter, color: color, size: size, isShared: isShared)
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : (isShared ? 1.6 : 0.8))
            .offset(shown ? .zero : offset)
    }
}

/// Üstünde harf olan krem taş (TileView ile aynı kabartma ve gölge).
private struct LetterTile: View {
    let letter: Character
    let color: Color
    let size: CGFloat
    /// İki kelimenin kesiştiği K: pirinç çerçeveyle vurgulanır.
    var isShared = false

    var body: some View {
        let radius = 6 * size
        ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(Theme.tileEdge)
                .offset(y: 2.5 * size)
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [Theme.tileTop, Theme.tileBottom], startPoint: .top, endPoint: .bottom))
            Text(String(letter))
                .font(Theme.display(28 * size, weight: .black))
                .foregroundStyle(color)
        }
        .frame(width: 34 * size, height: 48 * size)
        .shadow(color: .black.opacity(0.35), radius: 3 * size, y: 3 * size)
        .overlay {
            if isShared {
                RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.brass, lineWidth: 2.5)
            }
        }
    }
}

#Preview(traits: .landscapeLeft) {
    RootView()
}
