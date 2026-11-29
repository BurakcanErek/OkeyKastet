import SwiftUI

/// Uygulamanın kökü: giriş ekranı ile oyun arasında geçiş.
struct RootView: View {
    /// Her yeni oyun yeni bir kimlik alır; masa sıfırdan kurulur.
    @State private var gameID: UUID?

    var body: some View {
        ZStack {
            if let gameID {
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

/// Giriş ekranı.
struct MenuView: View {
    let onPlay: () -> Void
    @State private var showsSettings = false
    @State private var showsRules = false

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.36, blue: 0.22).ignoresSafeArea()
            RadialGradient(colors: [.white.opacity(0.08), .clear], center: .center, startRadius: 10, endRadius: 500)
                .ignoresSafeArea()

            HStack(spacing: 48) {
                VStack(spacing: 14) {
                    logoTiles
                    Text("Okey 101")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Klasik 101 okey")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }

                VStack(spacing: 12) {
                    MenuButton(title: "Botlara karşı oyna", subtitle: "Çevrimdışı", icon: "person.3.fill", color: .orange,
                               action: onPlay)
                    MenuButton(title: "Çevrimiçi", subtitle: "Yakında", icon: "globe", color: .gray, action: {})
                        .disabled(true)
                    HStack(spacing: 12) {
                        MenuButton(title: "Ayarlar", icon: "gearshape.fill", color: .teal) { showsSettings = true }
                        MenuButton(title: "Kurallar", icon: "book.fill", color: .indigo) { showsRules = true }
                    }
                }
                .frame(width: 320)
            }
            .padding()
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .sheet(isPresented: $showsRules) { RulesView() }
    }

    /// Başlığın üstünde bir grup: üç renkte 13 ve sahte okey.
    private var logoTiles: some View {
        let context = OkeyContext(indicator: .number(.yellow, 5))
        let tiles = [
            Tile(id: 0, face: .number(.red, 13)),
            Tile(id: 1, face: .number(.blue, 13)),
            Tile(id: 2, face: .number(.black, 13)),
            Tile(id: 3, face: .falseJoker),
        ]
        return HStack(spacing: 6) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { index, tile in
                TileView(tile: tile, context: context, size: 1.2)
                    .rotationEffect(.degrees(Double(index - 1) * 6))
                    .offset(y: index == 1 || index == 2 ? -6 : 0)
            }
        }
    }
}

private struct MenuButton: View {
    let title: String
    var subtitle: String?
    let icon: String
    let color: Color
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.title3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline)
                    if let subtitle {
                        Text(subtitle).font(.caption).opacity(0.85)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.6))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 14).fill(color.opacity(isEnabled ? 1 : 0.35)))
        }
        .buttonStyle(.plain)
    }
}

#Preview(traits: .landscapeLeft) {
    RootView()
}
