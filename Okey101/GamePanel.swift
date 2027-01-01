import SwiftUI

/// Oyunun kendi görünümündeki menü paneli: keçe masanın üstünde ahşap bir pano.
/// Giriş ekranında Ayarlar + Kurallar, oyun içinde ayrıca Oyun (devam / yeni oyun / ana menü) sekmesiyle açılır.
struct GamePanel: View {
    enum Tab: String, Identifiable {
        case game, settings, rules
        var id: String { rawValue }
        var title: String {
            switch self {
            case .game: "Oyun"
            case .settings: "Ayarlar"
            case .rules: "Kurallar"
            }
        }
        var icon: String {
            switch self {
            case .game: "suit.club.fill"
            case .settings: "slider.horizontal.3"
            case .rules: "book.closed.fill"
            }
        }
    }

    /// Oyun sekmesinin düğmeleri (yalnızca oyun içinde).
    struct GameActions {
        /// Yeni oyun (çevrimiçi masada yok).
        let onRestart: (() -> Void)?
        let onExit: () -> Void
    }

    let tabs: [Tab]
    var gameActions: GameActions?
    /// Çevrimiçi masada: ad, oyun uzunluğu ve bot ayarları gizlenir (masada geçerli değiller).
    var online = false
    let onClose: () -> Void
    @State private var tab: Tab

    init(tabs: [Tab], initial: Tab? = nil, gameActions: GameActions? = nil, online: Bool = false,
         onClose: @escaping () -> Void) {
        self.online = online
        self.tabs = tabs
        self.gameActions = gameActions
        self.onClose = onClose
        _tab = State(initialValue: initial ?? tabs[0])
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 10) {
                header
                Group {
                    switch tab {
                    case .game: gamePane
                    case .settings: SettingsPane(online: online)
                    case .rules: RulesPane()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(14)
            .frame(maxWidth: 640, maxHeight: 340)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [Theme.woodPanel, Theme.wood], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
            )
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.woodEdge, lineWidth: 1.5))
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .foregroundStyle(Theme.cream)
    }

    private var header: some View {
        HStack(spacing: 8) {
            ForEach(tabs) { item in
                Button {
                    withAnimation(.snappy(duration: 0.2)) { tab = item }
                } label: {
                    Label(item.title, systemImage: item.icon)
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .foregroundStyle(tab == item ? Theme.wood : Theme.cream)
                        .background(Capsule().fill(tab == item ? AnyShapeStyle(Theme.brass) : AnyShapeStyle(.black.opacity(0.2))))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.brass)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(.black.opacity(0.25)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kapat")
        }
    }

    private var gamePane: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            Button("Oyuna devam et", action: onClose)
                .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 46))
            if let gameActions {
                if let onRestart = gameActions.onRestart {
                    Button("Yeni oyun başlat", action: onRestart)
                        .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
                }
                Button("Ana menüye dön", action: gameActions.onExit)
                    .buttonStyle(KahvehaneButtonStyle(kind: .wood, height: 40))
            }
            Text(gameActions?.onRestart == nil
                 ? "Masadan çıkarsan yerine bot oynar."
                 : "Oyun kaydedilir; ana menüden kaldığın yerden devam edebilirsin.")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
        }
        .frame(width: 300)
    }
}

// MARK: - Ayarlar

