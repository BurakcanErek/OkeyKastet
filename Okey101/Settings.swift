import SwiftUI

/// Ayar anahtarları (UserDefaults / @AppStorage).
enum SettingsKey {
    static let playerName = "oyuncuAdi"
    static let handCount = "elSayisi"
    static let botSpeed = "botHizi"
    static let unopenedCapped = "acmayan404"
    static let autoArrange = "otomatikDiz"
    static let sound = "ses"
    static let haptics = "titresim"
}

enum BotSpeed: String, CaseIterable, Identifiable {
    case slow, normal, fast

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slow: "Yavaş"
        case .normal: "Normal"
        case .fast: "Hızlı"
        }
    }

    /// Bir botun turundan önceki bekleme.
    var delay: Duration {
        switch self {
        case .slow: .milliseconds(1500)
        case .normal: .milliseconds(900)
        case .fast: .milliseconds(400)
        }
    }
}

/// Yeni oyun başlarken ayarlardan okunan seçenekler.
struct GameOptions {
    static let handCounts = [1, 3, 5, 7]

    var playerName = ""
    var handCount = 5
    var botSpeed = BotSpeed.normal
    var rules = HouseRules()
    var autoArrange = true

    static func current(_ defaults: UserDefaults = .standard) -> GameOptions {
        var options = GameOptions()
        options.playerName = defaults.string(forKey: SettingsKey.playerName) ?? ""
        let hands = defaults.integer(forKey: SettingsKey.handCount)
        options.handCount = handCounts.contains(hands) ? hands : 5
        options.botSpeed = BotSpeed(rawValue: defaults.string(forKey: SettingsKey.botSpeed) ?? "") ?? .normal
        options.rules.unopenedCappedOnPairsOkeyFinish = defaults.bool(forKey: SettingsKey.unopenedCapped)
        options.autoArrange = defaults.object(forKey: SettingsKey.autoArrange) as? Bool ?? true
        return options
    }

    var displayName: String {
        let trimmed = playerName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Sen" : String(trimmed.prefix(12))
    }
}

/// Ayarlar ekranı.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @AppStorage(SettingsKey.handCount) private var handCount = 5
    @AppStorage(SettingsKey.botSpeed) private var botSpeed = BotSpeed.normal.rawValue
    @AppStorage(SettingsKey.unopenedCapped) private var unopenedCapped = false
    @AppStorage(SettingsKey.autoArrange) private var autoArrange = true
    @AppStorage(SettingsKey.sound) private var sound = true
    @AppStorage(SettingsKey.haptics) private var haptics = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Oyuncu") {
                    TextField("Adın (boş bırakılırsa \"Sen\")", text: $playerName)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                }

                Section {
                    Picker("Oyun uzunluğu", selection: $handCount) {
                        ForEach(GameOptions.handCounts, id: \.self) { Text("\($0) el").tag($0) }
                    }
                    Picker("Bot hızı", selection: $botSpeed) {
                        ForEach(BotSpeed.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Toggle("El başında taşları otomatik diz", isOn: $autoArrange)
                } header: {
                    Text("Oyun")
                } footer: {
                    Text("Oyun, seçilen el sayısı oynanınca biter; toplamı en düşük olan kazanır. Değişiklikler yeni oyunda geçerli olur.")
                }

                Section("Ses ve titreşim") {
                    Toggle("Oyun sesleri", isOn: $sound)
                    Toggle("Titreşim", isOn: $haptics)
                }

                Section {
                    Picker("Çiftten okeyle bitişte açmayan", selection: $unopenedCapped) {
                        Text("808 yazar").tag(false)
                        Text("404 yazar").tag(true)
                    }
                } header: {
                    Text("Ev kuralı")
                } footer: {
                    Text("101'in resmi kural kitabı yok; bu durum masadan masaya değişir. 808 katlamanın devamıdır, 404 bazı kaynaklardaki kuraldır.")
                }
            }
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tamam") { dismiss() }
                }
            }
        }
    }
}
