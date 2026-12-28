import SwiftUI

// Çevrimiçi bölümün arkadaş ve sıralama ekranları.

/// Arkadaşlar: kendi kodun, kodla ekleme, gelen istekler ve arkadaş listesi.
struct FriendsPage: View {
    let account: Account
    /// Mesajlaşmayı aç.
    let onChat: (FriendInfo) -> Void
    @State private var codeDraft = ""
    @State private var added = false
    /// İlk yükleme denendi mi (sunucuya ulaşılamazsa uyarı göstermek için).
    @State private var attempted = false
    /// Açık panel: eylemler, çıkarma ya da engelleme onayı.
    @State private var sheet: FriendSheet?

    private enum FriendSheet {
        case actions(FriendInfo)
        case remove(FriendInfo)
        case block(FriendInfo)
    }
    @FocusState private var editsCode: Bool

    var body: some View {
        let friends = account.friends
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Arkadaş kodun").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
                    HStack {
                        if let code = friends?.code {
                            Text(code)
                                .font(.system(size: 30, weight: .heavy, design: .rounded)).tracking(5)
                                .foregroundStyle(Theme.brassLight)
                                .textSelection(.enabled)
                        } else if attempted {
                            Text("Kod yüklenemedi; sunucuya ulaşılamıyor olabilir.")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xF08A7E))
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            ProgressView().tint(Theme.brass).frame(height: 36)
                        }
                        Spacer()
                        if let code = friends?.code {
                            ShareLink(item: "Okey Kastet'te beni arkadaş olarak ekle! Kodum: \(code)") {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.brass)
                                    .frame(width: 36, height: 34)
                                    .woodPanel(cornerRadius: 10)
                            }
                            .accessibilityLabel("Kodu paylaş")
                        }
                    }
                }
                HStack(spacing: 8) {
                    TextField("", text: $codeDraft, prompt: Text("ARKADAŞ KODU").foregroundStyle(Theme.muted.opacity(0.5)))
                        .font(.system(size: 17, weight: .heavy, design: .rounded)).tracking(3)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($editsCode)
                        .onChange(of: codeDraft) {
                            codeDraft = String(codeDraft.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                            added = false
                        }
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.25)))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodEdge, lineWidth: 1))
                    Button(added ? "Gönderildi" : "Ekle") {
                        Task {
                            if await account.addFriend(code: codeDraft) {
                                added = true
                                codeDraft = ""
                                editsCode = false
                            }
                        }
                    }
                    .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 40))
                    .frame(width: 96)
                    .disabled(codeDraft.count != 6)
                    .opacity(codeDraft.count == 6 || added ? 1 : 0.55)
                }
                if let incoming = friends?.incoming, !incoming.isEmpty {
                    Text("Arkadaşlık istekleri").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
                    ForEach(incoming) { person in
                        HStack(spacing: 8) {
                            Avatar(name: person.name, size: 26, style: person.avatar, rating: person.rating)
                            Text(person.name).font(.system(size: 14, weight: .bold, design: .rounded)).lineLimit(1)
                            Spacer()
                            iconButton("checkmark", brass: true) { Task { await account.acceptFriend(person.id) } }
                                .accessibilityLabel("Kabul et")
                            iconButton("xmark") { Task { await account.removeFriend(person.id) } }
                                .accessibilityLabel("Reddet")
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 290)
            .frame(maxHeight: .infinity, alignment: .top)
            .woodPanel(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                Text("Arkadaşların").font(Theme.display(18)).foregroundStyle(Theme.cream)
                if let friends, friends.friends.isEmpty, friends.outgoing.isEmpty {
                    Text("Henüz arkadaşın yok. Kodunu paylaş ya da arkadaşının kodunu gir.")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                        .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(friends?.friends ?? []) { person in friendRow(person) }
                            ForEach(friends?.outgoing ?? []) { person in pendingRow(person) }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .woodPanel(cornerRadius: 16)
        }
        .disabled(account.isBusy)
        .overlay {
            if let sheet {
                Group {
                    switch sheet {
                    case let .actions(person): actionsPanel(person)
                    case let .remove(person): removeConfirm(person)
                    case let .block(person): blockConfirm(person)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .task {
            await account.refreshFriends()
            attempted = true
        }
    }

    private func friendRow(_ person: FriendInfo) -> some View {
        HStack(spacing: 10) {
            Avatar(name: person.name, size: 32, style: person.avatar, rating: person.rating)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(person.online ? Color(hex: 0x5FD17A) : Theme.muted.opacity(0.5))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Theme.wood, lineWidth: 2))
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(person.name).font(.system(size: 14, weight: .bold, design: .rounded))
                Text(person.online ? "Çevrimiçi" : "Çevrimdışı")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(person.online ? Color(hex: 0x5FD17A) : Theme.muted)
            }
            Spacer()
            Label("\(person.rating)", systemImage: "chart.line.uptrend.xyaxis")
                .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.brass)
            Button { onChat(person) } label: {
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.brass)
                    .frame(width: 32, height: 30)
                    .overlay(alignment: .topTrailing) {
                        if let count = account.friends?.unread[person.id], count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(minWidth: 17, minHeight: 17)
                                .background(Circle().fill(Color(hex: 0xC0392B)))
                                .offset(x: 3, y: -3)
                        }
                    }
            }
            .accessibilityLabel("Mesaj gönder")
            Button {
                withAnimation(.snappy(duration: 0.2)) { sheet = .actions(person) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 30, height: 30)
            }
            .accessibilityLabel("Diğer")
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.2)))
    }

    private func close() {
        withAnimation(.snappy(duration: 0.2)) { sheet = nil }
    }

    /// Eylemler: mesaj, arkadaşlıktan çıkar, engelle.
    private func actionsPanel(_ person: FriendInfo) -> some View {
        panel {
            HStack(spacing: 10) {
                Avatar(name: person.name, size: 40, style: person.avatar, rating: person.rating)
                VStack(alignment: .leading, spacing: 1) {
                    Text(person.name).font(Theme.display(19)).foregroundStyle(Theme.brassLight)
                    Text("\(person.rating) reyting · \(person.wins) galibiyet")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                Spacer()
            }
            Button {
                close()
                onChat(person)
            } label: {
                Label("Mesaj gönder", systemImage: "bubble.left.fill")
            }
            .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 42))
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy(duration: 0.2)) { sheet = .remove(person) }
                } label: {
                    Label("Arkadaşlıktan çıkar", systemImage: "person.fill.xmark")
                }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
                Button {
                    withAnimation(.snappy(duration: 0.2)) { sheet = .block(person) }
                } label: {
                    Label("Engelle", systemImage: "hand.raised.fill")
                }
                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
            }
        }
    }

    private func removeConfirm(_ person: FriendInfo) -> some View {
        confirm(person, title: "\(person.name) arkadaşlarından çıkarılsın mı?",
                detail: "Yeniden eklemek için kodunu girmen gerekir.", action: "Çıkar") {
            Task { await account.removeFriend(person.id) }
        }
    }

    private func blockConfirm(_ person: FriendInfo) -> some View {
        confirm(person, title: "\(person.name) engellensin mi?",
                detail: "Arkadaşlığınız biter; sana mesaj gönderemez ve seni yeniden ekleyemez.", action: "Engelle") {
            Task { _ = await account.block(person.id) }
        }
    }

    /// Oyun görünümünde onay paneli.
    private func confirm(_ person: FriendInfo, title: String, detail: String, action: String,
                         perform: @escaping () -> Void) -> some View {
        panel {
            Avatar(name: person.name, size: 48, style: person.avatar, rating: person.rating)
            Text(title)
                .font(Theme.display(18)).foregroundStyle(Theme.brassLight)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Vazgeç", action: close)
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                DangerButton(title: action) {
                    close()
                    perform()
                }
            }
        }
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.55)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .onTapGesture(perform: close)
            VStack(spacing: 14, content: content)
                .padding(20)
                .frame(width: 380)
                .woodPanel(cornerRadius: 18)
        }
    }

    private func pendingRow(_ person: FriendInfo) -> some View {
        HStack(spacing: 10) {
            Avatar(name: person.name, size: 32, style: person.avatar, rating: person.rating).opacity(0.6)
            VStack(alignment: .leading, spacing: 1) {
                Text(person.name).font(.system(size: 14, weight: .bold, design: .rounded))
                Text("İstek gönderildi").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            Spacer()
            iconButton("xmark") { Task { await account.removeFriend(person.id) } }
                .accessibilityLabel("İsteği geri çek")
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.12)))
    }

    private func iconButton(_ icon: String, brass: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(brass ? Theme.wood : Theme.cream)
                .frame(width: 32, height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(brass ? Theme.brass : Theme.woodPanel))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.woodEdge, lineWidth: brass ? 0 : 1))
        }
    }
}

