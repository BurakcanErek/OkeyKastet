import AuthenticationServices
import SwiftUI

/// Çevrimiçi oyun: önce giriş (Apple ya da misafir), sonra profil ekranı — çip, reyting, avatar.
/// Buradan arkadaşlarla özel masa kurulur ya da koda katılınır; altta hızlı maç (4 gerçek oyuncu, bahisli).
/// Oyun başlayınca aynı masa ekranında oynanır, masadan kalkınca profile dönülür.
struct OnlineView: View {
    let onExit: () -> Void

    @State private var account = Account()
    @State private var session = OnlineSession()
    @State private var model: GameModel?
    @State private var code = ""
    @State private var handCount = GameOptions.current().handCount
    @State private var nameDraft = ""
    @State private var picksAvatar = false
    @FocusState private var editsName: Bool

    var body: some View {
        ZStack {
            if let model {
                TableView(model: model, onExit: leaveTable)
                    .transition(.opacity)
            } else {
                FeltTable { content.padding(.horizontal, 36).padding(.vertical, 16) }
                    .transition(.opacity)
                if case let .matching(players) = session.phase {
                    MatchingPanel(players: players) { session.cancelMatch() }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: session.phase)
        .onChange(of: session.phase) {
            if session.phase == .playing, model == nil, let state = session.latestState {
                withAnimation { model = GameModel(online: session, state: state) }
            }
        }
        .onChange(of: session.lastResult) {
            if let result = session.lastResult { account.apply(result) }
        }
        .onChange(of: account.profile?.name, initial: true) {
            if !editsName { nameDraft = account.profile?.name ?? "" }
        }
        .task {
            await account.restore()
            session.authToken = account.token
        }
        .onDisappear { session.disconnect() }
    }

    private func leaveTable() {
        session.disconnect()
        withAnimation { model = nil }
        Task { await account.refresh() }
    }

    private func leave() {
        session.disconnect()
        onExit()
    }

    // MARK: - Ekranlar

    @ViewBuilder private var content: some View {
        VStack(spacing: 12) {
            header
            if !account.restored {
                loading("Yükleniyor…")
            } else if let profile = account.profile {
                switch session.phase {
                case .connecting:
                    loading("Bağlanıyor…")
                case let .lobby(lobby):
                    waitingRoom(lobby)
                default:
                    home(profile)
                }
            } else {
                signIn
            }
            if let error = account.error ?? failure {
                Text(error).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0xF08A7E))
            }
        }
        .foregroundStyle(Theme.cream)
    }

    private var failure: String? {
        if case let .failed(text) = session.phase { return text }
        return nil
    }

