import SwiftUI

/// Arkadaşla yazışma. Açıkken 3 saniyede bir yeni mesajlar alınır.
/// Şikayet ve engelleme buradan da yapılır (Apple kullanıcı içeriği kuralı).
struct ChatView: View {
    let account: Account
    let friend: FriendInfo
    let onClose: () -> Void

    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var loaded = false
    @State private var sending = false
    @State private var panel: Panel?
    @State private var notice: String?
    @FocusState private var typing: Bool

    private enum Panel {
        case options, report, block
    }

    private static let reasons = ["Küfür / hakaret", "Taciz ya da tehdit", "Spam", "Uygunsuz ad", "Diğer"]

    var body: some View {
        ZStack(alignment: .trailing) {
            Color.black.opacity(0.35).ignoresSafeArea()
                .onTapGesture(perform: close)
            // Sağda yüzen, kompakt sohbet kartı.
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 12).padding(.vertical, 10)
                Rectangle().fill(Theme.woodEdge.opacity(0.35)).frame(height: 1)
                messageList
                inputBar
                    .padding(10)
            }
            .frame(width: 400)
            .frame(maxHeight: 330)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(LinearGradient(colors: [Theme.woodPanel, Theme.wood],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.woodEdge.opacity(0.6), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
            .padding(.trailing, 28)
            .transition(.move(edge: .trailing).combined(with: .opacity))

            if let panel {
                panelView(panel).transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .foregroundStyle(Theme.cream)
        .task {
            while !Task.isCancelled {
                await poll()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    // MARK: - Parçalar

    private var header: some View {
        HStack(spacing: 10) {
            Avatar(name: friend.name, size: 30, style: friend.avatar, rating: friend.rating)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(friend.online ? Color(hex: 0x5FD17A) : Theme.muted.opacity(0.5))
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Theme.woodPanel, lineWidth: 2))
                }
            VStack(alignment: .leading, spacing: 0) {
                Text(friend.name).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Theme.cream)
                Text(notice ?? (friend.online ? "Çevrimiçi" : "Çevrimdışı"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(notice != nil ? Theme.brass : friend.online ? Color(hex: 0x5FD17A) : Theme.muted)
            }
            Spacer()
            headerButton("ellipsis", label: "Şikayet et ya da engelle") { show(.options) }
            headerButton("xmark", label: "Kapat", action: close)
        }
    }

    private func headerButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.muted)
                .frame(width: 28, height: 28)
                .background(Circle().fill(.white.opacity(0.08)))
        }
        .accessibilityLabel(label)
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if loaded && messages.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.system(size: 22)).foregroundStyle(Theme.brass.opacity(0.6))
                            Text("İlk mesajı sen yaz.")
                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                        }
                        .padding(.top, 36)
                    }
                    ForEach(messages.indices, id: \.self) { index in
                        bubble(index).id(messages[index].id)
                    }
                }
                .padding(.vertical, 8)
            }
            .frame(maxHeight: .infinity)
            .onChange(of: messages.last?.id) {
                if let last = messages.last?.id {
                    withAnimation(.snappy) { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .onChange(of: typing) {
                if typing, let last = messages.last?.id { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
    }

    /// Aynı kişinin art arda mesajları birbirine yakın durur; saat yalnızca grubun sonunda.
    private func bubble(_ index: Int) -> some View {
        let message = messages[index]
        let mine = message.from == account.profile?.id
        let next = index + 1 < messages.count ? messages[index + 1] : nil
        let lastOfGroup = next?.from != message.from || (next.map { $0.sentAt - message.sentAt > 300 } ?? true)
        let previous = index > 0 ? messages[index - 1] : nil
        let firstOfGroup = previous?.from != message.from
        return VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
            Text(message.text)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(mine ? Theme.wood : Theme.cream)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 16, bottomLeadingRadius: !mine && lastOfGroup ? 4 : 16,
                        bottomTrailingRadius: mine && lastOfGroup ? 4 : 16, topTrailingRadius: 16)
                    .fill(mine ? AnyShapeStyle(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom],
                                                              startPoint: .top, endPoint: .bottom))
                               : AnyShapeStyle(Color.white.opacity(0.1)))
                )
            if lastOfGroup {
                Text(Date(timeIntervalSince1970: message.sentAt), format: .dateTime.hour().minute())
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.muted.opacity(0.7))
                    .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: 280, alignment: mine ? .trailing : .leading)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .padding(.horizontal, 10)
        .padding(.top, firstOfGroup ? 6 : 0)
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("", text: $draft, prompt: Text("Mesaj yaz…").foregroundStyle(Theme.muted.opacity(0.6)))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)
                .onChange(of: draft) { if draft.count > Chat.maxLength { draft = String(draft.prefix(Chat.maxLength)) } }
                .padding(.horizontal, 14).frame(height: 36)
                .background(Capsule().fill(.black.opacity(0.28)))
                .overlay(Capsule().strokeBorder(typing ? Theme.brass.opacity(0.7) : Theme.woodEdge.opacity(0.5), lineWidth: 1))
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.wood)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom],
                                                             startPoint: .top, endPoint: .bottom)))
            }
            .accessibilityLabel("Gönder")
            .disabled(blank || sending)
            .opacity(blank ? 0.4 : 1)
            .animation(.snappy(duration: 0.15), value: blank)
        }
    }

    private var blank: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: - Paneller

    @ViewBuilder private func panelView(_ panel: Panel) -> some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { show(nil) }
            VStack(spacing: 12) {
                switch panel {
                case .options:
                    Text(friend.name).font(Theme.display(19)).foregroundStyle(Theme.brassLight)
                    Button { show(.report) } label: { Label("Şikayet et", systemImage: "exclamationmark.bubble.fill") }
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                    Button { show(.block) } label: { Label("Engelle", systemImage: "hand.raised.fill") }
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                    Button("Vazgeç") { show(nil) }
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 36))
                case .report:
                    Text("Neden şikayet ediyorsun?").font(Theme.display(18)).foregroundStyle(Theme.brassLight)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(Self.reasons, id: \.self) { reason in
                            Button(reason) { Task { await report(reason) } }
                                .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 38))
                        }
                    }
                    Text("Şikayetler incelenir; gerekirse hesap kapatılır.")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                case .block:
                    Avatar(name: friend.name, size: 44, style: friend.avatar, rating: friend.rating)
                    Text("\(friend.name) engellensin mi?").font(Theme.display(18)).foregroundStyle(Theme.brassLight)
                    Text("Arkadaşlığınız biter; sana mesaj gönderemez ve seni yeniden ekleyemez.")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        Button("Vazgeç") { show(nil) }
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 42))
                        DangerButton(title: "Engelle") {
                            Task {
                                if await account.block(friend.id) { close() }
                            }
                        }
                    }
                }
            }
            .padding(18)
            .frame(width: 340)
            .woodPanel(cornerRadius: 18)
        }
    }

    // MARK: - İşler

    private func show(_ next: Panel?) {
        withAnimation(.snappy(duration: 0.2)) { panel = next }
    }

    private func close() {
        typing = false
        onClose()
    }

    private func poll() async {
        let fresh = await account.messages(with: friend.id, after: messages.last?.sentAt)
        loaded = true
        guard let fresh, !fresh.isEmpty else { return }
        let known = Set(messages.map(\.id))
        messages += fresh.filter { !known.contains($0.id) }
        // Okunanlar okundu sayıldı: rozetler tazelensin.
        await account.refreshFriends()
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        Task {
            if let sent = await account.send(text, to: friend.id) {
                if !messages.contains(where: { $0.id == sent.id }) { messages.append(sent) }
                draft = ""
            }
            sending = false
        }
    }

    private func report(_ reason: String) async {
        let lastTheirs = messages.last { $0.from == friend.id }?.id
        if await account.report(friend.id, messageID: lastTheirs, reason: reason) {
            notice = "Şikayetin alındı"
            show(.block)
        }
    }
}