/// Sıralama: genel (ilk 50 ve senin sıran) ya da arkadaşlarınla.
struct RankingPage: View {
    let account: Account
    @State private var friendsOnly = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                tab("Genel", icon: "globe", selected: !friendsOnly) { friendsOnly = false }
                tab("Arkadaşlar", icon: "person.2.fill", selected: friendsOnly) { friendsOnly = true }
                Spacer()
                Text("Hızlı maç reytingi").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            if rows.isEmpty {
                Text(friendsOnly ? "Arkadaş ekleyince burada aranızdaki sıralama görünür."
                                 : "Henüz kimse hızlı maç oynamadı.")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(rows) { row in rankRow(row) }
                    }
                }
                // Genelde ilk 50'de değilsen sıran altta sabit durur.
                if !friendsOnly, let me = account.leaderboard?.me, !rows.contains(where: { $0.id == me.id }) {
                    rankRow(me)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .woodPanel(cornerRadius: 16)
        .task {
            await account.loadLeaderboard()
            await account.refreshFriends()
        }
    }

    private var myID: String? { account.profile?.id }

    private var rows: [LeaderRow] {
        guard friendsOnly else { return account.leaderboard?.top ?? [] }
        guard let profile = account.profile else { return [] }
        var people = (account.friends?.friends ?? []).map {
            LeaderRow(rank: 0, id: $0.id, name: $0.name, avatar: $0.avatar, rating: $0.rating, games: $0.games, wins: $0.wins)
        }
        if people.isEmpty { return [] }
        people.append(LeaderRow(rank: 0, id: profile.id ?? "", name: profile.name, avatar: profile.avatar,
                                rating: profile.rating, games: profile.games, wins: profile.wins))
        people.sort { $0.rating > $1.rating }
        for index in people.indices {
            people[index].rank = index > 0 && people[index].rating == people[index - 1].rating
                ? people[index - 1].rank : index + 1
        }
        return people
    }

    private func rankRow(_ row: LeaderRow) -> some View {
        let isMe = row.id == myID
        let medal: Color? = [1: Color(hex: 0xE2C27A), 2: Color(hex: 0xC9CDD2), 3: Color(hex: 0xC98B5A)][row.rank]
        return HStack(spacing: 10) {
            Text("\(row.rank)")
                .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(medal != nil ? Theme.wood : Theme.muted)
                .frame(width: 30, height: 26)
                .background(Circle().fill(medal ?? .clear))
            Avatar(name: row.name, size: 28, style: row.avatar, rating: row.rating)
            Text(isMe ? "\(row.name) (sen)" : row.name)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)
            Spacer()
            Text("\(row.wins) galibiyet · \(row.games) oyun")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.muted)
            Text("\(row.rating)")
                .font(.system(size: 16, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.brassLight)
                .frame(width: 56, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10).fill(isMe ? Theme.brass.opacity(0.18) : .black.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isMe ? Theme.brass : .clear, lineWidth: 1.5))
    }

    private func tab(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy(duration: 0.2), action) } label: {
            Label(title, systemImage: icon)
        }
        .buttonStyle(KahvehaneButtonStyle(kind: selected ? .brass : .wood, height: 34))
        .frame(width: 130)
    }
}

