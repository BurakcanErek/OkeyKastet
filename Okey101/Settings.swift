import Foundation

/// Ayar anahtarları (UserDefaults / @AppStorage).
enum SettingsKey {
    static let playerName = "oyuncuAdi"
    static let serverAddress = "sunucuAdresi"
    static let handCount = "elSayisi"
    static let botSpeed = "botHizi"
    static let botLevel = "botZorlugu"
    static let savedGame = "kayitliOyun"
    static let autoArrange = "otomatikDiz"
    static let sound = "ses"
    static let haptics = "titresim"
    static let showsThrows = "firlatmalar"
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

extension KastetBotLevel: Identifiable {
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .easy: "Kolay"
        case .medium: "Orta"
        case .hard: "Zor"
        }
    }
}

/// Ayarlardan okunan seçenekler. Oyun sırasında da yeniden okunur (ayar değişince hemen geçerli olur).
struct GameOptions {
    static let handCounts = [1, 3, 5, 7]

    var playerName = ""
    var handCount = 5
    var botSpeed = BotSpeed.normal
    var botLevel = KastetBotLevel.medium
    var autoArrange = true
    /// Masada çiple fırlatılanlar görünsün mü (kapalıysa ben de fırlatamam).
    var showsThrows = true

    static func current(_ defaults: UserDefaults = .standard) -> GameOptions {
        var options = GameOptions()
        options.playerName = defaults.string(forKey: SettingsKey.playerName) ?? ""
        let hands = defaults.integer(forKey: SettingsKey.handCount)
        options.handCount = handCounts.contains(hands) ? hands : 5
        options.botSpeed = BotSpeed(rawValue: defaults.string(forKey: SettingsKey.botSpeed) ?? "") ?? .normal
        options.botLevel = KastetBotLevel(rawValue: defaults.string(forKey: SettingsKey.botLevel) ?? "") ?? .medium
        options.autoArrange = defaults.object(forKey: SettingsKey.autoArrange) as? Bool ?? true
        options.showsThrows = defaults.object(forKey: SettingsKey.showsThrows) as? Bool ?? true
        return options
    }

    /// Çevrimiçi hesap açılırken önerilen ad; ayarlarda ad yoksa boş (sunucu K12345 gibi bir numara verir).
    var onlineName: String? {
        let trimmed = playerName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(12))
    }

    var displayName: String {
        let trimmed = playerName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Sen" : String(trimmed.prefix(12))
    }
}
