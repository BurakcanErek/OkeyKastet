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

/// Giriş ekranı: solda ıstakada logo ve başlık, sağda düğmeler.
struct MenuView: View {
    let onPlay: () -> Void
    /// Kayıtlı oyundan devam.
    let onResume: () -> Void
    /// Çevrimiçi masa (arkadaşlarla, davet koduyla).
    let onOnline: () -> Void
    @State private var showsSettings = false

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

                VStack(spacing: 10) {
                    if let saved = SavedGame.load() {
                        Button(action: onResume) {
                            VStack(spacing: 2) {
                                Label("Devam et", systemImage: "play.fill")
                                Text("El \(saved.handNumber) · kaldığın yerden")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .opacity(0.75)
                            }
                        }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 58))
                        .font(Theme.display(19))
                        Button("Yeni oyun", action: onPlay)
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 46))
                    } else {
                        Button(action: onPlay) {
                            Label("Masaya otur", systemImage: "play.fill")
                        }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 58))
                        .font(Theme.display(19))
                    }

                    Button(action: onOnline) {
                        HStack {
                            Label("Çevrimiçi masa", systemImage: "person.3.fill")
                            Spacer()
                            Text("Arkadaşlarınla")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(Theme.brass)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.brass.opacity(0.18)))
                        }
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 48))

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

#Preview(traits: .landscapeLeft) {
    RootView()
}
