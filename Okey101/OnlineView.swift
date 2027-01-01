import AuthenticationServices
import SwiftUI

/// Çevrimiçi oyun: önce giriş (Apple ya da misafir), sonra profil ekranı — çip, reyting, avatar.
/// Tekli ve eşli hızlı maçlar ödüllüdür. Özel masaya davet veya kodla katılınır.
/// Oyun başlayınca aynı masa ekranında oynanır, masadan kalkınca profile dönülür.
struct OnlineView: View {
    let onExit: () -> Void

    @State private var account = Account()
    @State private var session = OnlineSession()
    @State private var model: GameModel?
    @State private var code = ""
    @State private var handCount = GameOptions.current().handCount
    /// Bekleme odasında masadan çıkarılması onay bekleyen oyuncu (koltuk, ad).
    @State private var kickCandidate: (seat: Int, name: String)?
    @State private var nameDraft = ""
    @State private var editsProfile = false
    @State private var joinsByCode = false
    @State private var page = Page.home
    /// Açık yazışma.
    @State private var chatWith: FriendInfo?
    /// Kapatılan masa çağrıları.
    @State private var dismissedInvites: Set<String> = []

    private enum Page {
        case home, messages, friends, ranking, shop

        var title: String {
            switch self {
            case .home: "Çevrimiçi"
            case .messages: "Mesajlar"
            case .shop: "Mağaza"
            case .friends: "Arkadaşlar"
            case .ranking: "Sıralama"
            }
        }
    }
    @State private var confirmsDelete = false
    @State private var shopKind: ShopKind? = .rack
    @State private var chipShop = ChipShop()
    @State private var rewarded = RewardedChips()
    @State private var offersAd = false
    @Environment(\.scenePhase) private var scenePhase
    /// Mağazada onay bekleyen ürün (ilk dokunuş fiyatı gösterir, ikincisi satın alır).
    @State private var pendingPurchase: String?
    @State private var previewItem: ShopItem?
    @State private var choosingPair = false
    private var pairPanelVisible: Bool { choosingPair || session.pairSearch != nil }
    @FocusState private var editsName: Bool
    @FocusState private var editsCode: Bool