private struct SettingsPane: View {
    let online: Bool
    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @AppStorage(SettingsKey.handCount) private var handCount = 5
    @AppStorage(SettingsKey.botSpeed) private var botSpeed = BotSpeed.normal.rawValue
    @AppStorage(SettingsKey.botLevel) private var botLevel = KastetBotLevel.medium.rawValue
    @AppStorage(SettingsKey.autoArrange) private var autoArrange = true
    @AppStorage(SettingsKey.sound) private var sound = true
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.showsThrows) private var showsThrows = true
    #if DEBUG
    @AppStorage(SettingsKey.serverAddress) private var serverAddress = ""
    #endif

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 18) {
                if !online { offlineOptions }
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Masa")
                    toggle("El başında taşları otomatik diz", isOn: $autoArrange)
                    if online { toggle("Su balonu, domates ve terlik fırlatma", isOn: $showsThrows) }
                    sectionTitle("Ses ve titreşim").padding(.top, 8)
                    toggle("Oyun sesleri", isOn: $sound)
                    toggle("Titreşim", isOn: $haptics)
                    #if DEBUG
                    if !online {
                        sectionTitle("Geliştirme sunucusu").padding(.top, 8)
                        TextField("", text: $serverAddress, prompt: Text("Boşsa canlı sunucu (Railway)").foregroundStyle(Theme.muted.opacity(0.6)))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(.black.opacity(0.25)))
                            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.woodEdge, lineWidth: 1))
                        Text("Yalnızca Xcode sürümünde. Simülatör: localhost · Telefon: Mac'in adresi, örn. 192.168.1.230")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.muted)
                    }
                    #endif
                    Text(online ? "Adını ve avatarını çevrimiçi profilinden değiştirebilirsin."
                                : "Değişiklikler hemen geçerli olur; otomatik dizme bir sonraki elde uygulanır.")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 10)
                }
                .frame(maxWidth: online ? 380 : .infinity)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
    }

    /// Yalnızca botlara karşı oyunda geçerli ayarlar.
    private var offlineOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("Adın") {
                TextField("", text: $playerName, prompt: Text("Boş bırakılırsa \"Sen\"").foregroundStyle(Theme.muted.opacity(0.6)))
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.woodEdge, lineWidth: 1))
            }
            field("Oyun uzunluğu") {
                PillPicker(options: GameOptions.handCounts.map { ("\($0) el", $0) }, selection: $handCount)
            }
            field("Bot zorluğu") {
                PillPicker(options: KastetBotLevel.allCases.map { ($0.title, $0.rawValue) }, selection: $botLevel)
            }
            field("Bot hızı") {
                PillPicker(options: BotSpeed.allCases.map { ($0.title, $0.rawValue) }, selection: $botSpeed)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(title)
            content()
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased(with: Locale(identifier: "tr")))
            .font(.system(size: 9, weight: .heavy)).tracking(1.2)
            .foregroundStyle(Theme.brass)
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).font(.system(size: 13, weight: .semibold))
        }
        .tint(Theme.brassBottom)
        .padding(.vertical, 4)
    }
}

/// Pirinç seçili haplardan oluşan seçici.
private struct PillPicker<Value: Hashable>: View {
    let options: [(String, Value)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.1) { title, value in
                let selected = selection == value
                Button {
                    withAnimation(.snappy(duration: 0.15)) { selection = value }
                } label: {
                    Text(title)
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .foregroundStyle(selected ? Theme.wood : Theme.cream)
                        .background(RoundedRectangle(cornerRadius: 9)
                            .fill(selected ? AnyShapeStyle(LinearGradient(colors: [Theme.brassTop, Theme.brassBottom], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(.black.opacity(0.22))))
                        .overlay(RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(selected ? Theme.brassLight : Theme.woodEdge, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

// MARK: - Kurallar

private struct RulesPane: View {
    @State private var selected = RuleTopic.all[0].id

    var body: some View {
        let topic = RuleTopic.all.first { $0.id == selected } ?? RuleTopic.all[0]
        HStack(alignment: .top, spacing: 14) {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(RuleTopic.all) { item in
                        let isSelected = item.id == selected
                        Button {
                            withAnimation(.snappy(duration: 0.15)) { selected = item.id }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.icon).frame(width: 18)
                                Text(item.title).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .foregroundStyle(isSelected ? Theme.wood : Theme.cream)
                            .background(RoundedRectangle(cornerRadius: 9)
                                .fill(isSelected ? AnyShapeStyle(Theme.brass) : AnyShapeStyle(.black.opacity(0.18))))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(width: 170)

            ScrollView {
                RuleTopicContent(topic: topic)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(topic.id)
            }
            .scrollIndicators(.hidden)
        }
    }
}

private struct RuleTopicContent: View {
    let topic: RuleTopic

    var body: some View {
        let examples = topic.lines.filter { $0.hasPrefix("Örnek:") }
        let rules = topic.lines.filter { !$0.hasPrefix("Örnek:") }
        VStack(alignment: .leading, spacing: 10) {
            Text(topic.title).font(Theme.display(20)).foregroundStyle(Theme.brass)
            ForEach(rules, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(Theme.brass).frame(width: 5, height: 5)
                    Text(line).font(.system(size: 13, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !examples.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("ÖRNEKLER").font(.system(size: 9, weight: .heavy)).tracking(1.2).foregroundStyle(Theme.brass)
                    ForEach(examples, id: \.self) { line in
                        Text(line.replacingOccurrences(of: "Örnek: ", with: ""))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.2)))
            }
        }
        .padding(.trailing, 4)
    }
}
