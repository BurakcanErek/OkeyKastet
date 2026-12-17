import SwiftUI

/// Masa sohbeti: sağdan kayan kart. Yazılar sunucuda küfür süzgecinden geçer; masadaki bir oyuncu
/// susturulabilir ya da şikayet edilebilir (Apple kullanıcı içeriği kuralı). Hazır tepkiler de akışta görünür.
struct TableChatView: View {
    let model: GameModel
    let account: Account?
    let onClose: () -> Void

    @State private var draft = ""
    @State private var panel: Panel?
    @State private var notice: String?
    @FocusState private var typing: Bool
    @State private var keyboard = KeyboardInset()

    private enum Panel: Equatable {
        case players
        case report(seat: Int)
    }

    private static let reasons = ["Küfür / hakaret", "Taciz ya da tehdit", "Spam", "Uygunsuz ad", "Diğer"]

    var body: some View {
        GeometryReader { geo in
            // Klavye açıkken kart onun üstünde kalan alana sığar.
            let bottom = keyboard.height > 0 ? keyboard.height + 6 : 0
            let room = geo.size.height - bottom - 10
            // iPhone yatayda klavye ekranın çoğunu kaplar: başlık gizlenir, son mesajlar görünür kalır.
            card(maxHeight: min(330, room), compact: room < 200)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: keyboard.height > 0 ? .bottomTrailing : .trailing)
                .padding(.bottom, bottom)
                .padding(.top, 4)
        }
        .background {
            Color.black.opacity(0.25).ignoresSafeArea()
                .onTapGesture(perform: close)
        }
        .foregroundStyle(Theme.cream)
        .animation(.snappy(duration: 0.2), value: panel)
    }

    private func card(maxHeight: CGFloat, compact: Bool) -> some View {
        ZStack(alignment: .trailing) {
            VStack(spacing: 0) {
                if !compact || panel != nil {
                    header
                        .padding(.horizontal, 12).padding(.vertical, 10)
                    Rectangle().fill(Theme.woodEdge.opacity(0.35)).frame(height: 1)
                }
                if let panel {
                    panelView(panel)
                        .frame(maxHeight: .infinity)
                        .transition(.opacity)
                } else {
                    messageList
                    inputBar.padding(compact ? 6 : 10)
                }
            }
            .frame(width: 360)
            .frame(maxHeight: maxHeight)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(LinearGradient(colors: [Theme.woodPanel, Theme.wood], startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.woodEdge.opacity(0.6), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
            .padding(.trailing, 20)
        }
    }

    // MARK: - Başlık

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.brass)
            VStack(alignment: .leading, spacing: 0) {
                Text("Masa sohbeti").font(.system(size: 15, weight: .heavy, design: .rounded))
                Text(notice ?? "Saygılı ol; küfürler gizlenir.")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(notice != nil ? Theme.brass : Theme.muted)
            }
            Spacer()
            if panel != nil {
                headerButton("chevron.left", label: "Sohbete dön") { panel = nil }
            } else {
                headerButton("person.2.fill", label: "Oyuncular: sustur ya da şikayet et") { panel = .players }
            }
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

    // MARK: - Mesajlar

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if model.chatLines.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.system(size: 22)).foregroundStyle(Theme.brass.opacity(0.6))
                            Text("Masadakilere bir selam ver.")
                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                        }
                        .padding(.top, 36)
                    }
                    ForEach(model.chatLines) { line in
                        row(line).id(line.id)
                    }
                }
                .padding(.vertical, 8)
            }
            .frame(maxHeight: .infinity)
            .defaultScrollAnchor(.bottom)
            .onChange(of: model.chatLines.last?.id) {
                if let last = model.chatLines.last?.id {
                    withAnimation(.snappy) { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .onChange(of: typing) {
                if typing, let last = model.chatLines.last?.id { proxy.scrollTo(last, anchor: .bottom) }
            }
            // Klavye açılıp kart küçülünce son mesaj görünür kalsın.
            .onChange(of: keyboard.height) {
                guard let last = model.chatLines.last?.id else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    withAnimation(.snappy) { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
        }
    }

    @ViewBuilder private func row(_ line: TableChatLine) -> some View {
        let mine = line.seat == GameModel.human
        if line.isReaction {
            Text("\(mine ? "Sen" : line.name): \(line.text)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Capsule().fill(.white.opacity(0.05)))
                .frame(maxWidth: .infinity)
        } else {
            VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
                if !mine {
                    Text(line.name)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(Avatar.styles[(model.avatars[line.seat] ?? 0) % Avatar.styles.count])
                        .padding(.horizontal, 6)
                }
                Text(line.text)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(mine ? Theme.wood : Theme.cream)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(mine ? AnyShapeStyle(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom],
                                                                      startPoint: .top, endPoint: .bottom))
                                       : AnyShapeStyle(Color.white.opacity(0.1)))
                    )
                    .contextMenu {
                        if !mine, model.profiles[line.seat] != nil {
                            Button { model.toggleMute(line.seat) } label: {
                                Label("\(line.name) adlı oyuncuyu sustur", systemImage: "speaker.slash.fill")
                            }
                            Button { panel = .report(seat: line.seat) } label: {
                                Label("Şikayet et", systemImage: "exclamationmark.bubble.fill")
                            }
                        }
                    }
            }
            .frame(maxWidth: 260, alignment: mine ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            .padding(.horizontal, 10)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("", text: $draft, prompt: Text("Masaya yaz…").foregroundStyle(Theme.muted.opacity(0.6)))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)
                .onChange(of: draft) {
                    if draft.count > TableChat.maxLength { draft = String(draft.prefix(TableChat.maxLength)) }
                }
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
            .disabled(blank)
            .opacity(blank ? 0.4 : 1)
            .animation(.snappy(duration: 0.15), value: blank)
        }
    }

    private var blank: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: - Oyuncular ve şikayet

    @ViewBuilder private func panelView(_ panel: Panel) -> some View {
        switch panel {
        case .players:
            ScrollView {
                VStack(spacing: 8) {
                    let others = (1..<4).filter { model.profiles[$0] != nil }
                    if others.isEmpty {
                        Text("Masada senden başka gerçek oyuncu yok.")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                            .padding(.top, 30)
                    }
                    ForEach(others, id: \.self) { seat in
                        playerRow(seat)
                    }
                }
                .padding(12)
            }
        case let .report(seat):
            ScrollView {
                VStack(spacing: 7) {
                    Text("\(model.names[seat]) neden şikayet ediliyor?")
                        .font(.system(size: 13, weight: .bold)).multilineTextAlignment(.center)
                    ForEach(Self.reasons, id: \.self) { reason in
                        Button(reason) { Task { await report(seat: seat, reason: reason) } }
                            .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 32))
                    }
                    Text("Şikayetin son mesajlarıyla birlikte incelenir.")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                .padding(12)
            }
        }
    }

    private func playerRow(_ seat: Int) -> some View {
        let isMuted = model.isMuted(seat)
        return HStack(spacing: 10) {
            Avatar(name: model.names[seat], size: 28, style: model.avatars[seat], rating: model.profiles[seat]?.rating)
            Text(model.names[seat])
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)
            Spacer()
            Button { model.toggleMute(seat) } label: {
                Image(systemName: isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 34, height: 30)
                    .background(Capsule().fill(isMuted ? Theme.brass.opacity(0.25) : .white.opacity(0.08)))
            }
            .accessibilityLabel(isMuted ? "Susturmayı kaldır" : "Sustur")
            Button { panel = .report(seat: seat) } label: {
                Image(systemName: "exclamationmark.bubble.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.coral)
                    .frame(width: 34, height: 30)
                    .background(Capsule().fill(.white.opacity(0.08)))
            }
            .accessibilityLabel("Şikayet et")
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.05)))
    }

    // MARK: - Eylemler

    private func send() {
        guard !blank else { return }
        if model.sendChat(draft) { draft = "" }
    }

    private func close() {
        typing = false
        onClose()
    }

    /// Şikayete oyuncunun bu masadaki son mesajları eklenir (sunucuda ileti kimliği yok).
    private func report(seat: Int, reason: String) async {
        guard let account, let id = model.profiles[seat]?.id else { return }
        let recent = model.chatLines.filter { $0.seat == seat && !$0.isReaction }.suffix(3).map(\.text)
        let quoted = recent.isEmpty ? "" : " — \"" + recent.joined(separator: "\" \"") + "\""
        if await account.report(id, messageID: nil, reason: "Masa sohbeti · \(reason)\(quoted)") {
            model.muteBlocked(id: id)
            notice = "Şikayetin alındı; oyuncu susturuldu."
        } else {
            notice = "Şikayet gönderilemedi."
        }
        panel = nil
    }
}