    var body: some View {
        ZStack {
            if let model {
                TableView(model: model, onExit: leaveTable)
                    .environment(account)
                    .transition(.opacity)
            } else {
                FeltTable { content.padding(.horizontal, 36).padding(.vertical, 10) }
                    .transition(.opacity)
                    .allowsHitTesting(previewItem == nil && !pairPanelVisible && rewarded.phase != .preparing && rewarded.phase != .showing)
                    .accessibilityHidden(previewItem != nil || pairPanelVisible)
                if pairPanelVisible {
                    PairedQuickPanel(account: account, session: session, onClose: {
                        choosingPair = false
                        if session.pairSearch != nil { session.cancelMatch() }
                    }, onFriends: {
                        choosingPair = false
                        page = .friends
                    })
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                if let previewItem, let profile = account.profile, page == .shop {
                    ShopFittingRoom(item: previewItem, profile: profile) {
                        self.previewItem = nil
                    }
                }
                if rewarded.phase == .preparing {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView().tint(Theme.brass)
                        Text("Reklam hazırlanıyor…").font(Theme.display(16)).foregroundStyle(Theme.cream)
                        Button("Vazgeç") { rewarded.cancel() }
                            .buttonStyle(KahvehaneButtonStyle(height: 38))
                    }
                    .padding(20).frame(width: 245).woodPanel(cornerRadius: 16)
                }
                if case let .matching(players, botsAt) = session.phase {
                    MatchingPanel(players: players, botsAt: botsAt) { session.cancelMatch() }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                if let friend = chatWith {
                    ChatView(account: account, friend: friend) {
                        withAnimation(.snappy(duration: 0.25)) { chatWith = nil }
                        Task { await account.loadConversations() }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
                if editsProfile, let profile = account.profile {
                    profileEditor(profile)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: session.phase)
        .onChange(of: account.accountID) {
            previewItem = nil
            choosingPair = false
            if session.pairSearch != nil { session.cancelMatch() }
        }
        .onChange(of: session.phase) {
            previewItem = nil
            choosingPair = false
            if session.phase == .playing, model == nil, let state = session.latestState {
                withAnimation { model = GameModel(online: session, state: state) }
            }
        }
        .onChange(of: session.chips) {
            if let chips = session.chips { account.updateChips(chips) }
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
        // Gerçek parayla çip: ürünler yüklenir, yarım kalan satın almalar giriş yapılınca işlenir.
        .task(id: account.isSignedIn) {
            guard account.isSignedIn else { return }
            chipShop.start(account: account)
            await chipShop.load()
        }
        // Arkadaşlar: çevrimiçi durumu, istekler ve masaya çağrılar 15 saniyede bir tazelenir.
        .task(id: account.isSignedIn) {
            while account.isSignedIn, !Task.isCancelled {
                await account.refreshFriends()
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .onChange(of: scenePhase) { _, value in
            if value == .active, session.phase == .idle {
                Task { await account.refreshFriends() }
                Task { await rewarded.refresh(account) }
            }
        }
        .task(id: account.accountID) {
            guard RewardedChips.enabled else { return }
            await rewarded.refresh(account)
            while !Task.isCancelled, account.accountID != nil {
                let wait = max(1, DailyCountdown.nextReset().timeIntervalSinceNow + 1)
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                await rewarded.refresh(account, reset: true)
            }
        }
        .onDisappear {
            rewarded.cancel()
            session.disconnect()
            chipShop.stop()
        }
    }

    private func leaveTable() {
        session.disconnect()
        withAnimation { model = nil }
        Task { await account.refresh() }
    }

    /// Geri: masadaysak (bekleme odası, bağlanma) masadan kalkıp profile döner; profildeyken menüye.
    private func leave() {
        switch session.phase {
        case .lobby, .connecting:
            withAnimation(.snappy(duration: 0.25)) { session.disconnect() }
            Task { await account.refresh() }
        default:
            if page != .home {
                withAnimation(.snappy(duration: 0.25)) { page = .home }
                pendingPurchase = nil
                return
            }
            session.disconnect()
            onExit()
        }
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
                    ZStack(alignment: .top) {
                        switch page {
                        case .home: home(profile)
                        case .shop: shop(profile)
                        case .friends: FriendsPage(account: account) { friend in
                            withAnimation(.snappy(duration: 0.25)) { chatWith = friend }
                        }
                        case .ranking: RankingPage(account: account)
                        case .messages:
                            MessagesPage(account: account) { friend in
                                withAnimation(.snappy(duration: 0.25)) { chatWith = friend }
                            } onFriends: {
                                withAnimation(.snappy(duration: 0.25)) { page = .friends }
                            }
                        }
                        // Masa çağrısı sayfanın üstünde yüzer (yatay ekranda yer dar).
                        if let quick = pendingQuickInvite {
                            QuickInviteBanner(invite: quick) {
                                dismissedInvites.insert(quick.id)
                                editsCode = false
                                page = .home
                                session.acceptPaired(quick)
                            } onDecline: {
                                dismissedInvites.insert(quick.id)
                                Task { await account.declinePaired(quick) }
                            }
                            .frame(maxWidth: 520)
                            .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                        } else if let invite = pendingInvite {
                            InviteBanner(invite: invite) {
                                dismissedInvites.insert(invite.id)
                                withAnimation(.snappy(duration: 0.25)) { page = .home }
                                session.join(code: invite.code, partnerInviteID: invite.asPartner == true ? invite.id : nil)
                            } onDismiss: {
                                withAnimation(.snappy(duration: 0.2)) { _ = dismissedInvites.insert(invite.id) }
                            }
                            .frame(maxWidth: 520)
                            .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .animation(.snappy(duration: 0.25), value: pendingQuickInvite?.id ?? pendingInvite?.id)
                }
            } else {
                signIn
            }
            if let error = account.error ?? failure {
                Text(error).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0xF08A7E))
            }
            if account.isSignedIn, session.phase == .idle || failure != nil {
                tabBar
            }
        }
        .foregroundStyle(Theme.cream)
    }

    /// Gösterilecek ilk masa çağrısı.
    private var pendingQuickInvite: QuickInvite? {
        account.friends?.quickInvites?.first { !dismissedInvites.contains($0.id) }
    }

    private var pendingInvite: TableInvite? {
        account.friends?.invites.first { !dismissedInvites.contains($0.id) }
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
            .frame(width: 110, alignment: .leading)
            Spacer()
            if case let .lobby(lobby) = session.phase, lobby.paired == true {
                Label("Eşli Kastet", systemImage: "person.2.fill")
                    .font(Theme.display(22)).foregroundStyle(Theme.brass)
            } else {
                Text(page.title).font(Theme.display(22)).foregroundStyle(Theme.brass)
            }
            Spacer()
            Color.clear.frame(width: 110, height: 32)
        }
    }

    // MARK: Alt sekmeler

    private var tabBar: some View {
        HStack(spacing: 4) {
            tabItem(.home, "Profil", icon: "person.crop.circle.fill")
            tabItem(.messages, "Mesajlar", icon: "bubble.left.and.bubble.right.fill", badge: account.unreadTotal)
            tabItem(.friends, "Arkadaşlar", icon: "person.2.fill", badge: account.friends?.incoming.count ?? 0)
            tabItem(.ranking, "Sıralama", icon: "trophy.fill")
            tabItem(.shop, "Mağaza", icon: "bag.fill")
        }
        .padding(4)
        .background(Capsule().fill(Theme.woodPanel.opacity(0.92)))
        .overlay(Capsule().strokeBorder(Theme.woodEdge, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        .frame(maxWidth: 600)
    }

    private func tabItem(_ target: Page, _ title: String, icon: String, badge: Int = 0) -> some View {
        let selected = page == target
        return Button {
            withAnimation(.snappy(duration: 0.25)) {
                page = target
                pendingPurchase = nil
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .bold))
                Text(title).font(.system(size: 12, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(selected ? Theme.wood : Theme.muted)
            .frame(maxWidth: .infinity).frame(height: 32)
            .background {
                if selected {
                    Capsule().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(minWidth: 17, minHeight: 17)
                        .background(Circle().fill(Color(hex: 0xC0392B)))
                        .offset(x: -4, y: -5)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
                    await account.signInWithApple(result, fallbackName: GameOptions.current().onlineName)
                    session.authToken = account.token
                }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(width: 280, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            Button("Misafir olarak devam et") {
                Task {
                    await account.signInAsGuest(name: GameOptions.current().onlineName)
                    session.authToken = account.token
                }
            }
            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
            .frame(width: 280)
            Text("Misafir hesabı bu telefona bağlıdır; sonradan profilinden Apple'a bağlayabilirsin.")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted.opacity(0.8))
            Link("Gizlilik politikası", destination: Account.privacyURL)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.muted)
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
        HStack(alignment: .top, spacing: 14) {
            profileCard(profile)
                .frame(width: 280)
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    quickButton(paired: false) { session.quickMatch() }
                    quickButton(paired: true) {
                        editsCode = false
                        withAnimation(.snappy(duration: 0.2)) { choosingPair = true }
                    }
                }
                friendsCard
            }
            .frame(maxWidth: .infinity)
        }
        // iPad'de tuval uzun; kartlar üste yığılıp altta boşluk kalmasın diye ortalanır.
        .frame(maxHeight: .infinity, alignment: ScaledCanvas<EmptyView>.isPad ? .center : .top)
    }

    private func profileCard(_ profile: PlayerProfile) -> some View {
        VStack(alignment: .leading, spacing: rewarded.available ? 6 : 12) {
            Button { withAnimation(.snappy(duration: 0.25)) { editsProfile = true } } label: {
                HStack(spacing: 12) {
                    Avatar(name: profile.name, size: 52, style: profile.avatar, rating: profile.rating)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(profile.name)
                            .font(Theme.display(21)).foregroundStyle(Theme.brassLight)
                            .lineLimit(1)
                        levelLine(profile.rating)
                        Label(profile.isGuest ? "Misafir · düzenle" : "Profili düzenle", systemImage: "pencil")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                statTile("Reyting", profile.rating)
                statTile("Oyun", profile.games)
                statTile("Galibiyet", profile.wins)
            }

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    ChipIcon(size: 22)
                    Text(profile.chips, format: .number)
                        .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.brassLight)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: profile.chips)
                    Text("çip").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if profile.dailyAvailable {
                    Button {
                        Task { await account.claimDaily() }
                    } label: {
                        Label("+\(Chips.daily)", systemImage: "gift.fill")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 34))
                    .frame(width: 92)
                    .accessibilityLabel("Günlük hediye: \(Chips.daily) çip")
                } else {
                    DailyCountdown { Task { await account.refresh() } }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.22)))
            if rewarded.available {
                adButton
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, rewarded.available ? 11 : 14)
        .woodPanel(cornerRadius: 16)
        .disabled(account.isBusy)
    }

    private var adButton: some View {
        Button { offersAd = true } label: {
            AdRewardLabel(rewarded: rewarded)
        }
        .buttonStyle(AdRewardStyle())
        .disabled(rewarded.isBusy || rewarded.exhausted)
        .alert(RewardedChips.demo ? "Test reklamı" : "Ekstra çip", isPresented: $offersAd) {
            Button("Reklamı izle") { rewarded.watch(account) }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text(RewardedChips.demo
                 ? "Google’ın test reklamı açılacak. \(Chips.adReward) çiplik ödül denemesi gerçek bakiyeni değiştirmez."
                 : "Bir reklamı tamamla, \(Chips.adReward) çip kazan. Günde en fazla \(Chips.adsPerDay) kez. İzlemeden de oynamaya devam edebilirsin.")
        }
        .alert("Reklam ödülü", isPresented: Binding(get: { rewarded.notice != nil },
                     set: { if !$0 { rewarded.notice = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(rewarded.notice ?? "") }
    }

    /// "Seviye 6" ve bir sonraki seviyeye ilerleme çubuğu.
    private func levelLine(_ rating: Int) -> some View {
        let level = Level.of(rating)
        let color = LevelStyle.color(level)
        return HStack(spacing: 6) {
            Text("Seviye \(level)")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
            Capsule().fill(.black.opacity(0.35))
                .frame(width: 60, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(color).frame(width: 60 * Level.progress(rating), height: 5)
                }
            if let left = Level.pointsToNext(rating) {
                Text("+\(left)").font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Level.pointsToNext(rating).map { "Seviye \(level), sonraki seviyeye \($0) puan" } ?? "Seviye \(level), en üst seviye")
    }

    private func statTile(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(value, format: .number)
                .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.cream)
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.22)))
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.brass)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Arkadaşlarınla oyna").font(Theme.display(18)).foregroundStyle(Theme.cream)
                    Text("Özel masa · Maç ödülü ve reyting yok")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                }
            }
            if joinsByCode {
                HStack(spacing: 8) {
                    TextField("", text: $code, prompt: Text("KOD").foregroundStyle(Theme.muted.opacity(0.5)))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .tracking(6)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($editsCode)
                        .onChange(of: code) { code = String(code.uppercased().prefix(4)) }
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.25)))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodEdge, lineWidth: 1))
                    Button("Katıl") { session.join(code: code) }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 42))
                        .frame(width: 80)
                        .disabled(code.count != 4)
                        .opacity(code.count == 4 ? 1 : 0.55)
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { joinsByCode = false; code = "" }
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                    .frame(width: 46)
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 7) {
                    Button { session.create() } label: {
                        Label("Klasik", systemImage: "plus")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                    .accessibilityLabel("Klasik masa kur")
                    Button { session.create(paired: true) } label: {
                        Label("Eşli 2×2", systemImage: "person.2.fill")
                            .foregroundStyle(Theme.coral)
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                    .accessibilityLabel("Eşli Kastet masası kur, ikiye iki")
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { joinsByCode = true }
                        editsCode = true
                    } label: {
                        Text("Koda katıl")
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                }
                .transition(.opacity)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .woodPanel(cornerRadius: 16)
    }

    private func quickButton(paired: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: paired ? "person.2.fill" : "bolt.fill").font(.system(size: 17, weight: .bold))
                    Text(paired ? "Eşli hızlı maç" : "Hızlı maç").font(Theme.display(19))
                }
                Text(paired ? "2’ye 2 · Ücretsiz" : "Tekli · Ücretsiz")
                    .font(.system(size: 12, weight: .bold, design: .rounded)).opacity(0.80)
            }
            .padding(.horizontal, 6)
        }
        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 84))
        .accessibilityHint(paired ? "Rastgele eş bul veya arkadaşını davet et" : "Tekli maç ara")
    }

    // MARK: Mağaza

    private func shop(_ profile: PlayerProfile) -> some View {
        // İçerik sayfaya sığmazsa kendi içinde kayar; sayfayı taşırıp başlığı ve Geri'yi yukarı itmez.
        ScrollView(.vertical) { shopBody(profile).padding(16) }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .woodPanel(cornerRadius: 16)
            .disabled(account.isBusy)
    }

    private func shopBody(_ profile: PlayerProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach([nil] + ShopKind.allCases.map(Optional.some), id: \.self) { kind in
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            shopKind = kind
                            pendingPurchase = nil
                        }
                    } label: {
                        ViewThatFits(in: .horizontal) {
                            Label(kind?.title ?? "Çip", systemImage: kind?.icon ?? "circle.circle.fill").fixedSize()
                            Text(kind?.title ?? "Çip")
                        }
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: shopKind == kind ? .brass : .wood, height: 34))
                    .frame(maxWidth: kind == nil ? 82 : 112)
                    .accessibilityAddTraits(shopKind == kind ? .isSelected : [])
                }
                Spacer()
                HStack(spacing: 6) {
                    ChipIcon(size: 20)
                    Text(profile.chips, format: .number)
                        .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(Theme.brassLight)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: profile.chips)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(.black.opacity(0.25)))
                .layoutPriority(1)
            }
            if let shopKind, ScaledCanvas<EmptyView>.isPad {
                // iPad'de sayfa uzun: kartlar yana kaymak yerine alt alta dizilir, alttaki boşluk dolar.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 196, maximum: 196), spacing: 12)],
                          alignment: .center, spacing: 12) {
                    ForEach(Shop.items(shopKind)) { item in
                        shopCard(item, profile)
                    }
                }
                .padding(.top, 2)
            } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    if let shopKind {
                        ForEach(Shop.items(shopKind)) { item in
                            shopCard(item, profile)
                        }
                    } else {
                        ForEach(ChipStore.packs) { pack in
                            chipCard(pack)
                        }
                    }
                }
                .padding(.top, shopKind == nil ? 9 : 2).padding(.bottom, 2).padding(.horizontal, shopKind == nil ? 4 : 0)
            }
            .id(shopKind)
            }
            if shopKind == nil, chipShop.loadFailed {
                HStack(spacing: 10) {
                    Label("Mağaza şu an yüklenemedi.", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.coral)
                    Button("Tekrar dene") { Task { await chipShop.reload() } }
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.brassLight)
                }
            } else {
                Text(shopHint)
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var shopHint: String {
        switch shopKind {
        case nil: chipShop.notice ?? "Çipler hemen hesabına eklenir. Apple ile giriş yaptıysan her cihazda seninle gelir."
        case .rack, .tiles: "Görsele dokunarak ücretsiz dene. Istaka ve taşlar ayrı satılır."
        case .table: "Görsele dokunarak masayı kendi ıstakan ve taşlarınla ücretsiz dene."
        }
    }

    private func chipCard(_ pack: ChipPack) -> some View {
        let product = chipShop.products[pack.productID]
        let featured = pack.tag != nil
        let size = ChipStore.packs.firstIndex(of: pack) ?? 0
        return VStack(spacing: 4) {
            ZStack {
                // Arkada pirinç parıltısı; paket büyüdükçe yığın da büyür.
                // Daire yassıltılır; degrade kenarda tamamen söner, çizgi kalmaz.
                Circle()
                    .fill(RadialGradient(colors: [Theme.brass.opacity(featured ? 0.45 : 0.28), .clear],
                                         center: .center, startRadius: 4, endRadius: 66))
                    .frame(width: 132, height: 132)
                    .scaleEffect(x: 1, y: 0.45)
                    .frame(height: 60)
                ChipPile(size: size)
            }
            .frame(height: 54)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(pack.chips.formatted())
                    .font(.system(size: 25, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(LinearGradient(colors: [Theme.brassTop, Theme.brassLight], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                Text("çip")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.muted)
            }
            // Bonus satırı: kartların boyu eşit kalsın diye yer hep ayrılır.
            Group {
                if let bonus = chipShop.bonus(for: pack) {
                    Label("%\(bonus) daha fazla çip", systemImage: "arrow.up.right")
                        .foregroundStyle(Color(hex: 0x7FD49B))
                } else if size == 0 {
                    Text("Başlangıç paketi").foregroundStyle(Theme.muted.opacity(0.8))
                } else {
                    Color.clear
                }
            }
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .lineLimit(1)
            .frame(height: 16)
            Button {
                Task { await chipShop.purchase(pack, account: account) }
            } label: {
                Text(product?.displayPrice ?? "—")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
            .disabled(product == nil || chipShop.isPurchasing)
            .opacity(product == nil ? 0.5 : 1)
        }
        .padding(.top, 14).padding(.horizontal, 12).padding(.bottom, 12)
        .frame(width: 164)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [.black.opacity(featured ? 0.34 : 0.28), .black.opacity(0.14)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(featured
                              ? AnyShapeStyle(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
                              : AnyShapeStyle(Color.white.opacity(0.07)),
                              lineWidth: featured ? 1.5 : 1)
        )
        .overlay(alignment: .top) {
            if let tag = pack.tag {
                // Kartın üst kenarına oturan şerit; tek satırda kalır.
                HStack(spacing: 4) {
                    Image(systemName: size == ChipStore.packs.count - 1 ? "crown.fill" : "star.fill")
                        .font(.system(size: 9, weight: .black))
                    Text(tag.uppercased(with: Locale(identifier: "tr_TR")))
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(0.6)
                }
                .fixedSize()
                .foregroundStyle(Theme.wood)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom)))
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                .offset(y: -9)
            }
        }
        .shadow(color: featured ? Theme.brass.opacity(0.25) : .clear, radius: 8)
    }

    private func shopPreview(_ item: ShopItem, profileTileIndex: Int) -> some View {
        Button {
            pendingPurchase = nil
            previewItem = item
        } label: {
            Group {
                switch item.kind {
                case .table:
                    TablePreview(skin: TableSkin(item.index))
                case .rack:
                    RackPreview(skin: .skin(item.index))
                        .environment(\.tileSkin, TileSkin.skin(item.atelier?.tiles.index ?? profileTileIndex))
                case .tiles:
                    TilesPreview(skin: .skin(item.index))
                }
            }
            .frame(width: 164, height: 70)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name) görünümünü masada dene")
        .accessibilityHint("Satın almadan tam ekran önizlemeyi açar")
    }

    private func shopCard(_ item: ShopItem, _ profile: PlayerProfile) -> some View {
        let equipped = profile.equipped(item.kind) == item.index
        let owned = profile.owns(item)
        let affordable = profile.chips >= item.price
        let confirming = pendingPurchase == item.id
        return VStack(spacing: 10) {
            shopPreview(item, profileTileIndex: profile.equipped(.tiles))
                .frame(height: 70)
                .overlay(alignment: .topTrailing) {
                    if item.unlock != nil {
                        Image(systemName: owned ? "rosette" : "lock.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.wood)
                            .padding(5)
                            .background(Circle().fill(Theme.brass))
                            .offset(x: 6, y: -6)
                            .allowsHitTesting(false)
                    }
                }
            HStack(spacing: 5) {
                if item.atelier != nil {
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.brass)
                        .accessibilityHidden(true)
                }
                Text(item.name)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(item.atelier == nil ? Theme.cream : Theme.brassLight)
            }
            .lineLimit(1).minimumScaleFactor(0.82)
            Group {
                if equipped {
                    Label("Kullanılıyor", systemImage: "checkmark")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.brass)
                        .frame(height: 38)
                } else if owned {
                    Button("Kullan") { Task { await account.update(equip: item.ref) } }
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 38))
                } else if let unlock = item.unlock {
                    VStack(spacing: 1) {
                        Text(unlock.goal)
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.brass)
                        Text(unlock.progress(profile))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(height: 38)
                } else {
                    Button {
                        if confirming {
                            pendingPurchase = nil
                            Task { await account.buy(item) }
                        } else {
                            withAnimation(.snappy(duration: 0.2)) { pendingPurchase = item.id }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if confirming { Text("Satın al ·") }
                            ChipIcon(size: 15)
                            Text(item.price, format: .number)
                        }
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: confirming ? .brass : .wood, height: 38))
                    .accessibilityLabel("\(item.name), \(item.price) çip")
                    .accessibilityHint(confirming ? "Satın almayı onaylar" : "Satın alma onayını açar")
                    .disabled(!affordable)
                }
            }
        }
        .padding(12)
        .frame(width: 196)
        .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.22)))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(equipped ? Theme.brass : (item.atelier != nil ? Theme.brass.opacity(0.48) : .clear),
                              lineWidth: equipped ? 2 : 1)
                .allowsHitTesting(false)
        }
    }

    // MARK: Profil düzenleme

    private func profileEditor(_ profile: PlayerProfile) -> some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { closeEditor() }
            Group {
                if confirmsDelete {
                    deleteConfirm(profile)
                } else {
                    editorContent(profile)
                }
            }
            .padding(20)
            .frame(width: 540)
            .woodPanel(cornerRadius: 18)
            .disabled(account.isBusy)
            .overlay { if account.isBusy { ProgressView().tint(Theme.brass) } }
        }
    }

    private func editorContent(_ profile: PlayerProfile) -> some View {
        VStack(spacing: 14) {
            Text("Profil").font(Theme.display(22)).foregroundStyle(Theme.brass)
            HStack(alignment: .top, spacing: 20) {
                // Sol: ad ve renk.
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Avatar(name: nameDraft.isEmpty ? profile.name : nameDraft, size: 52, style: profile.avatar, rating: profile.rating)
                        TextField("", text: $nameDraft, prompt: Text("Adın").foregroundStyle(Theme.muted.opacity(0.5)))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.cream)
                            .focused($editsName)
                            .submitLabel(.done)
                            .onSubmit(saveName)
                            .onChange(of: nameDraft) { if nameDraft.count > 12 { nameDraft = String(nameDraft.prefix(12)) } }
                            .padding(.horizontal, 12).frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.25)))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodEdge, lineWidth: 1))
                    }
                    HStack(spacing: 9) {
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Sağ: hesap.
                VStack(alignment: .leading, spacing: 8) {
                    if profile.isGuest {
                        Text("Misafir hesabın bu telefona bağlı. Apple'a bağla, çiplerin ve ıstakaların kaybolmasın.")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        SignInWithAppleButton(.continue) { request in
                            request.requestedScopes = []
                        } onCompletion: { result in
                            Task {
                                await account.linkApple(result)
                                session.authToken = account.token
                            }
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    } else {
                        Label("Apple hesabına bağlı", systemImage: "apple.logo")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.cream)
                        Text("Bu hesaba her cihazdan Apple ile girebilirsin.")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                    }
                    HStack(spacing: 14) {
                        textButton("Çıkış yap") {
                            closeEditor()
                            account.signOut()
                            session.authToken = nil
                        }
                        textButton("Hesabımı sil", color: Color(hex: 0xF08A7E)) {
                            withAnimation(.snappy(duration: 0.2)) { confirmsDelete = true }
                        }
                    }
                    .padding(.top, 4)
                }
                .frame(width: 220, alignment: .leading)
            }
            HStack(spacing: 14) {
                Link("Gizlilik politikası", destination: Account.privacyURL)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.muted)
                if RewardedChips.enabled {
                    if rewarded.privacyOptions {
                        textButton("Reklam gizliliği") { Task { await rewarded.showPrivacy() } }
                    }
                    Link("Reklam bildir", destination: Account.baseURL.appending(path: "destek"))
                        .font(Theme.display(12, weight: .bold)).foregroundStyle(Theme.brassLight)
                }
                Spacer()
                Button("Tamam", action: closeEditor)
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 40))
                    .frame(width: 140)
            }
        }
    }

    private func deleteConfirm(_ profile: PlayerProfile) -> some View {
        VStack(spacing: 14) {
            Text("Hesabın silinsin mi?").font(Theme.display(22)).foregroundStyle(Color(hex: 0xF08A7E))
            Text("\(profile.chips.formatted()) çipin, reytingin, istatistiklerin ve ıstakaların kalıcı olarak silinir. Bu işlem geri alınamaz.")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Vazgeç") { withAnimation(.snappy(duration: 0.2)) { confirmsDelete = false } }
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                if profile.isGuest {
                    Button {
                        Task { await deleteAccount(nil) }
                    } label: {
                        Text("Kalıcı olarak sil")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 42)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0xB0412F)))
                    }
                } else {
                    // Apple, hesap silinince giriş bağının da kaldırılmasını ister; bunun için yeni bir onay gerekir.
                    SignInWithAppleButton(.continue) { request in
                        request.requestedScopes = []
                    } onCompletion: { result in
                        Task { await deleteAccount(result) }
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            if !profile.isGuest {
                Text("Silmeyi onaylamak için Apple ile devam et.")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: 420)
    }

    private func deleteAccount(_ apple: Result<ASAuthorization, Error>?) async {
        guard await account.deleteAccount(apple) else { return }
        session.authToken = nil
        confirmsDelete = false
        withAnimation(.snappy(duration: 0.25)) { editsProfile = false }
    }

    private func textButton(_ title: String, color: Color = Theme.muted, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .underline()
        }
    }

    private func closeEditor() {
        saveName()
        editsName = false
        confirmsDelete = false
        withAnimation(.snappy(duration: 0.25)) { editsProfile = false }
    }

    // MARK: Bekleme odası

    private func waitingRoom(_ lobby: OnlineLobby) -> some View {
        let isHost = lobby.seat == lobby.hostSeat
        let missing = lobby.names.filter { $0 == nil }.count
        let paired = lobby.paired == true
        let partner = KastetTeams.partner(of: lobby.seat)
        let canInvitePartner = paired && (lobby.names[partner] == nil || lobby.bots?[partner] == true)
        let order = paired ? [lobby.seat, partner, (lobby.seat + 1) % 4, (lobby.seat + 3) % 4] : Array(lobby.names.indices)
        return HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 8) {
                sectionTitle("Masa kodu")
                Text(lobby.code)
                    .font(.system(size: 44, weight: .heavy, design: .rounded)).tracking(10)
                    .foregroundStyle(Theme.brassLight)
                    .textSelection(.enabled)
                ShareLink(item: (paired ? "Eşli Kastet masama gel!" : "Okey Kastet masama gel!") + " Masa kodu: \(lobby.code)\nUygulama: https://apps.apple.com/app/id6841455806") {
                    Label("Kodu paylaş", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.brass)
                }
                if session.isReconnecting {
                    Text("Bağlantı koptu — yeniden bağlanılıyor…")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                if paired {
                    Text("Karşılıklı oturanlar eş olur. İki oyuncunun puanı toplanır. En düşük toplam kazanır.")
                        .font(Theme.display(12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                InviteFriendsList(account: account, code: lobby.code, canInvitePartner: canInvitePartner)
                    .id(lobby.code)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                sectionTitle(paired ? "Takımlar · 2’ye 2" : "Koltuklar")
                ForEach(order, id: \.self) { index in
                    let isBot = lobby.bots.map { index < $0.count && $0[index] } ?? false
                    let canChoose = paired && isHost && index != lobby.hostSeat && index != partner
                    HStack(spacing: 6) {
                        if paired {
                            let ally = index == lobby.seat || index == partner
                            Text(index == lobby.seat ? "Sen" : (index == partner ? "Eşin" : "Rakip"))
                                .font(Theme.display(11, weight: .bold))
                                .foregroundStyle(ally ? Theme.coral : Theme.brassLight)
                                .frame(width: 43, height: 22)
                                .background((ally ? Theme.coral : Theme.brass).opacity(0.14), in: Capsule())
                        }
                        if let seatName = lobby.names[index] {
                            Avatar(name: seatName, size: 24, style: lobby.avatars[index])
                            Text(!paired && index == lobby.seat ? "\(seatName) (sen)" : seatName)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.8)
                            if index == lobby.hostSeat {
                                Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(Theme.brass)
                            }
                            if canChoose {
                                Spacer(minLength: 0)
                                Button("Eş seç") { session.send(.choosePartner(seat: index)) }
                                    .font(Theme.display(11, weight: .bold))
                                    .foregroundStyle(Theme.coral)
                                    .padding(.horizontal, 8).frame(height: 25)
                                    .background(Theme.coral.opacity(0.12), in: Capsule())
                                    .accessibilityLabel("\(seatName) ile eş ol")
                            }
                            if isBot {
                                Text("BOT")
                                    .font(.system(size: 9, weight: .heavy, design: .rounded)).tracking(0.6)
                                    .foregroundStyle(Theme.muted)
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .overlay(Capsule().strokeBorder(Theme.muted.opacity(0.6), lineWidth: 1))
                                Spacer(minLength: 0)
                                if isHost {
                                    Button { session.send(.removeBot(seat: index)) } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 17)).foregroundStyle(Theme.muted)
                                    }
                                    .accessibilityLabel("\(seatName) botunu kaldır")
                                }
                            } else if isHost, index != lobby.hostSeat {
                                if !canChoose { Spacer(minLength: 0) }
                                Button { kickCandidate = (index, seatName) } label: {
                                    Image(systemName: "person.crop.circle.badge.xmark")
                                        .font(.system(size: 18)).foregroundStyle(Theme.muted)
                                }
                                .accessibilityLabel("\(seatName) oyuncusunu masadan çıkar")
                            }
                        } else {
                            Image(systemName: "person.crop.circle.dashed").font(.system(size: 20)).foregroundStyle(Theme.muted)
                            Text(paired ? "Boş koltuk" : "Boş — arkadaşın bekleniyor")
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.muted)
                            Spacer(minLength: 0)
                            if isHost {
                                Button { session.send(.addBot(seat: index)) } label: {
                                    Label("Bot", systemImage: "plus")
                                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Theme.wood)
                                        .padding(.horizontal, 9).padding(.vertical, 4)
                                        .background(Capsule().fill(Theme.brass))
                                }
                                .accessibilityLabel("Bu koltuğa bot ekle")
                            }
                        }
                    }
                    .frame(height: 26)
                }
                if !paired, isHost, lobby.bots?.contains(true) == true {
                    Text("Arkadaşın katılırsa bir botun yerine oturur.")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 6)
                if isHost {
                    handStepper
                    if missing == 0 {
                        Button { session.send(.start(handCount: handCount)) } label: {
                            Label(paired ? "Eşli oyunu başlat" : "Oyunu başlat", systemImage: "play.fill")
                        }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 46))
                    } else {
                        Label("\(missing) oyuncu bekleniyor", systemImage: "hourglass")
                            .font(Theme.display(14, weight: .bold)).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                    }
                } else {
                    Text(missing == 0 ? "Masa sahibinin oyunu başlatması bekleniyor…"
                                      : "Masa dolunca oyun başlayabilir (\(missing) kişi eksik).")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .woodPanel(cornerRadius: 16)
        .confirmationDialog("\(kickCandidate?.name ?? "Oyuncu") masadan çıkarılsın mı?",
                            isPresented: Binding(get: { kickCandidate != nil }, set: { if !$0 { kickCandidate = nil } }),
                            titleVisibility: .visible) {
            Button("Masadan çıkar", role: .destructive) {
                if let kickCandidate { session.send(.kick(seat: kickCandidate.seat)) }
                kickCandidate = nil
            }
            Button("Vazgeç", role: .cancel) { kickCandidate = nil }
        } message: {
            Text("Bu masaya yeniden katılamaz.")
        }
    }

    /// El sayısı: − / + ile 1'er 1'er (en az 1, en çok 10).
    private var handStepper: some View {
        HStack(spacing: 10) {
            Text("Oyun uzunluğu").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            stepButton("minus", enabled: handCount > TableHands.range.lowerBound) { handCount -= 1 }
            Text("\(handCount) el")
                .font(.system(size: 17, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.brassLight)
                .contentTransition(.numericText())
                .frame(minWidth: 56)
            stepButton("plus", enabled: handCount < TableHands.range.upperBound) { handCount += 1 }
        }
        .animation(.snappy(duration: 0.2), value: handCount)
        .onAppear { handCount = min(max(handCount, TableHands.range.lowerBound), TableHands.range.upperBound) }
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(enabled ? Theme.wood : Theme.muted)
                .frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(enabled ? Theme.brass : Theme.woodPanel))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.woodEdge, lineWidth: enabled ? 0 : 1))
        }
        .disabled(!enabled)
        .accessibilityLabel(icon == "plus" ? "El sayısını artır" : "El sayısını azalt")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased(with: Locale(identifier: "tr")))
            .font(.system(size: 10, weight: .heavy)).tracking(1.4)
            .foregroundStyle(Theme.brass)
    }
}

