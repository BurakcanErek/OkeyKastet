import SwiftUI

/// Uygulamanın kökü: giriş ekranı ile oyun arasında geçiş.
struct RootView: View {
    /// Her yeni oyun yeni bir kimlik alır; masa sıfırdan kurulur.
    @State private var gameID: UUID?
    @State private var resumes = false
    @State private var showsOnline = false
    @State private var showsIntro = true

    var body: some View {
        ZStack {
            if showsIntro {
                IntroView { withAnimation(.easeInOut(duration: 0.45)) { showsIntro = false } }
                    .transition(.opacity)
                    .zIndex(1)
            } else if showsOnline {
                OnlineView { withAnimation { showsOnline = false } }
                    .transition(.opacity)
            } else if let gameID {
                TableView(resume: resumes,
                          onExit: { withAnimation { self.gameID = nil } },
                          onRestart: { resumes = false; self.gameID = UUID() })
                    .id(gameID)
                    .transition(.opacity)
            } else {
                MenuView(onPlay: { resumes = false; withAnimation { gameID = UUID() } },
                         onResume: { resumes = true; withAnimation { gameID = UUID() } },
                         onOnline: { withAnimation { showsOnline = true } })
                    .transition(.opacity)
            }
        }
    }
}

/// Giriş ekranı: solda logo, sağda iki büyük seçenek — çevrimdışı (botlara karşı) ve çevrimiçi.
/// Çevrimdışında kayıtlı oyun varsa önce devam mı yeni oyun mu diye sorulur.
struct MenuView: View {
    let onPlay: () -> Void
    /// Kayıtlı oyundan devam.
    let onResume: () -> Void
    /// Çevrimiçi: giriş, profil, hızlı maç ve arkadaşlarla masa.
    let onOnline: () -> Void
    @State private var showsSettings = false
    @State private var offlineChoice: SavedGame?

    var body: some View {
        FeltTable {
            HStack(spacing: 44) {
                VStack(alignment: .leading, spacing: 12) {
                    Emblem(height: 230)
                    Text("Taş atmak yok; masa herkesin.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 12) {
                    ModeCard(icon: "globe", title: "Çevrimiçi",
                             detail: "Hızlı maç · arkadaşlarınla masa", action: onOnline)
                    ModeCard(icon: "person.fill", title: "Çevrimdışı",
                             detail: "Botlara karşı · internet gerekmez") {
                        if let saved = SavedGame.load() {
                            withAnimation(.snappy(duration: 0.25)) { offlineChoice = saved }
                        } else {
                            onPlay()
                        }
                    }

                    Button { withAnimation(.snappy(duration: 0.25)) { showsSettings = true } } label: {
                        Label("Ayarlar ve kurallar", systemImage: "gearshape.fill")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.brass)
                            .padding(.horizontal, 14).frame(height: 34)
                            .woodPanel(cornerRadius: 10)
                    }
                    .padding(.top, 2)
                }
                .frame(width: 320)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 24)
        }
        .overlay {
            if let saved = offlineChoice {
                OfflineChoice(saved: saved,
                              onResume: onResume,
                              onNew: onPlay) {
                    withAnimation(.snappy(duration: 0.25)) { offlineChoice = nil }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if showsSettings {
                GamePanel(tabs: [.settings, .rules]) { withAnimation(.snappy(duration: 0.25)) { showsSettings = false } }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }
}

/// Giriş ekranındaki büyük seçenek kartı.
private struct ModeCard: View {
    let icon: String
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.wood)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom],
                                                             startPoint: .top, endPoint: .bottom)))
                    .overlay(Circle().strokeBorder(Theme.brassLight, lineWidth: 1))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Theme.display(22)).foregroundStyle(Theme.brassLight)
                    Text(detail)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.brass)
            }
            .padding(.horizontal, 16)
            .frame(height: 84)
            .woodPanel(cornerRadius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// Basınca hafifçe küçülen düğme.
private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Kayıtlı oyun varken: kaldığın yerden devam mı, yeni oyun mu?
private struct OfflineChoice: View {
    let saved: SavedGame
    let onResume: () -> Void
    let onNew: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
            VStack(spacing: 12) {
                Text("Çevrimdışı").font(Theme.display(22)).foregroundStyle(Theme.brassLight)
                Text("Yarım kalan bir oyunun var.")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Button(action: onResume) {
                    VStack(spacing: 2) {
                        Label("Devam et", systemImage: "play.fill")
                        Text("El \(saved.handNumber) · kaldığın yerden")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .opacity(0.75)
                    }
                }
                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 54))
                .font(Theme.display(18))
                Button("Yeni oyun", action: onNew)
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
            }
            .padding(.horizontal, 24).padding(.vertical, 20)
            .frame(width: 320)
            .woodPanel(cornerRadius: 18)
        }
    }
}

#Preview(traits: .landscapeLeft) {
    RootView()
}
