import Foundation

/// Ayar anahtarları (UserDefaults / @AppStorage).
enum SettingsKey {
    static let playerName = "oyuncuAdi"
    static let handCount = "elSayisi"
    static let botSpeed = "botHizi"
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
    var autoArrange = true

    static func current(_ defaults: UserDefaults = .standard) -> GameOptions {
        var options = GameOptions()
        options.playerName = defaults.string(forKey: SettingsKey.playerName) ?? ""
        let hands = defaults.integer(forKey: SettingsKey.handCount)
        options.handCount = handCounts.contains(hands) ? hands : 5
        options.botSpeed = BotSpeed(rawValue: defaults.string(forKey: SettingsKey.botSpeed) ?? "") ?? .normal
        options.autoArrange = defaults.object(forKey: SettingsKey.autoArrange) as? Bool ?? true
        return options
    }

    var displayName: String {
        let trimmed = playerName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Sen" : String(trimmed.prefix(12))
    }
}
