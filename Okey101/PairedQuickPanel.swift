import SwiftUI

/// Arkadaşın onayı ve rakip araması ayrı aşamalar. Geri sayım onaydan sonra başlar.
struct PairedQuickPanel: View {
    let account: Account
    let session: OnlineSession
    let onClose: () -> Void
    let onFriends: () -> Void
    @State private var choosingFriend = false
    @State private var refreshed = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.64).ignoresSafeArea()
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "person.2.fill").foregroundStyle(Theme.brass)
                    Text("Eşli hızlı maç").font(Theme.display(21))
                    Spacer()
                    if session.pairSearch == nil {
                        Button(action: onClose) {
                            Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                                .frame(width: 44, height: 44)
                                .background(.white.opacity(0.08), in: Circle())
                        }
                        .accessibilityLabel("Kapat")
                    } else {
                        Text("2’ye 2").font(Theme.display(14)).foregroundStyle(Theme.brassLight)
                    }
                }
                Divider().overlay(Theme.woodEdge)
                if let search = session.pairSearch {
                    searchStatus(search)
                    Button("Vazgeç", action: onClose)
                        .buttonStyle(KahvehaneButtonStyle(height: 44))
                        .frame(width: 170)
                } else if choosingFriend {
                    friends
                } else {
                    options
                }
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.cream)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 518)
            .background(Theme.woodPanel, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.woodEdge))
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.isModal)
        }
        .buttonStyle(.plain)
        .accessibilityAction(.escape, onClose)
    }

    private var options: some View {
        VStack(spacing: 10) {
            Text("\(Chips.quickHands) el · Ücretsiz").foregroundStyle(Theme.brassLight)
            HStack(spacing: 12) {
                choice("Rastgele eş bul", symbol: "shuffle", hint: "Eşini ve rakiplerini bulalım.",
                       primary: true) { session.quickPaired() }
                choice("Arkadaşla oyna", symbol: "person.2.badge.plus", hint: "Eşini seç, rakipleri bulalım.",
                       primary: false) { choosingFriend = true }
            }
            Text("Ödül için iki takımda da en az bir gerçek oyuncu hamle yapmalı.")
                .foregroundStyle(Theme.muted).font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)
        }
    }

    private func choice(_ title: String, symbol: String, hint: String, primary: Bool,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 25, weight: .bold))
                Text(title).font(Theme.display(17))
                Text(hint).font(.system(size: 12, weight: .medium)).opacity(0.85)
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(KahvehaneButtonStyle(kind: primary ? .brass : .wood, height: 104))
    }

    private var friends: some View {
        VStack(spacing: 8) {
            HStack {
                Button { choosingFriend = false } label: {
                    Label("Geri", systemImage: "chevron.left").foregroundStyle(Theme.brassLight)
                        .frame(height: 32)
                }
                Spacer()
                Text("Eşini davet et").font(Theme.display(16))
                Spacer()
                Button { Task { await refresh() } } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 48, height: 32)
                }
                .accessibilityLabel("Arkadaşları yenile")
            }
            if let list = account.friends {
                if list.friends.isEmpty {
                    Text("Önce arkadaş koduyla bir arkadaş ekle.").foregroundStyle(Theme.muted)
                    Button("Arkadaşlara git", action: onFriends)
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 44))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(list.friends) { friend in
                                HStack(spacing: 12) {
                                    Avatar(name: friend.name, size: 30, style: friend.avatar, rating: friend.rating)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(friend.name).font(Theme.display(15)).lineLimit(1)
                                        Text(friend.online ? "Çevrimiçi" : "Çevrimdışı")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(friend.online ? Color(hex: 0x88E3C1) : Theme.muted)
                                    }
                                    Spacer()
                                    Button("Davet et") { session.invitePaired(friend) }
                                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 44))
                                        .frame(width: 102)
                                        .accessibilityLabel("\(friend.name) adlı arkadaşını eş olarak davet et")
                                }
                                .padding(.leading, 9).padding(.trailing, 3).padding(.vertical, 3)
                                .background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                    .frame(minHeight: 106, idealHeight: 162, maxHeight: 162)
                    Text("Davet 2 dakika geçerli. Kabul edilince birlikte rakip ararsınız.")
                        .foregroundStyle(Theme.muted).font(.system(size: 12, weight: .medium))
                }
            } else if refreshed {
                Text("Arkadaş listesi alınamadı. Tekrar dene.").foregroundStyle(Theme.muted)
            } else {
                ProgressView().tint(Theme.brass)
            }
        }
        .task { await refresh() }
    }

    private func refresh() async {
        await account.refreshFriends()
        refreshed = true
    }

    @ViewBuilder
    private func searchStatus(_ search: OnlineSession.PairSearch) -> some View {
        switch search {
        case .connecting:
            ProgressView().tint(Theme.brass)
            Text("Sunucuya bağlanılıyor…")
        case let .invitation(name, expires):
            Image(systemName: "paperplane.fill").font(.system(size: 27)).foregroundStyle(Theme.brass)
            Text("\(name) için davet gönderildi").font(Theme.display(18)).lineLimit(1).minimumScaleFactor(0.75)
            Text("Arkadaşın kabul edince rakip arayacağız.").foregroundStyle(Theme.muted)
            countdown(expires, invitation: true)
        case let .searching(players, partner, botsAt):
            Text(partner == nil ? "Eş ve rakipler aranıyor" : "Rakipler aranıyor")
                .font(Theme.display(19)).foregroundStyle(Theme.brassLight)
            HStack(spacing: 18) {
                if let partner {
                    Label("Sen ve \(partner)", systemImage: "person.2.fill")
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Theme.brass.opacity(0.14), in: Capsule())
                    Image(systemName: "arrow.left.arrow.right").foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                    seats(ready: players - 2, total: 2)
                } else {
                    seats(ready: players, total: 4)
                }
            }
            Text("\(players) / 4 oyuncu hazır").foregroundStyle(Theme.muted)
            countdown(botsAt, invitation: false)
            Text("Ödül için her takımdan en az bir gerçek oyuncu hamle yapmalı.")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
    }

    private func seats(ready: Int, total: Int) -> some View {
        HStack(spacing: 10) {
            ForEach(0..<total, id: \.self) { i in
                Image(systemName: i < ready ? "person.fill" : "person")
                    .foregroundStyle(i < ready ? Theme.brass : Theme.muted)
                    .symbolEffect(.pulse, isActive: i == ready)
            }
        }
        .font(.system(size: 22, weight: .semibold))
        .accessibilityHidden(true)
    }

    private func countdown(_ date: Date, invitation: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(date.timeIntervalSince(context.date).rounded(.up)))
            Text(invitation ? "Yanıt bekleniyor · \(left) sn"
                            : left > 0 ? "\(left) sn sonra boş koltuklara bot oturur" : "Masa kuruluyor…")
                .monospacedDigit().foregroundStyle(Theme.brassLight)
        }
    }
}

struct QuickInviteBanner: View {
    let invite: QuickInvite
    let onJoin: () -> Void
    let onDecline: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Avatar(name: invite.from, size: 34, style: invite.avatar)
            VStack(alignment: .leading, spacing: 2) {
                Text("Eşli hızlı maç").font(Theme.display(15)).foregroundStyle(Theme.brassLight)
                Text("\(invite.from) seni takımına çağırıyor").font(.system(size: 13, weight: .semibold))
                    .lineLimit(2).minimumScaleFactor(0.8)
            }
            Spacer()
            Button("Reddet", action: onDecline)
                .buttonStyle(KahvehaneButtonStyle(height: 44)).frame(width: 80)
            Button("Kabul et", action: onJoin)
                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 44)).frame(width: 94)
        }
        .padding(10)
        .background(Theme.woodPanel, in: RoundedRectangle(cornerRadius: 14))
        .woodPanel(cornerRadius: 14, highlighted: true)
    }
}
