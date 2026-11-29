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

/// Giriş ekranı: solda ıstakada logo ve başlık, sağda düğmeler.
struct MenuView: View {
    let onPlay: () -> Void
    @State private var showsSettings = false
    @State private var showsRules = false

    var body: some View {
        FeltTable {
            HStack(spacing: 44) {
                VStack(alignment: .leading, spacing: 12) {
                    logoRack
                    VStack(alignment: .leading, spacing: 0) {
                        Text("OKEY 101")
                            .font(.system(size: 14, weight: .heavy)).tracking(4)
                            .foregroundStyle(Theme.brass)
                        Text("Kastet")
                            .font(Theme.display(58, weight: .black))
                            .foregroundStyle(Theme.cream)
                    }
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

                    HStack(spacing: 10) {
                        Button("Ayarlar") { showsSettings = true }
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 46))
                        Button("Kurallar") { showsRules = true }
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 46))
                    }
                }
                .frame(width: 320)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 24)
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .sheet(isPresented: $showsRules) { RulesView() }
    }

    /// Küçük bir ıstakada üç renkte 1 ve sahte okey.
    private var logoRack: some View {
        let context = OkeyContext(indicator: .number(.yellow, 5))
        let tiles = [
            Tile(id: 0, face: .number(.red, 1)),
            Tile(id: 1, face: .number(.yellow, 1)),
            Tile(id: 2, face: .number(.blue, 1)),
            Tile(id: 3, face: .falseJoker),
        ]
        return HStack(spacing: 6) {
            ForEach(tiles) { TileView(tile: $0, context: context, size: 1.2) }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [Theme.rackLight, Theme.rackMid, Theme.rackDark], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.45), radius: 10, y: 8)
        )
        .accessibilityHidden(true)
    }
}

#Preview(traits: .landscapeLeft) {
    RootView()
}