// MARK: - Parçalar

private struct AdRewardLabel: View {
    let rewarded: RewardedChips
    private let ink = Color(hex: 0x092F38)

    private var detail: String {
        if rewarded.exhausted { return "Günlük reklam hakkın doldu" }
        return "\(Chips.adsPerDay - rewarded.used) hakkın kaldı"
    }

    var body: some View {
        HStack(spacing: 8) {
            if rewarded.isBusy {
                ProgressView().tint(Theme.cream).frame(width: 32, height: 32)
            } else if rewarded.exhausted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 29)).foregroundStyle(Theme.coral)
                    .frame(width: 32, height: 32)
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white).offset(x: 1)
                    .frame(width: 32, height: 32)
                    .background(ink, in: Circle())
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(rewarded.label).font(Theme.display(15))
                if !rewarded.isBusy {
                    Text(detail).font(Theme.display(11, weight: .bold))
                        .foregroundStyle(rewarded.exhausted ? Theme.muted : ink.opacity(0.85))
                }
            }
            .lineLimit(1).minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !rewarded.exhausted && !rewarded.isBusy {
                HStack(spacing: 4) {
                    ChipIcon(size: 19)
                    Text("+\(Chips.adReward)").font(Theme.display(17).monospacedDigit())
                    Text("çip").font(Theme.display(12, weight: .bold))
                }
                .foregroundStyle(Theme.brassLight)
                .padding(.horizontal, 9)
                .frame(height: 32)
                .background(ink, in: Capsule())
                .fixedSize()
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 48)
        .foregroundStyle(rewarded.exhausted || rewarded.isBusy ? Theme.cream : ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(rewarded.label))
        .accessibilityValue(Text(accessibleValue))
    }

    private var accessibleValue: String {
        if rewarded.isBusy { return "" }
        if rewarded.exhausted { return detail }
        let reward = RewardedChips.demo ? "Deneme ödülü, gerçek bakiyen değişmez" : "\(Chips.adReward) çip kazan"
        return "\(reward). Bugün \(detail)."
    }
}

