import SwiftUI

/// Çevrimiçi masa: masa kur ya da davet koduyla katıl, bekleme odasında arkadaşlarını bekle,
/// oyun başlayınca aynı masa ekranında oyna. Boş koltuklara bot oturur.
struct OnlineView: View {
    let onExit: () -> Void

    @State private var session = OnlineSession()
    @State private var model: GameModel?
    @State private var code = ""
    @State private var handCount = GameOptions.current().handCount
    private let name = GameOptions.current().displayName

    var body: some View {
        ZStack {
            if let model {
                TableView(model: model, onExit: leave)
                    .transition(.opacity)
            } else {
                FeltTable { content.padding(.horizontal, 40).padding(.vertical, 24) }
                    .transition(.opacity)
            }
        }
        .onChange(of: session.phase) {
            if session.phase == .playing, model == nil, let state = session.latestState {
                withAnimation { model = GameModel(online: session, state: state) }
            }
        }
        .onDisappear { session.disconnect() }
    }

    private func leave() {
        session.disconnect()
        onExit()
    }

    // MARK: - Ekranlar

    @ViewBuilder private var content: some View {
        VStack(spacing: 16) {
            HStack {
                Button(action: leave) {
                    Label("Geri", systemImage: "chevron.left")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.brass)
                        .padding(.horizontal, 12).frame(height: 32)
                        .woodPanel(cornerRadius: 10)
                }
                Spacer()
                Text("Çevrimiçi masa").font(Theme.display(22)).foregroundStyle(Theme.brass)
                Spacer()
                Color.clear.frame(width: 70, height: 1)
            }
            switch session.phase {
            case .idle, .failed:
                start
            case .connecting, .playing:
                Spacer()
                ProgressView().tint(Theme.brass)
                Text("Bağlanıyor…").foregroundStyle(Theme.muted)
                Spacer()
            case let .lobby(lobby):
                waitingRoom(lobby)
            }
        }
        .foregroundStyle(Theme.cream)
    }

    private var start: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Yeni masa")
                Text("Masayı kur, kodu arkadaşlarına gönder. Boş kalan koltuklara bot oturur.")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button { session.create(name: name) } label: {
                    Label("Masa kur", systemImage: "plus.circle.fill")
                }
                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 50))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Koda katıl")
                TextField("", text: $code, prompt: Text("ABCD").foregroundStyle(Theme.muted.opacity(0.5)))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .tracking(8)
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: code) { code = String(code.uppercased().prefix(4)) }
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodEdge, lineWidth: 1))
                Button("Katıl") { session.join(code: code, name: name) }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 44))
                    .disabled(code.count != 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .woodPanel(cornerRadius: 16)
        .overlay(alignment: .bottom) {
            if case let .failed(text) = session.phase {
                Text(text).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0xF08A7E))
                    .offset(y: 26)
            }
        }
    }

    private func waitingRoom(_ lobby: OnlineLobby) -> some View {
        let isHost = lobby.seat == lobby.hostSeat
        return HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 8) {
                sectionTitle("Masa kodu")
                Text(lobby.code)
                    .font(.system(size: 44, weight: .heavy, design: .rounded)).tracking(10)
                    .foregroundStyle(Theme.brassLight)
                    .textSelection(.enabled)
                ShareLink(item: "Okey Kastet masama gel! Masa kodu: \(lobby.code)") {
                    Label("Kodu paylaş", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.brass)
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Koltuklar")
                ForEach(lobby.names.indices, id: \.self) { index in
                    HStack(spacing: 8) {
                        if let seatName = lobby.names[index] {
                            Avatar(name: seatName, size: 24)
                            Text(index == lobby.seat && seatName != "Sen" ? "\(seatName) (sen)" : seatName)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                            if index == lobby.hostSeat {
                                Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(Theme.brass)
                            }
                        } else {
                            Image(systemName: "person.crop.circle.dashed").font(.system(size: 20)).foregroundStyle(Theme.muted)
                            Text("Boş — başlayınca bot oturur").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.muted)
                        }
                    }
                }
                Spacer(minLength: 6)
                if isHost {
                    HStack(spacing: 6) {
                        ForEach(GameOptions.handCounts, id: \.self) { count in
                            Button("\(count) el") { handCount = count }
                                .buttonStyle(KahvehaneButtonStyle(kind: handCount == count ? .brass : .wood, height: 30))
                        }
                    }
                    Button { session.send(.start(handCount: handCount)) } label: {
                        Label("Oyunu başlat", systemImage: "play.fill")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 46))
                } else {
                    Text("Masa sahibinin oyunu başlatması bekleniyor…")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .woodPanel(cornerRadius: 16)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased(with: Locale(identifier: "tr")))
            .font(.system(size: 10, weight: .heavy)).tracking(1.4)
            .foregroundStyle(Theme.brass)
    }
}