    private var header: some View {
        HStack {
            Button(action: leave) {
                Label("Geri", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.brass)
                    .padding(.horizontal, 12).frame(height: 32)
                    .woodPanel(cornerRadius: 10)
            }
            Spacer()
            Text("Çevrimiçi").font(Theme.display(22)).foregroundStyle(Theme.brass)
            Spacer()
            if account.isSignedIn && session.phase == .idle || account.isSignedIn && failure != nil {
                Button {
                    account.signOut()
                    session.authToken = nil
                } label: {
                    Text("Çıkış yap")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 12).frame(width: 90, height: 32)
                        .woodPanel(cornerRadius: 10)
                }
            } else {
                Color.clear.frame(width: 90, height: 1)
            }
        }
    }

    private func loading(_ text: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            ProgressView().tint(Theme.brass)
            Text(text).foregroundStyle(Theme.muted)
            Spacer()
        }
    }

    // MARK: Giriş

    private var signIn: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                Text("Çevrimiçi oynamak için giriş yap").font(Theme.display(20)).foregroundStyle(Theme.brassLight)
                Text("Çiplerin, reytingin ve profilin hesabında saklanır.")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName]
            } onCompletion: { result in
                Task {
                    await account.signInWithApple(result, fallbackName: GameOptions.current().displayName)
                    session.authToken = account.token
                }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(width: 280, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            Button("Misafir olarak devam et") {
                Task {
                    await account.signInAsGuest(name: GameOptions.current().displayName)
                    session.authToken = account.token
                }
            }
            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
            .frame(width: 280)
            Text("Misafir hesabı bu telefona bağlıdır; uygulama silinirse çiplerin de silinir.")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted.opacity(0.8))
            Spacer(minLength: 0)
        }
        .disabled(account.isBusy)
        .overlay { if account.isBusy { ProgressView().tint(Theme.brass) } }
        .frame(maxWidth: .infinity)
        .padding(18)
        .woodPanel(cornerRadius: 16)
    }

    // MARK: Profil

    private func home(_ profile: PlayerProfile) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                profileCard(profile)
                friendsCard
            }
            quickMatchButton(profile)
        }
    }

    private func profileCard(_ profile: PlayerProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { withAnimation(.snappy) { picksAvatar.toggle() } } label: {
                    Avatar(name: profile.name, size: 52, style: profile.avatar)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "paintpalette.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.wood)
                                .padding(4)
                                .background(Circle().fill(Theme.brass))
                                .offset(x: 4, y: 4)
                        }
                }
                .accessibilityLabel("Avatar rengini değiştir")
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        TextField("", text: $nameDraft)
                            .font(Theme.display(19))
                            .foregroundStyle(Theme.brassLight)
                            .focused($editsName)
                            .submitLabel(.done)
                            .onSubmit(saveName)
                            .onChange(of: nameDraft) { if nameDraft.count > 12 { nameDraft = String(nameDraft.prefix(12)) } }
                            .onChange(of: editsName) { if !editsName { saveName() } }
                        Image(systemName: "pencil").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
                    }
                    HStack(spacing: 8) {
                        Label("\(profile.rating)", systemImage: "chart.line.uptrend.xyaxis")
                            .foregroundStyle(Theme.brass)
                        Text("\(profile.games) oyun · \(profile.wins) galibiyet").foregroundStyle(Theme.muted)
                        if profile.isGuest {
                            Text("Misafir")
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().strokeBorder(Theme.muted.opacity(0.6)))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                }
            }
            if picksAvatar {
                HStack(spacing: 8) {
                    ForEach(Avatar.styles.indices, id: \.self) { style in
                        Button {
                            Task { await account.update(avatar: style) }
                        } label: {
                            Circle().fill(Avatar.styles[style])
                                .frame(width: 24, height: 24)
                                .overlay(Circle().strokeBorder(Theme.brassLight, lineWidth: profile.avatar == style ? 2.5 : 0).padding(-3))
                        }
                    }
                }
                .padding(.leading, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Rectangle().fill(Theme.woodEdge.opacity(0.5)).frame(height: 1)
            HStack(spacing: 10) {
                ChipIcon(size: 24)
                Text(profile.chips, format: .number)
                    .font(.system(size: 24, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.brassLight)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: profile.chips)
                Text("çip").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.muted)
                Spacer()
                if profile.dailyAvailable {
                    Button {
                        Task { await account.claimDaily() }
                    } label: {
                        Label("+\(Chips.daily) günlük", systemImage: "gift.fill")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 34))
                    .frame(width: 140)
                } else {
                    Text("Günlük hediye yarın")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .woodPanel(cornerRadius: 16)
        .disabled(account.isBusy)
    }

    private func saveName() {
        let trimmed = nameDraft.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != account.profile?.name else {
            nameDraft = account.profile?.name ?? ""
            return
        }
        Task { await account.update(name: trimmed) }
    }

    private var friendsCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("Arkadaşlarınla")
            Button { session.create() } label: {
                Label("Masa kur", systemImage: "plus.circle.fill")
            }
            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
            HStack(spacing: 8) {
                TextField("", text: $code, prompt: Text("KOD").foregroundStyle(Theme.muted.opacity(0.5)))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .tracking(6)
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: code) { code = String(code.uppercased().prefix(4)) }
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodEdge, lineWidth: 1))
                Button("Katıl") { session.join(code: code) }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
                    .frame(width: 76)
                    .disabled(code.count != 4)
            }
            Text("Özel masada çip ve reyting değişmez; boş koltuklara bot oturur.")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 250, alignment: .leading)
        .woodPanel(cornerRadius: 16)
    }

    private func quickMatchButton(_ profile: PlayerProfile) -> some View {
        let canPlay = profile.chips >= Chips.stake
        return Button { session.quickMatch() } label: {
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill").font(.system(size: 18, weight: .heavy))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Hızlı maç").font(Theme.display(19))
                    Text(canPlay
                         ? "4 oyuncu · \(Chips.quickHands) el · giriş \(Chips.stake) çip"
                         : "En az \(Chips.stake) çip gerekir — günlük hediyeni al")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .opacity(0.75)
                }
                Spacer()
                HStack(spacing: 4) {
                    ChipIcon(size: 16)
                    Text("\(Chips.stake)").font(.system(size: 15, weight: .heavy, design: .rounded))
                }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .heavy))
            }
            .padding(.horizontal, 6)
        }
        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 54))
        .disabled(!canPlay)
        .opacity(canPlay ? 1 : 0.6)
    }

    // MARK: Bekleme odası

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
                if session.isReconnecting {
                    Text("Bağlantı koptu — yeniden bağlanılıyor…")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Koltuklar")
                ForEach(lobby.names.indices, id: \.self) { index in
                    HStack(spacing: 8) {
                        if let seatName = lobby.names[index] {
                            Avatar(name: seatName, size: 24, style: lobby.avatars[index])
                            Text(index == lobby.seat ? "\(seatName) (sen)" : seatName)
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

// MARK: - Parçalar

/// Pirinç çip simgesi.
struct ChipIcon: View {
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(Theme.wood.opacity(0.55), style: StrokeStyle(lineWidth: size * 0.12, dash: [size * 0.16, size * 0.12]))
                .padding(size * 0.08)
            Circle().fill(Theme.brassLight).padding(size * 0.3)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
        .accessibilityHidden(true)
    }
}

/// Hızlı maç sırasında: kaç oyuncunun hazır olduğu ve vazgeç düğmesi.
private struct MatchingPanel: View {
    let players: Int
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 12) {
                Text("Oyuncu aranıyor").font(Theme.display(22)).foregroundStyle(Theme.brassLight)
                HStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { index in
                        Image(systemName: index < players ? "person.fill" : "person")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(index < players ? Theme.brass : Theme.muted.opacity(0.5))
                            .symbolEffect(.pulse, isActive: index == players)
                    }
                }
                Text("\(players) / 4 oyuncu hazır · 4 kişi olunca masa kurulur")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                    .monospacedDigit()
                Button("Vazgeç", action: onCancel)
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
                    .frame(width: 160)
            }
            .padding(.horizontal, 28).padding(.vertical, 20)
            .frame(width: 340)
            .woodPanel(cornerRadius: 18)
        }
    }
}