private struct AdRewardStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let colors = enabled ? [Color(hex: 0x91F9D1), Color(hex: 0x3ED6CE)] : [Theme.woodPanel, Theme.wood]
        configuration.label
            .background {
                shape.fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: enabled ? Color(hex: 0x147875) : .clear, radius: 0, y: configuration.isPressed ? 0 : 3)
            }
            .overlay(shape.strokeBorder(enabled ? .white.opacity(0.55) : Theme.woodEdge, lineWidth: 1))
            .contentShape(shape)
            .brightness(configuration.isPressed ? -0.07 : 0)
            .offset(y: configuration.isPressed && !reduceMotion ? 2 : 0)
    }
}

/// Mağaza kartındaki çip yığınları: `size` 0 en küçük paket; büyüdükçe sütun ve yükseklik artar.
private struct ChipPile: View {
    let size: Int

    private var columns: [Int] {
        [[3], [3, 4], [3, 5, 4], [4, 6, 5, 3]][min(max(size, 0), 3)]
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: -10) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, height in
                ZStack(alignment: .bottom) {
                    ForEach(0..<height, id: \.self) { level in
                        ChipIcon(size: 30)
                            .scaleEffect(x: 1, y: 0.55)
                            .offset(y: -CGFloat(level) * 6)
                    }
                }
                .frame(width: 30, height: 30 * 0.55 + CGFloat(height - 1) * 6, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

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

/// Hızlı maç sırasında: kaç oyuncunun hazır olduğu, botların ne zaman oturacağı ve vazgeç düğmesi.
private struct MatchingPanel: View {
    let players: Int
    let botsAt: Date?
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
                Text("\(players) / 4 oyuncu hazır")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                    .monospacedDigit()
                if let botsAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let left = max(0, Int(botsAt.timeIntervalSince(context.date).rounded(.up)))
                        Text(left > 0 ? "\(left) sn sonra eksik koltuklara bot oturur" : "Masa kuruluyor…")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.cream)
                            .monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                    }
                    Text(players > 1 ? "Ödül ve reyting için en az iki oyuncu hamle yapmalı. Bot hamleleri sayılmaz."
                                     : "Tek kişilik alıştırmada çip ve reyting değişmez")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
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

/// Bir sonraki günlük hediyeye kalan süre. Hediye Türkiye saatiyle gece yarısı yenilenir;
/// süre dolunca `onReady` çağrılır (profil tazelenir, düğme görünür).
private struct DailyCountdown: View {
    var onReady: () -> Void
    @State private var target = DailyCountdown.nextReset()
    @State private var fired = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(target.timeIntervalSince(context.date).rounded(.up)))
            HStack(spacing: 6) {
                Image(systemName: "gift.fill").font(.system(size: 12))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Sonraki hediye")
                        .font(.system(size: 10, weight: .semibold))
                    Text(Self.format(left))
                        .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.brassLight)
                }
            }
            .foregroundStyle(Theme.muted)
            .onChange(of: left == 0) { _, done in
                guard done, !fired else { return }
                fired = true
                onReady()
            }
        }
    }

    private static func format(_ seconds: Int) -> String {
        String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    static func nextReset(now: Date = .now) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0),
                                 matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }
}

private extension ShopKind {
    var title: String {
        switch self {
        case .rack: "Istakalar"
        case .table: "Masalar"
        case .tiles: "Taşlar"
        }
    }

    var icon: String {
        switch self {
        case .rack: "rectangle.split.3x1.fill"
        case .table: "square.fill"
        case .tiles: "square.stack.fill"
        }
    }
}

private extension Unlock {
    /// Kartta görünen koşul.
    var goal: String {
        switch self {
        case let .rating(target): "\(target.formatted()) reytingde açılır"
        case let .wins(target): "\(target) galibiyette açılır"
        }
    }

    func progress(_ profile: PlayerProfile) -> String {
        switch self {
        case .rating: "Şu an \(profile.rating.formatted())"
        case let .wins(target): "\(min(profile.wins, target)) / \(target)"
        }
    }
}