/// Bir arkadaşın masaya çağrısı.
struct InviteBanner: View {
    let invite: TableInvite
    let onJoin: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Avatar(name: invite.from, size: 30, style: invite.avatar)
            Text(invite.asPartner == true
                 ? "**\(invite.from)** seni eş olarak çağırıyor"
                 : "**\(invite.from)** seni masasına çağırıyor")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
            Spacer()
            Button("Katıl", action: onJoin)
                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 34))
                .frame(width: 90)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.muted)
                    .frame(width: 30, height: 30)
            }
            .accessibilityLabel("Kapat")
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .woodPanel(cornerRadius: 14, highlighted: true)
    }
}

/// Bekleme odasında çevrimiçi arkadaşları masaya çağırma.
struct InviteFriendsList: View {
    let account: Account
    let code: String
    let canInvitePartner: Bool
    @State private var invited: Set<String> = []
    @State private var candidate: FriendInfo?

    private func invite(_ person: FriendInfo, asPartner: Bool) {
        Task {
            guard invited.insert(person.id).inserted else { return }
            if await account.inviteFriend(person.id, code: code, asPartner: asPartner) {
                try? await Task.sleep(for: .seconds(120))
            }
            invited.remove(person.id)
        }
    }

    var body: some View {
        let online = (account.friends?.friends ?? []).filter(\.online)
        if !online.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Çevrimiçi arkadaşların").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(online) { person in
                            inviteRow(person)
                        }
                    }
                }
                .frame(maxHeight: 110)
            }
            .frame(maxWidth: 270)
            .confirmationDialog("Davet", isPresented: Binding(get: { candidate != nil },
                                set: { if !$0 { candidate = nil } }), presenting: candidate) { person in
                Button("Eş olarak çağır") { invite(person, asPartner: true) }
                    .disabled(!canInvitePartner)
                Button("Masaya çağır") { invite(person, asPartner: false) }
                Button("Vazgeç", role: .cancel) {}
            } message: { person in
                Text("\(person.name) eş davetini kabul ederse karşına oturur.")
            }
        }
    }

    private func inviteRow(_ person: FriendInfo) -> some View {
        let sent = invited.contains(person.id)
        return HStack(spacing: 8) {
            Avatar(name: person.name, size: 24, style: person.avatar, rating: person.rating)
            Text(person.name).font(.system(size: 13, weight: .bold, design: .rounded)).lineLimit(1)
            Spacer()
            Button(sent ? "Çağrıldı" : "Çağır") {
                if canInvitePartner { candidate = person }
                else { invite(person, asPartner: false) }
            }
            .buttonStyle(KahvehaneButtonStyle(kind: sent ? .wood : .brass, height: 30))
            .frame(width: 84)
            .disabled(sent)
        }
    }
}

/// Kırmızı, geri alınamaz işlem düğmesi.
struct DangerButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0xB0412F)))
        }
    }
}

/// Mesajlar: arkadaşlarla yazışmalar, en yenisi üstte.
struct MessagesPage: View {
    let account: Account
    let onChat: (FriendInfo) -> Void
    let onFriends: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let conversations = account.conversations {
                if conversations.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.system(size: 28)).foregroundStyle(Theme.brass.opacity(0.6))
                        Text("Henüz mesajın yok.").font(Theme.display(17)).foregroundStyle(Theme.cream)
                        Text("Arkadaşlarından birine yaz; yazışmaların burada görünür.")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                        Button(action: onFriends) { Label("Arkadaşlara git", systemImage: "person.2.fill") }
                            .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 38))
                            .frame(width: 200)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(conversations) { conversation in
                                Button { onChat(conversation.friend) } label: { row(conversation) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
            } else {
                ProgressView().tint(Theme.brass).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .woodPanel(cornerRadius: 16)
        .task {
            while !Task.isCancelled {
                await account.loadConversations()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func row(_ conversation: Conversation) -> some View {
        let friend = conversation.friend
        let mine = conversation.last.from != friend.id
        let unread = conversation.unread > 0
        return HStack(spacing: 12) {
            Avatar(name: friend.name, size: 38, style: friend.avatar, rating: friend.rating)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(friend.online ? Color(hex: 0x5FD17A) : Theme.muted.opacity(0.5))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Theme.wood, lineWidth: 2))
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(friend.name)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.cream)
                Text((mine ? "Sen: " : "") + conversation.last.text)
                    .font(.system(size: 12, weight: unread ? .bold : .medium))
                    .foregroundStyle(unread ? Theme.cream : Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(Self.time(conversation.last.sentAt))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(unread ? Theme.brass : Theme.muted)
                if unread {
                    Text("\(conversation.unread)")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Circle().fill(Color(hex: 0xC0392B)))
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(unread ? Theme.brass.opacity(0.12) : .black.opacity(0.18)))
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }

    /// Bugünse saat, dünse "Dün", daha eskiyse gün ve ay.
    private static func time(_ seconds: Double) -> String {
        let date = Date(timeIntervalSince1970: seconds)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return date.formatted(.dateTime.hour().minute()) }
        if calendar.isDateInYesterday(date) { return "Dün" }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}
